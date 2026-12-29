# roster.md — エージェント編成とモデル割り当て

誰に何を任せ、どのモデルと effort で動かすかの定義(★単一の定義箇所)。指揮者が委譲するときに
[cli-routing](../../.agents/skills/cli-routing/SKILL.md) から読む。

## エージェント編成

担当はこの表だけで定義し、他の doc は領域名で参照する(責務の詳細と委譲の手順は
[cli-routing](../../.agents/skills/cli-routing/SKILL.md))。

**指揮者の責務(判断・検証・グリーン判定・レビュー最終採否)は委譲不可。**
担い手の既定は Claude Code。契約・環境の制約時のみ交代可(編成変更手順+実案件1件で検証)。
見直し案は [roster-review](../../.agents/skills/roster-review/SKILL.md) で作り、人間が決める。

| 能力領域 | 担当 | 代替(左から順に試す) | 変更の目安 |
|---|---|---|---|
| 指揮・判断・検証・レビュー最終採否 | 指揮者(既定: Claude Code) | なし(委譲不可) | 責務は変更しない(担い手の交代のみ可) |
| 判断の重い実装・難所・極小タスク(一行修正・typo・リネーム) | 指揮者 | なし(委譲しない) | 変更しない |
| 書面化済みの実装・テスト設計(軽量修正を含む) | Codex | Antigravity → Claude | コーディングが得意なモデルが変わったら |
| バルク生成・機械的 migration | Antigravity | Codex → Claude | 大量・反復に強い低コストモデルへ |
| Web検索・調査・長文要約 | Antigravity | Claude 自身(WebSearch)→ ux-researcher subagent | live 検索を持つモデルへ |
| マルチモーダル生成(画像・スライド。最終検証は指揮者) | Antigravity | Claude(可能な範囲) | Gemini 系が強い傾向。モデル更新ごとに見直す |
| 画面・画像・スライドの比較チェック、computer use(最終検証は指揮者) | Codex | Antigravity → Claude(可能な範囲) | 画面理解・computer use に強いモデルへ。モデル更新ごとに見直す |
| テスト・クロスレビュー(一次) | 作成者と**別の**エージェント(規模別の担当は下の「モデル割り当て」。[review.md](review.md)) | cross-reviewer subagent(同モデルの旨を記録) | 別モデル原則自体は変えない |

## モデル割り当て

作業の重さで「標準」と「軽量修正」を選び、委譲するときは呼び出し側でモデルと effort を
明示する(ユーザー設定の既定値に頼らない — 既定値が変わっても委譲先のモデルがぶれないように)。
規模は指揮者が bolt 開始時に判定し、intent.md に `規模: 標準` / `規模: 軽量修正` と1行書く。
どちらの規模でも**最終レビューと判断は指揮者**が行う。表記は「モデルID(effort)」で、
Antigravity はモデルID自体に effort を含む(`agy models` で一覧)。呼び出し方は
[cli-routing](../../.agents/skills/cli-routing/SKILL.md)。

| 役割 | 標準(計画・設計・複雑な実装) | 軽量修正 |
|---|---|---|
| 計画・指揮・最終レビューと判断 | Claude `claude-opus-5-5`(medium) | Claude `claude-opus-5-5`(medium) |
| 実装・テスト設計 | Codex `gpt-6.2-sol`(high) | Codex `gpt-6.2-sol`(medium) |
| テスト・レビュー(Codex 作の diff) | Codex `gpt-6.2-sol`(medium)+ agy `gemini-4-hydrogen-high` + agy `gemini-4-neon-high`。すべて実行する | agy `gemini-4-neon-medium` |
| レビュー(指揮者作の生成物) | Codex `gpt-6.2-sol`(medium)+ agy `gemini-4-hydrogen-high` + agy `gemini-4-neon-high` | Codex `gpt-6.2-sol`(low)+ agy `gemini-4-neon-medium` |
| 上記以外の委譲(バルク生成・マルチモーダル生成・代替経路。調査は下の箇条書き) | Codex `gpt-6.2-sol`(medium)/ agy `gemini-4-hydrogen-high` | Codex `gpt-6.2-sol`(low)/ agy `gemini-4-neon-medium` |
| 画面・画像・スライドの比較チェック、computer use | Codex `gpt-6.1-terra`(high)/ agy `gemini-4-hydrogen-high` | Codex `gpt-6.1-terra`(medium)/ agy `gemini-4-neon-medium` |

- **軽量修正の条件**(すべて満たすとき): 設計・公開インターフェース・スキーマを変えない /
  差分が目安 50行・3ファイル以下 / 何をするかが issue で決まっている(文言・テストの追加・
  1関数内のバグ修正など。typo・一行修正のような極小タスクは委譲せず指揮者が直接直す)/ 課金・認証・秘密情報に触れない。迷ったら標準にする。実装して条件を
  超えた、またはレビューで重大指摘が出たら標準に戻してやり直す。
- **誰が**レビューするかは [review.md](review.md) の作成者別の表で決め、この表は
  そのレビュアーが**どのモデルで**動くかを決める。Codex 作の diff を Codex がレビューしても
  同じモデルなので別モデル原則には数えない(補助の指摘として扱い、独立したレビュアーは
  Gemini と指揮者)。
- 調査(Web検索・長文要約)は規模に関わらず `gemini-4-neon-medium` を基本にし、深い調査は
  指揮者の判断で `gemini-4-hydrogen-medium` に上げてよい。
- 使ったモデルと effort は PR 本文の検証記録に書く。
- **非対応・エラー時の次点**(cli-routing の `max_delegation_retries` の1回として数える):
  `gpt-6.2-sol` → `gpt-6.1-sol`、`gpt-6.1-terra` → `gpt-6.2-sol`(effort は維持)/ Antigravity は
  `gemini-4-hydrogen-*` ⇄ `gemini-4-neon-*`(同じ effort)。標準のレビューのように両方を実行する場面で
  片方が失敗したときは、もう片方を重ねて実行せず、成功した結果だけで続け、失敗したモデルは未実施と記録する。
  Gemini が quota 切れで両方とも使えないときは、編成表の「代替」列に進む。
- **委譲先が使用量の上限に達したとき**: 待たずに「代替」列で進め、止まった作業はそのまま代替の担い手に
  引き継ぐ(元のセッションは再開しない。同じ worktree で変更が競合するため)。代替で済まないもの(例: 別モデルの
  レビューが1つも受けられない)だけを後回しにし、エラーに出る解除時刻(出なければ数時間後)の後に、使えるか
  確かめてからやり直す予約を入れる(Claude Code ならセッション内の予約。セッションを終えるときは、予約が消えるので
  後回しにしたものを issue か PR に書いて人間に伝える)。上限で使えなかったことと、代わりに誰がやったかは
  PR の検証記録に書く。
- **Claude Code の使用量が尽きたとき**: 指揮者の第一候補はあくまで Claude Code の `claude-opus-5-5`。
  使用量の上限で続けられないときだけ、agy 経由の `claude-opus-5-5-medium`(同じモデル・effort)に
  一時的に切り替えて続行し(環境の制約による担い手の一時交代で、指揮者の責務は変わらない)、
  Claude Code が使えるようになったら戻す。切り替えたことは PR の検証記録に書く。
  agy の Claude 系モデルはこの用途に限り、Gemini の代わりのレビュアーには使わない。
