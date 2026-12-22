# homelab — lab → dev / stage / prod with GitOps

**Last updated: 2026-12-21** · Cloud: the same platform was also tested on **AWS** (kubeadm on EC2) and **Google Cloud** (GKE) on Dec 20, 2026 · Status: full rebuild from scratch tested Nov 27 2026 (VMs → cluster → hardening → Argo CD → apps) · encryption at rest + audit log + CIS report · Velero nightly to AWS S3, restore tested

**Build process:** KVM/libvirt VMs (Terraform) → kubeadm (Ansible) → Argo CD. This is the only supported way to build the lab; the old MicroK8s notes are kept in `docs/microk8s.md` for reference only.

**Docs:** [**Lab guide — every layer explained**](docs/lab-guide.md) · [Changelog](docs/CHANGELOG.md) · [Platform components (what / why / settings / AWS)](docs/components.md) · [Labs](labs/README.md) · [Civic Hub (Ask Canada)](apps/civic-hub/README.md) · [AWS plan](docs/aws.md) · [Windows VM (side tool)](docs/windows-vm.md) · Tracking: Homelab HQ (Google Sheet, CloudKanata Drive)

One laptop, one Kubernetes cluster in VMs, three environments, everything rebuilt from this repo.
Built so the **same app manifests run on AWS or Google Cloud** — only the cluster layer changes.

```
Host (Ubuntu desktop, i5-8265U 4c/8t, 18 GB RAM)
└── KVM/libvirt  (Terraform: infra/libvirt)
    ├── cp1      2 vCPU · 3 GB   192.168.122.10   control plane
    ├── w1       2 vCPU · 4 GB   192.168.122.11   worker
    └── w2       2 vCPU · 4 GB   192.168.122.12   worker
        └── kubeadm cluster (Ansible: ansible/)  + Calico (NetworkPolicy for CKS labs)
            └── Argo CD (clusters/lab) ── watches this repo
                ├── platform: local-path storage (default StorageClass), MetalLB, Traefik,
                │             cert-manager, metrics-server, Kyverno (+ policies/ in Audit mode)
                └── apps/<app>/overlays/{dev,stage,prod} → namespaces dev / stage / prod
```

## Why this shape
* **Host stays a desktop.** Nodes are VMs: snapshot before you break something, revert in seconds.
* **11 GB for the cluster, ~7 GB left for the desktop.** Heavy apps (ERPNext, Odoo, Nextcloud,
  Prometheus stack) do not all fit at once — run them in `prod`, keep `dev`/`stage` light, scale to 0 when idle.
* **"Storage errors" fix:** PVCs stayed *Pending* before because there was no **default StorageClass**.
  `platform/local-path` installs one, so every app's PVC binds. On EKS this becomes `gp3` (EBS CSI).
* **kubeadm, not Kubernetes-the-hard-way, for daily use** — it is what CKA/CKS use and rebuilds in ~10 min.
  Do the hard way once on a branch for learning.

## Quick start
```bash
# 0. host prep (once, as YOUR user — not root): KVM, libvirt, AppArmor fix, Terraform, Ansible, SSH key
bash scripts/host-prep.sh
# >>> log out and back in (or reboot) so the libvirt group applies, then check:
groups | grep libvirt && virsh -c qemu:///system list --all

# 1. VMs
cd infra/libvirt && terraform init && terraform apply      # needs ~/.ssh/id_ed25519.pub

# 2. Kubernetes
cd ../../ansible && ansible-playbook site.yml
cd .. && export KUBECONFIG=$PWD/ansible/kubeconfig-lab   # add this line to ~/.bashrc
kubectl get nodes

# 3. GitOps
bash scripts/bootstrap-argocd.sh
```

