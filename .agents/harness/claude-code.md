# Claude Code 固有の事項

[AGENTS.md](../../AGENTS.md) の共通ルールに加えて、Claude Code で動くときだけ当てはまること。
CLAUDE.md が AGENTS.md とこのファイルを `@` で取り込むので、どちらも自動で読まれる。

- **既定役割は指揮者**。新しいトピックは bolt スキルで始める。
- **スキルとエージェント定義** — 正本は `.agents/skills/` と `.agents/agents/`。Claude Code は `.claude/skills/<名前>` と
  `.claude/agents/<名前>.md` のリンクから読むので、足したら `./tools/link-agents.sh sync` を実行する
  (`.claude/` に実体を置かない)。
- **モデルと effort** — 自分のモデルと effort が [roster.md](../../docs/process/roster.md) と違えば、人間に
  `/model`・`/effort` での変更を頼む(スラッシュコマンドは自分では実行できない)。使用量が尽きたときの切り替えも roster.md。
- **委譲** — Codex には codex-worker subagent(`codex exec`)、agy には antigravity:delegate スキル(レビューは `agy -p` を直接実行してもよい)。呼び出し方は
  [cli-routing](../skills/cli-routing/SKILL.md) の「指揮者が Claude Code のとき」。
- **権限** — `.claude/settings.json` は秘密情報の読み書きだけを確認し、Bash は PreToolUse フック
  `tools/guard-bash.sh` が見る。auto モードを既定にする個人設定の例は cli-routing の「権限で止まらないコマンドの書き方」。
