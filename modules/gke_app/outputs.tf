output "namespace" {
  description = "アプリの名前空間"
  value       = kubernetes_namespace_v1.this.metadata[0].name
}

output "deployment_name" {
  description = "Deployment 名"
  value       = kubernetes_deployment_v1.app.metadata[0].name
}

output "ingress_ip" {
  description = "外部 LB の IP アドレス（HTTP）。割り当て前は null"
  value       = try(kubernetes_ingress_v1.app.status[0].load_balancer[0].ingress[0].ip, null)
}

output "app_service_account_email" {
  description = "Pod が Workload Identity で使う Google SA（既定ではロールなし）"
  value       = google_service_account.app.email
}
