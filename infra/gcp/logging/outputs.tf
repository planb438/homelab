output "bucket" {
  value = google_storage_bucket.loki.name
}

output "loki_service_account" {
  value = google_service_account.loki.email
}
