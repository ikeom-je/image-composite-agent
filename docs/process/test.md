# test.md — テストループの回し方と収束条件

開発とテストの往復を「最小の回数で収束させる」ためのルール。
無限の修正ループと、テストを弱めて通すごまかしの両方を防ぐ。

## テストコードの原則(What を語る)

- **テストコードには What を書く**(AGENTS.md 表現の原則): テスト名は「何を満たすべきか」が
  仕様として読める文にし、アサーションは振る舞い(入力→期待される出力・状態)を検証する。
- 実装の内部手順をなぞるテスト(実装の写し)は書かない。実装をリファクタしたら壊れる
  テストは、What ではなく How を検証してしまっている兆候。

## テストループの手順

1. **実装** — plan.md のタスク単位で実装する(可能なら失敗するテストを先に書く)。
   コードは How をコード自身で語らせ、コメントは Why not(別のやり方をしなかった理由・
   自明でない制約)に限る。
2. **実行** — テストを実行し、結果をそのまま記録する。
3. **失敗分析** — 失敗したら、修正の前に「なぜ失敗したか」を1〜2行で言語化する。
   仮説なしに手を動かさない。
4. **修正** — 分析に基づく最小の修正を行い、2 に戻る。

## 収束条件(停止ルール)

- **修正ループは `max_fix_loops` 回まで**([lifecycle.md](lifecycle.md) の収束パラメータ)。
  同じテスト(または同じ原因系)への修正が上限回でも失敗したら、ループを止める。もう1回は試さない。
- 停止したら、issue(ローカル運用では merge コミット本文)に以下を書いて
  **`escalation_to` にエスカレーション**する:
  - 失敗しているテストと症状
  - 試した修正と、それぞれの仮説・結果
  - 現時点で最も疑わしい原因
- 上限は「同じ問題への挑戦回数」。別の独立したテスト失敗はカウントを分ける。

## グリーン判定の権限

- **グリーンの最終判定は指揮者(オーケストレーター)が行う**。subagent(奏者)の
  「テストは通りました」という自己申告を判定に使わない。
- 判定時はクリーンな状態で実行する: 未コミットの一時変更・環境の書き換えが無いことを
  `git status` で確認してからテストコマンドを実行する。
- subagent が環境側を書き換えて(依存パッケージへのパッチ、モックによる置き換え等)テストを
  通している兆候があれば、diff 全体を確認する。

## 禁止事項(テストを弱める修正)

失敗を消すために以下をしてはならない:

- テストの skip / disable / コメントアウト
- アサーションの削除・緩和(期待値をテスト対象の実出力に合わせて書き換える、を含む)
- 本来の依存を無断でモックに置き換えて通す
- タイムアウトやリトライの追加で不安定さを隠す

テスト自体が間違っていると判断した場合は、「テストが間違っている根拠」を PR 本文に
書いた上で修正する。根拠が書けないなら、それは実装側の問題である。

## このプロジェクトでの運用

上の規定に加えて、image-composite-agent だけに当てはまること。正式グリーン判定のコマンドは
[AGENTS.md](../../AGENTS.md) の「プロジェクト固有」が正。

### テストピラミッド

```
        E2E テスト (Playwright)        ← デプロイ済みの完全なスタック
       /                    \
    API テスト (Playwright)            ← API Gateway + Lambda(デプロイ済み)
   /                        \
ユニットテスト (Python unittest / Vitest)  ← ローカル。正式グリーン判定に含む
```

