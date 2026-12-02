#!/usr/bin/env bash
# One-word controls for the GKE lab cluster (ck-lab).
#   bash scripts/gke.sh status          node count right now
#   bash scripts/gke.sh on              scale the spot pool up and wait for Ready nodes
#   bash scripts/gke.sh off             scale the spot pool to 0 (stops node costs)
#   bash scripts/gke.sh off --backup    Velero backup first, then scale to 0
# The control plane stays up (free under the GKE free tier), so apps come back on "on".
set -euo pipefail
CLUSTER="${GKE_CLUSTER:-ck-lab}"
ZONE="${GKE_ZONE:-northamerica-northeast2-a}"
POOL="${GKE_POOL:-spot}"
NODES="${GKE_NODES:-2}"
CTX="${GKE_CONTEXT:-gke-lab}"

count() { gcloud container clusters describe "$CLUSTER" --zone "$ZONE" --format='value(currentNodeCount)'; }

case "${1:-status}" in
  status)
    n="$(count)"
    echo "Cluster $CLUSTER: $n node(s) running"
    [ "${n:-0}" -gt 0 ] && echo "Reminder: nodes cost money while on. Turn off with: bash scripts/gke.sh off"
    ;;
  on)
    gcloud container clusters resize "$CLUSTER" --node-pool "$POOL" --num-nodes "$NODES" --zone "$ZONE" --quiet
    echo "Waiting for $NODES Ready node(s)..."
    until [ "$(kubectl --context "$CTX" get nodes --no-headers 2>/dev/null | awk '$2=="Ready"' | wc -l)" -ge "$NODES" ]; do sleep 10; done
    kubectl --context "$CTX" get nodes
    ;;
  off)
    if [ "${2:-}" = "--backup" ]; then
      command -v velero >/dev/null || { echo "velero CLI not installed"; exit 1; }
      name="manual-$(date +%Y%m%d-%H%M)"
      velero --kubecontext "$CTX" backup create "$name" --wait
      velero --kubecontext "$CTX" backup get "$name"
    fi
    gcloud container clusters resize "$CLUSTER" --node-pool "$POOL" --num-nodes 0 --zone "$ZONE" --quiet
    echo "Off. Node costs stopped; disks and the free control plane remain."
    ;;
  *) echo "Usage: $0 status | on | off [--backup]"; exit 1 ;;
esac
