mock_provider "google" {}
mock_provider "kubernetes" {}

variables {
  name          = "test"
  project_id    = "test-project"
  workload_pool = "test-project.svc.id.goog"
}

run "defaults" {
  command = plan

  module {
    source = "./modules/gke_app"
  }

  assert {
    condition     = kubernetes_ingress_v1.app.metadata[0].annotations["kubernetes.io/ingress.class"] == "gce"
    error_message = "外部 Application Load Balancer（gce クラス）を、annotation で指定すること"
  }

  assert {
    condition     = kubernetes_service_v1.app.spec[0].type == "ClusterIP"
    error_message = "Service は ClusterIP（NEG による負荷分散）であること"
  }

  assert {
    condition     = kubernetes_service_account_v1.app.metadata[0].annotations["iam.gke.io/gcp-service-account"] == google_service_account.app.email
    error_message = "Workload Identity のため、KSA に Google SA を紐づけること"
  }

  assert {
    condition     = google_service_account_iam_member.workload_identity.role == "roles/iam.workloadIdentityUser" && google_service_account_iam_member.workload_identity.member == "serviceAccount:test-project.svc.id.goog[test/test]"
    error_message = "KSA（名前空間/名前）に、workloadIdentityUser を付けること"
  }

  assert {
    condition     = length(kubernetes_secret_v1.app) == 0
    error_message = "secrets が空なら、Kubernetes の Secret を作らないこと"
  }

  assert {
    condition     = kubernetes_horizontal_pod_autoscaler_v2.app.spec[0].min_replicas == 1 && kubernetes_horizontal_pod_autoscaler_v2.app.spec[0].max_replicas == 3
    error_message = "HPA の既定が 1〜3 であること"
  }

  assert {
    condition     = kubernetes_deployment_v1.app.spec[0].template[0].spec[0].container[0].security_context[0].allow_privilege_escalation == false
    error_message = "権限昇格を許可しないこと"
  }
}

run "db_password_is_passed_through_a_secret" {
  command = plan

  module {
    source = "./modules/gke_app"
  }

  variables {
    secrets = {
      DB_PASSWORD = {
        secret_id = "projects/test-project/secrets/db"
        version   = "1"
      }
    }
  }

  assert {
    condition     = length(kubernetes_secret_v1.app) == 1
    error_message = "secrets があれば、Kubernetes の Secret を 1 つ作ること"
  }

  assert {
    condition     = length(kubernetes_deployment_v1.app.spec[0].template[0].spec[0].container[0].env) == 1
    error_message = "DB パスワードを、Secret の参照で環境変数に渡すこと（平文の値を持たない）"
  }
}

run "rejects_zero_min_replicas" {
  command = plan

  module {
    source = "./modules/gke_app"
  }

  variables {
    min_replicas = 0
  }

  expect_failures = [var.min_replicas]
}

run "rejects_invalid_cpu_target" {
  command = plan

  module {
    source = "./modules/gke_app"
  }

  variables {
    target_cpu_utilization = 150
  }

  expect_failures = [var.target_cpu_utilization]
}
