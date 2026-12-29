# plan: nova-only

## 設計方針

### 既定モデルの決め方(要件1)

| 案 | 内容 | 判断 |
|---|---|---|
| A | 既定モデルを決める処理を純粋関数 `_resolve_default_model_id(env_model_id: Optional[str]) -> str` に切り出し、`DEFAULT_MODEL_ID = _resolve_default_model_id(os.environ.get('AGENT_MODEL_ID'))` とする。`None`(未設定)は警告なしでフォールバック、許可リスト外の文字列は警告してフォールバック。関数を直接テストする | **採用**。import 時の副作用に触れずに3通りを確かめられる |
| B | 定数だけ変え、テストで `importlib.reload(agent_handler)` を環境変数を変えて呼ぶ | 不採用。import 時に `importlib.metadata.entry_points` を差し替える処理が reload のたびに重なり、他のテストに状態が漏れる |
| C | 定数だけ変え、テストを書かない | 不採用。テストを先に書く規定に反する |

### 403 の確かめ方(要件2・5)

| 案 | 内容 | 判断 |
|---|---|---|
| A | 単体テストで `create_agent` を差し替え、AccessDenied を投げるエージェントを返す。E2E の H5 は外す | **採用**。毎回 403 の経路を通る(今の H5 は、モデルが有効なら 200 でも通るので 403 の経路を確かめていない) |
| B | E2E の H5 を Nova 系で残す | 不採用。Nova 2 Lite・Nova Micro はどちらも有効なので 403 にならない。許可モデルでの 200 は H2 と重なる |
| C | デプロイ済みの Lambda に、403 を起こすテスト用の入口を足す | 不採用。テストのためのコードを本番に入れることになる |

失うもの: 実際の Bedrock が返す AccessDenied の形(型名・メッセージ)と、API Gateway を通った 403 の応答を E2E で確かめなくなる。
今の判定(型名かメッセージに `AccessDenied`)を両方とも単体テストで押さえて補い、失うものは PR 本文に書く。

### H2 のモデルの選び方(要件4)

| 案 | 内容 | 判断 |
|---|---|---|
| A | `/chat/models` から Nova 系で `default` と違うものを選ぶ | **採用**。`modelId` を指定すると既定から切り替わることまで確かめられる |
| B | `us.amazon.nova-micro-v1:0` を直書きする | 不採用。許可リストが変わるとテストが壊れ、既定が Nova Micro の環境では切り替わりを確かめない |
| C | Nova 系の先頭を選ぶ | 不採用。既定と同じモデルになると、指定が効いているか分からない |

### 既定モデルの確認(要件3)

`modelId` を省くテスト(A〜G・I・J の大半と H4・H6)は既定モデルを使う。CDK・`deploy.yml`・Lambda のフォールバックはどれも Nova 2 Lite になるが、
`vars.AGENTMODEL` を Claude 系に変えた環境では Claude 系を呼んでしまう。共通の `beforeAll` で `default` を確かめ、Nova 系でなければ止める。
同じ確認を手で行う手順は test.md に既にある。`rules.api.spec.ts` は `/chat/rules` だけを呼び、エージェントを動かさないので対象外。

## タスク分解

- [ ] Task 1: 既定モデルを決める処理を `_resolve_default_model_id` に切り出す(値は旧フォールバックのまま。既存テストが通る)→ 要件1の単体テストを書き、
      期待値の違いで失敗することを確かめる → フォールバックを Nova 2 Lite に変えて通す → 文書(tech.md・strands-agent の requirements と design)を合わせる
- [ ] Task 2: 要件2の単体テスト(403 の2ケースと 500 の比較ケース)を書いて通す。型名の判定とメッセージの判定をそれぞれ一時的に外し、対応するケースが失敗することを確かめる
- [ ] Task 3: E2E の `beforeAll` に既定モデルの確認を足し、H2 を変え、H5 を外す。`--list` で確かめる。staging の `default` を確かめてから「H. マルチモデル」を実行する。
      test.md・PR テンプレートを合わせる
- [ ] Task 4: 正式グリーン判定、`git grep -n -i anthropic -- test` が 0 件、sanitize。PR 本文に H5 を外す根拠と失うものを書く

E2E の実行先: dev スタック(`ImageProcessorApiStack-Dev`)は今は無い。変えるのはテストのコードと、デプロイ済みの環境では通らないフォールバックの処理
(`AGENT_MODEL_ID` に Nova 2 Lite が入っている)なので、`origin/dev` と同じコードが動いている staging に対して実行する。
