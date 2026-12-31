"""Synthetic session platform. No wagering, payment, real users or personal data."""
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import urlopen
from urllib.error import URLError
from collections import Counter

ROLE = os.getenv("ROLE", "gateway")
SESSION_URL = os.getenv("SESSION_URL", "http://session:8080")
VERSION = os.getenv("VERSION", "1.0.0")
FAIL_READY = os.getenv("FAIL_READY", "false").lower() == "true"
LOCK = threading.Lock()
REQUESTS = Counter()
DURATIONS = Counter()
BUCKETS = (.005, .01, .025, .05, .1, .25, .5, 1, 2.5, 5)

def record(route, status, elapsed):
    with LOCK:
        REQUESTS[(route, status)] += 1
        DURATIONS[(route, "sum")] += elapsed
        DURATIONS[(route, "count")] += 1
        for b in BUCKETS:
            if elapsed <= b:
                DURATIONS[(route, str(b))] += 1

def metrics():
    lines = ["# HELP http_requests_total HTTP requests by route and status",
             "# TYPE http_requests_total counter"]
    with LOCK:
        for (route, status), count in sorted(REQUESTS.items()):
            lines.append(f'http_requests_total{{role="{ROLE}",route="{route}",status="{status}"}} {count}')
        lines.extend(["# HELP http_request_duration_seconds Request duration", "# TYPE http_request_duration_seconds histogram"])
        for route in sorted({r for r, _ in DURATIONS}):
            labels = f'role="{ROLE}",route="{route}"'
            for b in BUCKETS:
                lines.append(f'http_request_duration_seconds_bucket{{{labels},le="{b}"}} {DURATIONS[(route,str(b))]}')
            lines.append(f'http_request_duration_seconds_bucket{{{labels},le="+Inf"}} {DURATIONS[(route,"count")]}')
            for k in ("sum", "count"):
                lines.append(f'http_request_duration_seconds_{k}{{{labels}}} {DURATIONS[(route,k)]}')
    return "\n".join(lines)+"\n"

class Handler(BaseHTTPRequestHandler):
    def respond(self, status, value, content_type="application/json"):
        body = json.dumps(value).encode() if content_type == "application/json" else value.encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        start = time.monotonic()
        route = self.path.split("?", 1)[0]
        if route == "/healthz":
            return self.respond(200, {"ok": True})
        if route == "/readyz":
            return self.respond(503 if FAIL_READY else 200, {"ready": not FAIL_READY})
        if route == "/metrics":
            return self.respond(200, metrics(), "text/plain; version=0.0.4; charset=utf-8")
        if route == "/version":
            return self.respond(200, {"role": ROLE, "version": VERSION})
        if route == "/session" and ROLE == "session":
            status, value = 200, {"session": "synthetic", "version": VERSION}
        elif route == "/api/session" and ROLE == "gateway":
            try:
                with urlopen(SESSION_URL + "/session", timeout=1.5) as response:
                    upstream = json.load(response)
                status, value = 200, {"gateway": VERSION, "upstream": upstream}
            except (URLError, TimeoutError, ValueError, OSError):
                status, value = 503, {"error": "session service unavailable"}
        else:
            route = "unknown"
            status, value = 404, {"error": "not found"}
        record(route, status, time.monotonic() - start)
        self.respond(status, value)

class LabServer(ThreadingHTTPServer):
    # Absorb concurrent connection bursts; default backlog is only five.
    request_queue_size = 128

if __name__ == "__main__":
    LabServer(("0.0.0.0", int(os.getenv("PORT", "8080"))), Handler).serve_forever()
