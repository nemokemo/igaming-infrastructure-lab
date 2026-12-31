#!/usr/bin/env bash
set -euo pipefail
[[ "$(kubectl config current-context)" == "kind-igaming" ]]
mkdir -p evidence
exec > >(tee evidence/rollback.log) 2>&1
echo "Inject broken release: readiness probes return 503"
if helm upgrade platform charts/platform -n igaming --set-string failReady=true --set-string version=broken --atomic --timeout 45s; then
  echo "ERROR: a deliberately unready release was accepted"; exit 1
fi
echo "Expected upgrade failure; Helm atomic rollback"
kubectl -n igaming rollout status deploy/gateway --timeout=90s
kubectl -n igaming rollout status deploy/session --timeout=90s
helm history platform -n igaming
kubectl -n igaming get pods -o wide
curl --retry 5 --retry-all-errors --retry-delay 2 -fsS http://127.0.0.1:8080/api/session | tee evidence/recovered-session.json
python3 -c 'import json; d=json.load(open("evidence/recovered-session.json")); assert d["gateway"]=="1.0.0" and d["upstream"]["version"]=="1.0.0"'
echo "Rollback version and endpoint verified"
