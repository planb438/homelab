variable "project" {
  description = "Google Cloud project ID"
  type        = string
  default     = "ck-lab-planb438"
}

variable "region" {
  description = "Region (Toronto)"
  type        = string
  default     = "northamerica-northeast2"
}

variable "terraform_sa" {
  description = "Service account Terraform impersonates"
  type        = string
  default     = "terraform@ck-lab-planb438.iam.gserviceaccount.com"
}
