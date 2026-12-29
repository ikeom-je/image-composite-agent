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

## このプロジェクトでの運用

上の規定に加えて、image-composite-agent だけに当てはまること。上の規定と食い違う旧ルール
(`feature/*`・`bugfix/*` ブランチ、`.worktrees/` への worktree 配置)は廃止し、上の規定に従う。

### ブランチとデプロイ環境の対応

| ブランチ | デプロイ先 | デプロイ方式 | 用途 |
|---|---|---|---|
| `bolt/<issue番号>-<topic>` | dev 環境(スタック名 `-Dev`) | 手動(`./scripts/deploy.sh all dev`) | 開発中の bolt の E2E 確認 |
| `dev`(マージ先) | staging 環境(`-Staging`) | push で CI/CD が自動デプロイ | 統合テスト |
| `main` | production 環境(サフィックスなし) | push で CI/CD が自動デプロイ | 安定リリース |

```
bolt/* ──PR──▶ dev ──release PR──▶ main
   │             │                   │
 dev環境      staging環境        production環境
 (E2E)        (統合テスト)        (安定リリース)
```

- `dev`・`main` への直接 push は禁止。PR と CI(`ci.yml`)の成功が必須。
- **PR は作った時点で止め、人間の指示があるまで merge しない**。`dev` への merge は staging への
  自動デプロイを、`main` への merge は production への自動デプロイを起こすため、上の「人間のレビューを
  待つ PR」の条件にかかわらず、このプロジェクトでは常に人間の判断を待つ。人間の merge 指示がこのプロジェクトでの承認にあたる
  (クロスモデルレビューは承認の代わりにならない)。
- リリースブランチ `release/v<MAJOR>.<MINOR>.<PATCH>`(`dev` から分岐 → `main` へ Merge Commit)の
  手順は [release.md](release.md) の「このプロジェクトでの運用」。
- ホットフィックスは `hotfix/<バージョン>-<topic>`(例: `hotfix/3.1.2-lambda-timeout`)を `main` から切り、
  修正後に `main` と `dev` の両方へ PR を出し、どちらも Rebase and Merge で入れる。issue を閉じる `Closes #<番号>` は `dev` 向けの
  PR にだけ書き、`main` 向けの PR には `Refs #<番号>` と書く(GitHub の既定ブランチは `dev` で、キーワードで issue が閉じるのは
  既定ブランチへの merge のときだけ)。
- force push は自分の bolt ブランチに限り `git push --force-with-lease` を使う。`dev`・`main` には使わない。
- `.worktrees/` に残っている旧形式の worktree は、そのブランチの PR が閉じたら `git worktree remove` で片付ける
  (新しい worktree は `.worktree/` に作る)。

### コミットメッセージと PR タイトル

- 日本語で書く。形式は `<type>(<scope>): <内容>`(例: `feat(api): baseOpacity を追加し、背景だけを薄くできるようにする`)。
  上の規定どおり、1行目にもできるだけ Why を含め、本文に理由を書く。
- type: `feat` `fix` `docs` `style` `refactor` `perf` `test` `chore` `ci`
- scope(省略可): `lambda` `frontend` `cdk` `api` `s3` `video` `upload` `agent`
- PR タイトルも同じ形式にする。リリース PR だけは `release(v<VERSION>): <概要>`。

### issue・PR でのコミット参照

- コミットは 7桁の短縮ハッシュで書く(衝突するときだけ 40桁)。
- **ハッシュをバッククォートで囲まない**(インラインコード扱いになり、GitHub の自動リンクが効かなくなる)。

```markdown
- 3c0d5a6 feat(api): サムネイルURL追加
```

### PR のレビュー観点(このプロジェクトで必ず見ること)

- コード規約([docs/design/conventions.md](../design/conventions.md))に従っている
- テストがユニット・API・E2E の該当層にある([test.md](test.md) の「このプロジェクトでの運用」)
- IAM 最小権限・入力バリデーション・CORS が崩れていない
- 決定論的レンダリング(同一パラメータ→同一ピクセル)を崩していない
- CDK の変更は `npx cdk diff` の結果を確認した
- 性能が退行していない(Lambda の実行時間・コールドスタート。測り方は [release.md](release.md) の「Lambda のコールドスタート計測」)
- デバッグコード・不要な依存が無い
- 下の「ドキュメント更新チェックリスト」を満たしている

### ドキュメント更新チェックリスト(機能追加・変更時)

変更の種別ごとに、同じ PR で更新するドキュメント。PR テンプレート
([.github/pull_request_template.md](../../.github/pull_request_template.md))の確認項目はこの表と一致させる。
`<feature>` は `docs/specs/` 配下の仕様書ディレクトリ名(`image-composition` / `strands-agent` /
`custom-rules-prompt`)。

| 変更種別 | 更新するファイル | 補足 |
|---|---|---|
| 新 API パラメータ(例: `baseOpacity`) | `docs/specs/<feature>/requirements.md`(Req・AC)+ `docs/specs/<feature>/design.md`(パラメータ表)+ `docs/design/architecture.md`(エンドポイント表) | バリデーション・デフォルト値・後方互換性も書く |
| 新 Lambda エンドポイント(例: `/chat/models`) | `docs/design/architecture.md`(エンドポイント表)+ `docs/specs/<feature>/requirements.md`(Req)+ `docs/specs/<feature>/design.md`(API 設計) | リクエスト・レスポンス・エラー応答 |
| 新環境変数 | `docs/design/tech.md`(環境変数一覧)+ `docs/specs/<feature>/design.md`(該当 Lambda の環境変数表)+ `.env.example`(開発者が設定するもの) | デフォルト値・用途・スコープ |
| 新 Lambda 関数 | `docs/design/architecture.md`(Lambda 設計)+ `docs/design/structure.md`(依存関係図)+ `docs/specs/<feature>/design.md` | メモリ・タイムアウト・アーキテクチャ(X86_64/ARM_64) |
| デプロイ手順 | [release.md](release.md) の「このプロジェクトでの運用」+ AGENTS.md「プロジェクト固有」のデプロイ行 | `scripts/deploy.sh` を変えたらコメントと Usage も |
| 新テストコマンド | [test.md](test.md) の「このプロジェクトでの運用」+ `package.json`(scripts) | コマンド名・用途・引数 |
| 依存パッケージ | `docs/design/tech.md`(該当節) | バージョン制約も |
| CI/CD ワークフロー | [test.md](test.md)(GitHub Actions)+ [release.md](release.md)(CI/CD パイプライン) | トリガー・実行内容 |
| バージョン更新(リリース時) | `package.json`(version)+ `docs/design/product.md`(バージョン) | 他のファイルにバージョンを直書きしない |
| モジュール間依存 | `docs/design/structure.md`(Lambda モジュール間の依存関係図) | import 構造の変更時 |
| 開発ルール・プロセス | AGENTS.md「プロジェクト固有」または `docs/process/` の該当ファイル | ハーネス固有の場所(CLAUDE.md・`.claude/` 等)には書かない |

確認のしかた:

- [ ] 変更したコードに対応する仕様書(`requirements.md`・`design.md`)の該当節を更新した
- [ ] 上の表に当たる変更なら、そのファイルを更新した
- [ ] 仕様書の Acceptance Criteria が実装と一致している
- [ ] 対応する issue のチェックリストを更新した(進捗の正は issue。`tasks.md` のチェックボックスは使わない)
