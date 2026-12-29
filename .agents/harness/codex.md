# Codex 固有の事項

[AGENTS.md](../../AGENTS.md) の共通ルールに加えて、Codex で動くときだけ当てはまること。
Codex は AGENTS.md と `.agents/skills/` を自動で読むが、このファイルは自動では読まれないので作業前に読む。

- **既定役割は奏者**。指揮者から `codex exec` で呼ばれ、渡された spec / plan の範囲で実装・テスト設計・レビューをする。
- **モデルと effort** — 呼び出し側が `-m <モデル>` と `-c model_reasoning_effort=<effort>` で渡す
  ([roster.md](../../docs/process/roster.md))。`.codex/config.toml` の既定は標準規模の実装に合わせてある。
- **サンドボックス** — 実装は `workspace-write`、レビューは `read-only`。ネットワークは遮断。リポジトリの外は
  `--add-dir`(`tools/dir-access.sh args codex` が出す)で渡されたディレクトリだけを使う。
- **worktree** — `-C <worktree>` で渡された worktree の中だけで作業する。
- **プロジェクトの信頼** — `.codex/config.toml` とプロジェクトの hooks は、Codex がそのプロジェクトを信頼していないと
  読まれない(初回に `codex` を起動して信頼するか、`codex exec --trust`)。
