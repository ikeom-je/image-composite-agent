#!/usr/bin/env bash
# シェル実行の PreToolUse フック(Claude Code の Bash・Codex の Bash・agy の run_command)。critical なコマンド
# (秘密情報に触れる・push とマージ・データを外部へ送る)だけを止める。デプロイや削除は止めない
# (調査からデプロイ・検証まで一気に進め、後から確認する運用のため)。
# 使い方: guard-bash.sh [--format claude|codex|agy]
#   claude(既定): 確認(ask)を返す。auto モードでは秘密情報だけを見る(push などは分類器が判断する)
#   codex・agy: 奏者は push・マージ・外部送信・秘密情報を扱わないので拒否する
# 前置一致の権限ルールでは `git -C <dir> push`・`cat .env`・`curl -d` を拾えないので文字列で判定する。
set -u
set -o pipefail

format=claude
if [ "$#" -ne 0 ]; then
  if [ "$#" -ne 2 ] || [ "$1" != --format ]; then
    printf '%s\n' '使い方: guard-bash.sh [--format claude|codex|agy]' >&2
    exit 2
  fi
  case "$2" in
    claude|codex|agy) format="$2" ;;
    *) printf '%s\n' '未対応の hook 形式です' >&2; exit 2 ;;
  esac
fi

block() {
  # jq の欠落時にも応答できるよう、理由には JSON エスケープが不要な固定文だけを渡す。
  case "$format" in
    claude)
      printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"%s"}}\n' "$1"
      exit 0
      ;;
    codex) printf '%s\n' "$1" >&2; exit 2 ;;
    agy) printf '{"decision":"deny","reason":"%s"}\n' "$1"; exit 0 ;;
  esac
}

internal_error() { block "フックの内部エラーによりコマンドを確認できません"; }

input=$(cat 2>/dev/null) || internal_error
case "$format" in
  claude|codex) selector='.tool_input.command' ;;
  agy) selector='select(.toolCall.name == "run_command") | .toolCall.args.CommandLine' ;;
esac
command=$(printf '%s' "$input" | jq -ers \
  "select(length == 1) | .[0] | $selector | strings | select(index(\"\\u0000\") == null)" 2>/dev/null) ||
  block "フックの入力を解析できないため確認が必要です"

# ヒアドキュメントの本文は、ファイルに書く文章であることが確かな形のときだけ判定から外す
# (本文に「.env」などの語を書いただけで止まらないように)。対象は、1行に cat か tee とファイル名と
# 引用した区切り語(展開が起きない)だけがある形。本文を実行する形(bash <<'W'・cat <<'W' | sh)や、
# 宣言の解釈が分かれる形は外さずに判定する。宣言の行そのものと、終端の無い本文も判定に残す。
# 宣言を認めるのはコマンドの1行目と、外した本文の終端の直後の行だけ(前の行が複数行の引用や別のヒアドキュメントを
# 始めていたり、cat・tee を関数として定義し直していたりすると、その行は本文として実行されないことがあるため)。
without_heredoc_bodies() {
  LC_ALL=C awk '
    BEGIN {
      file = "([A-Za-z0-9_./~+:@%,=-]|\\$[A-Za-z_][A-Za-z0-9_]*|\\$\\{[A-Za-z_][A-Za-z0-9_]*\\})+"
      file = "(" file "|\"" file "\")"
      word = "(\047[A-Za-z_][A-Za-z0-9_]*\047|\"[A-Za-z_][A-Za-z0-9_]*\")"
      here = "<<-?[ \t]*" word
      sp = "[ \t]+"; osp = "[ \t]*"
      form[1] = "^" osp "cat" sp ">>?" osp file sp here osp "$"
      form[2] = "^" osp "cat" sp here sp ">>?" osp file osp "$"
      form[3] = "^" osp "tee(" sp "-a)?" sp file sp here "(" sp ">" osp "/dev/null)?" osp "$"
    }
    BEGIN { eligible = 1 }
    active {
      line = $0
      if (tabs) sub(/^\t+/, "", line)
      if (line == delimiter) { active = 0; body = ""; eligible = 1; next }
      body = body $0 "\n"
      next
    }
    {
      print
      if (!eligible) next
      eligible = 0
      for (n = 1; n <= 3; n++) {
        if ($0 ~ form[n]) {
          match($0, "<<-?[ \t]*" word)
          decl = substr($0, RSTART, RLENGTH)
          tabs = (decl ~ /^<<-/)
          sub(/^<<-?[ \t]*/, "", decl)
          delimiter = substr(decl, 2, length(decl) - 2)
          active = 1
          break
        }
      }
    }
    END { if (active) printf "%s", body }
  '
}

command=$(printf '%s\n' "$command" | without_heredoc_bodies 2>/dev/null) || internal_error

matches() {
  local status
  # grep -q は入力の途中で終了し、pipefail が書き込み側の SIGPIPE まで拾う。
  printf '%s\n' "$1" | grep -E -- "$2" >/dev/null 2>&1
  status=$?
  [ "$status" -le 1 ] || internal_error
  return "$status"
}

