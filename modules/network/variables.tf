variable "name" {
  description = "リソース名のプレフィックス"
  type        = string
}

variable "region" {
  description = "サブネット・Cloud NAT を作成するリージョン"
  type        = string
}

variable "subnet_cidr" {
  description = "Cloud Run（Direct VPC egress）が使うサブネットの CIDR。/26 以上（余裕を持って /24 を推奨）"
  type        = string
  default     = "10.0.0.0/24"

  validation {
    condition     = can(cidrhost(var.subnet_cidr, 0)) && tonumber(split("/", var.subnet_cidr)[1]) <= 26
    error_message = "subnet_cidr は有効な CIDR で、プレフィックス長が /26 以下（/26 以上の大きさ）である必要があります。"
  }
}

variable "psa_prefix_length" {
  description = "Cloud SQL 用の private services access に予約する範囲のプレフィックス長（/24 以上の大きさが必要）"
  type        = number
  default     = 20

  validation {
    condition     = var.psa_prefix_length <= 24
    error_message = "psa_prefix_length は 24 以下（/24 以上の大きさ）にしてください。"
  }
}

variable "enable_nat" {
  description = "true の場合 Cloud NAT を作成する（外部 API 等へのインターネット向け通信が必要な場合のみ。既定は無効）"
  type        = bool
  default     = false
}

variable "enable_gke_pod_range" {
  description = "true の場合、GKE Autopilot の Pod 用のセカンダリ範囲をサブネットに追加する（既定は無効。compute = gke のときに有効化する）"
  type        = bool
  default     = false
}

variable "gke_pod_cidr" {
  description = "GKE Autopilot の Pod 用のセカンダリ範囲。公式は /28 以上の大きさを許すが、/21 より小さいと Pod の IP が枯渇しやすいため、/21 以上の大きさを必須にする。Service 用の範囲は、GKE が管理する既定（Autopilot 1.27 以降）を使うため、作らない"
  type        = string
  default     = "10.64.0.0/20"

  validation {
    condition     = can(cidrhost(var.gke_pod_cidr, 0)) && tonumber(split("/", var.gke_pod_cidr)[1]) <= 21
    error_message = "gke_pod_cidr は有効な CIDR で、プレフィックス長が /21 以下（/21 以上の大きさ）である必要があります。"
  }
}
