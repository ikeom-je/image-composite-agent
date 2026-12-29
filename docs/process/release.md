# release.md — リリースの判定と手順

リリースは **bolt 横断の節目**であり、bolt 内のフェーズではない。複数の bolt が AGENTS.md の
「プロジェクト固有」で指定したマージ先ブランチに merge された状態を、
外(利用者・顧客・チーム)に出せる形に束ねて印を付ける行為。
プロジェクト種別ごとの固有手順(デプロイコマンド、ストア申請等)はここには書かず、
[AGENTS.md](../../AGENTS.md) の「プロジェクト固有」欄に記入する。

## リリース判定チェックリスト(GO の前提)

- [ ] 対象範囲の bolt がすべて収束している(各 PR に検証記録があり、
      未解決指摘・エスカレーション中の issue が無い)
- [ ] 正式グリーン判定(AGENTS.md プロジェクト固有欄のテストコマンド)を
      オーケストレーターがクリーンなマージ先ブランチ上で実行してグリーン
- [ ] リリースノートが書けている(下記)
- [ ] ロールバック手順が書けている(下記)
- [ ] **GO 判断は `escalation_to`(人間)が行う**。エージェントの仕事はチェックリストを
      揃えて提示するまで。**GO 前にタグ付け・デプロイ・公開を行わない**。
      GO 後の実行作業(タグ付け・デプロイ)は、人間の指示があればエージェントが行ってよい
      (判断は委譲不可、作業は委譲可)

## バージョニングとタグ

- 既定は Semantic Versioning(`vMAJOR.MINOR.PATCH`)。バージョン番号の解釈が
  なじまないプロジェクト(ドキュメント・社内ツール等)は日付タグ(`release-YYYY-MM-DD`)
  でよい。どちらを使うかは AGENTS.md プロジェクト固有欄に1行書く。
- タグは人間の GO 後に、人間(または指示を受けたエージェント)がマージ先ブランチの merge コミットに
  付ける(`git tag -a <tag> -m "<要約>"`)。

## リリースノートの作り方

- 前回リリースタグ以降のコミットログから作る: `git log <前回タグ>..HEAD --oneline`
  (前回タグが無い初回リリースは全履歴 `git log --oneline` を対象とする)
- コミットログには Why が書かれている(表現の原則・[git.md](git.md))ので、
  **Why を利用者の言葉に翻訳して束ねる**。「何を変えたか」の列挙ではなく
  「利用者にとって何が良くなるか・何に注意が必要か」で書く。
- 構成: ハイライト(1〜3個)/ 変更点 / 非互換・移行が必要な点 / 既知の問題。
- 対象読者(エンドユーザー/開発者/社内)に合わせた文体はプロジェクト固有欄の記載に従う。

## ロールバック方針

- リリース前に「戻し方」を1〜3行で書けること自体を GO の条件にする(上記チェックリスト)。
  書けないリリースは設計に問題がある。
- 既定の戻し方: 直前タグへの再デプロイ(サービス)/ 前バージョンの再公開(配布物)/
  revert コミット(ドキュメント・ライブラリ)。データマイグレーションを含む場合は、
  戻せない変更(不可逆)を リリースノートの非互換欄に明示する。

## リリース bolt

リリース作業自体も小さな bolt として回してよい(`bolt/<issue番号>-release-<tag>`)。
その場合の成果物は release-notes と検証記録(チェックリストの結果)であり、
上流フェーズは省略(intent に1行)。リリース後の不具合対応は新しい bolt として起票する。

## このプロジェクトでの運用

image-composite-agent のデプロイ・リリース・監視の手順。GO 判断が人間にあること、GO 前にタグ付け・
デプロイ・公開をしないことは上の規定どおり。

### 環境とデプロイ

単一の AWS アカウントに3環境をスタック名のサフィックスで分ける(詳細は
[docs/design/architecture.md](../design/architecture.md) の「環境戦略」)。

| 環境 | サフィックス | デプロイ |
|---|---|---|
| dev | `-Dev` | 手動: `ENVIRONMENT=dev ./scripts/deploy.sh [all\|backend\|frontend]`(`.env.local` は deploy.sh が読む) |
| staging | `-Staging` | `dev` への push で CI/CD が自動 |
| production | なし | `main` への push で CI/CD が自動 |

デプロイ前に確かめること: 正式グリーン判定が通る / `npm run synth` が通り `npm run diff` を確認した /
ドキュメントを更新した / リリースならバージョンを更新した / 破壊的変更を文書にした。

### CI/CD パイプライン(staging・production)

`.github/workflows/deploy.yml` が push で自動で動く(手動の `gh workflow run` は通常いらない)。

| push 先 | 環境 | スタックサフィックス | E2E |
|---|---|---|---|
| `dev` | staging | `-Staging` | api スイートを自動実行 |
| `main` | production | なし | api スイートを自動実行 |

ジョブの順序: `resolve-env`(ブランチから環境を決める)→ `ci-check`(`ci.yml`)→ `deploy-backend` →
`deploy-frontend`(`config.json` 生成 → ビルド → デプロイ → Lambda の `CLOUDFRONT_DOMAIN` を更新)→ `e2e-test`。
`workflow_dispatch` で環境(staging/production)と対象(all/backend/frontend)を選んで再デプロイできる。

### デプロイ後の確認

1. GitHub Actions の結果: `gh run list --workflow deploy.yml --limit 3`(失敗時は `gh run view <run-id> --log-failed`)
2. スタックの状態が `UPDATE_COMPLETE` か `CREATE_COMPLETE`:
   `aws cloudformation describe-stacks --stack-name ImageProcessorApiStack<サフィックス> --query "Stacks[0].StackStatus" --output text`
   (`FrontendStack<サフィックス>` も同様)
