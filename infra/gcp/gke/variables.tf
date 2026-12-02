variable "project" {
  type    = string
  default = "ck-lab-planb438"
}

variable "region" {
  type    = string
  default = "northamerica-northeast2"
}

variable "zone" {
  description = "Zonal cluster = the one GKE's free tier covers"
  type        = string
  default     = "northamerica-northeast2-a"
}

variable "terraform_sa" {
  type    = string
  default = "terraform@ck-lab-planb438.iam.gserviceaccount.com"
}

variable "cluster_name" {
  type    = string
  default = "ck-lab"
}

variable "machine_type" {
  description = "Spot node size: e2-standard-2 = 2 vCPU, 8 GB"
  type        = string
  default     = "e2-standard-2"
}

variable "node_count" {
  description = "Nodes at creation. Later on/off is done with gcloud resize (Terraform ignores the count)."
  type        = number
  default     = 2
}
