# spec: nova-only

## スコープ / 非スコープ

- スコープ: `lambda/python/agent_handler.py` の既定モデルの決め方、`test/lambda/test_agent_handler.py`、`test/e2e/chat-agent.api.spec.ts` の
  共通の `beforeAll`・H2・H5、文書5つ(`docs/process/test.md`・`.github/pull_request_template.md`・`docs/design/tech.md`・
  `docs/specs/strands-agent/requirements.md`・`docs/specs/strands-agent/design.md`)
- 非スコープ: `ALLOWED_MODELS` の中身と並び順、`GET /chat/models` の応答形式、UI、ワークフロー(`deploy.yml`・`e2e-test.yml`)、#122、
  `modelId` を明示した応答例(`design.md` の 310・331・349 行目。Claude 系は今も選べるので例として正しい)

## 要件

1. **既定モデルの決め方**: 環境変数 `AGENT_MODEL_ID` が
   - 未設定なら、警告ログを出さず、既定モデルは `us.amazon.nova-2-lite-v1:0`
   - 許可リスト(`ALLOWED_MODELS`)に無い値(空文字を含む)なら、警告ログを出し、既定モデルは `us.amazon.nova-2-lite-v1:0`
   - 許可リストにある値なら、その値(今と同じ)
2. **403 の処理(AC 13.7)を単体テストで確かめる**: `POST /chat` でエージェントの実行が AccessDenied で失敗したとき(例外の型名に
   `AccessDenied` を含む場合と、メッセージに `AccessDenied` を含む場合の2通り)、ステータス 403 を返す。本文の `error` はモデル名と
   「アクセスが許可されていません」を含み、`modelId` は要求したモデル ID。比較のため、AccessDenied を含まない例外では 500 を返すことも確かめる。
   テストで要求する `modelId` は許可リストの Nova 系(`us.amazon.nova-micro-v1:0`)にする。Bedrock は呼ばない。
3. **E2E の既定モデルの確認**: `chat-agent.api.spec.ts` の共通の `beforeAll` で `GET /chat/models` を呼び、`default` が `us.amazon.nova-` で
   始まらなければ、どの `POST /chat` よりも前にテストを失敗させる(`modelId` を省くテストは既定モデルを使うため)。
4. **E2E の H2**: `GET /chat/models` が返すモデルのうち、ID が `us.amazon.nova-` で始まり、かつ `default` と違うものを選ぶ。
   条件に合うモデルが無ければ、`POST /chat` を送る前にテストを失敗させる(黙って Claude 系や既定モデルに切り替えない)。
   選んだモデルを `modelId` として送り、ステータス 200、`response.content` が空でない、`response.modelId`・`response.modelName` が選んだモデルと
   一致する(今の H2 のアサーションを全部残す)。
5. **E2E の H5 を外す**: Claude Haiku 4.5 を指定する H5 を削除する。Claude 系を呼ばずにデプロイ済みの環境で 403 を起こせる許可モデルが無いため。
   403 の処理は要件2の単体テストで、許可モデルでの 200 は H2 で確かめる。ファイル冒頭のテスト一覧の H5 の行は、単体テストへ移したことが分かる
   書き方にする。H5 を外す根拠と、E2E で確かめなくなること(実際の Bedrock が返す AccessDenied の形、API Gateway を通った 403 の応答)を
   PR 本文に書く([test.md](../../process/test.md) の「テストが間違っている根拠」)。
6. **文書**:
   - `docs/process/test.md`: テストピラミッド表の API 統合の行の「Claude 系を呼ぶテストを除く」と、「dev 環境での段階的な検証」の
     `--grep-invert` とその説明を外す(コマンドは同じ `npx playwright test ... --project=api-tests --reporter=list` から `--grep-invert` を外したもの)
   - `.github/pull_request_template.md`: API テストの行から「Claude 系を呼ぶテストを除く」を外す
   - `docs/design/tech.md`: 許可モデル表の「デフォルト」を Claude Sonnet 4.5 から Nova 2 Lite に移し、`AGENT_MODEL_ID` の説明に内部フォールバックも Nova 2 Lite と書く
   - `docs/specs/strands-agent/requirements.md`: AC 13.1 の応答例の `default`、AC 13.4(未設定なら警告なしで Nova 2 Lite)、AC 13.5(フォールバック先)を
     `us.amazon.nova-2-lite-v1:0` に合わせる
   - `docs/specs/strands-agent/design.md`: `_FALLBACK_MODEL_ID`(64行目)、`/chat/models` の応答例の `default`(378行目)、CDK 設定例の
     `AGENT_MODEL_ID`(451行目)、環境変数表(477行目)を `us.amazon.nova-2-lite-v1:0` にする

## 成功基準

- 要件1の単体テストは、既定モデルを決める処理を関数に切り出した(値は旧フォールバックのまま)時点で、期待値の違い(Claude Sonnet 4.5 が返る)で
  失敗し、フォールバックを Nova 2 Lite に変えたあとは通る
- 要件2の 403 の2ケースは今の実装で通る。型名の判定とメッセージの判定をそれぞれ一時的に外すと、対応するケースが失敗する
- 正式グリーン判定(Lambda unittest・Vitest・CDK build・frontend build)が通る
- `git grep -n -i anthropic -- test` が 0 件
- `npx playwright test --config=test/playwright-api.config.ts --project=api-tests --list` に H2 があり、H5 が無い
- `GET /chat/models` の `default` が `us.amazon.nova-*` であることを確かめてから、変更後の「H. マルチモデル」(H1・H2・H3・H4・H6)を
  デプロイ済みの環境に対して実行して通る。H2 の送り先は、`/chat/models` の応答から決まる既定以外の Nova 系モデル
