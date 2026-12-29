#!/usr/bin/env bash
# 正本 .agents/skills/<name>/ と .agents/agents/<name>.md を、Claude Code が読む .claude/ 配下へ相対シンボリックリンクで出す。
# 使い方: tools/link-agents.sh check   … 過不足・リンク先違いを一覧にして終了コード 1
#         tools/link-agents.sh sync    … リンクを作り直し、正本の無いリンクを消す(リンクでない実体は消さずに 1)
#         どちらも入口(CLAUDE.md は @AGENTS.md を取り込む、GEMINI.md は .agents/harness/antigravity.md へのリンク)と、
#         正本の frontmatter(name が名前と同じ・description がある)を検査する
set -u

usage() { echo "usage: $0 check|sync" >&2; exit 2; }
[ $# -eq 1 ] || usage
mode="$1"
case "$mode" in check|sync) ;; *) usage ;; esac

root="${LINK_AGENTS_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null)}"
[ -n "$root" ] && [ -d "$root" ] || { echo "error: リポジトリのルートが分かりません" >&2; exit 2; }
cd "$root" || exit 2

problems=0
keep_links="${LINK_AGENTS_KEEP_LINKS:-0}"
report() { echo "$1: $2"; problems=1; }

ensure() {
  local link="$1" target="$2"
  if [ -L "$link" ]; then
    [ "$(readlink "$link")" = "$target" ] && return
    if [ "$keep_links" = 1 ]; then
      report "既存のリンクを変更できない" "$link"
      return
    fi
    case "$(readlink "$link")" in
      ../../.agents/*|AGENTS.md|.agents/harness/*) ;;
      *) report "正本と同名の管理外リンクがある(どちらを使うか決めて片方を消す)" "$link"; return ;;
    esac
    if [ "$mode" = sync ]; then
      /bin/rm "$link" && ln -s "$target" "$link" || report "リンクを作り直せない" "$link"
      return
    fi
    report "リンク先が違う" "$link"
  elif [ -e "$link" ]; then
    return
  elif [ "$mode" = sync ]; then
    mkdir -p "$(dirname "$link")" 2>/dev/null && ln -s "$target" "$link" 2>/dev/null || report "リンクを作れない" "$link"
  else
    report "リンクが無い" "$link"
  fi
}

# <dir>: .agents/ を指す管理リンクのうち、名前に対応する正本を指していないものを片付ける。管理外のリンク・実体は扱わない
prune() {
  local dir="$1" entry name expected
  [ -d "$dir" ] || return 0
  for entry in "$dir"/*; do
    [ -L "$entry" ] || continue
    case "$(readlink "$entry")" in ../../.agents/*) ;; *) continue ;; esac
    name="$(basename "$entry")"
    case "$dir" in
      .claude/skills) expected="../../.agents/skills/$name"; [ -f ".agents/skills/$name/SKILL.md" ] || expected= ;;
      *) expected="../../.agents/agents/$name"; case "$name" in *.md) [ -f ".agents/agents/$name" ] || expected= ;; *) expected= ;; esac ;;
    esac
    [ -n "$expected" ] && [ "$(readlink "$entry")" = "$expected" ] && continue
    if [ "$mode" = sync ] && [ "$keep_links" != 1 ]; then /bin/rm "$entry" || report "リンクを消せない" "$entry"; else report "正本に対応しないリンク" "$entry"; fi
  done
}

sync_claude_links() {
  local dir="$1" source="$2" entry name
  if [ -L .claude ] || [ -L "$dir" ]; then
    report "リンク先のディレクトリを変更できない" "$dir"
    return
  fi
  prune "$dir"
  for entry in "$source"/*; do
    case "$source" in
      .agents/skills) [ -f "$entry/SKILL.md" ] || continue ;;
      .agents/agents) [[ "$entry" == *.md ]] && [ -f "$entry" ] || continue ;;
    esac
    name="${entry##*/}"
    ensure "$dir/$name" "../../$entry"
  done
  for entry in "$dir"/*; do
    [ -e "$entry" ] && [ ! -L "$entry" ] || continue
    report "リンクでない実体がある(.agents/ に移して sync する)" "$entry"
  done
}

sync_claude_entry() {
  if [ -L CLAUDE.md ] && [ "$(readlink CLAUDE.md)" = AGENTS.md ]; then
    if [ "$mode" = sync ] && [ "$keep_links" != 1 ]; then
      /bin/rm CLAUDE.md || report "旧形式の入口を消せない" CLAUDE.md
    else
      report "旧形式の入口(AGENTS.md へのリンク。sync で @ 取り込みに移す)" CLAUDE.md
    fi
  fi
  if [ -L CLAUDE.md ]; then
    [ "$(readlink CLAUDE.md)" = AGENTS.md ] || report "リンクでなく @AGENTS.md を取り込むファイルにする" CLAUDE.md
  elif [ -e CLAUDE.md ]; then
    grep -Fqx '@AGENTS.md' CLAUDE.md || report "AGENTS.md を取り込んでいない(@AGENTS.md の行を足す)" CLAUDE.md
    grep -Fqx '@.agents/harness/claude-code.md' CLAUDE.md ||
      report "Claude Code 固有ファイルを取り込んでいない(@.agents/harness/claude-code.md の行を足す)" CLAUDE.md
  elif [ "$mode" = sync ]; then
    (set -C; printf '%s\n' '@AGENTS.md' '@.agents/harness/claude-code.md' > CLAUDE.md) ||
      report "入口を作れない" CLAUDE.md
  else
    report "入口が無い" CLAUDE.md
  fi
}

# <file> <name>: 先頭の frontmatter に name(ファイル・ディレクトリ名と同じ)と空でない description があるか。
# Codex・agy はこの2つでスキルを見つけるので、ハーネスを問わず検査する
check_frontmatter() {
  local file="$1" expected="$2" found
  # YAML を完全には解析しない。CRLF・BOM・引用符・末尾のコメント・複数行(| と >)だけを扱う
  found="$(awk -v bom="$(printf '\357\273\277')" '
    function scalar(v,   q, rest, end) {
      sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v)
      q = substr(v, 1, 1)
      if (q == "\"" || q == "\047") {
        rest = substr(v, 2); end = index(rest, q)
        if (end == 0) return ""
        if (substr(rest, end + 1) !~ /^([[:space:]]+#.*)?[[:space:]]*$/) return ""
        v = substr(rest, 1, end - 1); sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v); return v
      }
      if (v ~ /^#/) return ""
      sub(/[[:space:]]+#.*$/, "", v)
      if (tolower(v) == "null" || v == "~") return ""
      return v
    }
    { sub(/\r$/, "") }
    NR == 1 { sub("^" bom, ""); if ($0 != "---") exit; next }
    $0 == "---" { closed = 1; exit }
    pending { if ($0 ~ /^[[:space:]]*$/) next; if ($0 ~ /^[[:space:]]+[^[:space:]]/) desc = "ok"; pending = 0 }
    /^name:/ { v = $0; sub(/^name:/, "", v); name = scalar(v) }
    /^description:/ {
      v = $0; sub(/^description:[[:space:]]*/, "", v)
      quoted = (v ~ /^["\047]/); v = scalar(v)
      if (!quoted && v ~ /^[>|][-+0-9]*$/) pending = 1; else if (v != "") desc = "ok"
    }
    END { if (closed) print name "\t" desc }
  ' "$file")"
  if [ -z "$found" ]; then report "先頭に frontmatter(--- で始まり --- で閉じる)が無い" "$file"; return; fi
  [ "${found%%$'\t'*}" = "$expected" ] || report "frontmatter の name が名前($expected)と違う" "$file"
  [ "${found#*$'\t'}" = ok ] || report "frontmatter に description が無い" "$file"
}

