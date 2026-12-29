# spec: dot-agent

## Approaches(検討した案)

| 案 | 内容 | 採否 |
|---|---|---|
| A. init.sh 導入 + 固有ルールは別ファイル | dot-agent のファイルは書き換えず、プロジェクト固有の手順を `docs/process/project-*.md` に置く | 不採用。dot-agent の更新には追従しやすいが、同じテーマの文書が2か所に分かれる |
| B. init.sh でコピー + dot-agent のファイルに直接統合 | init.sh で入れたあと、`docs/process/git.md` 等にプロジェクト固有の内容を書き込み、このプロジェクトの文書として育てる | **採用**(人間の決定)。dot-agent のファイル構成とエッセンスをそのまま使い、テーマごとに文書が1つになる |
| C. dot-agent を手でコピー | init.sh を使わずに必要なファイルだけ複製する | 不採用。入口とリンクの同期(link-agents.sh)を手でやり直すことになる |

人間の決定(issue #117 の会話):
- 導入コマンドは `init.sh . --with product --harness claude,codex,agy --base dev`(user-story などの企画系も入れる)
- `~/dot-agent` との更新連携は前提にしない。導入後のファイルはこのプロジェクト用に書き換えてよい
- Kiro・Claude Code ありきにしない(プロジェクト固有のルールは AGENTS.md と docs/ にだけ置く)

## スコープ / 非スコープ

- スコープ: dot-agent 導入、CLAUDE.md・`.claude/steering/`・`.claude/specs/` の移設、参照パスの更新、PR テンプレートと .gitignore の調整
- 非スコープ: アプリのコード・CI/CD の挙動、Google Cloud 対応、`docs/superpowers/plans/*.md`・`history.md` の書き換え

## 要件

1. `~/dot-agent/init.sh . --with product --harness claude,codex,agy --base dev` で導入し、企画系の skill(prfaq・ux-research・user-story・ux-design)と `docs/product/templates/` も入っている
2. AGENTS.md「プロジェクト固有」に、プロダクト概要・技術スタック・ビルド/テスト/正式グリーン判定コマンド・デプロイ・バージョニング・設計原則(7項目)・Nova 限定ルール・ドキュメント更新トリガーへの参照がある
3. CLAUDE.md は `@AGENTS.md` と `@.agents/harness/claude-code.md` の取り込みだけで、プロジェクト固有の内容を持たない
4. `.claude/steering/` の移設先:
   - git.md・testing.md・workflow.md → dot-agent の `docs/process/git.md`・`test.md`・`workflows.md`・`release.md` に統合する(dot-agent と重複する一般論は dot-agent 側の記述を残し、プロジェクト固有の部分を書き足す)
   - product.md・architecture.md・tech.md・structure.md・conventions.md → `docs/design/` へ移動
5. `.claude/specs/<feature>/` → `docs/specs/<feature>/`。tasks.md は「進捗の正は issue」と冒頭に明記し、未完了タスクは必要に応じて issue 化する
6. `.claude/` 配下にはハーネス設定(`settings.json`・skills/agents のリンク)以外を置かない。`.gitignore` を dot-agent の形式に合わせる
7. 参照パスを更新: PR テンプレート、README、`lambda/python/composite_defaults.py`・`frontend/src/stores/compositeDefaults.ts`・`test/e2e/*.spec.ts` のコメント
8. PR テンプレートを dot-agent の検証記録 + ドキュメント更新チェックリストに置き換える
9. 環境変数のテンプレートを dot-agent の規約(`.env.example`)に合わせる。実ファイル `.env.local` はそのまま使う
10. 未コミットだった設計原則7(決定論的レンダリング)の文章を AGENTS.md と `docs/design/product.md`・`architecture.md` に反映する

## 成功基準

- `grep -rn "\.claude/s\(teering\|pecs\)\|\.kiro" --exclude-dir=node_modules .` が `docs/superpowers/`・`history.md` 以外でヒットしない
- 移動後の Markdown リンクがすべて解決する(dot-agent の `tools/check-links.sh` で確認)
- `./tools/link-agents.sh check` が通る
- Lambda unittest・frontend vitest・`npm run build` がグリーン
