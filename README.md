# iGaming Infrastructure Lab

[![Reliability lab](https://github.com/nemokemo/igaming-infrastructure-lab/actions/workflows/reliability.yml/badge.svg)](https://github.com/nemokemo/igaming-infrastructure-lab/actions/workflows/reliability.yml)

A reproducible **educational DevOps/SRE lab** for a synthetic gaming-session platform. The goal is to demonstrate infrastructure lifecycle, release safety, telemetry and recovery, not to operate a real gaming product. This is a portfolio practice project; no real bets, transactions, players or production credentials are involved.

## Verified CI results — 31 Dec 2026

[Passing integration run #2](https://github.com/nemokemo/igaming-infrastructure-lab/actions/runs/52960490178) · [Evidence ZIP](https://github.com/nemokemo/igaming-infrastructure-lab/actions/runs/52960490178/artifacts/18327827677)

| Check | Observed result |
|---|---|
| Baseline (first run) | 1,097 HTTP requests; 0 errors; p95 1.04 s — missed latency threshold |
| Revised run, 10 VUs / 20 seconds | 3,396 requests; 0 errors; p95 81.8 ms; 169.6 requests/s |
| Single session pod removed | Redundancy and automatic replacement verified |
| Session scaled to zero | Controlled HTTP 503; gateway health remained 200; Prometheus alert fired |
| Recovery | HTTP 200 after restoring replicas; 2 s from detection to verified recovery in this drill |
| Bad release | Helm rejected unready revision and restored version 1.0.0 |
| GitOps | Argo CD Synced/Healthy; restored declared two ready replicas after manual drift |
| Observability | Prometheus query, Grafana dashboard and screenshot captured in CI evidence |

The first run surfaced real latency under connection bursts. Increasing the server's TCP accept backlog from 5 to 128 retained the original 500 ms p95 threshold and the repeat run passed. These are measurements from an ephemeral synthetic lab, not a production benchmark or customer SLA.

![Grafana dashboard from actual CI run](docs/grafana.png)

## Architecture

```mermaid
flowchart LR
  K[k6 load generator] --> G[Gateway Service]
  subgraph kind["kind · Kubernetes / igaming namespace"]
    G --> G1[Gateway pod 1]
    G --> G2[Gateway pod 2]
    G1 --> S[Session Service]
    G2 --> S
    S --> S1[Session pod 1]
    S --> S2[Session pod 2]
    P[Prometheus] -. DNS discovery .-> G1
    P -. DNS discovery .-> G2
    P -. DNS discovery .-> S1
    P -. DNS discovery .-> S2
    F[Grafana] --> P
    A[Argo CD] -. sync / heal .-> G
    A -. sync / heal .-> S
  end
  T[Terraform] --> kind
  H[Helm] --> kind
  CI[GitHub Actions] --> K
  CI --> H
```

| Area | Implementation |
|---|---|
| Infrastructure as code | Terraform namespace in a dedicated local kind cluster |
| Deployment | Helm chart, two replicas each, readiness/liveness, resources, PodDisruptionBudget |
| Security | Non-root application containers, read-only filesystem, no service-account token, no published service ports |
| CI/CD | GitHub Actions creates disposable cluster, builds image, runs integration tests and captures evidence |
| GitOps | Argo CD syncs chart from Git and corrects replica drift |
| Observability | Prometheus per-pod DNS discovery; alerts for absent session targets and gateway errors; four Grafana panels |
| Reliability | k6 latency/error thresholds, pod deletion, dependency outage, Helm atomic rollback |

## Reproduce

Requirements: Linux/macOS shell, Docker, kind, kubectl, Helm 3, Terraform >=1.6, Python 3, curl. No paid cloud account. Use a disposable cluster only.

```bash
python3 -m unittest discover -s tests -v
kind create cluster --name igaming --wait 120s
docker build -t igaming-lab:local .
kind load docker-image igaming-lab:local --name igaming
terraform -chdir=infra init
terraform -chdir=infra plan
terraform -chdir=infra apply
helm upgrade --install platform charts/platform -n igaming --wait
kubectl -n igaming apply -f observability/stack.yaml
kubectl -n igaming rollout status deploy/prometheus
kubectl -n igaming rollout status deploy/grafana
```

In separate terminals (leave running):

```bash
bash scripts/forward.sh svc/gateway 8080:8080
bash scripts/forward.sh svc/prometheus 9090:9090
bash scripts/forward.sh svc/grafana 3000:3000
```

Try `curl http://localhost:8080/api/session`. Grafana: http://localhost:3000/d/igaming-reliability (anonymous viewer, isolated local demo); Prometheus: http://localhost:9090/alerts.

```bash
mkdir -p evidence
docker run --rm --user "$(id -u):$(id -g)" --network host -v "$PWD/load:/load:ro" -v "$PWD/evidence:/evidence" grafana/k6:0.54.0 run --summary-export=/evidence/k6-summary.json /load/session.js
bash scripts/incident.sh
bash scripts/rollback.sh
bash scripts/gitops-check.sh
```

On Docker Desktop, install/use k6 locally or set BASE_URL to the appropriate accessible host endpoint instead of relying on host networking.

**Order matters:** run Helm outage/rollback drills before activating Argo CD; after activation Git is the owner and self-healing intentionally reverses manual drift.

### Evidence and SLOs

- 10 virtual users, 20 seconds, p95 < 500 ms and HTTP failures < 1% in the **test window**; not a production SLA.
- One session replica is removed; healthy traffic should continue.
- Both session replicas are scaled to zero; gateway returns controlled HTTP 503; alert should fire; replicas are restored and HTTP 200 verified.
- A release with broken readiness must be rejected; Helm atomic rollback must restore known-good version.
- Argo CD must return manual replica drift to declared state.

View [workflow runs](https://github.com/nemokemo/igaming-infrastructure-lab/actions) and download the **reliability-evidence** artifact for measured results. Checks and thresholds are assertions rather than fabricated historic results. Local Python tests verified service responses, dependency failure, readiness and metrics. Kubernetes integration and GitOps status are shown by the actual workflow run.

See [incident runbook](docs/runbook.md) for diagnosis and [scope and limitations](docs/limitations.md) for production tradeoffs.

Cleanup:
```bash
kind delete cluster --name igaming
```

## About

Portfolio practice lab developed using AI-assisted engineering; validate results by reproducing the scripts and inspecting CI. No claim of commercial production experience.
