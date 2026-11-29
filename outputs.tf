output "enabled_apis" {
  description = "有効化した API の一覧"
  value       = sort([for s in google_project_service.this : s.service])
}

output "name" {
  description = "リソース名のプレフィックス（<project>-<env>）"
  value       = local.name
}

output "network_name" {
  description = "VPC ネットワーク名"
  value       = module.network.network_name
}

output "db_instance_name" {
  description = "Cloud SQL インスタンス名"
  value       = module.cloudsql.instance_name
}

output "db_connection_name" {
  description = "Cloud SQL の接続名（project:region:instance）"
  value       = module.cloudsql.connection_name
}

output "db_password_secret_id" {
  description = "DB パスワードの Secret Manager のシークレット ID（値は出力しない）"
  value       = module.cloudsql.password_secret_id
}

output "compute" {
  description = "使っているコンピュート（cloudrun / gke）"
  value       = var.compute
}

output "app_url" {
  description = "アプリの URL。cloudrun: *.run.app（HTTPS）。gke: 外部 LB の IP（HTTP のみ。割り当て前は null）"
  value       = var.compute == "gke" ? (module.gke_app[0].ingress_ip == null ? null : "http://${module.gke_app[0].ingress_ip}") : module.cloudrun[0].url
}

output "cloudrun_service_name" {
  description = "Cloud Run サービス名（compute = gke では null）"
  value       = var.compute == "cloudrun" ? module.cloudrun[0].service_name : null
}

output "gke_cluster_name" {
  description = "GKE クラスタ名（compute = cloudrun では null）"
  value       = var.compute == "gke" ? module.gke[0].cluster_name : null
}

output "dashboard_id" {
  description = "SLO ダッシュボードの ID"
  value       = module.monitoring.dashboard_id
}

output "lb_ip_address" {
  description = "外部 LB の IP（enable_lb = false なら null）。ドメインの A レコードを向ける"
  value       = var.enable_lb ? module.armor[0].lb_ip_address : null
}
