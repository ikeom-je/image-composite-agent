# Antigravity(agy)・Gemini CLI 固有の事項

[AGENTS.md](../../AGENTS.md) の共通ルールに加えて、agy・Gemini CLI で動くときだけ当てはまること。
GEMINI.md はこのファイルへのリンクなので、agy は AGENTS.md とこのファイルの両方を自動で読む
(GEMINI.md の中の `@` による取り込みは agy では展開されないため、リンクにしている)。

- **既定役割は奏者**。調査・バルク生成・マルチモーダル生成・一次レビューを担う。
- **モデル** — モデルIDに effort を含む(`agy models` で一覧)。呼び出し側が `--model` で渡す
  ([roster.md](../../docs/process/roster.md))。
- **モード** — レビュー・調査は `--mode plan`(読み取りだけ。書き込みは承認待ちになり実行されない)。
  `-p` はフラグ列の最後に置く。
- **スキル** — `.agents/skills/` を自動で読む。hooks は `.agents/hooks.json`。
- **Gemini CLI** — `.gemini/settings.json` で AGENTS.md を読むように設定してある(このファイルは自動では読まれないので作業前に読む)。
