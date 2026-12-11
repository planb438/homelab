# Google Cloud lab

The cloud side of the lab moved from AWS to Google Cloud on Dec 2, 2026: one zonal GKE Standard cluster in Toronto,
built with Terraform and fed by Argo CD from this repo. The laptop lab stays for control-plane and CKS practice.
Code: `infra/gcp/`. The full illustrated guide is the "Google Cloud Lab Guide" doc (copy in the CloudKanata Google Drive).

## Why
- Kubernetes is the focus, not one cloud's catalogue. GKE's free tier covers one zonal cluster's management fee every month.
- AWS costs kept closing the lab account; the laptop is at its RAM limit (18 GB, swapping).
- Free trial: credit until March 3, 2027; it cannot bill until upgraded.

## On and off
- Off: `gcloud container clusters resize <cluster> --node-pool spot --num-nodes 0 --zone northamerica-northeast2-a`
- On: same command with `--num-nodes 2`.
- Velero backs up to a Cloud Storage bucket for a full rebuild (Lesson 6).
- Before the trial ends: upgrade to keep the cluster, or back up and let it go.

## Two labs, two jobs (Dec 2, 2026)
- GKE is the main lab: platform, app copies, demos, monitoring and email alerts.
- The laptop is the test bench: powered on when needed for CKS/CKA practice, control-plane breakage and trying risky
  upgrades first. Monitoring, Velero and the dev/stage/prod apps are parked in `clusters/lab/optional/`; VM sizes unchanged.
- Same Git repo and the same Sealed Secrets key on both, so anything sealed opens on either cluster.
- Moving app data between them needs Velero file-system backup (Kopia); GKE disk snapshots only restore inside Google Cloud.

## AWS to Google Cloud
| AWS | Google Cloud |
| --- | --- |
| Account | Project |
| `aws` / `aws configure` | `gcloud` / `gcloud init` |
| ~/.aws/credentials | `gcloud auth application-default login` |
| IAM role for EC2 / IRSA | Service account / Workload Identity |
| VPC (regional) | VPC (global), subnets regional |
| Security group | Firewall rule (by network tag) |
| NAT Gateway | Cloud Router + Cloud NAT |
| S3 (+ DynamoDB lock) | Cloud Storage (locks state itself) |
| EKS | GKE |

Every service starts switched off: `gcloud services enable <api>` ("API not enabled" is the usual first error).
There is no root user: your Google account owns the project; tools get their own service accounts.

## Lessons
1. gcloud CLI: Toronto defaults, application default login for Terraform.
2. Project `ck-lab-planb438` linked to the trial billing; service account `terraform` (editor, projectIamAdmin,
   serviceAccountAdmin) used by impersonation. Needed `iamcredentials` and `cloudresourcemanager` APIs and a few
   minutes for IAM to spread.
3. Terraform foundations (applied Dec 2, 4 resources): state bucket `ck-lab-planb438-tfstate` (versioned, public access blocked), VPC `ck-lab`,
   subnet `gke-nodes` 10.20.0.0/24 with ranges `pods` 10.24.0.0/14 and `services` 10.28.0.0/20, Cloud NAT.

4. GKE cluster (applied Dec 2: cluster 8m18s, node pool 1m3s): zonal Standard `ck-lab` in northamerica-northeast2-a, Regular channel,
   VPC-native on `pods`/`services`, Dataplane V2, private nodes, no public IP endpoint, DNS-based endpoint
   (IAM-gated, works from any network), Workload Identity, node pool `spot` (2 x e2-standard-2, 30 GB pd-balanced,
   COS, Shielded, GKE metadata server), node service account `gke-nodes` with only
   `container.defaultNodeServiceAccount` + `artifactregistry.reader`, Cloud Logging/Monitoring for system components
   only, managed Prometheus off, deletion protection off (lab). Connect:
   `gcloud container clusters get-credentials ck-lab --zone northamerica-northeast2-a --dns-endpoint`.

