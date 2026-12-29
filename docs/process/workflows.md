# workflows.md — ユースケース別ワークフロープロファイル

同じ bolt 構造でも、案件の性質によって「どのフェーズを厚くするか・収束パラメータを
どう振るか」は変わる。ここでは代表的なプロファイルを定義する。

## 使い方

1. bolt 開始時(または AGENTS.md の「プロジェクト固有」記入時)にプロファイルを1つ選び、
   **standard を含めて** intent.md に「プロファイル: <名前>」と1行書く(選んだ/選んで
   いないを区別可能にする)。
2. プロジェクト全体で使う場合は [lifecycle.md](lifecycle.md) の収束パラメータ表の値を推奨値に書き換える。
   bolt 単位の一時調整は、lifecycle.md の収束パラメータ節の例外規定に従い intent.md の
   明記をもって適用する。
3. 迷ったら `standard`(既定値のまま)でよい。プロファイルは出発点であり、
   途中で性質が変わったら次の bolt から切り替える。

## プロファイル一覧

### standard(既定)

- 使う場面: 通常の機能開発・企画。
- フェーズ構成: lifecycle.md の全フェーズ(省略ルールは lifecycle.md 通り)。
- パラメータ: lifecycle.md の既定値のまま。

### design-first(計画と設計が重要な案件)

- 使う場面: 公開API・課金・データモデル変更など、後戻りコストが大きい案件。
- フェーズ構成: lifecycle.md 通り(その省略ルールは適用してよい。例: API 案件の UX設計省略)。
  ただし設計フェーズでは design-doc(2〜3案比較)+ ADR を必須にし、
  spec と plan のレビューを最重視する。
- パラメータ推奨値: `max_review_rounds`=3 / `review_gate_phases`=all / `max_phase_bounce`=3
- 注意: 実装の速さより「spec・設計docの曖昧さゼロ」を優先。レビューで設計案の比較根拠を
  必ず問う。

### mvp-sprint(MVPを早く出したい案件)

- 使う場面: 価値仮説をとにかく早く市場で確かめたい。作り直し前提。
- フェーズ構成: 上流は intent+最小 spec(スコープ/非スコープ/成功基準のみ)に圧縮。
  PRFAQ〜UX設計は省略可(省略を intent に1行残す)。ユーザーストーリーだけは
  MVPスライス1行群として spec 内に書く。
- パラメータ推奨値: `max_review_rounds`=1 / `review_gate_phases`=コードのみ / `max_fix_loops`=2
- 注意: 省略した上流は「やらない」のではなく「負債として記録する」。MVP検証後の
  本実装 bolt で design-first に切り替えて返済する。テストを弱める禁止事項は緩めない。

### pitch-deck(アイデアを共有するスライドを作りたい案件)

- 使う場面: 社内提案・壁打ち・投資家/上長へのアイデア共有。実装しない。
- フェーズ構成: 企画(intent)→ PRFAQ(または最小の課題/解決メモ)→ スライド構成
  (`docs/product/templates/pitch-deck.md`)で収束する上流bolt。
  データが必要なら ux-research を薄く(デスクリサーチのみ)挟む。
- パラメータ推奨値: `max_review_rounds`=1 / `review_gate_phases`=all(ドキュメント観点)
- 注意: スライドの主張には出典または「仮説」の明記を必須にする(cross-review の
  調査資料観点でレビューする)。ビジュアルデザインはこのフレームワークの対象外。

## プロファイルの追加

新しいユースケースが繰り返し発生したら、この表に「使う場面/フェーズ構成/パラメータ
推奨値/注意」の4点でプロファイルを追記する(それ自体を bolt として回す)。

## このプロジェクトでの運用

image-composite-agent での bolt の進め方。どのプロファイルでも、流れの骨格は
[AGENTS.md](../../AGENTS.md) の基本ワークフローと [bolt](../../.agents/skills/bolt/SKILL.md) スキルに従い、
ここにはこのプロジェクト固有の確認先とコマンドだけを書く。

