# git.md — issue・ブランチ運用とマージ収束ルール

## issue ベース運用(リモートがある場合)

- **1 bolt = 1 issue**。bolt 開始時に issue を作る(または既存 issue に紐付ける)。
  issue 本文には intent の骨子(課題・やること・完了の定義)を書き、
  intent.md に `Issue: #<番号>` を1行書く。
- issue は人間との合意点・非同期の会話場所として使う。エスカレーション
  (`escalation_to`)も issue コメントで行ってよい。
- リモートの無いローカル運用では issue を省略してよい。その場合もブランチは `bolt/<topic>`
  (日付なし)とし、検証記録は PR の代わりに merge コミット本文に書く。

## ブランチ運用

- **1 bolt = 1 ブランチ**。命名は issue があれば `bolt/<issue番号>-<topic>`、
  無ければ `bolt/<topic>`(work ディレクトリは `docs/work/<topic>/`。日付は使わない)。
- マージ先ブランチは AGENTS.md の「プロジェクト固有」に従う。直接コミットはしない。
  bolt 開始時に必ずブランチを切る。
- **worktree を推奨**: 分離した作業ツリーを作る。マージ先ブランチに作業途中の変更を入れず、
  並行 bolt の衝突も防げる。
  置き場所は**メインのリポジトリ直下の `.worktree/`** に統一し、ブランチ名から `bolt/` を
  除いた名前にする(例: `bolt/25-worktree-dir` → `.worktree/25-worktree-dir`)。
  `tools/new-bolt.sh` がこの規則で作る(worktree の中から実行してもメイン基準)。手動なら
  **メインのリポジトリ直下で** `git worktree add .worktree/<issue番号>-<topic> -b bolt/<issue番号>-<topic>`
  (issue が無ければ `.worktree/<topic>` と `bolt/<topic>`)。worktree の中で実行すると入れ子になる。
  - リポジトリ外に置かない: どの CLI でも作業ディレクトリの外になり、サンドボックスや
    権限設定で毎回の承認や拒否が起きる。`.claude/` 配下にも置かない(Claude Code 以外の
    CLI も同じ worktree を使う)。
    (作業場所の規約であり、リポジトリ外の参照の許可は別。`.agents/allowlist.txt` で指定する —
    [cli-routing](../../.agents/skills/cli-routing/SKILL.md) の「権限で止まらないコマンドの書き方」)
  - `.worktree/` は Git の追跡から外す(テンプレートの .gitignore に記載済み。無い
    プロジェクトでは new-bolt.sh が `.git/info/exclude` に追記する)。
  - gitignore 済みの個人ファイル(`.env`・`.env.*`・`.claude/settings.local.json`・
    `.agents/allowlist.txt`)は worktree に引き継がれないため、`tools/new-bolt.sh` がメイン側への
    シンボリックリンクを作る(コピーしない — 秘密情報の複製と更新のずれを防ぐ)。これで実行・検証・
    修正・commit・PR を worktree の中だけで完結させる。`.env` はプログラムが読むためのもので、
    エージェントは中身を読まない(deny はリンク経由のパスにも効く)。
  - merge 後にメインのリポジトリ直下で `git worktree remove .worktree/<名前>` を実行して片付ける。
- ブランチは短命に保つ。1セッションで merge まで到達できないなら bolt が大きすぎる。

## コミット規約

- **コミット前に `./tools/scan-sensitive.sh scan --staged` を実行する**(PII・credentials・非公開情報の混入を防ぐ。
  [sanitize](../../.agents/skills/sanitize/SKILL.md))。
- **検証済みの単位でのみコミットする**。「動くか未確認だがとりあえず保存」のコミットはしない
  (途中保存が必要なら `git stash` を使う)。
- メッセージは conventional commits(`feat:` `fix:` `docs:` `refactor:` `test:` `chore:`)。
- **コミットログには Why を書く**(AGENTS.md 表現の原則)。1行目の要約にも可能な限り
  理由を含める(例: `fix: 空リンクを見逃すため正規表現を緩和` — 「何を」だけの
  `fix: 正規表現を変更` にしない)。本文を省略してよいのは、1行目だけで Why が伝わる
  小さな変更のみ。変更内容(What)の列挙は diff が語るので書かない。
- 1コミット = 1つの意味のある変更。テストと実装は同じコミットに含めてよい。

## Git hook の有効化