5. GitOps on GKE (working Dec 2: 7 Argo CD pods Running, podinfo deployed, admin password changed): `bash scripts/bootstrap-argocd.sh gke` installs Argo CD on context `gke-lab`
   and applies `clusters/gke/root.yaml` (`root-gke`), which deploys `clusters/gke/apps/` (first app: podinfo base
   into namespace `demo`). No load balancer: Argo CD UI by
   `kubectl --context gke-lab -n argocd port-forward svc/argocd-server 8080:443`. Private nodes pull images and
   reach GitHub through Cloud NAT (first suspect for ImagePullBackOff).

6. Backups and on/off (done Dec 2: Velero Running, backup location Available, restore test PASS - namespace restore-test with pod + ConfigMap backed up, deleted, restored; gke.sh on/status tested): `infra/gcp/backup` (bucket `ck-lab-planb438-velero`, private, 35-day
   delete rule; Google service account `velero` with only bucket roles; Workload Identity link to
   `velero/velero-server`); `clusters/gke/apps/14-velero.yaml` (Velero 1.18, GCP plugin, no key file, CSI disk
   snapshots via class `pd-velero`, nightly 07:30 UTC when nodes are on, 30 days); `scripts/gke.sh on|off [--backup]|status`.

7. Kyverno (done Dec 2: 2 ValidatingPolicies READY; podinfo 2 PASS; privileged test pod `bad` 2 FAIL; staying in Audit, one shared policy set for both clusters): firewall rule `ck-lab-cp-webhooks` lets the private control plane (172.16.0.0/28)
   reach webhooks on nodes (tcp:9443); `clusters/gke/apps/06-kyverno.yaml` (chart 3.10.*) and `07-policies.yaml`
   (shared `policies/kyverno`, now also checking `demo`), Audit first, then Enforce test in `demo`.
   Kyverno 1.20 no longer runs `kyverno.io` ClusterPolicies ("legacy kyverno.io policies are no longer supported"),
   so both policies were rewritten as CEL `ValidatingPolicy` (`policies.kyverno.io/v1`); the laptop is pinned to the same chart line.

8. Monitoring + logs (done Dec 2: cluster dashboard shows CPU 16.7% used / 58.3% requested, memory 31.3% used / 39.6% requested; nodes 57% and 49%; Loki returns 714 Kyverno lines; first install: the operator stalled and never reconciled the Prometheus resource while CRDs were still arriving - `kubectl rollout restart deploy/monitoring-kube-prometheus-operator` fixed it; Loki crash-looped until its service account existed, then recovered): `infra/gcp/logging` (bucket `ck-lab-planb438-loki`, 8-day delete, service
   account `loki-logs` (Google service account names need 6-30 characters), Workload Identity `monitoring/loki`); `13-monitoring.yaml` (kube-prometheus-stack 93.4.1; etcd,
   scheduler, controller-manager, kube-proxy and CoreDNS scrapers off, kube-dns on; Prometheus 7 days on a 10 Gi
   `standard-rwo` disk; Grafana password generated by the chart; no alert receiver yet), `16-loki.yaml` (chart now
   at grafana-community, 12.*, Monolithic, GCS, 7 days), `17-alloy.yaml` (one pod: pod logs + events).
   Grafana: `kubectl --context gke-lab -n monitoring port-forward svc/monitoring-grafana 3000:80`.

9. Falco (done Dec 2: 2 pods Running in 25 s on COS; test raised `Warning Read sensitive file untrusted` for `cat /etc/shadow` in pod bait, and the same alert showed in Grafana Loki with pod, image and command; the 'write below /etc' and 'terminal shell' rules did not fire from the script): `clusters/gke/apps/15-falco.yaml`, same settings as the laptop (chart 9.2.2, modern eBPF,
   JSON alerts Notice+, 128 Mi per node, no rule auto-updates); alerts reach Loki through Alloy
   (`{namespace="falco"}` in Grafana). Test: `KUBE_CONTEXT=gke-lab bash scripts/falco-test.sh`.