3. スモークテスト(期待値 HTTP 200):
   ```bash
   API_URL=$(aws cloudformation describe-stacks --stack-name ImageProcessorApiStack<サフィックス> \
     --query "Stacks[0].Outputs[?OutputKey=='ApiUrl'].OutputValue" --output text)
   curl -sS -o /dev/null -w "HTTP %{http_code}\n" "${API_URL}images/composite?image1=test&image2=transparent&format=png"
   ```
4. フロントエンド: CloudFront の URL で画面とヘッダーのバージョン表記、`config.json` の `version`・`buildHash` が新しいこと
5. CloudFront の無効化は `index.html` などを即時に反映したいときだけ(`config.json` は TTL が短い)
6. デプロイ後 5〜10分、Lambda のエラー率とレイテンシを見る(`/aws/lambda/ImageProcessor*`・`/aws/lambda/AgentFunction*`)

### ロールバック

第一選択は `git revert` による再デプロイ(履歴が残る)。戻したあとは必ず「デプロイ後の確認」をやり直す。

```bash
# 1(推奨): main で revert して push → deploy.yml が production に再デプロイ
git checkout main && git pull origin main
git revert <commit-hash>          # merge コミットなら -m 1
git push origin main

# 2(CI/CD が壊れているときだけ): 前のリリースタグから手動デプロイ
git checkout <前のタグ>           # 例: v3.1.1
ENVIRONMENT=production ./scripts/deploy.sh

# 3(直前のデプロイの取り消しだけ): CloudFormation のロールバック
aws cloudformation rollback-stack --stack-name ImageProcessorApiStack<サフィックス>
```

### バージョンとリリース手順

- SemVer(MAJOR: 破壊的変更 / MINOR: 後方互換の機能追加 / PATCH: バグ修正)。バージョンは `package.json` と
  [docs/design/product.md](../design/product.md) にだけ書く。
- タグ: `v<VERSION>`(本番)・`v<VERSION>-rc.<n>`(リリース候補)・`v<VERSION>-beta.<n>`(ベータ)。
- リリースブランチ: `release/v<VERSION>` を `dev`(staging で検証済み)から切り、`main` へ **Merge Commit** で入れる(squash しない)。

手順(1〜3 はエージェントが準備してよい。4 以降は人間の GO の後に行う):

1. staging の E2E が合格し、CloudWatch にエラーが無いことを確かめる
2. バージョン更新(必要なら `dev` 上の PR で): `package.json` の `version` と `docs/design/product.md` の「バージョン」
3. release PR を作る:
   ```bash
   git checkout dev && git pull origin dev
   git checkout -b release/v<VERSION> && git push -u origin release/v<VERSION>
   gh pr create --base main --head release/v<VERSION> --title "release(v<VERSION>): <概要>" --body "<リリースノート>"
   ```
   本文は上の「リリースノートの作り方」に従い、関連 PR 番号と検証状況を書く
4. 人間の GO で Merge Commit により merge する(main への push で production デプロイと E2E が動く)
5. 「デプロイ後の確認」を行う
6. タグを付けて push する: `git checkout main && git pull origin main && git tag -a v<VERSION> -m "Release v<VERSION>" && git push origin v<VERSION>`
7. GitHub Release を作る: `gh release create v<VERSION> --title "v<VERSION>" --notes "<リリースノート>"`
8. `main` を `dev` に取り込む(release PR の merge コミットで履歴をそろえる):
   `git checkout dev && git pull origin dev && git merge origin/main && git push origin dev`

### 監視・保守

- **日次**: CloudWatch ダッシュボード(エラー率・Lambda 実行時間・API レイテンシ)、Cost Explorer
- **週次**: テストカバレッジ、パフォーマンス、利用者のフィードバック、技術的負債、依存関係の更新、
  セキュリティアドバイザリ、古いブランチと worktree の片付け
- **月次**: ドキュメントの見直し、コストの傾向、パフォーマンス最適化
- **四半期**: 主要な依存の更新、アーキテクチャレビュー、セキュリティ監査、障害復旧テスト
- **インシデント**: 検知(CloudWatch アラーム)→ 評価(ログ・メトリクス)→ 緩和(ロールバックかホットフィックス)→
  解決 → 記録(知見は [docs/knowledge/](../knowledge/README.md) に残す)

#### Lambda のコールドスタート計測

フォントや大きなライブラリを Lambda に同梱するときは、コールドスタートへの影響を CloudWatch Logs Insights で測る。

```bash
FUNC_NAME=$(aws cloudformation list-stack-resources --stack-name ImageProcessorApiStack<サフィックス> \
  --query "StackResourceSummaries[?ResourceType=='AWS::Lambda::Function' && contains(LogicalResourceId, 'ImageProcessor')].PhysicalResourceId" \
  --output text)
aws logs start-query --log-group-name "/aws/lambda/${FUNC_NAME}" \
  --start-time $(($(date +%s) - 3600)) --end-time $(date +%s) \
  --query-string 'fields @timestamp, @initDuration, @duration | filter @type = "REPORT" | stats avg(@initDuration), max(@initDuration), avg(@duration), count() by bin(5m)'
```

- `@initDuration` はコールドスタートのときだけ記録される
- 機能の有無で比べるときは、リクエストパラメータで絞った2つのクエリを並べる
- 500ms を超えて増えたら最適化を検討する(Layer 化・サブセット化・provisioned concurrency)
