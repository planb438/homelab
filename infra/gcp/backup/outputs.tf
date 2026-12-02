output "bucket" {
  value = google_storage_bucket.velero.name
}

output "velero_service_account" {
  value = google_service_account.velero.email
}
