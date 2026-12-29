# Strands Agent チャットエージェント - 要件定義

## 概要

Image Compositorの全機能を自然言語で操作できるAIチャットエージェントを、Strands Agents SDKとAWS Bedrock（既定は Nova 2 Lite。許可リストのモデルから選べる）を用いて構築する。

> 関連spec: カスタムルールプロンプト機能（system promptへの動的ルール注入・管理画面UI）は [`../custom-rules-prompt/`](../custom-rules-prompt/) を参照（issue #8 / #9）。

---

## Req 1: エージェントコア基盤

**説明**: Strands Agents SDKを使用したAIエージェントのコアシステム。AWS Bedrockを通じて許可リストのモデル（既定は Nova 2 Lite）を利用し、自然言語で画像合成システムの操作を行う。

**Acceptance Criteria**:
- AC 1.1: Strands Agents SDK (`strands-agents`) を使用してエージェントが初期化できること
- AC 1.2: AWS Bedrock の許可リストのモデル（US Cross-Region推論プロファイル）をモデルプロバイダーとして設定できること（当初の Claude Sonnet 4.5 は Legacy のため AC 13.8 で Nova 2 Lite に置き換えた）
- AC 1.3: 日本語のシステムプロンプトでエージェントが応答すること
- AC 1.4: `@tool` デコレータで定義されたカスタムツールをエージェントが呼び出せること
- AC 1.5: Lambda関数としてデプロイ可能であること（Python 3.12, ARM64）

---

## Req 2: 画像合成ツール

**説明**: 既存の画像合成APIを自然言語から呼び出すツール。ユーザーの曖昧な指示をAPIパラメータに変換する。

**Acceptance Criteria**:
- AC 2.1: 自然言語の位置指定（「左上」「中央」「右下」等）をx,y座標に変換できること
- AC 2.2: 最大3枚の画像を合成できること
- AC 2.3: ベース画像（test/transparent/white/#RRGGBB/#RRGGBBAA/S3 URL/HTTP URL）を指定できること
- AC 2.4: 画像ソースとしてtest画像、S3アップロード画像、HTTP URLを指定できること
- AC 2.5: 合成結果をBase64画像データとして返却できること
- AC 2.6: パラメータが不足する場合、デフォルト値を使用し、使用した値をユーザーに通知すること
- AC 2.7: テキストオーバーレイ（text1〜text3）を指定して合成画像にテロップを追加できること
- AC 2.8: テキストの位置を自然言語（「左下」等）または座標で指定できること
- AC 2.9: ベース画像の透明度（base_opacity: 0-100）を指定できること

---

## Req 3: 動画生成ツール

**説明**: 画像を合成して動画を生成するツール。合成パラメータと動画パラメータを一括指定する。

**Acceptance Criteria**:
- AC 3.1: 動画フォーマット（MXF/MP4/WEBM/AVI）を指定できること
- AC 3.2: 動画の長さ（1-30秒）を指定できること
- AC 3.3: 生成された動画のS3 URL（CloudFront経由）を返却できること
- AC 3.4: フォーマットや長さの指定がない場合、デフォルト値（MP4, 3秒）を使用すること
- AC 3.5: テキストオーバーレイ付きの動画を生成できること

---

## Req 4: アセット管理ツール

**説明**: S3にアップロードされた画像の一覧・削除を行うツール。

**Acceptance Criteria**:
- AC 4.1: アップロード済み画像の一覧を取得し、ファイル名・サイズ・日時を表示できること
- AC 4.2: 画像名を指定して削除できること
- AC 4.3: 一覧から画像を選択し、合成パラメータに設定できること

---

## Req 5: 会話履歴管理

**説明**: DynamoDBを使用した会話履歴の永続化。セッション間で会話を継続可能にする。

**Acceptance Criteria**:
- AC 5.1: 会話メッセージ（user/assistant）をDynamoDBに保存できること
- AC 5.2: セッションIDで会話履歴を取得できること
- AC 5.3: セッションIDで会話履歴を削除できること（ページネーション対応）
- AC 5.4: TTL（7日）で自動的に古い履歴が削除されること
- AC 5.5: 会話履歴をStrands Agentのコンテキストとして渡し、前回の会話を踏まえた応答ができること

---

## Req 6: API Gateway エンドポイント

**説明**: エージェントへのHTTPアクセスを提供するAPIエンドポイント。

**Acceptance Criteria**:
- AC 6.1: `POST /chat` でエージェントにメッセージを送信できること（リクエスト形式: `{ "message": string, "sessionId"?: UUIDv4, "modelId"?: string }`、メッセージは2000文字以内）
- AC 6.2: `GET /chat/history/{sessionId}` で会話履歴を取得できること
- AC 6.3: `DELETE /chat/history/{sessionId}` で会話履歴を削除できること
- AC 6.4: CORS設定が適切であること
- AC 6.5: リクエスト/レスポンスのJSON形式が定義通りであること
- AC 6.6: `GET /chat/models` で利用可能モデル一覧を取得できること（Req 13参照）

