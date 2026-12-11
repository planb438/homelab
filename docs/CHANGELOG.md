# Changelog

Newest first. One line per change that affects what runs or how to use it. Update `docs/lab-guide.md` in the same PR.

| Date | Change | Where |
| --- | --- | --- |
| 2026-12-11 | GKE capacity: CPU requests lowered (Kyverno, Prometheus, Loki, sitekit, podinfo); the two "survive a node loss" alerts swapped for "cluster 90% booked" alerts | clusters/gke/apps, apps/sitekit, apps/podinfo |
| 2026-11-27 | Security: encryption at rest (secretbox) + API audit log with auto-undo, kube-bench before/after report, Velero-on-S3 bootstrap script | ansible/security.yml, scripts/ |
| 2026-11-27 | Admin portals: ACB field-service admin, Ask Canada / Ask Authority community Q&A (new aa.dev.lab.local), CloudKanata tenant ops panel with RBAC + admission guard; two-step login for admins | apps/sitekit, apps/site-* |
| 2026-11-26 | Lab guide added to the repo; PR checklist + docs reminder workflow | docs/, .github/ |
| 2026-11-26 | Nightly HQ Google Sheets backup (setup pending: service account) | apps/hq-backup |
| 2026-11-26 | ParkingClub lab copy at pc.dev.lab.local (real Worker in workerd, test Stripe only, no email) | apps/parkingclub-lab |
| 2026-11-26 | Lab copies follow each site repo's `dev` branch; CI tags images by commit and Argo CD rolls out | apps/site-*, .github/workflows |
| 2026-11-26 | Fix: sealed secrets double name prefix (ck-ck-…) | apps/site-*/overlays/dev |
| 2026-11-26 | sitekit + 4 lab site copies with logins and PostgreSQL (ck, ask, acb, hub .dev.lab.local) | apps/sitekit, apps/site-* (PR #2) |
| 2026-11-20 | ParkingClub demo (static nginx) at parkingclub.lab.local | apps/parkingclub |
| 2026-11-19 | Civic Hub (Ask Canada) collector, web, Postgres, Grafana | apps/civic-hub |
| 2026-11-18 | Cluster builds end-to-end; Argo CD UI via Traefik | infra/, ansible/, clusters/ |

## 2026-11-27 — rebuild fix
- Fresh VMs run unattended-upgrades on first boot and hold the apt lock. The `common` role now waits for it to finish, and every apt task waits up to 15 min for the lock instead of 60 s.

## 2026-11-27 — Velero on (AWS S3)
- Bucket `cloudkanata-homelab-backups` (ca-central-1), nightly 2:30 AM, kept 30 days.
- local-path disks can't be copied by Velero, so databases and the ParkingClub lab now dump themselves into a `backup` emptyDir before every backup. Restore: `scripts/velero-restore-db.sh`.
- Velero's node agent now also runs on cp1.

## 2026-11-27 — docs
- Lab guide: database-dump step, Velero test results, full-rebuild walkthrough. README: status, rebuild order, keys to keep. MicroK8s marked legacy: libvirt + Terraform + Ansible/kubeadm is the only build path.

## 2026-11-28 — Falco
- Falco 0.45.2 (chart 9.2.2) on all 3 nodes via Argo CD (`clusters/lab/apps/15-falco.yaml`): modern eBPF, JSON alerts at Notice and above, 128 Mi per node. Test: `scripts/falco-test.sh`.

## 2026-11-29 — Windows VM (side tool)
- `scripts/windows-vm.sh` + `docs/windows-vm.md`: create/view/start/stop/eject/delete a Windows VM on the lab host. ISO path is a setting, never in Git; delete keeps the ISO. Not part of the cluster.

## 2026-11-30 — monitoring prep
- Alertmanager reads its config from a SealedSecret (`alertmanager-email`); `scripts/setup-alert-email.sh` asks for the addresses and a Gmail App Password (hidden) and seals them. `setup-monitoring.sh` works in either order.
- Monitoring **on** (commit 99e28c4): kube-prometheus-stack 93.4.1 running (Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter on all 3 nodes). All main pods landed on w2. Email alerts go to the digital-mentor Gmail through Gmail SMTP; test alert (`amtool alert add`) delivered. Watch: cp1 memory rose 75% → 90% after install (more API traffic from scraping), and kube-scheduler/controller-manager restarted once. Loki logs and the worker RAM bump stay on the to-do list.

## 2026-12-02 — Google Cloud lab (Lesson 3 code)
- Cloud side moves from AWS to Google Cloud: one zonal GKE Standard cluster planned (Toronto); laptop lab stays for control-plane practice.
- `infra/gcp/bootstrap.sh` (Terraform state bucket, versioned, public access blocked) and `infra/gcp/network/` (VPC `ck-lab`, subnet `gke-nodes` with `pods`/`services` ranges, Cloud Router + NAT). Terraform uses impersonation of `terraform@ck-lab-planb438`, no key files.
- New `docs/gcp.md` (why, on/off, AWS → Google Cloud, lessons, security notes).
- Applied: state bucket created by `bootstrap.sh`; `terraform apply` in `infra/gcp/network` added 4 resources (network, subnet, router, NAT). Google provider v8.12.0.
- Lesson 4 code: `infra/gcp/gke/` (zonal GKE Standard `ck-lab`, Dataplane V2, private nodes, DNS-based control plane endpoint with no public IP endpoint, Workload Identity, minimal node service account, spot pool of 2 x e2-standard-2). Provider pinned `~> 8.12`.
- Applied: `infra/gcp/gke` added 5 resources; cluster `ck-lab` created in 8m18s, node pool `spot` in 1m3s. Warning to clean up: `remove_default_node_pool` is deprecated on GKE 1.36.4+.
- Lesson 5 code: `clusters/gke/` (root app `root-gke`, first app podinfo into `demo`), `scripts/bootstrap-argocd.sh` takes `gke` (context `gke-lab`); no argument still bootstraps the laptop lab unchanged. kubectl on the host upgraded to 1.35 (works with laptop 1.34 and GKE 1.36); kube contexts renamed `laptop-lab` and `gke-lab`.
- Lesson 6 code: `infra/gcp/backup/` (Velero bucket + service account + Workload Identity), `clusters/gke/apps/14-velero.yaml` (no key file, CSI snapshots, nightly 30 days), `platform/velero-gke/` (VolumeSnapshotClass), `scripts/gke.sh` (on / off [--backup] / status).
- Lesson 7 code: Kyverno on GKE (`clusters/gke/apps/06-kyverno.yaml`, `07-policies.yaml`), firewall rule for private-cluster webhooks (`infra/gcp/gke`, tcp:9443 from the control plane range to the node service account), policies also check `demo`. Laptop Velero restore-test namespace note: GKE `restore-test` can be deleted.
- Kyverno 1.20 removed legacy `kyverno.io` ClusterPolicy support (GKE showed `READY False: legacy kyverno.io policies are no longer supported`). `policies/kyverno/` rewritten as CEL `ValidatingPolicy` (`policies.kyverno.io/v1`, Audit, namespaces dev/stage/prod/demo). Laptop Kyverno pinned from `"*"` to `3.10.*` so both clusters run the same line.
- Lesson 8 code: monitoring + Loki + Alloy on GKE (`clusters/gke/apps/13-monitoring.yaml`, `16-loki.yaml`, `17-alloy.yaml`) and `infra/gcp/logging/` (Loki bucket + Workload Identity). Loki's Helm chart moved to grafana-community in March 2026.
- Lesson 8 running: Grafana, Loki (GCS), Alloy, Alertmanager, Prometheus (10 Gi disk). Fixes: Loki service account renamed `loki-logs` (Google ids need 6-30 characters); operator restart needed once for Prometheus to reconcile.
- Lesson 9 code: Falco on GKE (`clusters/gke/apps/15-falco.yaml`, same settings as the laptop; alerts flow to Loki). `scripts/falco-test.sh` takes `KUBE_CONTEXT` (unset = current context, as before).
- Lesson 10 code: Sealed Secrets on GKE with the shared laptop key (portable across clusters and clouds); `scripts/sealed-secrets-key.sh backup|restore <context>`; GKE Alertmanager email via `platform/monitoring-gke/` (copy of the laptop's sealed `alertmanager-email`).
- Lesson 10 verified: shared key restored on GKE; laptop-sealed `alertmanager-email` decrypted unchanged (SealedSecret Synced True, Secret created); Alertmanager 2/2; test alert `GkeTestEmail` delivered to the digital-mentor inbox. amtool warns about the old label parser for `--annotation` values with spaces; harmless.
- Laptop becomes the test bench: `10-workloads`, `13-monitoring` and `14-velero` (AWS S3) parked in `clusters/lab/optional/`; GKE is the main lab. One-time cleanup: `kubectl --context laptop-lab delete ns dev stage prod`.
- Lesson 11 code: Cloudflare Tunnel to GKE on `cloudkanata.ca` (`clusters/gke/apps/03-traefik.yaml` ClusterIP, `04-cert-manager`, `11-cert-issuers`, `12-cloudflared`, `18-ingress-gke`; `platform/cloudflared-gke/`, `platform/ingress-gke/`), `scripts/seal-cloudflared-token.sh`. No public IP or Google load balancer.
- Lesson 11 verified: tunnel `gke-lab` healthy (4 QUIC connections to Toronto), `podinfo-gke.cloudkanata.ca` public; `argocd-gke` and `grafana-gke` require Cloudflare Access (one Access app, reusable policy "GKE admin", single allowed email) before their own logins. Gotcha: a reusable Access policy protects nothing until an application uses it.
- GKE Velero nightly backup moved from 2:30 AM to midnight Toronto (`0 5 * * *` UTC; 1 AM during daylight time). Runs only while nodes are on; `scripts/gke.sh off --backup` covers nights the cluster is off.
- Lesson 12 Phase A code: `clusters/gke/apps/20-workloads-gke.yaml` (list-based ApplicationSet, finalizers so removed apps are cleaned up) and `apps/{podinfo,site-cloudkanata,site-acb}/gke/<env>/` (overlay + IngressRoute, lab Ingress removed). Validated with `kustomize build`.
- Fix: the CloudKanata ops-panel guard (`ValidatingAdmissionPolicy ck-sitekit-ops-tenants-only`) was never created on either cluster: the API rejects `resources: ["*", "*/*"]` ("if '*/*' is present, must not specify other resources"). Now `["*/*"]`. Found because Argo CD showed it Missing on GKE.
- Fix: the ops panel's ClusterRoleBinding pointed at `sitekit-ops` while the real service account is `ck-sitekit-ops` (kustomize's namePrefix does not rename subjects that name a namespace), so the panel had no cluster rights on either cluster. Found while testing the admission policy with `kubectl --as`.
- Lesson 12 Phase A verified: 5 apps Synced/Healthy on GKE; admission policy test with `kubectl --as=system:serviceaccount:dev:ck-sitekit-ops`: non-tenant namespace denied, `t-*` without label denied, `t-*` with `cloudkanata.io/tenant` allowed. Lesson: test a security control both ways (it blocks AND it allows), and read who refused (RBAC vs admission).
- Lesson 12 Phase B code: Ask Authority, Ask Canada and hub site copies on GKE (`apps/site-{askauthority,askcanada,hub}/gke/dev/`, 3 lines in `20-workloads-gke`). Hostnames `aa-dev-gke`, `ask-dev-gke`, `hub-dev-gke` (behind Cloudflare Access). Capacity before: node 1 CPU requests 47%, ~0.33 vCPU / ~0.7 GiB added.
- Lesson 12 Phase B verified: 3 more site copies Synced/Healthy (web pods restart once at start while their database comes up). Capacity after: node 1 CPU requests 64%, memory requests 44%.
- Restore drill PASSED on GKE (ACB lab DB): table dropped in `dev`, recovered into namespace `drill` from a Velero CSI snapshot. Lesson: label-filtered backups miss controller-made Secrets. Runbook: `docs/restore-drill.md`.
- Housekeeping (Dec 4): civic-hub `requests` 2.32.3 -> 2.33.0 (closes both Dependabot alerts); sitekit web gets a startupProbe (no more one restart while the DB starts); original GKE demo `podinfo-gke` retired (`clusters/gke/apps/10-podinfo.yaml` and its route removed; dev/stage/prod replace it).

## 2026-12-11 — GKE overcommit alerts
- Cause: KubeCPUOvercommit and KubeMemoryOvercommit emailed from Dec 3 to Dec 7. They fire when every pod could not fit on the cluster with one node gone. With 2 x e2-standard-2 that means one 2-vCPU node; after Lesson 12 Phase B the pods asked for about 3.0 vCPU (node 1 64%, node 2 95% booked), 1.11 vCPU over, and memory 427 MB over. Real CPU use was much lower (Dec 2: 17% used vs 58% requested).
- CPU requests lowered (memory unchanged, no CPU limits anywhere, so nothing is slowed): Kyverno 4 controllers 100m -> 25m, Prometheus 200m -> 100m, Loki 100m -> 50m, sitekit web and Postgres 50m -> 25m (all 5 site copies, laptop too), podinfo 20m -> 10m. About 0.74 vCPU freed: roughly 3.0 -> 2.3 vCPU requested, about 60% of the two nodes.
- `13-monitoring.yaml`: `defaultRules.disabled` turns off the two node-loss alerts; new `LabCPURequestsHigh` / `LabMemoryRequestsHigh` (requests over 90% of both nodes for 15 min) warn before pods go Pending. With a third node the originals can come back.
