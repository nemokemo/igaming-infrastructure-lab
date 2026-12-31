#!/usr/bin/env bash
# Run only against the lab cluster; never point this at production.
set -euo pipefail
export TZ=UTC
[[ "$(kubectl config current-context)" == "kind-igaming" ]]
mkdir -p evidence
exec > >(tee evidence/incident.log) 2>&1
k() { kubectl -n igaming "$@"; }
stamp() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*"; }
code() { curl --max-time 3 -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/session || true; }
wait_code() {
  local expected="$1"
  for i in $(seq 1 60); do
    [[ "$(code)" == "$expected" ]] && return 0
    sleep 1
  done
  echo "Timed out waiting for HTTP $expected"; return 1
}
restore() { k scale deployment/session --replicas=2 >/dev/null 2>&1 || true; }
trap restore EXIT
stamp "Baseline"; wait_code 200
k get pods -o wide
stamp "Delete one session pod to verify replica redundancy"
pod=$(k get pod -l app=session -o jsonpath='{.items[0].metadata.name}')
k delete pod "$pod" --wait=false
for i in $(seq 1 10); do wait_code 200; sleep 1; done
k rollout status deployment/session --timeout=90s
stamp "Redundancy and self-healing observed"
stamp "Inject dependency outage (scale session to zero)"
start=$(date +%s)
k scale deployment/session --replicas=0
wait_code 503
detected=$(date +%s)
stamp "HTTP 503 detected after $((detected-start))s; gateway still alive"
curl -fsS http://127.0.0.1:8080/healthz
for i in $(seq 1 120); do
  code >/dev/null
  curl -fsS http://127.0.0.1:9090/api/v1/alerts > evidence/alerts-outage.json
  if python3 -c 'import json; d=json.load(open("evidence/alerts-outage.json")); assert any(a["labels"]["alertname"]=="SessionUnavailable" and a["state"]=="firing" for a in d["data"]["alerts"])' 2>/dev/null; then
    stamp "Prometheus SessionUnavailable is firing"; break
  fi
  if [[ "$i" == 120 ]]; then echo "Alert did not fire"; exit 1; fi
  sleep 2
done
stamp "Restore session replicas"
restore
k rollout status deployment/session --timeout=90s
wait_code 200
recovered=$(date +%s)
stamp "Recovery confirmed; observed outage exercise duration $((recovered-detected))s (includes deliberate alert observation)"
k get pods -o wide
stamp "Incident drill completed"