## Day to day
| Command | What it does |
|---|---|
| `scripts/lab.sh snapshot clean` | snapshot all 3 VMs |
| `scripts/lab.sh revert clean` | roll back after a CKS lab |
| `scripts/lab.sh stop` / `start` | give the RAM back to your desktop |
| `bash scripts/versions.sh` | live versions of everything (paste into Homelab HQ) |
| `for t in labs/*/tests/test.sh; do bash $t; done` | run every lab test (PASS/FAIL) |
| `bash scripts/reset-lab.sh` | delete the 3 VMs + disks and start over |
| `WIN_ISO=… bash scripts/windows-vm.sh create` | a Windows desktop VM beside the lab (not part of it; `docs/windows-vm.md`) |
| PR to `main` | CI validates Terraform + every overlay; merge = Argo CD deploys |

## Promotion flow
`apps/<app>/base` is shared. Overlays only change what differs (replicas, resources, image tag, host).
Change `dev` → PR → merge → check → copy the same change to `stage`, then `prod`.

## Opening Argo CD and the apps (through Traefik)
Traefik gets an IP from MetalLB. Point the lab names at it once:
```bash
IP=$(kubectl -n traefik get svc traefik -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
echo "$IP argocd.lab.local hello.lab.local podinfo.dev.lab.local podinfo.stage.lab.local podinfo.prod.lab.local" | sudo tee -a /etc/hosts
```
- Argo CD: https://argocd.lab.local (user `admin`; self-signed cert, so accept the browser warning)
- Apps: http://podinfo.dev.lab.local, `.stage.`, `.prod.`
- Fallback if Traefik is down: `kubectl -n argocd port-forward svc/argocd-server 8080:443` → https://localhost:8080

Argo CD is routed with an `IngressRouteTCP` in TLS passthrough (`platform/argocd-ingress/`), so Argo CD needs no config change.
New app = add an `Ingress` with `ingressClassName: traefik` and a host, then add that host to `/etc/hosts`.