10. Secrets (done, Dec 2; verified: laptop-sealed secret opened on GKE, test email delivered): Sealed Secrets on GKE with the SAME key as the laptop, chosen for portability
   (seal once, open on any cluster or cloud, works offline). `clusters/gke/apps/09-sealed-secrets.yaml` (chart 2.22.0);
   `scripts/sealed-secrets-key.sh restore gke-lab` loads `~/homelab-keys/sealed-secrets-key.yaml` and removes the key
   GKE made by itself; `backup <context>` saves a cluster's key. Email alerts: `platform/monitoring-gke/` holds a copy
   of the laptop's `alertmanager-email` SealedSecret; GKE Alertmanager uses `useExistingSecret`. Trade-off: one key
   opens every cluster's secrets, so it lives only in the password manager and `~/homelab-keys`, never in Git.

11. HTTPS without a public IP (done, Dec 3; verified: podinfo public, Argo CD + Grafana behind Cloudflare Access): Cloudflare Tunnel on `cloudkanata.ca`. Browser -> Cloudflare
   (public TLS + Access login) -> tunnel <- `cloudflared` (2 pods, dial OUT through Cloud NAT) -> Traefik (ClusterIP,
   no load balancer) -> app. cert-manager + the same `lab-ca` issuer sign `*.cloudkanata.ca` for the hop
   cloudflared -> Traefik. NetworkPolicy: only cloudflared reaches Traefik. Hostnames are one level deep
   (`argocd-gke`, `grafana-gke`, `podinfo-gke`) because Cloudflare's free certificate covers `*.cloudkanata.ca`
   only. Apps: `03-traefik`, `04-cert-manager`, `11-cert-issuers`, `12-cloudflared`, `18-ingress-gke`.
   One-time, in the Cloudflare dashboard (Zero Trust -> Networks -> Tunnels): create tunnel `gke-lab`, seal its
   token with `bash scripts/seal-cloudflared-token.sh` (never pasted anywhere else), add the three public
   hostnames -> `https://traefik.traefik.svc.cluster.local:443` with No TLS Verify + Match SNI to Host, and an
   Access application (your email only) for `argocd-gke` and `grafana-gke`.

12. Apps on GKE, Phase A (done, Dec 4; verified: podinfo dev/stage/prod and both site copies live, laptop-sealed DB passwords opened on GKE, ops-panel guard proven with kubectl --as: hacker-test and unlabelled t-demo DENIED, labelled t-demo ALLOWED): `clusters/gke/apps/20-workloads-gke.yaml` (ApplicationSet with a LIST,
   so only chosen apps run on GKE; ParkingClub stays out). Each app gets `apps/<app>/gke/<env>/` = the laptop overlay,
   minus its `*.lab.local` Ingress, plus a Traefik IngressRoute. Same images, same SealedSecrets (shared key), disks
   on GKE's default `standard-rwo` (the manifests never named a storage class, so nothing to change).
   Hostnames: `podinfo-{dev,stage,prod}-gke` (public), `ck-dev-gke` and `acb-dev-gke` (lab copies, behind Cloudflare
   Access). One tunnel route per hostname in the Cloudflare dashboard. Phase B (other sites) only if CPU allows:
   check `kubectl describe nodes | grep -A6 "Allocated resources"`.

   Phase B (done, Dec 4): Ask Authority, Ask Canada and hub copies live (`aa-dev-gke`, `ask-dev-gke`, `hub-dev-gke`,
   behind Access). All 5 brand site copies + podinfo dev/stage/prod now run on GKE. After: node 1 CPU requests 64%,
   memory requests 44%; real memory 61% / 72%. Node 2 stays CPU-booked at 95%.
   Capacity follow-up (Dec 11): this pushed the KubeCPUOvercommit / KubeMemoryOvercommit emails (pods could no longer
   all fit on one node). CPU requests trimmed and the two alerts swapped for 90%-booked alerts; see CHANGELOG 2026-12-11. Still laptop-only: civic-hub (prod secret
   missing), hq-backup (setup unfinished), ParkingClub (paused on purpose).

## Security notes
- The default Compute Engine service account gets `roles/editor` on the project automatically. GKE nodes will use
  their own minimal service account instead (Lesson 4).
- No service-account key files anywhere: impersonation only.
