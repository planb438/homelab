output "network" {
  value = google_compute_network.lab.name
}

output "subnet" {
  value = google_compute_subnetwork.gke_nodes.name
}

output "pods_range" {
  value = "pods"
}

output "services_range" {
  value = "services"
}
