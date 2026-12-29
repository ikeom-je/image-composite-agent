---
name: cli-routing
description: タスクを Claude Code / Codex / Antigravity のどれで実行するか判断するとき、または subagent への委譲を検討するときに使う。委譲の損益分岐と委譲時の必須手順を定める。
---

# cli-routing — エージェントCLIの使い分け

指揮者(既定: Claude Code。編成表で特定)がルーティングを判断し、それ以外が奏者。
委譲は目的ではなくコスト・品質の最適化手段。**迷ったら指揮者が自分でやる。**

## 役割の責務(全CLI共通)

- **指揮者**: bolt の進行(bolt スキル)/ 委譲判断(このスキル)/ グリーン判定を自ら実行 /
  レビューの採否判断 / `escalation_to` への報告。
- **奏者**: 渡された書面(spec / plan / エージェント定義)の範囲でのみ作業。結果は
  ダイジェスト(変更ファイル一覧・要約・実行した検証と結果・未解決事項)で返す。
  自己検証は参考情報であり、GREEN の断定報告をしない。

## スキル・エージェント定義の互換性(全CLI共通)

正本は CLI に依存しない `.agents/` に置く(`.agents/skills/*/SKILL.md` と `.agents/agents/*.md`)。

| CLI | スキルの見つけ方 |
|---|---|
| Claude Code | `.claude/skills/<name>` と `.claude/agents/<name>.md` の相対シンボリックリンク経由で自動発見 |
| Codex / Antigravity | `.agents/skills/` をネイティブに自動発見 |
| DeepSeek Harness など自動発見しない CLI | AGENTS.md の参照表からパスを引き、ファイルを読んで従う([other.md](../../harness/other.md)) |

スキル・エージェント定義を足したら、`.agents/` に置いてから `./tools/link-agents.sh sync` で Claude Code 用のリンクを作る
(`.claude/` に実体を置かない。他の CLI から見えなくなり、`link-agents.sh check` が失敗する)。
正本の先頭には frontmatter を書く。`name` はディレクトリ名(エージェント定義は `.md` を除いたファイル名)と同じにし、
`description` にはいつ使うかを書く(CLI はこの2つでスキルを選ぶ。`link-agents.sh check` は name の一致と、description が
空でないことだけを検査する)。
シンボリックリンクを作れない環境(Windows で git の `core.symlinks` が無効など)では、開発者モードを有効にして
`git config --global core.symlinks true` にしてから clone し直す。それができなければ、Claude Code にもスキルを AGENTS.md の
参照表から読ませる(`.claude/` にコピーを置くと正本とずれる)。

- **スキル**: 自動発見する CLI はそのまま使う。しない CLI は上の表のとおりファイルを読んで従う。
- **エージェント定義**: frontmatter の `tools:`(Claude Code 固有)は無視し、
  本文を役割指示として対象CLIに渡す(手段は下の「呼び出し方」)。

## 担当の決め方

1. タスクの**能力領域**を特定する(実装/バルク/調査/マルチモーダル生成/比較チェック・computer use/レビュー…)。
2. [roster.md のエージェント編成表](../../../docs/process/roster.md) でその領域の「担当」を引く
   (担当の定義はあの表が唯一。ここには書かない)。
3. 下の損益分岐を超えるときだけ委譲する。超えないなら領域に関わらず自分でやる。
4. 委譲するときは、intent.md の規模(標準/軽量修正)と役割から
   [roster.md のモデル割り当て](../../../docs/process/roster.md) のモデルと effort を引く。

## 委譲の損益分岐

委譲には「仕様の書面化+往復+検証」の固定コストがかかる。以下は**委譲しない**:

- 極小タスク(一行修正・typo・リネーム)— 指示を書くより自分で直す方が安い。
  規模が**軽量修正**のタスク(条件は roster.md「モデル割り当て」)は、intent.md の
  修正内容と完了条件を書面として軽量修正列のモデルに委譲する(spec/plan との兼用は
  [lifecycle.md](../../../docs/process/lifecycle.md) の省略ルール)
