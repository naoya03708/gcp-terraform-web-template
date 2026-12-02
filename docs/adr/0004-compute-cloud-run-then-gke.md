# 0004. コンピュートは Cloud Run を先に、GKE Autopilot を後から追加する

状態: Accepted（GKE Autopilot の dev 検証は、2026-12-02 に実施。結果は下の「実機の結果」）

## 背景
AWS 版の ECS Fargate に最も近いのは Cloud Run（サーバーレスのコンテナ実行）。一方、SRE の案件では Kubernetes（GKE）の経験を求められることも多い。両方を示したいが、作業量と検証の費用が増える。

## 決定
- **第1段階は Cloud Run** で全体（ネットワーク、DB、監視、CI/CD）を完成させる。
- **第2段階で GKE Autopilot** を、別モジュール（`modules/gke`）として追加する。ネットワーク・DB・監視は、第1段階と共有する。
- 基本設計は両方を見据えて書く。実装と実機検証は、段階ごとに行う。

- **Kubernetes のリソース（Deployment・HPA・Service・Gateway など）は、Terraform の `kubernetes` プロバイダで管理する**。クラスタと同じ state・同じ CI で扱え、`terraform test` の対象にできる。
- 切り替え方式は、[ADR 0007](0007-compute-switching-variable-vs-separate-root.md)（`compute` 変数）。

## 理由
- 段階を分けると、費用と作業を段階的に抑えられ、第1段階だけでも公開できる品質になる。
- GKE を後から足す前提で、共有部分（VPC、DB、監視）を最初から分けて設計できる。

## トレードオフ（Kubernetes のリソースの管理）
- `kubernetes` プロバイダは、クラスタの作成後でないと接続できない。クラスタと同じ apply で扱うと、初回の plan で接続先が未確定になる場合がある。実装では、プロバイダの設定をクラスタの出力から組み立て、**実機で、初回の apply と destroy の両方が通ること**を確認する（未検証）。
- マニフェスト（kubectl）や Helm は、採用しない。CI とテストの対象が、Terraform の外に分かれるため。

## トレードオフ
- 第2段階が完了するまでは、Kubernetes の実績としては示せない。
- SLI の元データが、Cloud Run と GKE（LB のメトリクス）で異なる。監視モジュールに、compute に応じた分岐を持たせる必要がある（ADR 0007）。

## 実機の結果（2026-12-02）
- Kubernetes のリソースを、Terraform の `kubernetes` プロバイダで管理する方式は、**クラスタと同じ apply で動いた**。ただし、初回は、コントロールプレーンの準備が間に合わず、名前空間の作成が 503 で失敗した（再 apply で解消）。クラスタの作成と、Kubernetes のリソースの作成の間に、待ちが要る場合がある。
- 接続は、DNS エンドポイントと IAM のトークンで通った（クラスタの CA の指定は不要）。
- `kubectl` は、`gcloud container clusters get-credentials --dns-endpoint` で、同じ入口を使える。
- 初回 apply の別の失敗（Workload Identity のプールの依存）は、出力に `depends_on` を付けて修正した。
