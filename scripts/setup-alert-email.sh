#!/usr/bin/env bash
# Seals Alertmanager's email settings so alerts arrive in your inbox. Nothing secret is printed or written in plain text.
#   bash scripts/setup-alert-email.sh        then: git add -A && git commit -m "alerts: email" && git push
# Needs: a Gmail account to SEND from, with 2-Step Verification on and an App Password
#        (Google Account → Security → 2-Step Verification → App passwords → "Alertmanager").
set -euo pipefail
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
export KUBECONFIG="${KUBECONFIG:-$REPO_DIR/ansible/kubeconfig-lab}"
OUT="$REPO_DIR/platform/monitoring/alertmanager-sealedsecret.yaml"
KUST="$REPO_DIR/platform/monitoring/kustomization.yaml"
command -v kubeseal >/dev/null || { echo "kubeseal missing - see labs/03-sealed-secrets/README.md"; exit 1; }
[ -f "$OUT" ] && { echo "$OUT exists already (delete it to change the settings)"; exit 1; }

read -rp  "Send alerts TO (your inbox): " TO
read -rp  "Send FROM (Gmail address that owns the App Password): " FROM
read -rsp "Gmail App Password for $FROM (16 letters, hidden): " PASS; echo
PASS="${PASS// /}"   # Google shows it with spaces
[ ${#PASS} -eq 16 ] || { echo "That doesn't look like a 16-letter App Password"; exit 1; }

CFG="$(cat <<YAML
global:
  smtp_smarthost: smtp.gmail.com:587
  smtp_from: "Homelab alerts <$FROM>"
  smtp_auth_username: "$FROM"
  smtp_auth_password: "$PASS"
  smtp_require_tls: true
route:
  receiver: email
  group_by: [alertname, namespace]
  group_wait: 1m
  group_interval: 10m
  repeat_interval: 12h
  routes:
    - receiver: "null"          # Watchdog fires all the time on purpose (it proves alerting works); don't email it
      matchers: ['alertname =~ "Watchdog|InfoInhibitor"']
inhibit_rules:
  - source_matchers: ['severity = critical']
    target_matchers: ['severity =~ warning|info']
    equal: [namespace, alertname]
receivers:
  - name: "null"
  - name: email
    email_configs:
      - to: "$TO"
        send_resolved: true
YAML
)"
printf '%s' "$CFG" | kubectl create secret generic alertmanager-email -n monitoring \
  --from-file=alertmanager.yaml=/dev/stdin --dry-run=client -o yaml | kubeseal -o yaml > "$OUT"
unset PASS CFG
grep -q "kind: SealedSecret" "$OUT" || { rm -f "$OUT"; echo "sealing failed"; exit 1; }
grep -q "alertmanager-sealedsecret.yaml" "$KUST" || python3 - "$KUST" <<'PY'
import sys,re; p=sys.argv[1]; s=open(p).read()
s=s.replace("resources: []","resources:\n  - alertmanager-sealedsecret.yaml") if "resources: []" in s else s.replace("resources:\n","resources:\n  - alertmanager-sealedsecret.yaml\n",1)
open(p,"w").write(s)
PY
echo "Alert email sealed for $TO (password not shown, not saved)."
echo "Next: git add -A && git commit -m 'alerts: email' && git push"