- 判断が重いタスク(要件の解釈、設計のトレードオフ、レビューの採否)— 指揮者の仕事
- 自己完結していないタスク(会話の文脈を大量に引き継がないと説明できないもの)

逆に、仕様が明確で反復的・大量なら、細切れに委譲せず**1回の大きな委譲にまとめる**。

## 委譲時の必須3点

1. **仕様を書面で渡す** — 会話履歴の貼り付けではなく、`spec.md` / `plan.md` へのパスと完了条件を渡す。
   リポジトリを直接読ませる(Antigravity なら `--dir` で AGENTS.md を読ませる)。
2. **ダイジェストで受ける** — 生の出力全文をコンテキストに戻さない。変更ファイル一覧+要約を受け、
   確認は diff に対して行う。
3. **検証は指揮者が行う** — subagent の自己申告 GREEN を信じない。
   [docs/process/test.md](../../../docs/process/test.md) に従い、クリーン状態で自分で実行して判定する。

委譲プロンプトに書面以外の本文(ログ・データの抜粋など)を含めるときは、ファイルに書いて
`./tools/scan-sensitive.sh scan <ファイル>` を通してから渡す([sanitize](../sanitize/SKILL.md))。

## 委譲失敗時のフォールバック

委譲先の失敗(空応答・エラー・タイムアウト)への対処:

- 試行は**ひとつの委譲先につき合計 `max_delegation_retries` 回まで**
  (次点モデルへの切り替え・プロンプト言い換えによる再試行も1回と数える)。
- 上限に達したらその委譲先を諦め、**編成表([roster.md](../../../docs/process/roster.md))の「代替」列を左から順に**試す。
  代替経路も同じ上限で数える(失敗し続ける委譲先へのリトライ連打をしない)。
- **同一委譲先内でも、モデルが非対応・エラー(例: 「要アップグレード」400エラー)なら
  [roster.md のモデル割り当て](../../../docs/process/roster.md) の次点を明示指定して再試行する**
  (これも1回と数える。「呼び出し方」のモデル指定例を参照)。
- 最後の代替まで失敗したら、bolt の該当タスクを中断して `escalation_to` に報告する。

フォールバックしたこと・理由は PR 本文に1行残す。

## 編成の変更手順(モデルの強み・得意領域が変わったとき)

適用対象は**運用開始後の担当差し替え・領域追加**(テンプレート導入時の初期記入は対象外。
初期記入は README の導入手順に従い編成表を直接編集してよい)。

1. [roster.md](../../../docs/process/roster.md) のエージェント編成表の「担当」「代替」列を書き換える(領域の行が無ければ追加)。
2. 下の「呼び出し方」対応に、新担当への呼び出し手段があるか確認する。無ければ
   subagent 定義(`.agents/agents/`。足したら `./tools/link-agents.sh sync`)や利用プラグインを追加・調整する。
3. 変更理由(どのモデルのどの強みを根拠にしたか)を ADR
   ([docs/design/templates/adr.md](../../../docs/design/templates/adr.md))として1枚残す。
4. 変更自体を bolt として回し、次の実案件1件で新担当の品質を検証してから恒久化する。

## 呼び出し方(エージェント→手段の対応)

委譲は常に**ファイルベース**(spec/plan/エージェント定義のパス+完了条件を渡し、
ダイジェストで受ける)。これはどの指揮者でも同じ。手段だけが環境で変わる:

### 指揮者が Claude Code のとき(最適経路)

呼び出しには [roster.md のモデル割り当て](../../../docs/process/roster.md) から、規模×役割のモデルと
effort を明示指定する(未指定だと環境のデフォルトモデルが動き、非対応エラーになることがある)。
effort の指定先: Claude は `/effort`(ユーザーが決める)、Codex は `model_reasoning_effort`、
Antigravity はモデルID(`gemini-4-neon-high` のように effort を含む。`--effort` と併用すると
エラーになる)。codex-worker subagent にはプロンプトでモデルと effort を渡し、subagent が下の `codex exec` に
書き写す。Bash から直接呼ぶ場合の例:

