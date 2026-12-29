<!--
PR タイトルは `<type>(<scope>): <内容>` の形式(例: feat(api): baseOpacity を追加し、背景だけを薄くできるようにする)。
リリース PR だけは `release(v<VERSION>): <概要>`。詳細は docs/process/git.md の「このプロジェクトでの運用」。
この PR は作った時点で止め、人間の指示があるまで merge しない(dev への merge は staging への自動デプロイになる)。
-->

Closes #<issue番号>

## 概要

<!-- この変更の目的(Why)を1〜3文で -->

## 検証記録

<!-- 成功の主張ではなく、実行したコマンドと結果を書く(AGENTS.md「原則: 証拠」) -->

- 実行した検証コマンドと結果:
  - [ ] 正式グリーン判定(AGENTS.md「プロジェクト固有」のビルド2つ・テスト2つ)
  - [ ] dev 環境の API テスト(API・Lambda を変えたとき。エージェントは docs/process/test.md「dev 環境での段階的な検証」のコマンドで、Claude 系を呼ぶテストを除く)
  - [ ] dev 環境の E2E テスト(画面を変えたとき。`npm run test:all-e2e`。Chat Agent・Settings の画面は docs/process/test.md の E2E の行)
  - [ ] Chat Agent の API テスト(Agent を変えたとき。Nova 系モデルのみ)
- レビュー往復の記録(レビュアーのモデル・指摘・採否と理由):
- 使ったモデルと effort(docs/process/roster.md):
- knowledge dump:(docs/knowledge/insights.md への追記、または「なし」)
- エスカレーション・未解決事項:(あれば)

## ドキュメント更新確認

<!-- docs/process/git.md の「ドキュメント更新チェックリスト」と一致させる。`<feature>` は docs/specs/ 配下のディレクトリ名 -->

- [ ] **新 API パラメータ** → `docs/specs/<feature>/requirements.md`(Req・AC)+ `docs/specs/<feature>/design.md`(パラメータ表)+ `docs/design/architecture.md`(エンドポイント表)
- [ ] **新 Lambda エンドポイント** → `docs/design/architecture.md`(エンドポイント表)+ `docs/specs/<feature>/requirements.md`(Req)+ `docs/specs/<feature>/design.md`(API 設計)
- [ ] **新環境変数** → `docs/design/tech.md`(環境変数一覧)+ `docs/specs/<feature>/design.md` + `.env.example`(開発者が設定するもの)
- [ ] **新 Lambda 関数** → `docs/design/architecture.md` + `docs/design/structure.md`(依存関係図)+ `docs/specs/<feature>/design.md`
- [ ] **デプロイ手順** → `docs/process/release.md`(このプロジェクトでの運用)+ AGENTS.md「プロジェクト固有」のデプロイ行
- [ ] **新テストコマンド** → `docs/process/test.md`(このプロジェクトでの運用)+ `package.json`
- [ ] **依存パッケージ** → `docs/design/tech.md`(バージョン制約も)
- [ ] **CI/CD ワークフロー** → `docs/process/test.md`(GitHub Actions)+ `docs/process/release.md`(CI/CD パイプライン)
- [ ] **バージョン更新**(リリース時)→ `package.json` + `docs/design/product.md` のみ
- [ ] **モジュール間依存** → `docs/design/structure.md`(Lambda モジュール間の依存関係図)
- [ ] **開発ルール・プロセス** → AGENTS.md「プロジェクト固有」または `docs/process/` の該当ファイル
- [ ] 対応する issue のチェックリストを更新した(進捗の正は issue)
- [ ] 上のどれにも当たらない

## スクリーンショット(UI 変更時)
