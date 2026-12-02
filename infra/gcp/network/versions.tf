terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0"
    }
  }

  # State lives in Cloud Storage (made by bootstrap.sh). GCS locks the state itself,
  # so there's no DynamoDB-style lock table. Terraform logs in by impersonation: no key files.
  backend "gcs" {
    bucket                      = "ck-lab-planb438-tfstate"
    prefix                      = "network"
    impersonate_service_account = "terraform@ck-lab-planb438.iam.gserviceaccount.com"
  }
}