```bash
# Codex: 標準入力を閉じる(</dev/null)。閉じないとバックグラウンド実行で入力待ちのまま止まる
# -c の値は TOML として読めなければ文字列として扱われるので、effort に引用符は要らない
codex exec -s workspace-write -m gpt-6.2-sol -c model_reasoning_effort=high "<指示>" </dev/null
codex exec -s read-only -m gpt-6.2-sol -c model_reasoning_effort=medium "<レビュー依頼>" </dev/null
# 画面・画像・スライドの比較チェックは terra(画像は -i で渡す)
# -i は可変長で後ろの引数をすべて画像として読むため、プロンプトは -i より前に置く
codex exec -s read-only -m gpt-6.1-terra -c model_reasoning_effort=high "<比較の観点>" -i "before.png" -i "after.png" </dev/null
# Antigravity: 使えるモデルIDは agy models で確かめる
# レビューは --mode plan(読み取りはでき、書き込みは承認待ちで実行されない)
# -p はフラグ列の最後に置く(前に置くと次のフラグをプロンプトとして読む)
agy --mode plan --model gemini-4-hydrogen-high -p "<レビュー依頼>" </dev/null
```

#### 権限で止まらないコマンドの書き方

承認待ち・権限エラーで作業が止まらないよう、Claude Code から呼ぶコマンドは次の形にする。
権限は **credentials・PII の読み込みと、外部送信・push の可能性があるときだけ確認し、それ以外は
自動実行**にする(`.claude/settings.json`)。調査→要件→クラウドへのデプロイ→検証を
一気に進め、後から人間が確認する運用のため、デプロイ・削除・`sudo` も止めない。
Bash 全般・どこでもの読み取り・リポジトリとホーム配下と /tmp への書き込みは allow。確認は、
秘密情報(`.env`・`.env.local`・`.env.production` などの代表的な `.env.*`・鍵・credentials・`~/.ssh` 等)の読み書きを権限ルールの ask で、Bash の秘密情報・push・PR の
マージ・データ送信(`cat .env`・`git -C <dir> push`・`curl -d`・`scp host:` など)を PreToolUse フック
[tools/guard-bash.sh](../../../tools/guard-bash.sh) で拾う。確認が出たらそれは critical な操作なので、
人間の承認を待つ。

Codex と Antigravity の PreToolUse フックは同じガードを呼び、奏者の秘密情報へのアクセス・push・
PR マージ・外部送信を拒否する。Codex のプロジェクトフックは初回と `hooks.json` の更新後に信頼の承認が必要。
対象は Claude Code の Bash、Codex の Bash、Antigravity の run_command によるシェル実行。
MCP と専用のファイルツールは対象外。Claude Code のファイルツールでは権限ルールの ask が秘密情報を保護する。
ヒアドキュメントの本文は、`cat > <ファイル> <<'EOF'`・`tee <ファイル> <<'EOF'` のように引用した区切り語でファイルに
書く形のときだけ判定から外す(本文に `.env` などの語を書いても止まらない)。本文を実行する形(`bash <<'EOF'`・パイプ)は外さない。
`scp`・`rsync` はリモートの指定があれば取得も止める。
このガードは文字列による判定で、うっかりの事故を止める安全策であり、意図的な回避までは防げない(守りの本体は
サンドボックス・権限ルール・auto モードの分類器)。止まりすぎるときは例外を広げるより、コマンドの書き方を変える。

