# アーキテクチャルール

## 設計思想: 決定論的レンダリングパイプライン

本システムのレンダリングパス（`ImageProcessorFunction`）は、Pillow（PIL）による**決定論的**な画素操作のみで構成され、拡散モデル等の生成AIをレンダリング処理そのものには使用しない。

- **AI（Bedrock/Strands Agent）の役割は「自然言語→厳密パラメータへの翻訳」に限定される**。`AgentFunction`が解釈した結果（座標・色・フォント名等）は、`/images/composite`（`ImageProcessorFunction`）と同じ決定論的な合成関数`create_composite_image`（`lambda/python/image_compositor.py`）に渡される（Agent Lambda 内で直接呼び、HTTP は経由しない）。Agentがピクセルを直接生成・加工することはない
- 同一パラメータからは常に同一のピクセル出力を返す。これはGemini（Nano Banana Pro）等の生成AI画像モデル（seed非対応・出力に再現性なし）との明確なアーキテクチャ上の差別化点であり、放送テロップ等の位置・色ズレが許容されない用途の前提となっている
- 将来、生成AI（背景除去・画像生成等）を組み込む場合は、**Strands Agentの前処理ツールとして呼び出し、生成結果を`image1`〜`3`等の入力アセットとして`/images/composite`に渡す**構成とし、最終合成の決定論性は維持する

## 環境戦略

単一AWSアカウント内で3環境（dev / staging / production）を運用する。

| 環境 | スタック名サフィックス | ブランチ | デプロイ方式 |
|------|---------------------|---------|------------|
| dev | `-Dev` | `bolt/<issue番号>-<topic>` | 手動（ローカルから） |
| staging | `-Staging` | dev | CI/CD自動 |
| production | (なし) | main | CI/CD自動 |
| **PR preview** | `-Dev-Pr<num>` | PR ブランチ（`preview` ラベル） | CI/CD自動（backend + frontend 両方、per-PR で完全独立） |

### 環境分離方式
- CloudFormationスタック名にサフィックスを付与して同一アカウント内でリソースを分離
- 例: `ImageProcessorApiStack-Dev`, `ImageProcessorApiStack-Staging`, `ImageProcessorApiStack`
- 各環境のS3バケット、Lambda関数、API Gateway、CloudFront等はすべて独立
- 環境名は dev / staging / production（`scripts/deploy.sh` の第2引数。省略時は環境変数 `ENVIRONMENT`）

### 環境ごとの設定差異
- **dev**: デバッグモード有効、ログレベルDEBUG
- **staging**: デバッグモード無効、ログレベルINFO、本番同等設定
- **production**: デバッグモード無効、ログレベルINFO、最適化済み
- **PR preview**: `ImageProcessorApiStack-Dev-Pr<num>` + `FrontendStack-Dev-Pr<num>` を per-PR で完全独立に作成。frontend は自身の per-PR backend を参照するため front + back の full E2E が実行可能。認証なし (dev/main と同等、URL 難読性に依存)。PR close または 7日 idle で frontend → backend の順で自動 destroy（issue #87）

## サーバーレス原則

- コンピュートにはLambdaを使用（ステートレス関数）
- ストレージにはS3を使用（4つのバケット: resources、test、upload、frontend）
- HTTPエンドポイントにはAPI Gatewayを使用
- CDNとキャッシングにはCloudFrontを使用
- 監視とログにはCloudWatchを使用
- 会話履歴にはDynamoDBを使用
- AI推論にはBedrock（マルチモデル対応）を使用

## Lambda設計

### 関数の責務
- `ImageProcessorFunction`: 画像合成 + テキスト描画 + 動画生成（X86_64）
- `UploadManagerFunction`: 署名付きURL + 画像一覧（X86_64）
- `AgentFunction`: Chat Agent — Bedrock推論 + 会話管理（ARM_64）

### 設定
- メモリ: 2048MB
- タイムアウト: 90秒
- アーキテクチャ: X86_64（ImageProcessor/UploadManager）、ARM_64（Agent）
- 同時実行数: 10（コスト管理）
- デッドレターキュー: 常に設定
- リトライ回数: 2回

### ベストプラクティス
- 関数を集中させる（単一責任）
- 設定には環境変数を使用
- 適切なエラーハンドリングを実装
- 構造化形式でログを記録
- トレース用にリクエストIDを使用
- コールドスタート時間を最適化

## API Gateway設計

### エンドポイント
- `/images/composite` - 画像合成
- `/upload/presigned-url` - アップロードURL取得
- `/upload/images` - アップロード済み画像一覧
- `/chat` - Chat Agent（POST: メッセージ送信、 任意フィールド `ruleIds` / `inlineRules` でカスタムルール注入可）
- `/chat/history` - 会話履歴（GET: 取得、DELETE: 削除）
- `/chat/models` - 利用可能モデル一覧（GET）
- `/chat/rules` - カスタムルールプロンプト CRUD（GET一覧 / POST作成）
- `/chat/rules/{ruleId}` - 個別ルール（GET / PUT / DELETE、 デフォルトルール削除は403）
- `/chat/rules/preview` - 結合済み system prompt プレビュー（GET、 静的パスを `{ruleId}` より先に定義）

### `/images/composite` のデフォルト値（Issue #58 / Req 21）