for skill in .agents/skills/*/SKILL.md; do
  [ -f "$skill" ] || continue
  name="${skill%/SKILL.md}"; check_frontmatter "$skill" "${name##*/}"
done
for definition in .agents/agents/*.md; do
  [ -f "$definition" ] || continue
  name="${definition##*/}"; check_frontmatter "$definition" "${name%.md}"
done

if [ -f .agents/harness/claude-code.md ]; then
  sync_claude_links .claude/skills .agents/skills
  sync_claude_links .claude/agents .agents/agents
  if [ -f AGENTS.md ]; then sync_claude_entry; fi
fi

# agy は GEMINI.md の中の @ を展開しない。
if [ -f AGENTS.md ]; then
  if [ -f .agents/harness/antigravity.md ]; then
    if [ -L GEMINI.md ] || [ ! -e GEMINI.md ]; then ensure GEMINI.md .agents/harness/antigravity.md; else report "agy 固有ファイルへのリンクでない" GEMINI.md; fi
  fi
  # 固有ファイルを消したあとに残った切れたリンクは、agy が読めないので片付ける
  if [ -L GEMINI.md ] && [ ! -e GEMINI.md ] && [ "$(readlink GEMINI.md)" = .agents/harness/antigravity.md ]; then
    if [ "$mode" = sync ] && [ "$keep_links" != 1 ]; then /bin/rm GEMINI.md || report "切れたリンクを消せない" GEMINI.md; else report "リンク先が無い" GEMINI.md; fi
  fi
fi

exit "$problems"
