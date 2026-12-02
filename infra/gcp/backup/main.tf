provider "google" {
  project                     = var.project
  region                      = var.region
  impersonate_service_account = var.terraform_sa
}

# Where Velero keeps backups (the S3 equivalent). Private, Toronto, and anything
# older than 35 days is deleted as a safety net (Velero itself keeps 30 days).
resource "google_storage_bucket" "velero" {
  name                        = "${var.project}-velero"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false # never lose backups by accident

  lifecycle_rule {
    condition {
      age = 35
    }
    action {
      type = "Delete"
    }
  }
}

# Velero's own Google identity: only this bucket, nothing else in the project.
resource "google_service_account" "velero" {
  account_id   = "velero"
  display_name = "Velero (backups)"
}

resource "google_storage_bucket_iam_member" "velero" {
  for_each = toset([
    "roles/storage.objectAdmin",      # read/write backup files
    "roles/storage.legacyBucketReader", # see the bucket itself
  ])
  bucket = google_storage_bucket.velero.name
  role   = each.value
  member = "serviceAccount:${google_service_account.velero.email}"
}

# Workload Identity: the Kubernetes service account velero/velero-server may act as
# this Google account. No key file exists anywhere.
resource "google_service_account_iam_member" "velero_workload_identity" {
  service_account_id = google_service_account.velero.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project}.svc.id.goog[velero/velero-server]"
}

# The GCP plugin signs download links for backups with this account (signBlob).
resource "google_service_account_iam_member" "velero_sign" {
  service_account_id = google_service_account.velero.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${google_service_account.velero.email}"
}