| 種類 | 場所 | 実行 | 見るもの |
|---|---|---|---|
| Lambda ユニット | `test/lambda/` | `PYTHONPATH=lambda/python python -m unittest discover -s test/lambda` | 個別関数・エラーハンドリング・エッジケース。外部依存(S3・boto3)はモック |
| フロントエンド ユニット | `frontend/` | `cd frontend && npx vitest run` | ストア・コンポーネント・ユーティリティ |
| API 統合 | `test/e2e/*.api.spec.ts` | `npm run test:api`(エージェントは下の「dev 環境での段階的な検証」のコマンドで Claude 系を呼ぶテストを除く) | エンドポイント・リクエスト/レスポンス・エラーコード |
| E2E | `test/e2e/*.spec.ts` | `npm run test:all-e2e`(upload・selection・integration だけ)。Chat Agent と Settings の画面は `npx playwright test --config=test/playwright.config.ts --project=chat-agent-tests --project=settings-tests` | ユーザーの操作フロー・UI |

その他のコマンド:

```bash
npm run test:upload           # アップロード E2E
npm run test:selection        # 画像選択 E2E
npm run test:integration      # 統合 E2E
```

### dev 環境での段階的な検証

バックエンドとフロントエンドを段階的に dev 環境へデプロイし、段階ごとにテストする
(スタック名は `-Dev` サフィックス付き。サフィックスの無いスタックは production なので、
ローカルから `npx cdk deploy <スタック名>` を直接実行しない)。

```
1. バックエンドデプロイ → 2. API テスト
3. フロントエンドデプロイ(config.json 生成・ビルド込み)→ 4. E2E テスト
```

```bash
# 1. バックエンド(環境は第2引数で渡す。deploy.sh は .env.local を読み込んでから環境を決める)
./scripts/deploy.sh backend dev

# 2. API テスト
export API_URL=$(aws cloudformation describe-stacks --stack-name ImageProcessorApiStack-Dev \
  --query "Stacks[0].Outputs[?OutputKey=='ApiUrl'].OutputValue" --output text)
# Chat の API テストは CHAT_API_URL を API_URL より優先する。別環境の値が残っているとそちらに送られるので、dev の値で上書きする
export CHAT_API_URL=$(aws cloudformation describe-stacks --stack-name ImageProcessorApiStack-Dev \
  --query "Stacks[0].Outputs[?OutputKey=='ChatApiUrl'].OutputValue" --output text)
# modelId を省くテストは対象環境の既定モデルを使う。既定が us.amazon.nova-* でなければ API テストを実行しない
curl -sS "${CHAT_API_URL}/models" | jq -r .default
# npm run test:api は Claude 系モデルを呼ぶテスト(chat-agent.api.spec.ts の H2・H5)を含むので、エージェントは除いて実行する
npx playwright test --config=test/playwright-api.config.ts --project=api-tests --reporter=list \
  --grep-invert "H2: modelId指定|H5: アクセス未許可モデル"

# 3. フロントエンド
./scripts/deploy.sh frontend dev

# 4. E2E テスト
export FRONTEND_URL=$(aws cloudformation describe-stacks --stack-name FrontendStack-Dev \
  --query "Stacks[0].Outputs[?OutputKey=='FrontendUrl'].OutputValue" --output text)
npm run test:all-e2e
```

### GitHub Actions

- `ci.yml`: PR と `dev`・`main` への push で、CDK ビルドと synth・フロントエンドのビルドと lint・
  Lambda ユニット・Vitest を実行する。
- `deploy.yml`: デプロイ後に `e2e-test.yml` を自動で呼び出す(`test_suite: api`)。
  手動実行は Actions → E2E Test → Run workflow で環境とテストスイートを選ぶ。