### プロファイルの目安

| 案件 | プロファイル |
|---|---|
| 公開 API のパラメータ追加・変更、Chat Agent のツール追加、データ形式の変更 | `design-first`(後方互換性が設計原則のため) |
| 通常の機能追加・UI 改善 | `standard` |
| 試作・技術検証(マルチクラウド比較など) | `mvp-sprint`(本実装の bolt で `design-first` に切り替える) |

### 着手前に確認すること

1. [AGENTS.md](../../AGENTS.md) の「プロジェクト固有」(設計原則・コマンド・Nova 限定ルール)
2. 対象機能の仕様書 `docs/specs/<feature>/`(`requirements.md`・`design.md`。`tasks.md` は要件とタスクの対応表)
3. 変更に関係する設計文書 `docs/design/`(新機能・構成変更なら `architecture.md`・`structure.md`、依存・環境変数なら `tech.md`、コードなら `conventions.md`)
4. 親 issue・関連 issue・進行中の PR(`gh issue view <番号>`・`gh pr list`)

### 機能開発の流れ

1. **issue と bolt** — `tools/new-bolt.sh <topic> <issue番号>` で worktree を作る。依存関係は worktree の中で入れる
   (`npm ci`・`cd frontend && npm ci`・`pip install -r lambda/python/requirements.txt -r lambda/python/requirements-test.txt`)。
   `lambda-layers/ffmpeg-layer.zip` は git 管理外で、`npx cdk synth` と dev デプロイに要る。synth だけならダミーで足りる
   (`mkdir -p lambda-layers && echo dummy | zip lambda-layers/ffmpeg-layer.zip -`。ci.yml と同じ)。dev デプロイの前には
   `bash scripts/create-ffmpeg-layer.sh` で実物を作る
2. **spec** — `docs/work/<topic>/spec.md` を書く。要件が仕様書に入るものは、同じ bolt で `docs/specs/<feature>/requirements.md` に
   Req・Acceptance Criteria として足す(Acceptance Criteria をテストケースにする)
   コンポーネント構造・データモデル・API 設計は `docs/specs/<feature>/design.md` に従い、変えるなら同じ bolt で design.md も直す。
   `tasks.md` の `_要件: X.X_` で、実装するタスクと要件の対応を確かめる
3. **テストと実装** — 失敗するテストを先に書く。正式グリーン判定をローカルで通す
4. **dev 環境での検証** — [test.md](test.md) の「dev 環境での段階的な検証」。実機確認が必要な PR は `preview` ラベルで PR Preview を使ってもよい
5. **レビュー** — [review.md](review.md) のクロスモデルレビュー + [git.md](git.md) の「PR のレビュー観点」
6. **issue への記録** — 区切りのコミットは、ハッシュと対応内容を issue にコメントする([git.md](git.md) の「issue・PR でのコミット参照」)
7. **PR(→ `dev`)** — 検証記録と [git.md](git.md) のドキュメント更新チェックリストを満たして PR を作り、**人間の指示を待つ**
8. **merge 後** — CI/CD が staging にデプロイし E2E(api)を流す。結果と CloudWatch を確認する
   ([release.md](release.md) の「デプロイ後の確認」)。production へは release PR で出す

### バグ修正の流れ

1. **再現** — CloudWatch Logs で症状を確かめ、再現するテスト(ユニットまたは API)を先に書いて失敗を見る
2. **修正** — 最小の修正でテストを通す。リグレッションテストとして残す
3. **検証** — 正式グリーン判定 + dev 環境の該当テスト
4. **PR** — 機能開発の 5〜8 と同じ。production の緊急修正は [git.md](git.md) のホットフィックスで出す

### ローカル開発

```bash
npm ci && (cd frontend && npm ci)   # 初回
npm run watch                       # TypeScript(CDK)のウォッチビルド
cd frontend && npm run dev          # フロントエンド開発サーバー
npm run synth && npm run diff       # CDK の変更確認
```
