provider "google" {
  project                     = var.project
  region                      = var.region
  impersonate_service_account = var.terraform_sa
}

# Loki keeps log chunks and its index here. Private, Toronto; anything older than
# 8 days is deleted (Loki itself keeps 7 days).
resource "google_storage_bucket" "loki" {
  name                        = "${var.project}-loki"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # logs are disposable in a lab; backups are not

  lifecycle_rule {
    condition {
      age = 8
    }
    action {
      type = "Delete"
    }
  }
}

# Loki's own Google identity: only this bucket.
resource "google_service_account" "loki" {
  account_id   = "loki-logs" # Google needs 6-30 characters
  display_name = "Loki (logs)"
}

resource "google_storage_bucket_iam_member" "loki" {
  for_each = toset([
    "roles/storage.objectAdmin",
    "roles/storage.legacyBucketReader",
  ])
  bucket = google_storage_bucket.loki.name
  role   = each.value
  member = "serviceAccount:${google_service_account.loki.email}"
}

# Workload Identity: Kubernetes service account monitoring/loki acts as this account.
resource "google_service_account_iam_member" "loki_workload_identity" {
  service_account_id = google_service_account.loki.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project}.svc.id.goog[monitoring/loki]"
}