省略時のデフォルト値は `composite-default.json` の `system_default` を参照。CDK ビルド時に Lambda へ同梱（`lambda/python/composite_defaults.json`）し、JSON 読み込み失敗時は `composite_defaults.HARDCODED_FALLBACK` で動作継続。

| パラメータ | 旧デフォルト | 新デフォルト（破壊的変更） |
|----------|------------|------------------------|
| `baseImage` | 透明 | `#000000`（黒） |
| `video_format` | `XMF` | `MP4` |
| `image1` 単独座標 | `(100, 100, 400, 300)` | `(1700, 96, 200, 200)` 右上アイコン |
| `image1` (double) | `(100, 100, 400, 300)` | `(1700, 96, 200, 200)` |
| `image2` (double) | `(600, 100, 400, 300)` | `(600, 400, 300, 300)` |
| `image1`〜`3` (triple) | (旧値群) | 上記 + `image3=(1520, 700, 300, 300)` |

mode 判定は `image2` / `image3` の有無のみで決定（テキスト有無は影響しない）。詳細は `docs/specs/image-composition/design.md §6` 参照。

### 設定
- バイナリメディアタイプ: 明示的に設定
- CORS: すべてのオリジンで有効（開発環境）
- スロットリング: 100 req/s、バースト200
- 使用量プラン: 10,000 req/日
- エラーレスポンス: 400、500にCORSヘッダー付き

## S3バケット戦略

### バケットの目的
1. **ResourcesBucket**: 生成された動画、共有リソース（RETAIN）
2. **TestImagesBucket**: API用テスト画像（DESTROY）
3. **UploadBucket**: ユーザーアップロード画像（DESTROY）
4. **FrontendBucket**: Vue.js SPA（DESTROY）

### セキュリティ
- すべてのバケット: プライベートアクセスのみ
- CloudFront OAI: フロントエンド/リソースアクセス用
- 署名付きURL: アップロードバケット用（1時間有効期限）
- 暗号化: S3管理（SSE-S3）

## CloudFront戦略

### キャッシュポリシー
- HTML: デフォルト5秒、最大5分（高速更新）
- JS/CSS: デフォルト5秒、最大1時間（開発環境）
- 画像: デフォルト7日、最大365日
- 動画: デフォルト24時間、最大365日

### ビヘイビア
- デフォルト: フロントエンドSPA
- `/generated-videos/*`: リソースバケットからの動画ファイル
- エラーレスポンス: 404/403 → index.html（SPAルーティング）

## 状態管理

### バックエンド（Lambda）
- ステートレス: Lambdaにセッション状態なし
- 一時的: 処理には/tmpを使用（512MB制限）
- 永続的: S3に保存

### フロントエンド（Vue.js）
- Piniaストア: app、config、image、notification、chat、rules
- ローカル状態: コンポーネントのref/reactive
- localStorage は原則使用しない（設定は S3 の `config.json` から動的取得）。例外: `chat-session-id` / `chat-selected-model` / `chat-pending-test-rule` の3キーのみ、ユーザー体験継続性のためにブラウザに保持し、`chatStore` 内に I/O を集約

## エラーハンドリング

### Lambda
- カスタム例外: ParameterError、ImageFetchError、ImageProcessingError
- 構造化レスポンス: statusCode、headers、body
- リクエストID: ログ全体でトラッキング
- DLQ: 失敗した呼び出しをキャプチャ

### フロントエンド
- 通知システム: トーストメッセージ
- エラーバウンダリ: コンポーネントレベル
- リトライロジック: 指数バックオフ
- ユーザーフレンドリーなメッセージ: スタックトレースなし

## 監視

### CloudWatchアラーム
- Lambdaエラー: 10分間で5回以上
- Lambda実行時間: 平均50秒以上
- API Gateway 4XX: 10分間で10回以上
- API Gatewayレイテンシ: 平均5秒以上

### ログ
- Lambda: /aws/lambda/{function-name}
- 保持期間: 1週間
- 構造化: リクエストID付きJSON形式

## セキュリティ

### IAM原則
- 最小権限: 最小限のアクセス許可
- Lambda実行ロール: S3読み取りのみ（画像プロセッサ）
- Lambda実行ロール: S3読み書き（アップロードマネージャー）
- ハードコードされた認証情報なし: IAMロールを使用

### APIセキュリティ
- 認証なし: パブリックAPI（必要に応じて追加）
- レート制限: 使用量プラン
- 入力検証: Lambda関数レベル
- CORS: 本番環境では制限的に設定

## パフォーマンス

### Lambda最適化
- 並列処理: 画像用ThreadPoolExecutor
- メモリ割り当て: プロファイリングに基づく
- コールドスタート: 依存関係を最小化
- バンドルサイズ: 不要なファイルを削除

### フロントエンド最適化
- コード分割: Vite自動
- 遅延ロード: ルートベース
- 画像最適化: アップロード前に圧縮
- CDN: すべての静的アセットにCloudFront

## スケーラビリティ

### オートスケーリング
- Lambda: 自動（同時実行制限まで）
- API Gateway: 自動
- S3: 無制限
- CloudFront: グローバルエッジロケーション

### 制限
- Lambda同時実行: 10（設定可能）
- APIスロットル: 100 req/s（設定可能）
- S3オブジェクトサイズ: 最大5GB
- Lambda /tmp: 512MB