コミットと push の内容も [Git hook](../../../docs/process/git.md#git-hook-の有効化) で検査できる。
pre-commit を省略する `git commit --no-verify` の使用は人間が判断する。

**auto モードを既定にする(推奨)** — Claude Code の auto モードは、分類器が操作ごとに判断し、作業中の
リポジトリへの push や依頼どおりの PR は確認なしで通す。秘密情報を含む push・別リポジトリへの PR・データの
持ち出しは既定で止める対象だが、判断は分類器によるもので確実ではない(`autoMode` で信頼範囲を広げるほど通りやすくなる)。
コミット・push する内容の秘密情報は [sanitize](../sanitize/SKILL.md) の検査でも止める。ask ルールとフックの ask は分類器より優先されて毎回確認になるため、フックは auto モードでは
秘密情報だけを見る。個人のユーザー設定(`~/.claude/settings.json`。`defaultMode: auto` と `autoMode` は
プロジェクト設定では効かない)の例:

```json
{
  "permissions": { "defaultMode": "auto" },
  "autoMode": {
    "environment": ["$defaults", "Source control: github.com/<組織> and every repository under it"],
    "allow": ["$defaults", "Pushing bolt/* branches and merging pull requests in github.com/<組織> after the green check is routine"]
  }
}
```

個人設定やプロジェクト設定に `Bash(git push:*)` などの ask が残っていると、auto モードでも毎回確認が出る。

- **権限のスコープはリストで登録する** — 書き込みは既定でリポジトリ配下(一時ファイルは
  セッションの scratchpad かリポジトリ内の無視済みディレクトリ)。リポジトリ外は、守るものを
  `.agents/denylist.txt`、書き込みや委譲先に渡すディレクトリを `.agents/allowlist.txt`(`rw`)に
  登録し、`./tools/dir-access.sh sync` で Claude Code の設定に反映する。リポジトリ外の読み取りは
  denylist に無ければ止めない(Claude Code の `blockReadsOutsideWorkingDirectories` を有効に
  している環境では、allowlist に載せた範囲だけが読める)。
  - **denylist のパスはどの CLI でも読まない・書かない**。Claude Code の deny は Read/Edit
    ツールにしか効かず、シェル(`cat`・`grep`・`find`)や Codex・agy には強制されない。
    リポジトリ外をシェルや委譲先で扱う前に `./tools/dir-access.sh allowed <パス>` で判定する
    (`deny` なら扱わない、`none` なら allowlist に無い)。
  - Codex・agy にリポジトリ外を扱わせるときは Bash 経路で呼び、`./tools/dir-access.sh args codex`
    (`-s workspace-write` の委譲用。rw のみ)/ `args agy` の出力を引数としてそのまま書き写す
    (`$(...)` で埋め込まない — 確認待ちになる)。codex-worker も Bash で `codex exec` を呼ぶので、同じ引数を渡せる。
- **ファイルの中身は Read ツールで読む** — 差分の表示が短く、秘密情報の ask も効く(シェルでは
  フックの文字列判定だけになる)。
- **削除は止めない** — 一時ファイルは scratchpad に置く。worktree の片付けは `git worktree remove` を使う
  (`rm -rf` で消すと git の管理情報が残る)。
- **長い本文はファイル経由で渡す** — issue・PR 本文は Write で書いて `--body-file`、
  コミットは `git commit -F <ファイル>`。`"$(cat <<'EOF' ...)"` の埋め込みは解析できず確認が出る。
- **引用符入りの展開を避ける** — `${...}` と引用符の組み合わせ(`'"high"'` のような引用符の
  入れ子を含む)は「brace with quote character」として毎回確認が出る。値は引用符なしで書き、
  複雑な処理はスクリプトファイルにして実行する。
- **連結を減らす** — 許可は `git status` のような前置一致なので、`&&`・`;`・パイプで繋ぐと
  1つでも許可外のコマンドが混ざれば全体が確認待ちになる(`git -C <パス> ...` も前置一致しない)。
  1呼び出し1コマンドを基本にし、worktree の作業は Claude Code の作業ディレクトリを
  その worktree に移してから行う(worktree には AGENTS.md を含む全ファイルがあるので、
  移した後はメイン側を `../../` で読まない)。
- **agy にはシェルを使わせない** — ヘッドレスではシェルコマンドの許可を求められず自動拒否され、
  出力が空になる。レビュー依頼には「シェルコマンドは使わず、ファイル読み取りツールだけを使う」と書き、
  差分は `docs/work/<topic>/` にファイルとして置いてパスで渡す。

- **Codex へ**: `codex-worker` subagent(`.agents/agents/codex-worker.md`)。
  プロンプトにモデルと effort を必ず書く)、またはレビューなら上の `codex exec -s read-only` を直接実行する。
  `-m` にモデル、`-c model_reasoning_effort=` に effort を指定し、非対応エラーなら次点を指定して再試行する。
  MCP(`codex mcp-server`)は codex-cli 0.174.0 で無くなったので使わない。
  画面・画像・スライドの比較チェックは上の `codex exec` の例のように画像を `-i` で渡す(モデルは roster.md の表)。