---

## Req 7: モデル認証（AWS Bedrock IAM）

**説明**: AWS BedrockのIAMロールベース認証でモデルにアクセスする。APIキー管理は不要。

**Acceptance Criteria**:
- AC 7.1: Agent LambdaがIAMロールでBedrock InvokeModelを実行できること
- AC 7.2: US Cross-Region推論プロファイルのIAMポリシーが正しく設定されていること
- AC 7.3: `aws-marketplace:ViewSubscriptions`、`aws-marketplace:Subscribe`、`aws-marketplace:Unsubscribe` 権限が設定されていること（Bedrockモデル自動サブスクリプション用）
- AC 7.4: モデルIDが環境変数（`AGENT_MODEL_ID`）で設定可能であること

---

## Req 8: CDKインフラストラクチャ

**説明**: Agent機能に必要なAWSリソースをCDKで定義する。

**Acceptance Criteria**:
- AC 8.1: Agent Lambda関数がCDKで定義されていること（Python 3.12, 2048MB, 90秒, ARM64）
- AC 8.2: DynamoDBテーブルがCDKで定義されていること（PAY_PER_REQUEST, TTL有効）
- AC 8.3: API Gatewayに `/chat` リソースが追加されていること
- AC 8.4: Bedrock InvokeModel用のIAMポリシーが設定されていること
- AC 8.5: 依存パッケージがDocker bundlingでインライン含まれること
- AC 8.6: IAMポリシーが最小権限で設定されていること

---

## Req 9: フロントエンド統合

**説明**: 既存のChatPage UIをStrands Agentバックエンドに接続する。

**Acceptance Criteria**:
- AC 9.1: `useChatAgent.ts` がAgent API (`POST /chat`) を呼び出すよう改修されること
- AC 9.2: セッションID管理（生成・保持・復元）が実装されていること
- AC 9.3: エージェントの応答（テキスト、画像、動画URL）を適切に表示できること
- AC 9.4: ツール実行中のローディング表示があること
- AC 9.5: ページリロード後に会話履歴をロードし表示できること
- AC 9.6: 会話リセット機能が動作すること

---

## Req 10: システムプロンプト設計

**説明**: エージェントの振る舞いを定義するシステムプロンプト。

**Acceptance Criteria**:
- AC 10.1: 日本語で応答すること
- AC 10.2: 画像合成の専門用語（キャンバスサイズ、座標系、アルファチャンネル）を理解すること
- AC 10.3: 曖昧な指示に対してデフォルト値を提案しつつ確認すること
- AC 10.4: 合成結果に対して調整提案を行うこと
- AC 10.5: 利用可能なツールの使い方をガイドできること

---

## Req 11: エラーハンドリング

**説明**: エージェント実行時の各種エラーを適切に処理する。

**Acceptance Criteria**:
- AC 11.1: Bedrock API呼び出し失敗時にユーザーフレンドリーなメッセージを返すこと
- AC 11.2: ツール実行エラー（画像合成失敗、S3エラー等）をキャッチしてエージェントに報告すること
- AC 11.3: タイムアウト（Lambda 90秒）時に適切なレスポンスを返すこと
- AC 11.4: DynamoDB操作エラー時にも応答自体は返却できること（履歴保存は best-effort）
- AC 11.5: リクエストIDを含む構造化ログを出力すること

---

## Req 12: テスト

**説明**: Agent機能の品質を保証するテスト。

**Acceptance Criteria**:
- AC 12.1: Agent Lambdaのユニットテスト（ツール単位、エラーケース）が存在すること
- AC 12.2: `/chat` APIエンドポイントの統合テストが存在すること
- AC 12.3: フロントエンドのChat UI E2Eテストが存在すること
- AC 12.4: Bedrock APIのモック/スタブでユニットテストが実行可能であること
- AC 12.5: すべてのテストがCI環境で実行可能であること

---

## Req 13: 動的モデル選択（マルチモデル対応）

**説明**: フロントエンドから利用可能モデル一覧を取得し、リクエストごとにモデルを切り替えられるようにする。許可リスト方式でモデルIDを管理し、インジェクションを防止する。

**Acceptance Criteria**:
- AC 13.1: `GET /chat/models` でJSON形式のモデル一覧を返却すること

  ```json
  {
    "models": [
      { "id": "us.anthropic.claude-haiku-4-5-20251001-v1:0", "name": "Claude Haiku 4.5", "provider": "Anthropic", "description": "高速・低コスト" },
      { "id": "us.amazon.nova-2-lite-v1:0", "name": "Nova 2 Lite", "provider": "Amazon", "description": "AWS製・低コスト・マルチモーダル" },
      { "id": "us.amazon.nova-micro-v1:0", "name": "Nova Micro", "provider": "Amazon", "description": "AWS製・最小コスト" }
    ],
    "default": "us.amazon.nova-2-lite-v1:0"
  }
  ```

