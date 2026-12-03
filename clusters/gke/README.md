# GKE cluster (ck-lab)

Argo CD app-of-apps for the Google Cloud cluster. `root.yaml` (app `root-gke`) manages everything in `apps/`.
Bootstrap once: `bash scripts/bootstrap-argocd.sh gke` (kube context `gke-lab`).

Not needed on GKE (the laptop has them in `clusters/lab/apps`):
- local-path storage: GKE has the `standard-rwo` StorageClass (persistent disks)
- MetalLB: GKE has cloud load balancers
- metrics-server: built in

No load balancer yet (about $18/month each): use `kubectl port-forward`; public access later via Cloudflare Tunnel.
Sealed Secrets on GKE uses the SAME key as the laptop (portable): `bash scripts/sealed-secrets-key.sh restore gke-lab`.

| App | What | Namespace |
| --- | --- | --- |
| `06-kyverno.yaml` | Kyverno 1.20 line (chart 3.10.*) | kyverno |
| `07-policies.yaml` | `policies/kyverno` (disallow-privileged, require-requests-limits), Audit | kyverno |
| `09-sealed-secrets.yaml` | Sealed Secrets 2.22.0, shared key | kube-system |
| `10-podinfo.yaml` | podinfo from `apps/podinfo/base` (no Ingress) | demo |
| `14-velero.yaml` | Velero, GCP plugin, Workload Identity, CSI snapshots, nightly 2:30 AM, 30 days | velero |
| `13-monitoring.yaml` | kube-prometheus-stack 93.4.1 (GKE scrapers adjusted, 10 Gi disk, 7 days) | monitoring |
| `15-falco.yaml` | Falco 0.45.2 (chart 9.2.2), modern eBPF, JSON alerts to Loki | falco |
| `16-loki.yaml` | Loki 12.* chart (grafana-community), Monolithic, GCS via Workload Identity | monitoring |
| `17-alloy.yaml` | Alloy, 1 pod: pod logs + Kubernetes events to Loki | monitoring |
