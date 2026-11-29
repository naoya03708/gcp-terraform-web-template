variable "name" {
  description = "リソース名のプレフィックス（名前空間・Deployment・Service などの名前）"
  type        = string
}

variable "project_id" {
  description = "プロジェクト ID"
  type        = string
}

variable "workload_pool" {
  description = "Workload Identity のプール名（modules/gke の workload_pool）"
  type        = string
}

variable "container_image" {
  description = "デプロイするコンテナイメージ"
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "container_port" {
  description = "コンテナが待ち受けるポート"
  type        = number
  default     = 8080
}

variable "health_check_path" {
  description = "起動確認と、LB のヘルスチェック（readinessProbe から導出される）に使うパス"
  type        = string
  default     = "/"
}

variable "cpu" {
  description = "Pod の CPU（requests と limits を同じ値にする。Autopilot は requests で課金する）"
  type        = string
  default     = "500m"
}

variable "memory" {
  description = "Pod のメモリ（requests と limits を同じ値にする）"
  type        = string
  default     = "512Mi"
}

variable "min_replicas" {
  description = "HPA の最小レプリカ数。1 以上にする（公式: レプリカが 0 になると、LB のヘルスチェックは、readinessProbe ではなく既定のものになる）"
  type        = number
  default     = 1

  validation {
    condition     = var.min_replicas >= 1
    error_message = "min_replicas は 1 以上にしてください。"
  }
}

variable "max_replicas" {
  description = "HPA の最大レプリカ数"
  type        = number
  default     = 3

  validation {
    condition     = var.max_replicas >= 1
    error_message = "max_replicas は 1 以上にしてください。"
  }
}

variable "target_cpu_utilization" {
  description = "HPA が目標にする CPU 使用率（%）"
  type        = number
  default     = 70

  validation {
    condition     = var.target_cpu_utilization >= 1 && var.target_cpu_utilization <= 100
    error_message = "target_cpu_utilization は 1〜100 にしてください。"
  }
}

variable "environment" {
  description = "平文の環境変数（秘密を入れない）"
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Secret Manager のシークレットを環境変数として渡す。キーが環境変数名。値は、Terraform が固定バージョンで読み取り、Kubernetes の Secret に入れる（state に平文で残る。Cloud SQL のパスワードは、すでに state にある）"
  type = map(object({
    secret_id = string
    version   = string
  }))
  default = {}
}