## Where everything lives (and how a rebuild works)
| What | Lives in | Comes back after a rebuild? |
|---|---|---|
| Desired state (all YAML) | this GitHub repo | yes — Argo CD re-applies it |
| Your own app images (civic-hub) | GHCR, built by GitHub Actions | yes — pulled again |
| Third-party images / charts | their public registries | yes |
| Encrypted secrets | this repo (SealedSecrets) | only if you restore the **sealing key** first |
| App data (databases, PVCs) | VM disks | **only from a Velero backup** |
| VMs + Kubernetes | libvirt, built by Terraform + Ansible | yes — you re-run them (they don't sync anything) |

**Rebuild order:** `terraform apply` → `ansible-playbook site.yml` → restore the sealing key with
`grep -vE '^\s+(resourceVersion|uid|creationTimestamp):' ~/homelab-keys/sealed-secrets-key.yaml | kubectl apply -f -`
(from your password manager) → `bash scripts/bootstrap-argocd.sh` → wait for Synced →
`velero restore create --from-backup <latest> --wait` → `bash scripts/velero-restore-db.sh dev` to load the database dumps (`docs/aws-velero.md`).

**Keep these two files off the laptop** (password manager): `~/homelab-keys/sealed-secrets-key.yaml` and `~/homelab-keys/encryption-config.yaml`. The second changes on every rebuild.

**Optional platform apps** (`clusters/lab/optional/`): monitoring (`bash scripts/setup-monitoring.sh`) and
Velero backups to S3 (`bash scripts/aws-velero-bootstrap.sh <bucket> <region>` creates the bucket, IAM user and sealed key in one go). Each script seals its secret and enables the app. **Velero is on** since 2026-11-27 (bucket `cloudkanata-homelab-backups`, ca-central-1). **Monitoring is on** since 2026-11-30, with email alerts (`bash scripts/setup-alert-email.sh` first).

## Cloud lab: Google Cloud (since 2026-12-02)
The cloud side moved from AWS to Google Cloud: one zonal GKE Standard cluster in Toronto (`infra/gcp/`, guide in `docs/gcp.md`).
The laptop lab stays for control-plane and CKS practice. GKE's free tier covers one zonal cluster's management fee;
switch the cluster off by scaling its spot node pool to 0.

## AWS (also supported)
AWS is still supported alongside Google Cloud. See `docs/aws.md`. Keep `apps/` and `policies/` as they are; add `clusters/eks` and `infra/aws`
(reuse your `EKS-Terraform-Lab` modules: VPC, EKS, IRSA, EBS CSI).

## Related repos
* `argocd-applications-homelab` — app manifests to migrate into `apps/` one by one
* `Kubernetes-CKS-Security-Labs`, `CKS-Security-Labs-Preparation` — security labs to run on this cluster
* `EKS-Terraform-Lab` — course notes / Terraform modules for the AWS phase

**No secrets in this repo.** Use SOPS + age or Sealed Secrets when an app needs one.

## Troubleshooting (Ubuntu 26.04)
| Error | Fix |
|---|---|
| `scripts/...: Permission denied` | run with `bash scripts/<name>.sh`, as your user (not `sudo bash`) |
| `Package 'qemu-kvm' has no installation candidate` | fixed in host-prep (installs `qemu-system-x86`) |
| `kubectl: command not found` | `sudo snap install kubectl --classic --channel=1.34/stable` (host-prep now does this) |
| `libvirt-sock: permission denied` | log out/in after host-prep; `newgrp libvirt` works for one terminal |
| `NO_PUBKEY FC9CA96ACA026560` (Terraform) | key must come from `https://apt.releases.hashicorp.com/gpg` — host-prep does this |
| podinfo `CreateContainerConfigError` | image user is non-numeric; fixed by `runAsUser: 100` in `apps/podinfo/base` |
| `traefik` namespace empty / no ingress IP | `kubectl -n argocd get applications`, then `kubectl -n argocd describe application traefik`; chart pinned to 42.4.1; chart v38+ wants `service.spec.type`, not `service.type` (schema error) |
| `Could not open ...ubuntu-noble-base.qcow2: Permission denied` | AppArmor; host-prep sets `security_driver = "none"` in `/etc/libvirt/qemu.conf` and restarts libvirt |

## What you install vs. what Argo CD installs
You only run **three things by hand**: `host-prep.sh` → `terraform apply` → `ansible-playbook site.yml`,
then `bootstrap-argocd.sh` once. From that point **Argo CD installs everything else from this repo**:

| Installed automatically (in order) | Why |
|---|---|
| local-path storage (default StorageClass) | PVCs bind instead of staying *Pending* |
| MetalLB (192.168.122.240-250) | `LoadBalancer` services get an IP |
| Traefik | ingress / HTTP routing |
| cert-manager | TLS certificates |
| metrics-server | `kubectl top`, autoscaling |
| Kyverno + `policies/` (Audit) | guardrails: resources set, no privileged pods |
| Sealed Secrets | encrypted Secrets you can commit |
| lab CA (`platform/cert-issuers`) | HTTPS certificates for `*.lab.local` |
| every `apps/<app>/overlays/<env>` | your apps in `dev`, `stage`, `prod` |
| every `labs/<NN-name>` | security labs, each in namespace `lab-<NN-name>` |

Never `kubectl apply` apps by hand — change Git, and Argo CD makes the cluster match (it also undoes manual edits).

## How to deploy an app
```bash
git checkout -b add-wikijs
mkdir -p apps/wikijs/base apps/wikijs/overlays/{dev,prod}
# base/: Deployment, Service, PVC (no storageClassName), resources requests + memory limit
# overlays/<env>/kustomization.yaml: resources: [../../base] + what differs (replicas, host, image tag)
kubectl kustomize apps/wikijs/overlays/dev          # check it renders
git add apps/wikijs && git commit -m "wikijs: base + dev/prod" && git push -u origin add-wikijs
# open a PR → CI must pass → merge to main
```
Within ~3 minutes Argo CD creates **wikijs-dev** and **wikijs-prod** (namespaces `dev`, `prod`). Watch it:
`kubectl get applications -n argocd` or the UI (`kubectl -n argocd port-forward svc/argocd-server 8080:443`).

**Promote** dev → prod: make the same change in `overlays/prod` in a second PR.
**Remove** an environment: delete its overlay folder and merge — Argo CD deletes it from the cluster.
**Copy the pattern** from `apps/podinfo/`. Bring apps over from `argocd-applications-homelab` one at a time (`docs/migrating-apps.md`).

## Is this production-ready?
**The workflow is production-grade; this hardware is not.** It is the right place for dev, stage, demos,
CKS labs and your own low-stakes tools. Do not put clients' data here yet.

| Production-grade already | Gap on this laptop | Fix (in order) |
|---|---|---|
| GitOps: every change reviewed, versioned, reversible | 1 control plane — if cp1 dies, the cluster can't be managed | 3 control planes, or EKS (managed control plane) |
| CI validates every PR | local-path storage: data lives on one worker; lose w1 = lose its volumes | Velero nightly to AWS S3 (on, restore tested); next NFS so Velero can copy volumes directly; later Longhorn or EBS (gp3) |
| Policies (Kyverno), NetworkPolicy (Calico) | 11 GB RAM, laptop CPU, home power & internet | a VPS or EKS for real prod |
| Rebuild from scratch in ~20 min | private NAT network — not reachable from the internet | Cloudflare Tunnel for safe public access |
| Snapshots / reset scripts | Prometheus + Grafana + email alerts (on) | Prometheus + Grafana + alerting (prod overlay only) |

**Rule of thumb:** if losing the data for a day would hurt a client, it belongs on EKS or a VPS with backups —
and thanks to this repo, moving it there is a new `clusters/eks` folder, not a rewrite (`docs/aws.md`).

## Changelog
| Date | Change |
|---|---|
| 2026-12-21 | README refreshed: lab now runs on bare metal, AWS and Google Cloud |
| 2026-12-20 | Same platform tested end to end on AWS (3 nodes, audit log, etcd encryption, IMDSv2) and GKE (private spot nodes), both torn down cleanly |
| 2026-12-02 | Google Cloud lab started: project `ck-lab-planb438`, Terraform service account (impersonation), `infra/gcp/` bootstrap + network, `docs/gcp.md` |
| 2026-11-30 | Monitoring on: Prometheus, Grafana, Alertmanager email alerts (Gmail), test email delivered |
| 2026-11-28 | Falco runtime security on all nodes (modern eBPF, JSON alerts, `scripts/falco-test.sh`) |
| 2026-11-27 | Security pass (encryption at rest, audit log, kube-bench before/after); full rebuild from scratch tested (waits for VM boot and apt lock); Velero on AWS S3 with database dumps, restore tested; libvirt is the only build path (MicroK8s retired). Details: `docs/CHANGELOG.md` |
| 2026-11-19 (pm) | Optional platform apps: kube-prometheus-stack 93.4.1 (Grafana at grafana.lab.local) and Velero 12.2.5 → S3 nightly; setup scripts; `docs/aws-velero.md`; rebuild/data guide; sealed-secrets Helm URL fixed |
| 2026-11-19 | Civic Hub v0.1.0 (Ask Canada): Python collectors for IRCC, Canada.ca news, StatCan, Bank of Canada, open.canada.ca → PostgreSQL with change tracking + history; public page; Grafana; image CI to GHCR; `seal-civic-hub.sh` |
| 2026-11-18 (eve) | Labs 01–06 (pod security, network policy, sealed secrets, ingress+TLS, RBAC, supply chain) rebuilt from old repos; Sealed Secrets + lab CA; `docs/components.md`; `scripts/versions.sh`; old repos tagged `backup-2026-11-18` |
| 2026-11-18 (pm) | Argo CD UI at https://argocd.lab.local via Traefik (TLS passthrough); podinfo UID fix; Traefik chart pinned to 42.4.1 |
| 2026-11-18 | Fresh-install fixes for Ubuntu 26.04 (qemu-system-x86, AppArmor, Terraform repo, kubectl on host); `reset-lab.sh`; bootstrap finds the kubeconfig itself; deploy guide + production-readiness notes |
| 2026-11-17 | Initial repo: libvirt VMs (Terraform), kubeadm (Ansible), Argo CD app-of-apps, dev/stage/prod overlays, Kyverno, CI |
