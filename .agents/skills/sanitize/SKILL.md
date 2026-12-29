---
name: sanitize
description: コミット・push・PR・issue の作成、成果物の公開(artifact・スライド・ドキュメント)、委譲プロンプトや外部サービスへの貼り付け、knowledge dump の前に使う。PII・credentials・特定の会社や個人の情報など public にすべきでないものを検出して警告し、サニタイズ(プレースホルダーへの置換)する。
---

# sanitize — 公開してはいけない情報の検出とサニタイズ

外に出す前に、PII・credentials・会社や個人を特定できる情報が混ざっていないかを確かめる。
機械的な検出は `tools/scan-sensitive.sh`、正規表現で拾えない文脈依存の情報は指揮者が目で見て判断する。
スキャンはローカルで完結し、外部サービスには送らない。

## いつ使うか

| タイミング | コマンド |
|---|---|
| コミット前 | `./tools/scan-sensitive.sh scan --staged` |
| PR 作成前(bolt の収束) | `./tools/scan-sensitive.sh scan --diff origin/<マージ先>`(リモートが無ければ `<マージ先>`。マージ先は AGENTS.md の「プロジェクト固有」) |
| issue・PR 本文、成果物、委譲プロンプトを外に出す前 | 本文を書いたファイル(scratchpad など未追跡で残らない場所)を `./tools/scan-sensitive.sh scan <ファイル>`、または標準入力で `scan` |
| knowledge dump の前 | `./tools/scan-sensitive.sh scan docs/knowledge/insights.md` |

## 手順

1. **スキャン** — 上の表のコマンドを実行する。検出があると終了コード 1 で、`<ファイル>:<行>: <種類> (len=<文字数>)` が
   出る。値そのものは出力されない。
2. **判定** — 検出を1件ずつ開いて、本物か誤検知かを決める。**誤検知の除外を先に済ませる**
   (除外前に `sanitize --in-place` を実行すると、誤検知の箇所まで置き換わって本文が壊れる)。
   - 誤検知: 値の形が決まっているものは `.agents/sensitive-allow.txt` に ERE を1行足す。その行だけの例外なら
     行に `sensitive-scan:allow` を書く。除外を足した理由はコミットログに書く。
   - 本物: 値を消すか環境変数・プレースホルダーに置き換える。まとめて置換するなら、誤検知を除外した後に
     `./tools/scan-sensitive.sh sanitize --in-place <ファイル>`(`[REDACTED:<種類>]` になる)。
3. **文脈の確認** — 正規表現では、会社名・顧客名・個人名・社内の事情・未公開の数値や計画は拾えない。
   差分と本文を読み、public にすべきでないものが無いかを指揮者が確かめる。繰り返し出る語句は
   `.agents/sensitive-terms.txt` に登録する(個人用・gitignore 済み。書式例は `.agents/sensitive-terms.example.txt`。
   worktree には `tools/new-bolt.sh` がリンクする)。
4. **再スキャン** — 検出ゼロ(またはすべて判定済み)になるまで 1〜3 を繰り返す。
5. **既に外に出たもの** — push・公開済みの credentials は、置換しても履歴や複製に残る。値を貼り直さずに、
   人間に失効(ローテーション)を依頼する。git 履歴の書き換えは人間の判断で行う。

## 報告の仕方

検出を報告するとき(PR 本文・会話・issue)も値そのものを書かない。「`config/app.yml:12` に GITHUB_TOKEN を検出し、
環境変数に置き換えた」のように、場所と種類と対処だけを書く。

## 検出する種類

- credentials: 秘密鍵ブロック、AWS・GitHub・Slack・OpenAI・Anthropic・Google のキー、JWT、`password=...` のような
  代入、URL に埋め込んだパスワード
- PII: メールアドレス(example ドメイン等は除く)、日本の電話番号、クレジットカード番号(Luhn 検査)、
  マイナンバー(文脈語がある行のみ)、公開 IPv4 アドレス
- 登録語句: `.agents/sensitive-terms.txt` の会社名・顧客名・個人名・社内コード名・社内ドメイン

詳細な規則はスクリプトのテスト(`tools/test-scan-sensitive.sh`)が正。
