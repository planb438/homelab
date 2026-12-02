#!/usr/bin/env bash
# Installs Argo CD, then hands the cluster to Git.
#   bash scripts/bootstrap-argocd.sh        -> laptop lab (clusters/lab/root.yaml), as before
#   bash scripts/bootstrap-argocd.sh gke    -> GKE (kube context gke-lab, clusters/gke/root.yaml)
set -euo pipefail
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-lab}"

command -v kubectl >/dev/null || { echo "kubectl missing: sudo snap install kubectl --classic --channel=1.34/stable"; exit 1; }

case "$TARGET" in
  lab)
    export KUBECONFIG="${KUBECONFIG:-$REPO_DIR/ansible/kubeconfig-lab}"
    [ -f "$KUBECONFIG" ] || { echo "No kubeconfig at $KUBECONFIG - run the Ansible playbook first."; exit 1; }
    K=(kubectl)
    ROOT="$REPO_DIR/clusters/lab/root.yaml"
    ;;
  gke)
    CTX="${GKE_CONTEXT:-gke-lab}"
    kubectl config get-contexts "$CTX" >/dev/null 2>&1 || {
      echo "No kube context '$CTX'. Run:"
      echo "  gcloud container clusters get-credentials ck-lab --zone northamerica-northeast2-a --dns-endpoint"
      echo "  kubectl config rename-context gke_ck-lab-planb438_northamerica-northeast2-a_ck-lab gke-lab"
      exit 1; }
    K=(kubectl --context "$CTX")
    ROOT="$REPO_DIR/clusters/gke/root.yaml"
    ;;
  *) echo "Usage: $0 [lab|gke]"; exit 1 ;;
esac

echo "Target: $TARGET"
"${K[@]}" get nodes
"${K[@]}" create namespace argocd --dry-run=client -o yaml | "${K[@]}" apply -f -
"${K[@]}" apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
"${K[@]}" -n argocd rollout status deploy/argocd-server --timeout=300s
"${K[@]}" apply -f "$ROOT"
echo "Argo CD admin password:"
"${K[@]}" -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
if [ "$TARGET" = gke ]; then
  echo "UI: kubectl --context $CTX -n argocd port-forward svc/argocd-server 8080:443  ->  https://localhost:8080"
else
  echo "UI: kubectl -n argocd port-forward svc/argocd-server 8080:443  ->  https://localhost:8080"
fi
