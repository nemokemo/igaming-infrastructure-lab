import os
import subprocess
import sys
import time
import unittest
from urllib.request import urlopen
from urllib.error import HTTPError
import json

class TestPlatform(unittest.TestCase):
    def launch(self, port, role, **extra):
        process = subprocess.Popen([sys.executable, "app/server.py"],
            env={**os.environ, "PORT": str(port), "ROLE": role, **extra},
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: (process.terminate(), process.wait(timeout=5)) if process.poll() is None else None)
        for _ in range(50):
            try:
                urlopen(f"http://127.0.0.1:{port}/healthz", timeout=.2).close()
                return process
            except OSError:
                time.sleep(.1)
        self.fail("service did not start")

    def get(self, port, path):
        with urlopen(f"http://127.0.0.1:{port}{path}", timeout=3) as r:
            return json.load(r)

    def test_gateway_success_and_dependency_failure(self):
        session = self.launch(18081, "session")
        self.launch(18080, "gateway", SESSION_URL="http://127.0.0.1:18081")
        self.assertEqual(self.get(18080, "/api/session")["upstream"]["session"], "synthetic")
        session.terminate()
        session.wait(timeout=5)
        with self.assertRaises(HTTPError) as error:
            self.get(18080, "/api/session")
        self.assertEqual(error.exception.code, 503)
        with urlopen("http://127.0.0.1:18080/metrics") as r:
            metrics = r.read().decode()
        self.assertIn('status="200"} 1', metrics)
        self.assertIn('status="503"} 1', metrics)
        self.assertIn('http_request_duration_seconds_bucket', metrics)

    def test_unready_release_and_404(self):
        self.launch(18082, "session", FAIL_READY="true")
        self.assertTrue(self.get(18082, "/healthz")["ok"])
        for path, code in [("/readyz", 503), ("/missing", 404)]:
            with self.assertRaises(HTTPError) as error:
                self.get(18082, path)
            self.assertEqual(error.exception.code, code)

if __name__ == "__main__":
    unittest.main(verbosity=2)
