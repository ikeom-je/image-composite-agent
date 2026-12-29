# 旧 steering(git・testing・workflow)→ 統合先の対応表

| 旧ファイル | 見出し | 統合先 / 扱い |
|---|---|---|
| git.md | ブランチ戦略(main・dev・環境対応) | git.md「ブランチとデプロイ環境の対応」 |
| git.md | 機能・バグ修正ブランチ(`feature/*`・`bugfix/*`) | 廃止 → dot-agent の `bolt/<issue>-<topic>` |
| git.md | ホットフィックスブランチ | git.md「ブランチとデプロイ環境の対応」 |
| git.md | Git Worktree(`.worktrees/`) | 廃止 → dot-agent git.md の `.worktree/` と `tools/new-bolt.sh`。旧 worktree の片付けだけ記載 |
| git.md | コミットメッセージ(形式・タイプ・スコープ・例) | git.md「コミットメッセージと PR タイトル」(Why は dot-agent の規定を採用) |
| git.md | PR タイトル・PR 説明 | git.md「コミットメッセージと PR タイトル」+ PR テンプレート |
| git.md | レビュー基準 | git.md「PR のレビュー観点」 |
| git.md | レビュープロセス(ピアレビュー・指示まで merge しない) | dot-agent review.md + git.md「PR は作った時点で止め、人間の指示があるまで merge しない」 |
| git.md | ドキュメント更新チェックリスト | git.md「ドキュメント更新チェックリスト」(パスを docs/ に更新、「開発ルール」行を追加) |
| git.md | コミットハッシュ参照ルール | git.md「issue・PR でのコミット参照」 |
| git.md | コミットプラクティス(頻度・内容) | dot-agent git.md「コミット規約」を採用 |
| git.md | コミット前チェック・プリコミットチェック | AGENTS.md「正式グリーン判定」+ `.githooks/`(秘密情報検査) |
| git.md | Husky による自動化(任意) | 廃止 → `.githooks/` |
| git.md | ファイル除外(.gitignore) | 削除(`.gitignore` 自体が正) |
| git.md | バージョンタグ付け | release.md「バージョンとリリース手順」 |
| git.md | マージ戦略(squash・release は Merge Commit・hotfix は Rebase) | dot-agent git.md(squash)+ release.md(Merge Commit)+ git.md(hotfix) |
| git.md | ブランチ保護 | git.md「ブランチとデプロイ環境の対応」 |
| git.md | 開発フロー図 | git.md「ブランチとデプロイ環境の対応」 |
| git.md | コンフリクト解決 | 削除(git の一般手順) |
| git.md | ホットフィックス・リバート・強制プッシュ | git.md(hotfix・force push)+ release.md「ロールバック」 |
| testing.md | テストピラミッド・テストタイプ | test.md「テストピラミッド」 |
| testing.md | デプロイ後の検証フロー・ローカル実行手順 | test.md「dev 環境での段階的な検証」(本番スタック名を直接 deploy していた手順を `-Dev` と deploy.sh に修正) |
| testing.md | GitHub Actions | test.md「GitHub Actions」 |
| testing.md | テストコマンド | test.md「テストピラミッド」 |
| testing.md | テスト用環境変数・CHAT_API_URL のフォールバック・取得方法 | test.md「テスト用の環境変数」 |
| testing.md | Chat Agent テストでのセッションID管理・履歴クリーンアップ・ConsistentRead | test.md「Chat Agent のテスト」(待機・リトライは既知の競合に限ると条件を追加。Nova 限定ルールを追加) |
| testing.md | テストの書き方 | test.md「テストの形」 |
| testing.md | テストデータ・期待値画像の管理 | test.md「テストデータ」(再生成の条件を dot-agent の禁止事項に合わせて追加) |
| testing.md | ベストプラクティス | test.md「テストの形」+ dot-agent test.md の原則 |
| workflow.md | 開発ワークフロー(セットアップ・ローカル開発・ローカルテスト) | workflows.md「ローカル開発」+ AGENTS.md「正式グリーン判定」 |
| workflow.md | dev 環境へのデプロイ + e2e・環境別デプロイ | test.md「dev 環境での段階的な検証」+ release.md「環境とデプロイ」 |
| workflow.md | 機能開発ワークフロー(ステップ0〜9)・PR Preview | workflows.md「着手前に確認すること」「機能開発の流れ」+ test.md「GitHub Actions」 |
| workflow.md | バグ修正ワークフロー | workflows.md「バグ修正の流れ」 |
| workflow.md | デプロイ前チェックリスト・デプロイ手順(dev) | release.md「環境とデプロイ」 |
| workflow.md | CI/CD パイプライン | release.md「CI/CD パイプライン」 |
| workflow.md | デプロイ後の確認 | release.md「デプロイ後の確認」 |
| workflow.md | ロールバック手順 | release.md「ロールバック」(リモート名 `github` を `origin` に修正) |
| workflow.md | リリースワークフロー | release.md「バージョンとリリース手順」(GO 前後の分担を dot-agent の規定に合わせて明記) |
| workflow.md | 監視・コールドスタート計測・インシデント対応 | release.md「監視・保守」 |
| workflow.md | コードレビューワークフロー | git.md「PR のレビュー観点」 |
| workflow.md | メンテナンスワークフロー | release.md「監視・保守」 |
