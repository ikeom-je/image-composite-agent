# insights — 運用知見の記録(追記式)

## dot-agent の init.sh は jq を前提にする
- 事実: Raspberry Pi OS の開発機に jq が無く、`init.sh` が途中で `jq: command not found` で止まった(記録日 2026-12-29、issue #117)。
- 知見: 新しい開発機で dot-agent を入れる前に `jq --version` を確かめる(`sudo apt-get install -y jq`)。
- 反映: 未反映

## 開発機の grep はシェル関数で、パイプの行頭一致が効かないことがある
- 事実: `grep -rn ... | grep -v "^./docs/..."` で除外が効かなかった。`type grep` は「grep is a function」で、色付けの制御文字が行頭に入る(記録日 2026-12-29)。
- 知見: エージェントが検証に使う grep は `command grep` と書く。スクリプト内(`tools/*.sh`)は関数を引き継がないので影響しない。
- 反映: 未反映

## git check-ignore -q は1パスしか受け付けない
- 事実: `! git check-ignore -q a b` がエラー(終了コード 128)になり、`!` で反転して検証が空振りで通った(記録日 2026-12-29)。
- 知見: 否定付きの検証は、エラーも成功に化ける。パスごとに実行し、終了コード(0=無視される / 1=無視されない)を明示的に比べる。
- 反映: 未反映

## Lambda のユニットテストは requirements-test.txt まで入れた venv で実行する
- 事実: リポジトリ直下の既存 `.venv` に Pillow が無く、`unittest discover` で 18 件が import エラーになった。`lambda/python/requirements.txt` と `requirements-test.txt` を入れた venv では 316 件が成功した(記録日 2026-12-29)。
- 知見: import エラーで落ちたら、まずコードではなく venv を疑う。CI(`ci.yml`)と同じ2つの requirements を入れる。
- 反映: 未反映

## guard-bash は `source .env.local` を毎回確認にする
- 事実: `source .env.local && ENVIRONMENT=dev ./scripts/deploy.sh` は guard-bash が ask を返す。`scripts/deploy.sh` は自分で `.env.local` を読む(記録日 2026-12-29)。
- 知見: エージェントのコマンドに `source .env.local` を書かない。環境は `./scripts/deploy.sh <対象> dev` と第2引数で渡す
  (deploy.sh は `.env.local` を読み込んでから環境を決めるので、前に付けた `ENVIRONMENT=` は `.env.local` の値に負ける)。
- 反映: AGENTS.md「プロジェクト固有」のデプロイ行に反映済み

## agy のヘッドレスレビューはシェルコマンドを実行できない
- 事実: `agy --mode plan -p "...git diff origin/dev...HEAD をレビュー..."` が「command 権限をヘッドレスでは確認できず自動拒否」で出力ゼロのまま終了した(終了コードは 0。記録日 2026-12-29)。
- 知見: agy にレビューさせるときは、差分を `git diff -M origin/<マージ先>...HEAD -- <範囲> > <ファイル>` で書き出し、ファイルを読ませる依頼にする。終了コード 0 でも出力を確かめる。`--dangerously-skip-permissions` で回避しない。
- 反映: 未反映(cross-review スキルの「実証済みの注意点」に足す候補)

## frontend の lint は設定ファイルが無く、CI でも結果を見ていない
- 事実: `cd frontend && npm run lint` は 49 ファイルすべてで `Parsing error: The keyword 'import' is reserved` になる。リポジトリに ESLint の設定ファイルが無く、`ci.yml` の Lint ステップは `continue-on-error: true`(記録日 2026-12-29)。
- 知見: lint の失敗を自分の変更のせいと決めつけない。直すときは設定ファイルを足す別の bolt にする(`npm run lint` は `--fix` 付きで、設定が直ると全ファイルを書き換えうる)。
- 反映: AGENTS.md「プロジェクト固有」の lint 行に反映済み
