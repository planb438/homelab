# Google Cloud lab (GKE)

The cloud side of the lab, on Google Cloud. The laptop lab (`infra/libvirt`) stays for control-plane and CKS practice;
this folder builds one zonal GKE cluster in Toronto. Full lessons: `docs/gcp.md`.

| Folder | Builds | Lesson |
| --- | --- | --- |
| `bootstrap.sh` | Terraform state bucket (one time, gcloud) | 3 |
| `network/` | VPC `ck-lab`, subnet `gke-nodes` + pod/service ranges, Cloud Router + NAT | 3 |
| `backup/` | Velero bucket `ck-lab-planb438-velero`, service account `velero`, Workload Identity link | 6 |
| `logging/` | Loki bucket `ck-lab-planb438-loki` (8-day delete), service account `loki-logs`, Workload Identity link | 8 |
| `gke/` | Zonal GKE Standard cluster `ck-lab`, spot node pool, minimal node service account, DNS-based control plane endpoint | 4 |

Project `ck-lab-planb438`, region `northamerica-northeast2`. Terraform logs in by impersonating
`terraform@ck-lab-planb438.iam.gserviceaccount.com` (no key files).

```bash
bash infra/gcp/bootstrap.sh
cd infra/gcp/network
terraform init
terraform plan      # read it before applying
terraform apply
```

## Lesson 4: the cluster

```bash
cd infra/gcp/gke
terraform init
terraform plan        # expect: 5 to add (service account, 2 role bindings, cluster, node pool)
terraform apply       # 8-12 minutes
gcloud container clusters get-credentials ck-lab --zone northamerica-northeast2-a --dns-endpoint
kubectl get nodes
```

On / off:

```bash
gcloud container clusters resize ck-lab --node-pool spot --num-nodes 0 --zone northamerica-northeast2-a   # off
gcloud container clusters resize ck-lab --node-pool spot --num-nodes 2 --zone northamerica-northeast2-a   # on
```
