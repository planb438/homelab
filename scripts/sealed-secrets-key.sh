#!/usr/bin/env bash
# One Sealed Secrets key for every cluster: seal a secret once, open it on the laptop, GKE or any other cloud.
#   bash scripts/sealed-secrets-key.sh backup  <kube-context>   save the cluster's key(s) to ~/homelab-keys/sealed-secrets-key.yaml
#   bash scripts/sealed-secrets-key.sh restore <kube-context>   load that key into a cluster and make it the only one
# The key file is a PRIVATE key: never commit it, never paste it anywhere; keep a copy in your password manager.
set -euo pipefail
ACTION="${1:-}"; CTX="${2:-}"
KEY="${SEALED_KEY_FILE:-$HOME/homelab-keys/sealed-secrets-key.yaml}"
SEL=sealedsecrets.bitnami.com/sealed-secrets-key
[ -n "$CTX" ] || { echo "Usage: $0 backup|restore <kube-context>"; exit 1; }
K=(kubectl --context "$CTX" -n kube-system)

case "$ACTION" in
  backup)
    mkdir -p "$(dirname "$KEY")"
    umask 077
    "${K[@]}" get secret -l "$SEL" -o yaml > "$KEY"
    echo "Saved $("${K[@]}" get secret -l "$SEL" --no-headers | wc -l) key(s) from $CTX to $KEY"
    ;;
  restore)
    [ -f "$KEY" ] || { echo "No key file at $KEY"; exit 1; }
    # strip fields that belong to the cluster the key came from (same filter as the laptop rebuild)
    keep=$(grep -vE '^\s+(resourceVersion|uid|creationTimestamp):' "$KEY" | "${K[@]}" apply -f - -o name)
    echo "Loaded: $keep"
    # remove any key this cluster made by itself, so new secrets are sealed with the shared key only
    for s in $("${K[@]}" get secret -l "$SEL" -o name); do
      grep -qx "$s" <<<"$keep" || { echo "Removing this cluster's own key: $s"; "${K[@]}" delete "$s"; }
    done
    "${K[@]}" rollout restart deploy/sealed-secrets-controller
    "${K[@]}" rollout status deploy/sealed-secrets-controller --timeout=180s
    echo "Done: $CTX now uses the shared key. Existing SealedSecrets will be decrypted on startup."
    ;;
  *) echo "Usage: $0 backup|restore <kube-context>"; exit 1 ;;
esac