- **PR Preview**(`pr-preview.yml`、issue #87): `preview` ラベルを付けた PR ごとに、バックエンドと
  フロントエンドを独立した一時環境へデプロイし、Frontend・API の URL を PR にコメントする。
  認証は無い(CloudFront ドメインの推測しにくさに頼る限定共有)。PR を閉じるかラベルを外すと
  frontend → backend の順で自動削除する。
- **Stale Preview Cleanup**(`cleanup-stale-previews.yml`): 毎日 UTC 18:00 に、7日間使われていない
  preview スタック(`FrontendStack-Dev-Pr*`・`ImageProcessorApiStack-Dev-Pr*`)を削除する。

### テスト用の環境変数

CloudFormation の出力から取る。環境ごとにスタック名のサフィックス(`-Dev`・`-Staging`・なし)が違う。

| 環境変数 | 用途 | CDK 出力キー |
|---|---|---|
| `API_URL` | 画像合成 API(`/images/composite` を含む完全な URL。Playwright 設定で末尾を外して baseURL にする) | `ApiUrl`(ImageProcessorApiStack) |
| `CHAT_API_URL` | Chat Agent API のベース URL(末尾 `/chat` を含む)。`POST /chat`・`GET /chat/models`・`GET/DELETE /chat/history/{sessionId}` で使う | `ChatApiUrl`(ImageProcessorApiStack) |
| `FRONTEND_URL` | フロントエンド(CloudFront)。E2E の baseURL | `FrontendUrl`(FrontendStack) |

`CHAT_API_URL` が未設定のとき、`test/e2e/chat-agent.api.spec.ts` は `API_URL` の末尾
`/images/composite` を `/chat` に置き換えて使う。CI と手動テストでは明示的に設定する。

```bash
export CHAT_API_URL=$(aws cloudformation describe-stacks --stack-name ImageProcessorApiStack-Dev \
  --query "Stacks[0].Outputs[?OutputKey=='ChatApiUrl'].OutputValue" --output text)
```

### Chat Agent のテスト

- **`/chat` を検証で呼ぶときは Nova 系モデルだけを使う**。`modelId` を省略する(既定は `AGENT_MODEL_ID`
  = Nova 2 Lite)か、`us.amazon.nova-2-lite-v1:0`・`us.amazon.nova-micro-v1:0` を明示する。
  `us.anthropic.claude-*` は比較・診断の目的でも指定しない(コストが想定外になるため)。
- セッション ID は会話履歴(DynamoDB)の影響を受けるので、目的で使い分ける:

| パターン | 用途 | 実装 |
|---|---|---|
| スイートごとに固定 | フロー全体で履歴を共有したい E2E | `test.beforeAll` で `randomUUID()` を作り describe 全体で使う |
| テストごとに新規 | 履歴の影響を受けたくない独立テスト | 各 `test()` 内で `randomUUID()` |
| エラーケース用 | バリデーションテスト | data に直接 `randomUUID()` を渡す |

- テストの最後に `DELETE /chat/history/{sessionId}` で履歴を消す(`test.afterAll`)。
- 履歴は `ConsistentRead=True` で読むが、書き込み直後(数十 ms 以内)の取得は競合することがある。
  `POST /chat` 直後に `GET /chat/history` を読むテストに限り、短い待機かリトライを入れてよい。
  上の禁止事項(リトライで不安定さを隠す)との区別のため、理由をテストのコメントに書く。

### テストの形

- ユニットテスト・API テストとも Arrange(準備)/ Act(実行)/ Assert(検証)の順に書く。
- 1テスト1振る舞い。テスト後にリソースを片付ける。ユニットテストでは外部サービスをモックし、
  統合テストでは実サービスを使う。

### テストデータ

| 種類 | 場所 | 用途 |
|---|---|---|
| 基本テスト画像 | `lambda/python/images/` | `circle_red.png`・`rectangle_blue.png`・`triangle_green.png`・`default-base.png` |
| 期待値画像 | `test/test-assets/expected-*.png` | API テストのレスポンス比較 |
| テスト出力 | `test/test-results/` | 実行時の一時ファイル(git 管理外) |

- 期待値画像は必ず PNG 形式で保存する(base64 テキストは不可)。`file test/test-assets/expected-*.png` が
  "PNG image data" を返すこと。修正は `npm run fix-test-assets`、再生成は `npm run regenerate-expected-images`。
- 期待値画像の再生成は、描画結果が変わる理由(仕様変更)を PR に書いたときだけ行う。テストを通すための
  再生成は、上の禁止事項「期待値を実出力に合わせて書き換える」に当たる。
