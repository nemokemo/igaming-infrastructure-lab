#!/usr/bin/env bash
set -euo pipefail
[[ "$(kubectl config current-context)" == "kind-igaming" ]]
mkdir -p evidence
exec > >(tee evidence/gitops.log) 2>&1
kubectl create namespace argocd
# CI uses a short-lived, read-only token for this exact repository.
if [[ -n "${GH_GITOPS_TOKEN:-}" ]]; then
  kubectl -n argocd create secret generic lab-repo --from-literal=type=git --from-literal=url=https://github.com/nemokemo/igaming-infrastructure-lab.git --from-literal=username=x-access-token --from-literal=password="$GH_GITOPS_TOKEN"
  kubectl -n argocd label secret lab-repo argocd.argoproj.io/secret-type=repository
fi
kubectl apply --server-side --force-conflicts -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.4.19/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=180s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=180s
kubectl apply -f gitops/application.yaml
for i in $(seq 1 90); do
  sync=$(kubectl -n argocd get application igaming-platform -o jsonpath='{.status.sync.status}')
  health=$(kubectl -n argocd get application igaming-platform -o jsonpath='{.status.health.status}')
  echo "sync=$sync health=$health"
  if [[ "$sync" == Synced && "$health" == Healthy ]]; then break; fi
  [[ "$i" != 90 ]] || exit 1
  sleep 3
done
echo "Simulate drift: scale session to one"
kubectl -n igaming scale deployment session --replicas=1
kubectl -n argocd annotate application igaming-platform argocd.argoproj.io/refresh=hard --overwrite
for i in $(seq 1 90); do
  replicas=$(kubectl -n igaming get deployment session -o jsonpath='{.spec.replicas}')
  ready=$(kubectl -n igaming get deployment session -o jsonpath='{.status.readyReplicas}')
  if [[ "$replicas" == 2 && "$ready" == 2 ]]; then
    kubectl -n argocd get application igaming-platform -o yaml > evidence/argocd-application.yaml
    echo "GitOps self-healing restored two ready replicas"; exit 0
  fi
  sleep 3
done
echo "GitOps drift did not resolve"; exit 1