- AC 13.2: モデルIDは許可リスト（`ALLOWED_MODELS`）方式で管理すること（インジェクション防止）
- AC 13.3: `POST /chat` のリクエストボディに `modelId` を指定でき、許可リスト外の値は400エラー（`Invalid modelId`）を返すこと（AC 13.8 の置き換え対象は、置き換え先で処理する）
- AC 13.4: `modelId` 未指定時は環境変数 `AGENT_MODEL_ID` を使用すること。`AGENT_MODEL_ID` が未設定なら警告ログを出さず `us.amazon.nova-2-lite-v1:0` を使用すること
- AC 13.5: 環境変数 `AGENT_MODEL_ID` が許可リスト外の場合は警告ログを出力し、`us.amazon.nova-2-lite-v1:0` にフォールバックすること
- AC 13.6: レスポンスに使用したモデル情報（`modelId`, `modelName`）を含めること
- AC 13.7: モデルアクセスが未有効化（`AccessDeniedException`）の場合、403で日本語エラーメッセージとモデル名を返却すること
- AC 13.8: Bedrock で Legacy になった Claude Sonnet 4.5（`us.anthropic.claude-sonnet-4-5-20250929-v1:0`）は `GET /chat/models` に含めず、`modelId` に指定された場合は 400 にせず `us.amazon.nova-2-lite-v1:0` で処理し、応答の `modelId`・`modelName` は Nova 2 Lite を返すこと（#123）


---

## Req 14: 相対配置・サイズ指示の解釈（issue #19）

**説明**: 「画像の下にテキスト」「テキスト幅と同じ画像サイズ」のような、要素間の相対関係でユーザーが指示する位置・サイズを正しく解釈する。LLM 側で計算するが、テキスト寸法のみ `estimate_text_size` ツール（既存 `text_renderer.py` の Pillow `textbbox` を流用）で確定値を得る。

**設計方針 — プロンプトチューニング前提**: 相対位置の計算式は SYSTEM_PROMPT のガイドで近似的に与えるのみで、画素単位の厳密な見た目一致は保証しない。Preview 環境（per-PR ephemeral）で実画面確認 → SYSTEM_PROMPT 微調整 → 再 deploy → 再確認のループで人間の許容範囲に収束させる。

**Acceptance Criteria** (Preview 環境での chat UI 経由で人間検証):
- AC 14.1: 「画像の下にテキスト」で `テキスト Y = 画像 Y + 画像 H + 20px` の位置にテキストが配置される
- AC 14.2: 「テキスト幅と同じサイズの画像」で画像 width = `estimate_text_size` 結果の width が反映される
- AC 14.3: 「横に並べて」「縦に並べて」で要素が水平/垂直に整列される（マージン 20px）
- AC 14.4: 複合指示（位置 + サイズの相対指定）が順序立てて解釈される（issue #19 のライブテロップ例）
- AC 14.5: 絶対座標指定 (`x=100,y=200` 等) と既存 POSITION_MAP 名前指定の挙動が変わらない（後方互換）
- AC 14.6: `estimate_text_size(text, font_size)` ツールが Noto Sans JP の `textbbox` で `{"width", "height", "line_height"}` を返す
- AC 14.7: テキスト寸法に依存しない配置（POSITION_MAP 名 / 絶対座標）では `estimate_text_size` が呼び出されない

---

## Req 15: プリセット機能 — typical 配置パターンと Agent 連携（issue #59）

**説明**: ライブ配信・番組宣伝・字幕などの**典型配置パターン**を `composite-default.json` の `presets` セクションに事前定義し、Chat Agent から名前で呼び出して compose_images に適用できるようにする。LLM の暗算依存を避け、典型シナリオは一発で完成系を作れるようにする。

**設計方針**:
- 適用は **Lambda 側で merge**（`compose_images(preset="live", ...)`）
- **α 方針**: ユーザー明示引数が常に preset 値より優先される（preset は default 値だけを埋める）
- **曖昧時の逆質問**: 「Live風で」等の表現で preset 名が複数候補ある時、LLM は推測せずユーザーに確認

**Acceptance Criteria**:
- AC 15.1: `composite-default.json` の `presets` に `live` / `promo` / `subtitle` の 3 種が定義されている
- AC 15.2: `compose_images(preset="live")` で preset の base_image / position / text 等が default に適用される
- AC 15.3: `compose_images(preset="live", text1="緊急")` で text1 はユーザー指定の "緊急" になる（preset の "LIVE" を上書き）
- AC 15.4: 未知 preset 名は `{"success": False, "error": "unknown preset: ..."}` を返し、合成は実行されない
- AC 15.5: `list_presets()` ツールが `{"presets": [{"name", "description"}, ...]}` を返す
- AC 15.6: SYSTEM_PROMPT の指示により、Nova が「Live風で」等の曖昧表現で preset 候補をユーザーに確認する（推測呼び出ししない）
- AC 15.7: 既存の preset 未指定呼び出しは挙動無変更（後方互換）
