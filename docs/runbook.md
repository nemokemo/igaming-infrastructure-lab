# Incident runbook — synthetic session dependency outage

**Severity:** lab simulation, critical if all session endpoints are gone.
**Signal:** HTTP 503 from gateway and `SessionUnavailable` in Prometheus.

1. Check user-facing path: `curl -i localhost:8080/api/session`; compare `/healthz`.
2. Inspect endpoints: `kubectl -n igaming get endpointslices -l kubernetes.io/service-name=session`.
3. Inspect deployments, events, probes: `kubectl -n igaming get pods -o wide`, `kubectl -n igaming describe deployment session`, `kubectl -n igaming get events --sort-by=.lastTimestamp`.
4. Check log messages: `kubectl -n igaming logs -l app=session --tail=50`; `kubectl -n igaming logs -l app=gateway --tail=50`.
5. Restore declared replicas via GitOps, or during pre-GitOps drill `kubectl -n igaming scale deployment session --replicas=2`.
6. Verify rollout, HTTP 200 and recovery of metrics before closing. Do not equate container liveness with customer readiness.

## Postmortem form

- Trigger: intentional `replicas=0` in the disposable cluster.
- Impact: synthetic session dependency inaccessible, gateway responds 503, no real users.
- Detection: timestamps and actual Prometheus alert state in `evidence/incident.log` and `evidence/alerts-outage.json`.
- Mitigation: restore replicas; compare actual HTTP status before and after.
- Follow-up: enforce desired state with Argo CD; test readiness before release; alert on missing endpoints and rising 5xx.
- Measured impact and elapsed times: take from CI logs (do not substitute estimates).

## Bad deployment

Readiness failures mean new pods should not serve traffic. Check `helm history platform -n igaming` and `kubectl -n igaming describe pod`. In Helm-only phase the `--atomic` upgrade rolls back on timeout. In GitOps phase revert the bad commit, sync and verify response version. Never manually override the production source of truth.
