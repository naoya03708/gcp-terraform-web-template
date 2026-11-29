variable "name" {
  description = "リソース名のプレフィックス"
  type        = string
}

variable "project_id" {
  description = "プロジェクト ID（Workload Identity のプール名の組み立てに使う）"
  type        = string
}

variable "region" {
  description = "クラスタを作成するリージョン（Autopilot はリージョンクラスタ）"
  type        = string
}

variable "network_id" {
  description = "クラスタを接続する VPC ネットワークの ID"
  type        = string
}

variable "subnet_id" {
  description = "クラスタを置くサブネットの ID（Pod 用のセカンダリ範囲を持つこと）"
  type        = string
}

variable "pod_range_name" {
  description = "サブネットの、Pod 用のセカンダリ範囲の名前（modules/network の gke_pod_range_name）"
  type        = string
}

variable "deletion_protection" {
  description = "true の場合、クラスタを削除できない（dev では false にして destroy できるようにする）"
  type        = bool
  default     = true
}

variable "enable_private_nodes" {
  description = "true の場合、ノードを private にする（外部のイメージの取得などに Cloud NAT が要る。既定は無効）"
  type        = bool
  default     = false
}

variable "release_channel" {
  description = "リリースチャンネル"
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["RAPID", "REGULAR", "STABLE"], var.release_channel)
    error_message = "release_channel は RAPID / REGULAR / STABLE のいずれかにしてください。"
  }
}
