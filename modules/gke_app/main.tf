locals {
  namespace = var.name
}

# Workload Identity（キーなし）で、Pod が Google API を呼ぶための Google SA。
# 付与するロールは、アプリの必要に応じて、利用側で追加する（既定では、ロールなし）。
resource "google_service_account" "app" {
  account_id   = "${var.name}-app"
  display_name = "GKE app workload (${var.name})"
}

resource "google_service_account_iam_member" "workload_identity" {
  service_account_id = google_service_account.app.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.workload_pool}[${local.namespace}/${var.name}]"
}

resource "kubernetes_namespace_v1" "this" {
  metadata {
    name = local.namespace
  }
}

resource "kubernetes_service_account_v1" "app" {
  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name

    annotations = {
      "iam.gke.io/gcp-service-account" = google_service_account.app.email
    }
  }
}

# Secret Manager の値（固定バージョン）を読み取り、Kubernetes の Secret にする。
data "google_secret_manager_secret_version" "this" {
  for_each = var.secrets

  secret  = each.value.secret_id
  version = each.value.version
}

resource "kubernetes_secret_v1" "app" {
  count = length(var.secrets) > 0 ? 1 : 0

  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }

  data = { for k, v in data.google_secret_manager_secret_version.this : k => v.secret_data }
}

resource "kubernetes_deployment_v1" "app" {
  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }

  spec {
    # レプリカ数は HPA が管理する（Deployment の差分にしない）
    selector {
      match_labels = {
        app = var.name
      }
    }

    template {
      metadata {
        labels = {
          app = var.name
        }
      }

      spec {
        service_account_name = kubernetes_service_account_v1.app.metadata[0].name

        container {
          name  = "app"
          image = var.container_image

          port {
            container_port = var.container_port
          }

          resources {
            requests = {
              cpu    = var.cpu
              memory = var.memory
            }
            limits = {
              cpu    = var.cpu
              memory = var.memory
            }
          }

          dynamic "env" {
            for_each = var.environment

            content {
              name  = env.key
              value = env.value
            }
          }

          dynamic "env" {
            for_each = var.secrets

            content {
              name = env.key

              value_from {
                secret_key_ref {
                  name = kubernetes_secret_v1.app[0].metadata[0].name
                  key  = env.key
                }
              }
            }
          }

          # LB のヘルスチェックは、Ingress の作成時に、この readinessProbe から導出される（後から変えても反映されない）。
          readiness_probe {
            http_get {
              path = var.health_check_path
              port = var.container_port
            }
          }

          startup_probe {
            http_get {
              path = var.health_check_path
              port = var.container_port
            }
            failure_threshold = 30
            period_seconds    = 2
          }

          security_context {
            allow_privilege_escalation = false
          }
        }
      }
    }
  }

  # Ingress の作成時に Pod が存在している必要がある（ヘルスチェックの導出のため）。
  wait_for_rollout = true

  lifecycle {
    ignore_changes = [spec[0].replicas]
  }
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "app" {
  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name
  }

  spec {
    min_replicas = var.min_replicas
    max_replicas = var.max_replicas

    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment_v1.app.metadata[0].name
    }

    metric {
      type = "Resource"

      resource {
        name = "cpu"

        target {
          type                = "Utilization"
          average_utilization = var.target_cpu_utilization
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "app" {
  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name

    # コンテナネイティブの負荷分散（NEG）を使う。
    annotations = {
      "cloud.google.com/neg" = jsonencode({ ingress = true })
    }
  }

  spec {
    type = "ClusterIP"

    selector = {
      app = var.name
    }

    port {
      port        = 80
      target_port = var.container_port
    }
  }
}

# 外部 Application Load Balancer（GKE Ingress）。クラス指定は、annotation で行う（ingressClassName は使えない）。
# TLS は設定しない（ドメインが要るため。HTTP のみ）。
resource "kubernetes_ingress_v1" "app" {
  metadata {
    name      = var.name
    namespace = kubernetes_namespace_v1.this.metadata[0].name

    annotations = {
      "kubernetes.io/ingress.class" = "gce"
    }
  }

  spec {
    default_backend {
      service {
        name = kubernetes_service_v1.app.metadata[0].name

        port {
          number = 80
        }
      }
    }
  }

  wait_for_load_balancer = true

  depends_on = [kubernetes_deployment_v1.app]
}
