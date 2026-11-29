output "cluster_name" {
  description = "クラスタ名"
  value       = google_container_cluster.this.name
}

output "cluster_endpoint" {
  description = "クラスタの DNS エンドポイント（kubernetes プロバイダの接続先。IAM の認証で使う）"
  value       = try(google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint, null)
}

output "cluster_ca_certificate" {
  description = "クラスタの CA 証明書（base64）。kubernetes プロバイダの接続に使う"
  value       = try(google_container_cluster.this.master_auth[0].cluster_ca_certificate, null)
  sensitive   = true
}

output "workload_pool" {
  description = "Workload Identity のプール名（<project>.svc.id.goog）"
  value       = "${var.project_id}.svc.id.goog"
}

output "node_service_account_email" {
  description = "ノード用サービスアカウントのメールアドレス"
  value       = google_service_account.nodes.email
}
