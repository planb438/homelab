provider "google" {
  project                     = var.project
  region                      = var.region
  impersonate_service_account = var.terraform_sa
}

# The network from Lesson 3 (infra/gcp/network), looked up by name.
data "google_compute_network" "lab" {
  name = "ck-lab"
}

data "google_compute_subnetwork" "nodes" {
  name   = "gke-nodes"
  region = var.region
}

# --- Node identity: least privilege -------------------------------------------
# Google's default Compute Engine service account has roles/editor on the whole project.
# Nodes get their own account with only what a node needs (logs, metrics, pulling images).
resource "google_service_account" "nodes" {
  account_id   = "gke-nodes"
  display_name = "GKE nodes (minimal)"
}

resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/container.defaultNodeServiceAccount", # logging + monitoring writers for nodes
    "roles/artifactregistry.reader",              # pull your own images later
  ])
  project = var.project
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# --- The cluster ------------------------------------------------------------------
resource "google_container_cluster" "lab" {
  name     = var.cluster_name
  location = var.zone # zonal: covered by the GKE free tier credit

  network    = data.google_compute_network.lab.id
  subnetwork = data.google_compute_subnetwork.nodes.id

  # Lab choice: let `terraform destroy` work. A company would keep this true.
  deletion_protection = false

  # We manage nodes in our own pool below, so GKE's default pool is removed.
  remove_default_node_pool = true
  initial_node_count       = 1

  release_channel {
    channel = "REGULAR"
  }

  # VPC-native: pods and Services take addresses from the Lesson 3 ranges.
  networking_mode = "VPC_NATIVE"
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Dataplane V2 = Cilium/eBPF networking with NetworkPolicy built in.
  datapath_provider = "ADVANCED_DATAPATH"

  # Private nodes (no public IPs) and no public IP endpoint for the control plane.
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  # No IP allowlist: access is decided by Google identity (IAM) instead.
  master_authorized_networks_config {}

  # The DNS-based endpoint: reachable from anywhere, but every request needs
  # a valid Google login with Kubernetes Engine permissions.
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }
  }

  # Pods get Google permissions through Kubernetes service accounts, no key files.
  workload_identity_config {
    workload_pool = "${var.project}.svc.id.goog"
  }

  # Only GKE's own components go to Cloud Logging/Monitoring; apps use your own
  # Prometheus/Loki, so you don't pay twice.
  logging_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }
  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
    managed_prometheus {
      enabled = false
    }
  }

  # Applies to the short-lived default pool before it is removed.
  node_config {
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    spot            = true
    disk_size_gb    = 30
  }

  depends_on = [google_project_iam_member.nodes]
}

# --- The node pool ----------------------------------------------------------------
resource "google_container_node_pool" "spot" {
  name     = "spot"
  cluster  = google_container_cluster.lab.id
  location = var.zone

  node_count = var.node_count

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type = var.machine_type
    spot         = true # cheap; Google may stop a node at any time (fine for a lab)
    disk_size_gb = 30
    disk_type    = "pd-balanced"
    image_type   = "COS_CONTAINERD" # Container-Optimized OS: minimal, read-only root

    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"] # real limits come from the SA's roles

    # Pods can't read the node's credentials from the metadata server.
    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    # Shielded nodes: secure boot + integrity monitoring.
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    labels = {
      pool = "spot"
    }
  }

  # On/off is done with `gcloud container clusters resize`; Terraform must not undo it.
  lifecycle {
    ignore_changes = [node_count]
  }
}

# --- Firewall: let the private control plane reach admission webhooks -----------
# Private clusters only allow the control plane to reach nodes on 443 and 10250.
# Webhooks listen on other ports (Kyverno 9443); without this rule, every webhook call
# times out. Add ports here as more webhook tools arrive (cert-manager, ...).
resource "google_compute_firewall" "control_plane_webhooks" {
  name        = "${var.cluster_name}-cp-webhooks"
  network     = data.google_compute_network.lab.id
  direction   = "INGRESS"
  description = "Private GKE control plane -> admission webhooks on nodes (Kyverno 9443)"

  source_ranges           = [google_container_cluster.lab.private_cluster_config[0].master_ipv4_cidr_block]
  target_service_accounts = [google_service_account.nodes.email]

  allow {
    protocol = "tcp"
    ports    = ["9443"]
  }
}