b='(^|[^A-Za-z0-9_.])' # process.env.X の .env を秘密情報と誤認しないため . も含める
e='([^A-Za-z0-9_]|$)'
d='([/[:space:]"'"'"']|$)'
secret="$b\\.env$e|\\.(pem|key)$e|credentials[^[:space:]/]*\\.json"
secret="$secret|(^|/)secrets$d|\\.ssh$d|\\.aws$d|\\.gnupg$d|\\.config/gcloud$d|\\.kube$d|\\.config/gh$d"
secret="$secret|\\.docker/config\\.json|\\.netrc|Keychains|\\.credentials\\.json|\\.npmrc|\\.pypirc|\\.git-credentials"
# .env.example は変数名だけを git 管理するひな形なので、その名前だけを取り除いてから判定する。取り除くのは名前が
# そこで終わるときだけ: 引用の外なら直後が空白・区切り記号・行末、引用の中なら直後がその閉じ引用符で、さらにその後ろが
# 空白・区切り記号・行末のとき(.env.example.bak・.env.example".bak"・".env.example backup" は取り除かない)
without_env_example() {
  LC_ALL=C awk '
    function ends(c) { return c == "" || c ~ /[[:space:];|&)<>]/ }
    {
      out = ""; quote = ""; n = length($0); name = ".env.example"; k = length(name)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (substr($0, i, k) == name && (i == 1 || substr($0, i - 1, 1) !~ /[A-Za-z0-9_.]/)) {
          next_c = substr($0, i + k, 1)
          if ((quote == "" && ends(next_c)) || (quote != "" && next_c == quote && ends(substr($0, i + k + 1, 1)))) {
            i += k - 1; continue
          }
        }
        if (quote == "" && c == "\\") { out = out c substr($0, i + 1, 1); i++; continue }
        if (quote == "" && (c == "\"" || c == "\047")) quote = c
        else if (quote != "" && c == quote) quote = ""
        out = out c
      }
      print out
    }
  '
}
scan=$(printf '%s\n' "$command" | without_env_example 2>/dev/null) || internal_error
if matches "$scan" "$secret"; then
  block "秘密情報に触れる可能性のあるコマンドです"
fi

if [ "$format" = claude ]; then
  # auto で ask を返すと分類器より優先され、分類器が許可する操作にも確認が出る。
  mode=$(printf '%s' "$input" | jq -r '.permission_mode // ""' 2>/dev/null) || internal_error
  [ "$mode" != auto ] || exit 0
fi

# BSD sed の置換では \n が改行にならない。
# 単独の & はバックグラウンド実行の区切りにも、2>&1 や URL の一部にもなる。どちらに読んでも止まるよう、
# & で区切った場合と区切らない場合の両方を判定する
segments=$(printf '%s\n' "$command" | awk '
  { line = line $0 "\n" }
  END {
    gsub(/\\\n/, " ", line)
    gsub(/&&|\|\||;|\||\(|\)|`/, "\n", line)
    split_amp = line
    gsub(/&/, "\n", split_amp)
    printf "%s\n%s", line, split_amp
  }' 2>/dev/null) || internal_error

while [ -n "$segments" ]; do
  seg="${segments%%$'\n'*}"
  if [[ "$segments" == *$'\n'* ]]; then segments="${segments#*$'\n'}"
  else segments=''; fi
  seg="${seg#"${seg%%[![:space:]]*}"}"
  while [[ "$seg" =~ ^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+(.*)$ ]]; do
    seg="${BASH_REMATCH[1]}"
  done
  if matches "$seg" '^git([[:space:]].*)?[[:space:]]push([[:space:]]|$)'; then
    block "critical な操作です: git push"
  fi
  if matches "$seg" '^gh([[:space:]].*)?[[:space:]]pr[[:space:]]+merge([[:space:]]|$)'; then
    block "critical な操作です: PR のマージ"
  fi
  if matches "$seg" '^curl[[:space:]]' &&
     matches "$seg" '[[:space:]](-[A-Za-z]*[dFT]|--data|--form|--upload-file|--json)|[[:space:]](-X|--request)[[:space:]=]*(POST|PUT|PATCH)'; then
    block "critical な操作です: curl によるデータ送信"
  fi
  if matches "$seg" '^wget[[:space:]].*--(post|body)-(data|file)'; then
    block "critical な操作です: wget によるデータ送信"
  fi
  if matches "$seg" '^sftp([[:space:]]|$)'; then
    block "critical な操作です: sftp による転送"
  fi
  # 送信先だけを正しく取り出すのは難しい(末尾のオプション・コメント・引用)ので、リモートの指定があれば取得も止める。
  # 引用符とバックスラッシュを除いてから、/ より前に : がある引数(host:path・user@host:path・$HOST:path・rsync://)を探す
  if matches "$seg" '^(scp|rsync)[[:space:]]'; then
    unquoted=${seg//[\"\'\\]/}
    if matches "$unquoted" '[[:space:]][^-/[:space:]][^/[:space:]]*:'; then
      block "critical な操作です: リモートホストとの転送"
    fi
  fi
done
exit 0
