# ノード用の専用サービスアカウント（既定の Compute SA は使わない）。
resource "google_service_account" "nodes" {
  account_id   = "${var.name}-gke-nodes"
  display_name = "GKE Autopilot nodes (${var.name})"
}

# ノードが、ログとメトリクスを書き、イメージを取得するための最小限の権限。
# 必要十分かは、実機で確認する（不足するとノードが起動しない）。
resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

resource "google_container_cluster" "this" {
  name                = var.name
  location            = var.region
  enable_autopilot    = true
  deletion_protection = var.deletion_protection

  network    = var.network_id
  subnetwork = var.subnet_id

  # VPC ネイティブ。Pod の IP は、サブネットのセカンダリ範囲から割り当てる。
  # Service の範囲は指定しない（Autopilot 1.27 以降は、GKE が管理する範囲を使う）。
  ip_allocation_policy {
    cluster_secondary_range_name = var.pod_range_name
  }

  # Kubernetes API への入口。
  # - DNS エンドポイント: IP の許可リストは不要。IAM の権限（container.clusters.connect）で守る。
  # - IP エンドポイント: master_authorized_cidrs を指定したときだけ有効にし、その CIDR に限る。
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }

    ip_endpoints_config {
      enabled = length(var.master_authorized_cidrs) > 0
    }
  }

  dynamic "master_authorized_networks_config" {
    for_each = length(var.master_authorized_cidrs) > 0 ? [1] : []
    content {
      dynamic "cidr_blocks" {
        for_each = var.master_authorized_cidrs
        content {
          display_name = cidr_blocks.key
          cidr_block   = cidr_blocks.value
        }
      }
    }
  }

  release_channel {
    channel = var.release_channel
  }

  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account = google_service_account.nodes.email
      oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    }
  }

  dynamic "private_cluster_config" {
    for_each = var.enable_private_nodes ? [1] : []
    content {
      enable_private_nodes = true
    }
  }

  # Workload Identity は、Autopilot では常に有効（公式: "In Autopilot, Workload Identity Federation for GKE is always enabled."）。
  # このため workload_identity_config は、明示しない。

  depends_on = [google_project_iam_member.nodes]
}
