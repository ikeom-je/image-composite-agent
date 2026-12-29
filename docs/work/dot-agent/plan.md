# dot-agent 導入 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** dot-agent を導入し、Kiro・Claude Code に依存していたプロジェクト固有ルールを AGENTS.md と `docs/` に移す。

**Architecture:** `~/dot-agent/init.sh` で dot-agent のファイル一式(企画系を含む)をコピーし、以後はこのプロジェクトの文書として書き換える。プロジェクト固有の内容は dot-agent と同じファイル構成の中に統合する: AGENTS.md「プロジェクト固有」、`docs/process/{git,test,workflows,release}.md`、`docs/design/`、`docs/specs/`。CLAUDE.md・GEMINI.md は入口だけにする。

**Tech Stack:** bash(init.sh・link-agents.sh)、git mv、Markdown

**Spec:** [spec.md](spec.md)(issue #117)

## Global Constraints

- 導入コマンドは `~/dot-agent/init.sh . --with product --harness claude,codex,agy --base dev`(worktree のルートで実行)
- `~/dot-agent` との更新連携は前提にしない。dot-agent から入れたファイルも書き換えてよいが、dot-agent の規定(bolt・収束条件・禁止事項)を弱める書き換えはしない
- ファイル構成は dot-agent に合わせる。`project-*.md` のような別系統のファイルは作らない
- 移動は `git mv` で行い、履歴を追えるようにする
- アプリのコード(`lambda/`・`lib/`・`frontend/src/`・`test/`)はコメント内のパス以外を変えない。`.github/workflows/` は変えない
- `docs/superpowers/plans/*.md`・`history.md` は書き換えない
- コミットメッセージは日本語の conventional commits で Why を書く。コミット前に `./tools/scan-sensitive.sh scan --staged`

## Review Focus

1. 移動で相対リンクの深さが変わる(`.claude/specs/x/` → `docs/specs/x/`、`.claude/steering/` → `docs/design/`)→ Task 5 の check-links で全件確認
2. `.gitignore` の書き換えで、追跡中のファイルが無視されたり、秘密情報が追跡対象になったりする → Task 4 で `git check-ignore` を確認
3. steering のプロセス系を統合するときに、プロジェクト固有のルールを「一般論」と誤認して落とす、または dot-agent の規定と矛盾する記述を持ち込む(例: worktree 置き場 `.worktrees/` と `.worktree/`、ブランチ名 `feature/*` と `bolt/*`)→ Task 3 で元の見出しごとに統合先を対応表で確認し、矛盾は dot-agent 側の規定に寄せる
4. `.claude/settings.json` の guard-bash フックが、既存のデプロイ・テストスクリプト(`aws`・`curl -d`)を毎回確認で止める → Task 1 で `tools/guard-bash.sh` の判定を代表コマンドで試す
5. 進捗管理が tasks.md と issue に二重化する → Task 2 で tasks.md 冒頭に「進捗の正は issue」と明記

---

### Task 1: dot-agent を導入する

**Files:**
- Create: `AGENTS.md`・`.agents/`(企画系 skill と ux-researcher を含む)・`docs/process/`・`docs/product/templates/`・`docs/knowledge/`・`docs/work/README.md`・`docs/design/templates/`・`tools/`・`.githooks/`・`.claude/settings.json`・`.codex/`・`.gemini/`・`.env.example`(init.sh が作る)
- Modify: `.gitignore`(init.sh が追記)

- [ ] **Step 1:** `~/dot-agent/init.sh . --with product --harness claude,codex,agy --base dev` を実行する。終了コード 0 か 2(競合)を確認する。2 なら出力の「競合したパス」を記録し、`*.dot-agent.new` は Task 4 で取り込む
- [ ] **Step 2:** `jq .modules,.harness,.base .agents/dot-agent.json` が `["product"]`・`["claude","codex","agy"]`・`"dev"` を返し、`.agents/skills/user-story/SKILL.md` があることを確認する
- [ ] **Step 3:** `./tools/link-agents.sh check` が成功することを確認する(失敗なら `./tools/link-agents.sh sync`)
- [ ] **Step 4:** `echo '{"tool_input":{"command":"npm run test:lambda"}}' | ./tools/guard-bash.sh` などで、`npm run`・`aws cloudformation describe-stacks`・`./scripts/deploy.sh` が止められないことを確認する(Review Focus 4)
- [ ] **Step 5:** `git config core.hooksPath .githooks` を実行する(既存の `.git/hooks` に有効な hook は無いことを確認済み)
- [ ] **Step 6:** コミット `chore: dot-agent を導入し、全エージェントが同じ運用ルールで動けるようにする`

### Task 2: 仕様書と設計文書を移す

**Files:**
- Move: `.claude/specs/<feature>/*` → `docs/specs/<feature>/*`(image-composition・strands-agent・custom-rules-prompt)
- Move: `.claude/steering/{product,architecture,tech,structure,conventions}.md` → `docs/design/`
- Modify: 移動したファイルの冒頭 front matter(`inclusion: auto`)を削除。相互参照パスを更新

- [ ] **Step 1:** `git mv` で移動する
- [ ] **Step 2:** Kiro の front matter(`---\ninclusion: auto\n---`)を全ファイルから削除する
- [ ] **Step 3:** 各 `tasks.md` の冒頭に「進捗の正は GitHub issue。このファイルは要件とタスクの対応表として残す」と1行足す(Review Focus 5)
- [ ] **Step 4:** 未コミットだった設計原則7の文章を `docs/design/product.md`(「プロダクトの立ち位置(生成AIとの違い)」節)と `docs/design/architecture.md`(「設計思想: 決定論的レンダリングパイプライン」節)に入れる
- [ ] **Step 5:** `grep -rn "steering/\|\.claude/specs\|\.kiro" docs/specs docs/design` がゼロ件になるまで参照を直す
- [ ] **Step 6:** コミット `docs: 仕様書と設計文書を docs/ に移し、特定ハーネスに依存しない場所に置く`

### Task 3: プロセス系を dot-agent の文書に統合する

**Files:**
- Modify: `docs/process/git.md` ← 旧 git.md から: ブランチと環境の対応(dev→staging・main→production)・release/hotfix ブランチ・コミット形式(日本語・`<type>(<scope>)`)・ドキュメント更新チェックリスト(変更種別→更新先。パスは `docs/specs/`・`docs/design/` に置き換え)・コミットハッシュ参照・バージョンタグ
- Modify: `docs/process/test.md` ← 旧 testing.md から: テストピラミッド・テストコマンド・テスト用環境変数・Chat セッションID管理・テストデータと期待値画像・dev デプロイ後の E2E 検証フロー
- Modify: `docs/process/workflows.md` ← 旧 workflow.md の機能開発・バグ修正の流れを、bolt の手順(issue→worktree→spec→テスト→レビュー→収束)に合わせて書き直した節
- Modify: `docs/process/release.md` ← 旧 workflow.md から: ローカル開発・dev デプロイ・CI/CD(staging・production)・デプロイ後確認・ロールバック・リリース手順・監視・コールドスタート計測
- Delete: `.claude/steering/{git,testing,workflow}.md`

- [ ] **Step 1:** 元3ファイルの見出しごとに「統合先ファイルと節」か「dot-agent の <doc> と重複のため dot-agent 側の記述を採用」を割り当てた対応表を作る(PR 本文に載せる。Review Focus 3)。dot-agent 側を採用する例: worktree 手順・コミット頻度・PR レビュープロセス・squash マージ・コンフリクト解決
- [ ] **Step 2:** 対応表どおりに4ファイルへ書き込む。プロジェクト固有の内容は各ファイルの末尾に「## このプロジェクトでの運用」節としてまとめ、dot-agent 本来の記述と区別できるようにする。旧ルールのうち dot-agent と矛盾するもの(ブランチ名 `feature/*`、worktree 置き場 `.worktrees/`)は dot-agent 側に寄せる
- [ ] **Step 3:** `git rm` で元3ファイルを消し、`.claude/steering/` が空になったことを確認する
- [ ] **Step 4:** コミット `docs: プロセス文書を dot-agent の構成に統合し、テーマごとに1つの文書で読めるようにする`

### Task 4: AGENTS.md・入口・設定を整える

**Files:**
- Modify: `AGENTS.md`(「プロジェクト固有」節のみ)
- Modify: `CLAUDE.md`(入口だけにする)、`GEMINI.md`(link-agents.sh の形式)
- Modify: `.gitignore`、`.github/pull_request_template.md`
- Move: `.env.local.example` → `.env.example` に統合(dot-agent が作った `.env.example` とマージ)

- [ ] **Step 1:** AGENTS.md「プロジェクト固有」に書く(現 CLAUDE.md から): プロダクト概要1行 / 技術スタック / ビルド `npm run build` / テスト `PYTHONPATH=lambda/python python -m unittest discover -s test/lambda` と `cd frontend && npx vitest run` / 正式グリーン判定(前記2つ + `npm run build` + `cd frontend && npm run build`)/ デプロイ `source .env.local && ENVIRONMENT=dev ./scripts/deploy.sh`(staging・production は CI/CD)/ バージョニング SemVer(`package.json` と `docs/design/product.md` のみに書く)/ 設計原則7項目 / `/chat` 検証は Nova 系のみ(`us.anthropic.claude-*` 禁止)/ 文書の場所(`docs/specs/`・`docs/design/`・`docs/process/`)/ ドキュメント更新トリガーは `docs/process/git.md` を参照
- [ ] **Step 2:** CLAUDE.md を `@AGENTS.md` と `@.agents/harness/claude-code.md` の2行にする(`CLAUDE.md.dot-agent.new` があればその内容で置き換えて `.new` を消す)
- [ ] **Step 3:** `.gitignore` の `.claude/*`・`!.claude/specs/`・`!.claude/steering/` を消し、dot-agent の行(`.claude/settings.local.json` など)に任せる。`.worktrees/` は既存 worktree のために残し、`.worktree/` を足す
- [ ] **Step 4:** `.env.local.example` の変数を `.env.example` に移して `git rm .env.local.example`。`grep -rn "env.local.example"` で参照を直す
- [ ] **Step 5:** `git check-ignore -v .claude/settings.json .claude/skills .env.example` が何も返さず、`git check-ignore .env.local .claude/settings.local.json` が両方返すことを確認する(Review Focus 2)
- [ ] **Step 6:** PR テンプレートを dot-agent の検証記録(`docs/work/README.md` の「検証記録」)+ `docs/process/git.md` のドキュメント更新チェックリストへのリンクに置き換える
- [ ] **Step 7:** `./tools/link-agents.sh check` を再実行して成功を確認する
- [ ] **Step 8:** コミット `chore: プロジェクト固有のルールを AGENTS.md に集め、どのハーネスからも同じ内容を読めるようにする`

### Task 5: 残りの参照を直して全体を検証する

**Files:**
- Modify: `README.md`、`lambda/python/composite_defaults.py`、`frontend/src/stores/compositeDefaults.ts`、`test/e2e/chat-agent.api.spec.ts`、`test/e2e/chat-agent.spec.ts`、`test/e2e/rules.api.spec.ts`(コメント内のパスのみ)

- [ ] **Step 1:** `grep -rn "\.claude/s\(teering\|pecs\)\|\.kiro\|steering/" --exclude-dir={node_modules,.git,.worktrees,.worktree} . | grep -v "^./docs/superpowers/\|^./history.md"` がゼロ件になるまで直す
- [ ] **Step 2:** `~/dot-agent/tools/check-links.sh` を worktree のルートで実行し、リンク切れゼロを確認する(実行方法は `~/dot-agent/tools/check-links.sh` の usage に従う)
- [ ] **Step 3:** 正式グリーン判定を実行する: `PYTHONPATH=lambda/python python -m unittest discover -s test/lambda`、`npm ci && npm run build`、`cd frontend && npm ci && npx vitest run && npm run build`。すべて成功
- [ ] **Step 4:** `./tools/scan-sensitive.sh scan --diff origin/dev` が検出ゼロ(または判定済み)
- [ ] **Step 5:** コミット `docs: 移設先に参照を合わせ、古いパスを辿って迷わないようにする`

### Task 6: 収束

- [ ] **Step 1:** cross-review スキルでブランチ全体を別モデル(Codex・agy)にレビューさせ、採否を記録する
- [ ] **Step 2:** knowledge dump(`docs/knowledge/insights.md` に追記、無ければ PR に「なし」)
- [ ] **Step 3:** `docs/work/dot-agent/` を削除してコミットし、push して PR(`Closes #117`・検証記録・Task 3 の対応表)を dev 向けに作る
