output "cluster" {
  value = google_container_cluster.lab.name
}

output "dns_endpoint" {
  value = google_container_cluster.lab.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
}

output "node_service_account" {
  value = google_service_account.nodes.email
}

output "connect" {
  value = "gcloud container clusters get-credentials ${google_container_cluster.lab.name} --zone ${var.zone} --project ${var.project} --dns-endpoint"
}
