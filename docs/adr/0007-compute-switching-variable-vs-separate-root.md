# 0007. コンピュートの切り替え方式（変数で出し分ける）

状態: Accepted（`compute = gke` の dev 検証は実施済み。`cloudrun` との切り替えで、既存の Cloud Run の plan に差分が出ないことは、CI で確認）

## 背景
Cloud Run と GKE Autopilot を、同じテンプレートで提供する。切り替え方式が、コードの複雑さと、テストの量に影響する。

## 案
| 案 | 内容 | 長所 | 短所 |
| --- | --- | --- | --- |
| A | ルートに `compute = "cloudrun" \| "gke"` を持ち、モジュールを `count` で出し分ける | 1つのルートで完結し、共通部分（VPC・DB・監視）を再利用しやすい。ルート直下 + tfvars の方針（ADR 0001）と合う | 条件分岐が増え、テストの組み合わせが増える。監視のメトリクスの分岐も要る |
| B | 別ルート（`cloudrun/`、`gke/`）で、共通モジュールを呼ぶ | 各ルートが単純で、読みやすい | ルートが2つになり、ADR 0001 の方針と衝突する |
| C | 同時に両方を作れるようにし、フラグでそれぞれ有効化 | 比較検証がしやすい | 費用が増え、通常は片方で足りる。LB・DB の共有の取り合いが生じる |

## 決定
**案 A**。ルートに `compute`（既定 `"cloudrun"`、許可値は `cloudrun` と `gke`）を追加し、`modules/cloudrun` と `modules/gke` を `count` で出し分ける。

- 既定は `cloudrun`。既存の利用者の plan に、差分は出ない。
- 共通部分（`network`、`cloudsql`、`monitoring`）は、そのまま共有する。
- 不正な値は、`validation` で拒否し、`terraform test` で確認する。
- 案 C は採用しない（同時稼働は、費用と複雑さに見合わない）。比較したい場合は、`compute` を切り替えて、順に検証する。

## 理由
- ルート直下 + tfvars の方針を保てる。
- Cloud SQL・VPC・監視を、コンピュートに依存しない部品として維持でき、AWS 版の ECS / EKS 的な拡張にも使い回せる。

## トレードオフ
- 条件分岐が増える。`terraform test` で、`compute` ごとの組み合わせ（cloudrun / gke × LB の有無）を網羅する。
- 監視の SLI の元データが異なる（Cloud Run のメトリクスと、LB のメトリクス）。`modules/monitoring` が、`compute` を受け取って、フィルタを切り替える（`docs/design.md` の 3.6）。
- `compute` を後から切り替えると、コンピュートのリソースが作り直しになる（DB・VPC は、そのまま残る）。
