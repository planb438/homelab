# Optional platform apps (not deployed until you enable them)

Argo CD only watches `clusters/lab/apps/`. Apps here need a secret first, so a script seals the
secret **and** copies the app into `apps/` in one step:

| App | Enable with | Needs |
|---|---|---|
| `13-monitoring.yaml` (Prometheus + Grafana) | `bash scripts/setup-monitoring.sh` | kubeseal |
| `14-velero.yaml` (nightly backups to S3) | `bash scripts/setup-velero.sh <bucket> <region>` | S3 bucket + IAM user (`docs/aws-velero.md`) |

## Parked (Dec 2, 2026): laptop is now the test bench
GKE is the main lab; the laptop keeps the CKS kit (storage, MetalLB, Traefik, cert-manager, metrics-server,
Kyverno + policies, Falco, Sealed Secrets, Argo CD, practice labs). These were turned off on the laptop:

| App | Why off | Turn back on |
|---|---|---|
| `10-workloads.yaml` (dev/stage/prod apps) | Moving to GKE; frees laptop RAM | `git mv clusters/lab/optional/10-workloads.yaml clusters/lab/apps/` |
| `13-monitoring.yaml` | GKE has monitoring + email alerts | `bash scripts/setup-monitoring.sh` (or copy into `apps/`) |
| `14-velero.yaml` | Pointed at AWS S3, which is gone; laptop is rebuilt from Git | Point it at Cloud Storage first (needs a sealed key file: no Workload Identity on the laptop) |

Note: the workloads apps have no Argo CD delete finalizer, so parking them leaves their pods running.
Clear them once with `kubectl --context laptop-lab delete ns dev stage prod`.
