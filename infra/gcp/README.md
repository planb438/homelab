# Google Cloud lab (GKE)

The cloud side of the lab, on Google Cloud. The laptop lab (`infra/libvirt`) stays for control-plane and CKS practice;
this folder builds one zonal GKE cluster in Toronto. Full lessons: `docs/gcp.md`.

| Folder | Builds | Lesson |
| --- | --- | --- |
| `bootstrap.sh` | Terraform state bucket (one time, gcloud) | 3 |
| `network/` | VPC `ck-lab`, subnet `gke-nodes` + pod/service ranges, Cloud Router + NAT | 3 |
| `gke/` | Zonal GKE Standard cluster, spot node pool | 4 (next) |

Project `ck-lab-planb438`, region `northamerica-northeast2`. Terraform logs in by impersonating
`terraform@ck-lab-planb438.iam.gserviceaccount.com` (no key files).

```bash
bash infra/gcp/bootstrap.sh
cd infra/gcp/network
terraform init
terraform plan      # read it before applying
terraform apply
```
