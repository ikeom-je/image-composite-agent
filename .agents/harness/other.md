# その他のハーネス(DeepSeek Harness など)の事項

[AGENTS.md](../../AGENTS.md) の共通ルールに加えて、AGENTS.md やスキルを自動で読まないハーネスで動くときのこと。

- **既定役割は奏者**。起動時に「AGENTS.md とこのファイルを読み、次に <エージェント定義のパス> の本文を役割として
  従う」と渡す(呼び出し方の例は [cli-routing](../skills/cli-routing/SKILL.md) の「任意の指揮者で使える汎用経路」)。
- **スキル** — `.agents/skills/<名前>/SKILL.md` を AGENTS.md の参照表から引いて読み、手順に従う。
- **エージェント定義** — `.agents/agents/<名前>.md` の本文を役割の指示として読む(frontmatter の `tools:` は Claude Code 用なので無視する)。
- **新しいハーネスを足すとき** — このファイルをコピーして `.agents/harness/<名前>.md` を作り、モデルの指定方法・
  スキルやプラグインの仕組み・権限を書いて、AGENTS.md の表に1行足す。
