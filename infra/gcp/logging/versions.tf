terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12" # pinned: a future major version can't surprise us
    }
  }

  backend "gcs" {
    bucket                      = "ck-lab-planb438-tfstate"
    prefix                      = "logging"
    impersonate_service_account = "terraform@ck-lab-planb438.iam.gserviceaccount.com"
  }
}
