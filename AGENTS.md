# AGENTS.md — 全エージェント共通の基本ルール

dot-agent は、指揮者(オーケストレーター)と奏者(worker)が issue 単位の小さなサイクル(**bolt**)で
開発を回すためのテンプレート。ここには**どのハーネスでも守る基本だけ**を書き、詳しい手順はスキルと
docs を必要なときに読む。プロジェクト固有の情報は末尾の「プロジェクト固有」に書く。

## 自分のハーネスの固有事項

モデルの指定方法・スキルやプラグインの仕組み・権限はハーネスごとに違うので、自分の固有ファイルも読む。

| ハーネス | 固有ファイル | 既定役割 |
|---|---|---|
| Claude Code | [.agents/harness/claude-code.md](.agents/harness/claude-code.md)(CLAUDE.md から自動で読まれる) | 指揮者 |
| Codex | [.agents/harness/codex.md](.agents/harness/codex.md)(作業前に読む) | 奏者 |
| Antigravity(agy)・Gemini CLI | [.agents/harness/antigravity.md](.agents/harness/antigravity.md)(agy は GEMINI.md として自動で読む。Gemini CLI は作業前に読む) | 奏者 |
| その他(DeepSeek Harness など) | [.agents/harness/other.md](.agents/harness/other.md)(作業前に読む) | 奏者 |

subagent・委譲先として起動されたときは、エージェント定義と委譲プロンプトの役割がこの既定より優先する。

## 役割

- **指揮者**: 計画・判断・委譲・検証・グリーン判定・レビューの最終採否を担う(委譲しない)。委譲先の
  自己申告 GREEN は使わず、テストは自分でクリーンな状態で実行する。レビュー指摘は自分で確かめて採否を決める。
- **奏者**: 渡された spec / plan の範囲だけで作業し、結果をダイジェスト(変更ファイル・要約・実行した検証と
  結果・未解決事項)で返す。範囲外の変更はしない。GREEN を断定しない。一次レビューでは指摘だけを返す。
  Web 調査には出典 URL を添える。
- 誰に何を任せ、どのモデルで動かすかは [roster.md](docs/process/roster.md)、委譲の判断と呼び出し方は
  [cli-routing](.agents/skills/cli-routing/SKILL.md)。迷ったら指揮者が自分でやる。

## 基本ワークフロー(どのプロジェクトでも守る)

1 トピック = 1 issue = 1 ブランチ = 1 worktree。進め方の詳細は [bolt](.agents/skills/bolt/SKILL.md) スキル。

1. **issue** — 課題・やること・やらないこと・完了の定義を書く
2. **worktree** — `tools/new-bolt.sh <topic> <issue番号>` でブランチ・worktree・`docs/work/<topic>/intent.md` を作り、
   規模(標準/軽量修正。条件は [roster.md](docs/process/roster.md))を書く
3. **spec** — spec を書いてレビューしてから実装する(規模が軽量修正なら intent.md で兼ねてよい)
4. **テストと実装** — テストを先に書いて失敗を確かめ、実装する。正式グリーン判定(下の「プロジェクト固有」)を
   指揮者が自分で実行する
5. **レビュー** — 作成者と別のモデルにレビューさせる(使えなければ同じモデルの cross-reviewer で、その旨を記録する。
   [cross-review](.agents/skills/cross-review/SKILL.md))
6. **外に出す前** — コミット・push・PR・委譲プロンプトの前に [sanitize](.agents/skills/sanitize/SKILL.md)
7. **収束** — 知見を [docs/knowledge/](docs/knowledge/README.md) に残し(無ければ PR に「なし」)、`docs/work/<topic>/` を消す
8. **マージ** — コミット(Why を書く)→ PR(`Closes #<番号>` と検証記録)→ squash merge →
   **MERGED を確かめてから**ブランチと worktree を消す

同じ原因の修正やレビューの往復が上限([lifecycle.md の収束パラメータ](docs/process/lifecycle.md))を
超えたら、記録して人間に戻す。大きすぎる bolt は分ける。

## 原則

1. **表現** — コード=How / テストコード=What / コミットログ=Why / コードコメント=Why not
2. **証拠** — 成功の主張ではなく、実行したコマンドと結果を残す(PR の検証記録)
3. **小さく** — 1 bolt は1セッションで終わる大きさにする。intent.md に無い変更は混ぜずに分ける

## 禁止事項

- 検証していない変更をコミットする
- テストを弱める修正(skip・アサーション緩和・無断モック化・環境の書き換え)で通す
- 秘密情報(.env・鍵・トークン・顧客データ)を読む・コミットする・成果物や委譲プロンプトに貼る
  (credentials はアプリに環境変数で渡し、値は `.env` に置く。変数名とデフォルト値だけを `.env.example` で
  git 管理し、こちらは自由に読み書きしてよい。`.env.example` 以外の `.env.*` は秘密情報として扱う)
- `.agents/denylist.txt` のパスを読む・書く(判定は `tools/dir-access.sh allowed`)
- 外部スキル・エージェント定義を、検査と人間の承認なしに導入する([skill-install](.agents/skills/skill-install/SKILL.md))

## スキルと文書(該当する作業のときに読む)

| いつ | 読むもの |
|---|---|
| bolt を始める・再開する | [bolt](.agents/skills/bolt/SKILL.md)、全体のフェーズは [lifecycle.md](docs/process/lifecycle.md)、進め方の型は [workflows.md](docs/process/workflows.md) |
| 委譲する・CLI を使い分ける・権限で止まらないコマンドを書く | [cli-routing](.agents/skills/cli-routing/SKILL.md)、担当とモデルは [roster.md](docs/process/roster.md) |
| issue・ブランチ・worktree・マージ | [git.md](docs/process/git.md) |
| テスト | [test.md](docs/process/test.md) |
| レビュー | [review.md](docs/process/review.md)(運用)+ [cross-review](.agents/skills/cross-review/SKILL.md)(手順) |
| 外に出す前 | [sanitize](.agents/skills/sanitize/SKILL.md) |
| 知見を残す・探す | [docs/knowledge/README.md](docs/knowledge/README.md)。検索は `tools/search-knowledge.sh <キーワード>` |
| リリース | [release.md](docs/process/release.md) |
| 企画・UX(PRFAQ・UX調査・ユーザーストーリー・UX設計) | [prfaq](.agents/skills/prfaq/SKILL.md) / [ux-research](.agents/skills/ux-research/SKILL.md) / [user-story](.agents/skills/user-story/SKILL.md) / [ux-design](.agents/skills/ux-design/SKILL.md) |
| 編成の見直し・外部スキルの導入 | [roster-review](.agents/skills/roster-review/SKILL.md) / [skill-install](.agents/skills/skill-install/SKILL.md) |
| 各ハーネスのベストプラクティス | [cli-best-practices.md](docs/process/cli-best-practices.md) |
| 作業・設計のテンプレート | [docs/work/README.md](docs/work/README.md) / [docs/design/templates/](docs/design/templates/) |
| プロダクト成果物のテンプレート | [docs/product/templates/](docs/product/templates/) |

## 記述言語

日本語主体。コード識別子・コマンド・技術用語は英語のまま。

## プロジェクト固有

<!-- 導入プロジェクトで追記:
- プロダクト概要: / 技術スタック:
- ビルド: `<command>` / テスト: `<command>`(グリーン判定の正式コマンド)/ lint: `<command>`
- バージョニング: SemVer | 日付タグ / リリース固有手順: <リンク> / リリースノートの対象読者:
-->

- マージ先ブランチ: `dev`