リポジトリで `git config core.hooksPath .githooks` を実行すると、pre-commit がステージ済みの
追加行を検査し、pre-push が送信先のリモート追跡 ref に含まれていないコミットを個別に検査する。
途中のコミットで追加され、後続のコミットで削除された秘密情報も検出対象になる。検出または検査エラーで
コミット・push が止まる。ブランチの削除は検査対象外。

`tools/new-bolt.sh` は作成した worktree の設定を確認する。別の `core.hooksPath` を利用中なら
その設定を維持し、既存の hook から対応する `.githooks/pre-commit` / `.githooks/pre-push` を呼ぶ。
pre-push には Git から受け取った引数と標準入力を渡し、両方の hook で検査結果を終了コードに反映する。
pre-commit を省略する `git commit --no-verify` の使用は人間が判断する。

## 秘密情報をコミット・push してしまったとき

1. **認証情報の失効を最優先にする。** トークン・鍵などを発行元で失効させ、必要な認証情報を再発行する。
2. push 前なら、直近のコミットは秘密情報を取り除いて `git commit --amend` で修正する。
   複数のコミットに入った場合は、作業内容を保全したうえで reset して、混入前からコミットを作り直す。
3. push 後は、共有ブランチや共同作業者への影響を踏まえ、履歴を書き換えるかを人間が判断する。
   後続コミットで値を削除したりマスクしたりしても、すでに共有された履歴や他の clone に残る。

## diff 膨張の分割基準

作業中の diff に **intent.md に書かれていない変更**が混ざったら、その場で止まって分割する:

1. 目的外の変更(ついでのリファクタ、無関係なバグ修正)を発見したら、まず intent.md と照合する。
2. intent の達成に必須でなければ、変更を revert し、新しい bolt の intent.md として起票する。
3. intent の達成に必須なら、intent.md に1行追記してから進める(黙ってスコープを広げない)。

「ついでにやる」は循環最適化の入り口。bolt を小さく保つことが収束の前提条件になる。

## マージ収束ルール(bolt の閉じ方)

以下を順に満たしたときだけ merge する:

1. **グリーン確認**: [test.md](test.md) の手順でオーケストレーター自身がテストを実行し確認済み。
2. **レビュー**: [review.md](review.md) のクロスモデルレビューが収束済み。
3. **検証記録**: 何をどう確認したか・レビュー往復と採否を PR 本文(ローカル運用では
   merge コミット本文)に書く。
4. **knowledge dump**: 揮発しやすい知見があれば [docs/knowledge/](../knowledge/README.md) に
   追記する(無ければ PR 本文に「knowledge dump: なし」と1行)。
5. **work ディレクトリの削除**: `docs/work/<topic>/` は一時作業場であり、merge に含めない。
   intent の骨子は issue に、検証記録は PR にあるので、削除してから merge する
   (spec / plan / design-doc など後から参照する成果物は `docs/design/` 等の恒久位置へ移す)。
6. **merge**: リモートがあれば push して PR を作り(`gh pr create`)、squash merge する。
   PR 本文は issue を `Closes #<番号>` で参照し、merge で issue を自動クローズする。
   ローカル運用では `git merge --squash` でよい。
7. **後始末**: bolt ブランチと worktree を削除する。

### 人間のレビューを待つ PR

ふだんは上の 1〜5 を満たせば、指揮者が 6(merge)と 7(後始末)に進んでよい。次のどれかに当たるときは、
PR を作ったところで止め、人間の承認を待つ(PR 本文の先頭に「人間のレビュー待ち: <理由>」と書く。ローカル運用では
merge せずに止め、理由を人間に伝える)。プロジェクトに合わせて足し引きしてよい。

- 外から使われる契約の互換性を壊す変更(公開 API・CLI の引数・データ形式・DB スキーマ)
- 課金・認証・権限の判定や、秘密情報の保護に影響する変更(画面の文言だけの修正などは当たらない)
- 利用者のデータを削除・移行する処理(DB のマイグレーション、一括削除)や、本番環境の設定を変える変更
- 修正を見送った critical / major のレビュー指摘がある、または往復の上限で打ち切った(根拠を添えて却下した
  指摘は数えない)
- 別モデルのレビューを1つも受けられなかった(委譲先の無い単一 CLI の運用では、この条件を外すかどうかを
  導入時に決める)

merge 後にそのブランチへ戻って作業を続けない。続きがあるなら新しい bolt(新しい issue)を切る。
merge された bolt 群を外(利用者)に出すときは [release.md](release.md) に従う。
