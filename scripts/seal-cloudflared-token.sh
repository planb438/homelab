#!/usr/bin/env bash
# Seal the Cloudflare Tunnel token for GKE without it ever touching disk or your shell history.
# Usage: bash scripts/seal-cloudflared-token.sh    (paste the token when asked; nothing is shown)
set -euo pipefail
CTX="${KUBE_CONTEXT:-gke-lab}"
OUT="$(cd "$(dirname "$0")/.." && pwd)/platform/cloudflared-gke/tunnel-token-sealedsecret.yaml"
command -v kubeseal >/dev/null || { echo "kubeseal not found"; exit 1; }
read -rsp "Paste the tunnel token (input hidden): " TOKEN; echo
[ -n "$TOKEN" ] || { echo "No token given"; exit 1; }
printf '%s' "$TOKEN" | kubectl create secret generic cloudflared-token -n cloudflared \
  --from-file=token=/dev/stdin --dry-run=client -o yaml \
  | kubeseal --context "$CTX" --controller-namespace kube-system --controller-name sealed-secrets-controller -o yaml > "$OUT"
unset TOKEN
echo "Wrote $OUT (encrypted; safe to commit). Next: git add it, commit, push."