- **Antigravity へ**: `antigravity:delegate` スキル(または antigravity-delegate subagent)。
  Web調査は `antigravity:research`、クロスレビューは `antigravity:review`。
  `agy-delegate -m <モデルID>` で表のモデルを指定し、失敗時は次点を指定する
  (ティア指定 `--tier` とは別軸)。
  マルチモーダル生成(画像・スライド)も同経路で委譲し、成果物は指揮者が実物を開いて検証する。
  比較チェック・computer use を Antigravity に回すとき(担当とモデルは roster.md の表)も同じ経路を使う。
- **レビュアーが複数のとき**(標準規模): 表のレビュアーに1件ずつ順番に依頼し、
  指摘を統合してから採否を判断する(往復数は成果物単位で数える。手順は
  [cross-review](../cross-review/SKILL.md))。
- **クロスレビュー**: `cross-reviewer` subagent。運用ルールは
  [docs/process/review.md](../../../docs/process/review.md)。

### 任意の指揮者で使える汎用経路(ヘッドレスCLI)

MCP・プラグイン・subagent 機構が無い環境では、対象CLIのヘッドレス実行に
「エージェント定義の本文+書面のパス+完了条件」を指示として渡す:

| 呼び出し先 | コマンド例(バージョンにより異なる。交代時の実案件検証で要確認) |
|---|---|
| Claude | `claude -p --model <モデル> "<指示>"` |
| Codex | `codex exec -m <モデル> -c model_reasoning_effort=<effort> "<指示>" </dev/null`(read-only レビューは `-s read-only`) |
| Antigravity | `agy [--mode plan] --model <モデルID> -p "<指示>" </dev/null`(レビューは `--mode plan` を `-p` より前に付ける。または環境のラッパー。Web検索系は yolo/承認オプションが必要な場合あり) |
| DeepSeek Harness | `ollama launch dsh --model <モデル>` または `npx @deepseek-ai/dsh` で起動し、起動後に指示を渡す(ヘッドレス実行と AGENTS.md の自動読み込みは未確認。developer preview のため互換性が変わりうる。指示の型どおり先頭で AGENTS.md を読ませる) |

- 指示の型: 「まず AGENTS.md を読み、次に <エージェント定義のパス> の本文を役割として、
  <spec/plan のパス> のタスクを実行し、ダイジェスト(変更ファイル一覧・要約・実行した
  検証と結果・未解決事項)だけを出力せよ」。
- ヘッドレス実行は1呼び出し=1往復。セッションを再開できる CLI(Codex の `codex exec resume <session id>`)は
  cross-review の「同一スレッドで再依頼」をそれで行う。再開できない CLI では、**再依頼(レビューの2往復目
  など)は新規呼び出しに前回の指摘・修正内容を引用して行う**。往復回数の上限(`max_review_rounds` 等)は
  経路に関わらず同一に適用する。
- 委譲・検証・採否の**規律(必須3点・フォールバック・グリーン判定)は経路に関わらず同一**。
