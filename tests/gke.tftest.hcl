mock_provider "google" {}

variables {
  name           = "test"
  project_id     = "test-project"
  region         = "asia-northeast1"
  network_id     = "projects/test-project/global/networks/test-vpc"
  subnet_id      = "projects/test-project/regions/asia-northeast1/subnetworks/test-subnet"
  pod_range_name = "test-pods"
}

run "autopilot_defaults" {
  command = plan

  module {
    source = "./modules/gke"
  }

  assert {
    condition     = google_container_cluster.this.enable_autopilot == true
    error_message = "Autopilot で作ること"
  }

  assert {
    condition     = google_container_cluster.this.ip_allocation_policy[0].cluster_secondary_range_name == "test-pods"
    error_message = "Pod の IP は、サブネットのセカンダリ範囲から割り当てること"
  }

  assert {
    condition     = google_container_cluster.this.deletion_protection == true
    error_message = "削除保護が、既定で有効であること"
  }

  assert {
    condition     = length(google_container_cluster.this.private_cluster_config) == 0
    error_message = "既定では、private ノードにしないこと（Cloud NAT が不要）"
  }

  assert {
    condition     = google_container_cluster.this.release_channel[0].channel == "REGULAR"
    error_message = "リリースチャンネルの既定は REGULAR"
  }

  assert {
    condition     = length(google_project_iam_member.nodes) == 5
    error_message = "ノード用 SA に、最小限の 5 ロールだけを付けること"
  }

  assert {
    condition     = output.workload_pool == "test-project.svc.id.goog"
    error_message = "Workload Identity のプール名が <project>.svc.id.goog であること"
  }
}

run "private_nodes_enabled" {
  command = plan

  module {
    source = "./modules/gke"
  }

  variables {
    enable_private_nodes = true
    deletion_protection  = false
  }

  assert {
    condition     = length(google_container_cluster.this.private_cluster_config) == 1
    error_message = "enable_private_nodes = true で、private ノードにすること"
  }

  assert {
    condition     = google_container_cluster.this.deletion_protection == false
    error_message = "deletion_protection = false を指定できること（dev の destroy 用）"
  }
}

run "invalid_release_channel_is_rejected" {
  command = plan

  module {
    source = "./modules/gke"
  }

  variables {
    release_channel = "NIGHTLY"
  }

  expect_failures = [var.release_channel]
}

run "dns_endpoint_only_by_default" {
  command = plan

  module {
    source = "./modules/gke"
  }

  assert {
    condition     = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].allow_external_traffic == true
    error_message = "DNS エンドポイント（IAM で守る）を有効にすること"
  }

  assert {
    condition     = google_container_cluster.this.control_plane_endpoints_config[0].ip_endpoints_config[0].enabled == false
    error_message = "master_authorized_cidrs が空なら、IP エンドポイントを無効にすること"
  }

  assert {
    condition     = length(google_container_cluster.this.master_authorized_networks_config) == 0
    error_message = "master_authorized_cidrs が空なら、承認済みネットワークを設定しないこと"
  }
}

run "ip_endpoint_is_limited_to_authorized_cidrs" {
  command = plan

  module {
    source = "./modules/gke"
  }

  variables {
    master_authorized_cidrs = {
      operator = "192.0.2.0/24"
    }
  }

  assert {
    condition     = google_container_cluster.this.control_plane_endpoints_config[0].ip_endpoints_config[0].enabled == true && length(google_container_cluster.this.master_authorized_networks_config) == 1
    error_message = "CIDR を指定したときだけ、IP エンドポイントを有効にし、その CIDR に限ること"
  }
}

run "rejects_open_to_the_world" {
  command = plan

  module {
    source = "./modules/gke"
  }

  variables {
    master_authorized_cidrs = {
      anywhere = "0.0.0.0/0"
    }
  }

  expect_failures = [var.master_authorized_cidrs]
}
