# GCP Terraform Web Template

[![terraform-ci](https://github.com/naoya03708/gcp-terraform-web-template/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/naoya03708/gcp-terraform-web-template/actions/workflows/terraform-ci.yml)

Google Cloud 上の Web アプリ向けインフラを、Terraform / Terragrunt で再利用できるテンプレートです。[AWS 版](https://github.com/naoya03708/aws-terraform-web-template)の GCP 版にあたります。

> **状態: Cloud Run 構成（フェーズ 1）と、GKE Autopilot 構成（フェーズ 2、`compute = "gke"`）を、dev で実環境検証済み**（Cloud Run: 2026-11-24、GKE: 2026-12-02）。apply、応答、擬似障害でのバーンレートのアラートの発火、destroy まで確認しました。**prod、外部 LB と Cloud Armor（Cloud Run 構成）、GKE の HTTPS、CI からの GKE は、未検証です。** 検証した範囲と、していない範囲、実機で見つかった問題は、[下の表](#検証状況)に書いています。

## 特徴

- **Cloud Run と GKE Autopilot を、変数 1 つで切り替え**（`compute`）。VPC・Cloud SQL・監視は共有（[ADR 0007](docs/adr/0007-compute-switching-variable-vs-separate-root.md)）
- **SLO ベースの監視**: ネイティブの SLO、バーンレートのアラート（緊急 / チケット）、ダッシュボード。擬似障害で、発火を実機確認
- **キーなしの認証**: GitHub Actions は Workload Identity Federation。plan 用と apply 用の SA を分離（[ADR 0006](docs/adr/0006-workload-identity-federation-and-sa-scope.md)）
- **設計判断の記録**: ADR 7 件。実機でしか分からなかった問題も、README に記録
- **品質ゲート**: fmt / validate / tflint / trivy / `terraform test`（モックプロバイダ）、lock ファイル、devcontainer
- **検証していない範囲を明記**（prod、外部 LB と Cloud Armor、GKE の HTTPS など）

## 構成図

```mermaid
flowchart LR
  user([クライアント]) -->|"HTTPS (cloudrun)"| run["Cloud Run<br/>Direct VPC egress"]
  user -->|"HTTP (gke)"| lb["外部 Application LB<br/>Ingress"] --> gke["GKE Autopilot<br/>Deployment + HPA"]
  subgraph vpc["VPC"]
    run -->|private IP| sql[("Cloud SQL<br/>PostgreSQL")]
    gke -->|private IP| sql
  end
  run & gke -.->|参照| sm["Secret Manager"]
  run & lb --> mon["Cloud Monitoring<br/>SLO / アラート / ダッシュボード"]
  mon -->|"page / ticket"| notif["通知チャネル"]
```

`compute` で、Cloud Run と GKE のどちらか一方を作ります。詳細は [docs/design.md](docs/design.md)。

## 構成

Cloud Run **または** GKE Autopilot（変数 `compute` で切り替え。既定は `cloudrun`）+ Cloud SQL（PostgreSQL、private IP のみ）+ VPC + SLO ベースの監視。Cloud Run 構成では、任意で、外部 HTTPS LB と Cloud Armor。

| 項目 | 内容 |
| --- | --- |
| ネットワーク | カスタム VPC、Cloud Run 用サブネット（Direct VPC egress）、Cloud SQL 用の private services access。Cloud NAT は既定で作らない |
| コンピュート | `compute = "cloudrun"`: Cloud Run（専用サービスアカウント、起動プローブ、scale-to-zero 対応）。URL は `*.run.app`（HTTPS）。<br>`compute = "gke"`: GKE Autopilot（Deployment + HPA、Workload Identity）+ 外部 Application Load Balancer（Ingress）。**HTTP のみ**（ドメインが要るため）。Kubernetes API は、DNS エンドポイント（IAM で守る）。[設計](docs/design.md) |
| DB | Cloud SQL for PostgreSQL 16（private IP のみ、暗号化接続のみ）。パスワードは Terraform で生成して Secret Manager に格納し、Cloud Run に参照で注入 |
| 監視 | Cloud Monitoring の SLO（可用性 99.5%、レイテンシ「500ms 以内が 95%」）、バーンレートのアラート（緊急 / チケット）、ダッシュボード。原因系のアラームは、DB のディスクだけ。SLI の元データは、`cloudrun` では Cloud Run のメトリクス、`gke` では LB のメトリクス |
| CI/CD | GitHub Actions（fmt / validate / lint / trivy / test、PR で plan、main→dev、タグ→prod）。認証は Workload Identity Federation（長期キーなし） |
| 任意機能 | 外部 HTTPS LB + Cloud Armor（`enable_lb`、既定は無効。ドメインが必要） |


## ドキュメント

| 文書 | 内容 |
| --- | --- |
| [docs/requirements.md](docs/requirements.md) | 要件定義（スコープ、要件、受け入れ基準、AWS 版からの教訓） |
| [docs/design.md](docs/design.md) | 基本設計（構成図、モジュール、セキュリティ、検証計画） |
| [docs/adr/](docs/adr/) | 設計判断の記録（7 件） |
| [docs/slo.md](docs/slo.md) | SLO の定義と、アラームごとの一次対応（runbook） |
| [docs/cost.md](docs/cost.md) | 費用の要因、稼働時間の記録、請求の実績（Cloud Run 構成は記録済み。GKE 構成は、請求の反映待ち） |

## 使い方

前提: 課金が有効な GCP プロジェクト、[devcontainer](.devcontainer/devcontainer.json)（terraform / terragrunt / tflint / gcloud が入ります）。

```bash
gcloud auth application-default login      # ローカルの認証（長期キーは使わない）
export GCP_PROJECT=<your-gcp-project-id>   # 必須。リポジトリには書かない
export TF_VAR_alarm_email=<you@example.com> # 任意。未設定なら通知チャネルを作らない

ENV=dev terragrunt plan                    # dev.tfvars を使用
ENV=dev terragrunt apply                   # state 用の GCS バケットは、初回に自動で作られる
ENV=dev terragrunt destroy                 # 検証が終わったら、必ず削除する
```

- リージョンは `GCP_REGION` で変更できます（既定: `asia-northeast1`）。
- 環境の差分は、`dev.tfvars` / `prod.tfvars` だけです。
- **GKE Autopilot を使う場合**は、`TF_VAR_compute=gke` を付けます（例: `ENV=dev TF_VAR_compute=gke terragrunt apply`）。**手元の apply が前提**です（CI は `cloudrun` を扱う）。Kubernetes API には、DNS エンドポイントと IAM で接続します（`gcloud container clusters get-credentials <クラスタ名> --region <リージョン> --dns-endpoint`）。IP の許可リストを併用したいときだけ、`TF_VAR_gke_master_authorized_cidrs`（`{ 名前 = "<CIDR>" }`）を、実行時に渡します（リポジトリには書かない）。
- prod は、CI の承認ゲート（タグ `v*` と GitHub Environment）で apply する想定です。

### destroy の注意

`ENV=dev terragrunt destroy` は、**一度で完了しないことがあります**（実機で確認）。Cloud SQL と Cloud Run は、最初の実行で削除されます。残りは、次のとおりです。いずれも、公式ドキュメントに根拠があります。

| 症状 | 原因と、待ち時間の上限 | 対処 |
| --- | --- | --- |
| サブネットの削除が `already being used by …serverless-ipv4-cloudrun-…` で失敗 | Cloud Run が、サービスの削除後に、IP アドレスを解放するまでの待ち。公式は「**1〜2 時間**待つ」（[Direct VPC egress](https://docs.cloud.google.com/run/docs/configuring/vpc-direct-vpc)）。実機では、1 回目（2026-11-24）は 9 時間以内に消えたが、2 回目（2026-11-26 に失敗）は、**3 日後（11-29）に確認したときに消えていた**（消えた時刻は不明。**待ち時間は、ばらつく**） | アドレスが消えたことを、`gcloud compute addresses list` で確認（`serverless-ipv4-…` が無いこと）してから、再実行する。時間では、判断しない |
| Service Networking の接続が `…are still using this connection` で失敗 | Cloud SQL の削除は、成功を返しても、**プロデューサー側のリソースは、4 日後に削除**される。その間、接続は削除できない（公式: "the service waits for four days before deleting the service producer resources"、"If you try to delete the connection during the waiting period, the deletion fails"。[Configure private services access](https://docs.cloud.google.com/vpc/docs/configure-private-services-access) の「Delete a private connection」）。**最大 4 日** | 下の「選択肢」 |

**接続の削除が詰まった場合の選択肢**

1. **4 日待って、再実行する**（公式の手順に沿う。ただし、VPC とアドレスの予約が、その間残る。いずれも、ほぼ無料）。
2. **Compute 側の peering を直接削除してから、再実行する**: `gcloud compute networks peerings delete servicenetworking-googleapis-com --network=<VPC 名>`。今回は、これで残り全部が削除できた（Cloud SQL の削除から約 9 時間後）。**ただし、公式は「Don't attempt to delete a private connection by deleting its associated VPC Network Peering connection directly」と、この方法を勧めていない**。Cloud SQL の削除済みの dev で、残るものが無いことを確認して使う、という位置づけにする（prod や、他のサービスが接続を使っている環境では使わない。その副作用は、未確認）。

destroy 後は、Secret Manager、サービスアカウント、Artifact Registry、ログ バケット、LB、静的 IP、予約アドレスが残っていないかを、確認してください。残る課金の要因は、ほぼありません（state 用の GCS バケットと、`bootstrap/wif` は、意図して残します）。

`compute = "gke"` の場合は、先に **Ingress だけを削除**し、LB の部品（転送ルール、NEG）が消えるのを待ってから、全体を destroy してください（クラスタを先に消すと、LB の部品が残る恐れがある）。実機では、`kubectl delete ingress` の約 2 分半で、すべて消えた。Service Networking の接続は、Cloud SQL を削除した直後は、公式の待ち期間（最大 4 日）で失敗する。Cloud SQL が削除済みの dev では、上の peering の直接削除で、通った（3 回とも）。

### CI の設定（Workload Identity Federation）

1. 初回のみ、手元から `bootstrap/wif` を apply します（ローカル state）。

   ```bash
   cd bootstrap/wif
   export TF_VAR_gcp_project_id=$GCP_PROJECT
   # 最近作られたリポジトリは OIDC の sub が「不変のサブジェクト」形式。API の値を渡す（ADR 0006）
   export TF_VAR_github_subject_prefix=$(gh api repos/<OWNER>/<REPO>/actions/oidc/customization/sub --jq .sub_claim_prefix)
   terraform init && terraform apply
   terraform output -raw workload_identity_provider   # 値は GitHub Secrets に登録する
   ```
2. GitHub Secrets に、`GCP_PROJECT`、`GCP_WIF_PROVIDER`、`GCP_PLAN_SA`、`GCP_APPLY_SA` を登録します。**アラームの通知先を CI でも使うなら、`ALARM_EMAIL` も登録します**（任意。未登録だと CI の plan / apply は通知チャネルを作らず、手元で作った場合は、削除の差分が出ます）（公開リポジトリのログに、プロジェクト番号を出さないため、変数ではなく Secrets に置きます）。
3. GitHub Environment（`dev`、`prod`）を作ります。`prod` には、必須レビュアーを設定します。
4. 最初の `terragrunt apply`（state バケットの作成）の後に、`TF_VAR_state_bucket=<バケット名>` を付けて、`bootstrap/wif` を再 apply します。plan 用 SA が、state のロックを取れるようになります。
5. main への自動 apply（dev）を有効にするときは、リポジトリ変数 `AUTO_DEPLOY_DEV=true` を設定します（誤課金を防ぐため、既定は無効）。

## 検証状況

**Cloud Run 構成**: dev 環境を、実際の GCP（無料トライアル、東京）に apply し、擬似障害を起こして destroy するまでを、検証しました（2026-11-24。時刻は UTC）。GKE 構成は、この表のあと（[GKE Autopilot の検証結果](#gke-autopilotcompute--gkedevの検証結果)）です。

| 確認済み | 内容 |
| --- | --- |
| 静的チェック・単体テスト | `terraform fmt` / `validate`、`terragrunt hcl fmt`、tflint、trivy、actionlint、`terraform test` 45 件（モックプロバイダ） |
| state バケット | Terragrunt 0.77.22 が、GCS バケットを自動作成（東京、均一なバケットレベルのアクセス、バージョニング有効）。ADR 0001 |
| CI でゼロから apply（dev） | main へのマージ（PR #16）で起動。apply 用 SA（Environment `dev`）が、37 リソースを、エラーなしで作成（約 12 分、2026-11-26）。ロールは足りた |
| apply（手元） | 37 リソース、12:57:43〜13:11:09（約 13 分 26 秒）。Service Networking と Cloud SQL（`db-f1-micro`）を含め、一度で成功 |
| HTTPS | HTTP 200、証明書の検証に成功。150 件のリクエストが、すべて 200（スケールゼロからの 1 回目は 0.42 秒） |
| 擬似障害 | 5xx だけを返す小さなサーバ（公式の `python` イメージ）へ、一時的に差し替え。5xx を 640 件発生 |
| バーンレートのアラート（発火） | 注入の開始から約 5 分後に、4 通のメール（fast: 1h ∧ 5m、slow: 6h ∧ 30m の各 2 条件）が届いた。レイテンシのアラートは、鳴らなかった（想定どおり） |
| バーンレートのアラート（解決） | fast は最後の 5xx の約 14 分後、slow は約 33 分後に、解決のメールが届いた。**長窓が高いままでも、短窓が外れて閉じた**（AND 条件が働いた。ADR 0003） |
| ダッシュボード | API で、全 8 タイルが使うクエリを実行し、実際のリクエストと一致することを確認（達成率 0.4145 = 453 / (453 + 640)、エラーバジェットは負、5xx は 640 件）。AWS 版で出た「障害中も 100%」の不具合は、出なかった。**画面での見た目は、確認していない** |
| CI の WIF 認証（plan） | PR の `terraform-plan`（dev / prod）が、キーなしで成功し、plan が PR コメントに出た |
| CI の WIF 認証と apply（dev） | main へのマージで、`environment: dev` のトークンによる WIF 認証と apply に成功（アラートポリシー 5 件の更新） |
| destroy | 一度では完了しなかった。手順は、[destroy の注意](#destroy-の注意)に書いた |

### GKE Autopilot（`compute = "gke"`、dev）の検証結果

2026-12-02（時刻は UTC）。手元の apply で、Cloud SQL・GKE Autopilot・外部 Application Load Balancer（Ingress）を作り、擬似障害を起こして destroy しました。

| 確認済み | 内容 |
| --- | --- |
| apply | 50 リソース。**初回は 2 件のエラーで途中で止まり**（下記）、再 apply（03:48:41〜03:52:27、約 3 分 46 秒）で完了。初回の開始時刻は、記録していない |
| HTTP | LB の IP への `http://` が 200（03:57〜03:59 に 6 回、すべて 200）。**HTTPS は、ドメインが無いため未検証**（設計上、HTTP のみ） |
| Pod → Cloud SQL | Pod から、Cloud SQL の private IP の 5432 へ、TCP で到達できた（`nc` が open） |
| Terraform の `kubernetes` プロバイダ | **DNS エンドポイントに、IAM のトークンで接続できた**。クラスタの CA の指定は不要で、証明書の検証も通った。IP の許可リストは、使っていない（`gke_master_authorized_cidrs` は空） |
| LB のメトリクスと SLO のフィルタ | `response_code_class` は **INT64**（値は 200 / 500）。SLO の `bad_service_filter` と同じ条件で、5xx を 528 件取得できた（注入は 600 回。差の原因は未確認） |
| バーンレートのアラート（発火） | 注入の約 5〜10 分後に、4 通のメール（`[ALERT - Critical] [page]` が 5m と 1h、`[ALERT - Warning] [ticket]` が 30m と 6h）。Cloud Run 構成と、同じ形 |
| destroy | Ingress の削除から、転送ルールは約 1 分、NEG は約 2 分 20 秒で消えた。そのあとの全体の destroy は、Service Networking の接続で失敗し、peering の直接削除で完了（下の「destroy の注意」）。**残存確認で、GKE・LB の部品・ディスク・サービスアカウントなど、残りはなかった** |

実機で見つかった問題（モックのテストでは、見つからなかったもの）:

1. **Workload Identity のプールが無い、というエラー**: `modules/gke` の `workload_pool` の出力が、クラスタに依存しておらず、プール（クラスタの作成時に作られる）より先に、IAM の紐づけが走った。出力にクラスタへの依存を付けて修正。
2. **名前空間の作成が `the server is currently unable to handle the request`**: クラスタの作成直後で、コントロールプレーンが、まだ処理できなかった。再 apply で解消（待てば通る）。

| 未検証（GKE） | 理由・備考 |
| --- | --- |
| アラートの解決、ダッシュボードの GKE 用のタイルの画面表示 | 解決は、Cloud Run 構成で確認済みの同じポリシー。Pod の CPU のメトリクスは、定義の存在だけ確認した |
| prod、GKE の HTTPS、Gateway API | 設計上、GKE の外部公開は Ingress（公式でメンテナンスモード）。Gateway API は、将来の拡張 |
| CI からの GKE の plan / apply | DNS エンドポイントなら、技術的には可能な見込みだが、未検証。apply 用 SA に、GKE のロールは足していない |
| 費用の実績 | 請求への反映を待って、`docs/cost.md` に記録する |

### 実機で見つかった問題

単体テスト（モック）では、見つからなかったものです。

1. **OIDC の `sub` が「不変のサブジェクト」形式**（`repo:OWNER@<id>/REPO@<id>:…`）で、従来形式の紐づけだと権限借用が拒否された。`github_subject_prefix` で対応（ADR 0006）。
2. **IAM の紐づけを作り直した直後は、反映が遅れる**ことがある。同時に走った 2 つのジョブの片方だけが、1 回目に失敗し、再実行で成功した。
3. Terragrunt は、バケットの存在確認が失敗すると、「無い」とみなして**作成を試みる**。権限の問題でも「bucket 作成の 403」と出て、原因が分かりにくい（最初のエラーを見る）。
4. **プロジェクト番号が、公開の PR コメントとログに出た**（dev の構築後、plan が `projects/<番号>/…` を出力。伏せ字の対象は、プロジェクト ID だけだった）。該当のコメントとログは削除し、番号も伏せ字にするよう修正した。
5. **ダッシュボードが、plan のたびに「更新」になった**。API が返す形（0 の位置指定は省略、`targetAxis` の既定値）と、定義が違ったため。定義を合わせて解消。
6. **CI にメールアドレスが渡らず、通知チャネルの削除が失敗**した（削除が、チャネルを参照するアラートポリシーの更新より先に走る）。任意の Secrets `ALARM_EMAIL` を、CI の plan / apply にも渡す形に修正。
7. **通知の件名から、緊急かチケットかが分からず、重大度も無かった**。条件名に `[page]` / `[ticket]` を付け、`severity` を設定した。
8. **destroy が、一度で完了しない**（Cloud Run のサブネットのアドレスの解放待ち、Service Networking の接続の削除の失敗）。

| 未検証 | 理由・備考 |
| --- | --- |
| prod 環境（Cloud SQL の高可用、常時 1 台の Cloud Run、`db-custom-1-3840`） | 実環境で未確認 |
| 外部 HTTPS LB と Cloud Armor | ドメインを持っていないため、**実機検証の予定なし** |
| ダッシュボードの画面での見た目 | API でクエリと数値のみ確認 |

## 注意事項

- **DB のパスワードは、Terraform の state に残ります**（`random_password`）。state バケットのアクセス制御と暗号化で守っています。plan 用の SA も、state を読めます（ADR 0005 / 0006）。
- devcontainer の `gcloud` は、**サードパーティの feature**（`ghcr.io/dhoeric/features/google-cloud-cli`）です。ビルド時に、その提供元のコードが実行されます。
- provider の lock ファイル（`.terraform.lock.hcl`、ルートと `bootstrap/wif`）をコミットしています（linux / darwin の amd64・arm64 のハッシュ入り）。provider を更新するときは、Dependabot の PR で、lock も更新されることを確認してください。
- apply 用のサービスアカウントのロールは、広めです（オーナー / エディタは付けていません）。実運用では絞り込んでください（ADR 0006）。
- 公開リポジトリのため、プロジェクト ID、メールアドレスなどは、コードに書かず、環境変数と GitHub Secrets で渡します。
- 手元の apply 中に、同じ環境へ CI の plan が重なると、state のロックで失敗します（実機で発生）。apply が終わってから、CI を再実行すれば通ります。
- GKE の外部公開は、GKE の Ingress です。公式で、メンテナンスモード（新機能の追加なし）とされています。Gateway API への移行は、将来の拡張です。LB の SLI は、「プロジェクトに LB が 1 つだけ」の前提です（[docs/slo.md](docs/slo.md)）。

## フェーズ

| フェーズ | 内容 | 状態 |
| --- | --- | --- |
| 0 | 要件定義・基本設計 | 完了 |
| 1 | Cloud Run 構成の実装 | 完了（dev で実機検証済み。prod・外部 LB は未検証） |
| 2 | GKE Autopilot の追加 | 完了（dev で実機検証済み。prod・HTTPS・CI は未検証） |
| 3 | 実機検証と実績の記録 | dev は完了。費用の実績: Cloud Run 構成は約 11 円（2 回の合計。`docs/cost.md`）、GKE 構成は請求の反映待ち。prod・外部 LB と Cloud Armor は未検証 |

## ライセンス
MIT
