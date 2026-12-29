#!/usr/bin/env bash
set -u
set -o pipefail

usage() {
  echo 'Usage: dir-access.sh check | sync | args codex|agy | allowed <path>' >&2
}

error() {
  printf '%s: %s\n' "$LOCATION" "$*" >&2
  return 1
}

warn() {
  printf '%s: 警告: %s\n' "$LOCATION" "$*" >&2
}

lexical_path() {
  local rest="$1" part result=""
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    if [ "$part" = "$rest" ]; then rest=""; else rest=${rest#*/}; fi
    case "$part" in
      ''|.) ;;
      ..) error 'パス要素 .. は使えません'; return 1 ;;
      *) result="$result/$part" ;;
    esac
  done
  NORMALIZED=${result:-/}
}

safe_characters() {
  local LC_ALL=C value="$1" invalid=$'[^a-zA-Z0-9._/@+,:\200-\377-]'
  [[ ! "$value" =~ $invalid ]]
}

normalize() {
  local path="$1" home="${HOME:-}" home_normalized=""
  case "$path" in
    '~/'*)
      path=${path#\~/}
      safe_characters "$path" || { error 'パスに禁止文字があります'; return 1; }
      case "$home" in /*) ;; *) error 'HOME は絶対パスが必要です'; return 1 ;; esac
      safe_characters "$home" || { error 'HOME に禁止文字があります'; return 1; }
      path="$home/$path"
      ;;
    /*) safe_characters "$path" || { error 'パスに禁止文字があります'; return 1; } ;;
    *) error '絶対パスか ~/ で始まるパスが必要です'; return 1 ;;
  esac
  lexical_path "$path" || return 1
  path="$NORMALIZED"
  if [[ "$home" = /* ]]; then
    lexical_path "$home" || return 1
    home_normalized="$NORMALIZED"
  fi
  [ "$path" != / ] && [ "$path" != "$home_normalized" ] || {
    error 'ルートまたは HOME 全体は指定できません'; return 1;
  }
  NORMALIZED="$path"
}

real_path() {
  # cd -P で解決しない: 検索権限の無いディレクトリで失敗し、未作成のパスも扱えないため。
  # 要素を1つずつ辿り、リンクなら残りの要素の前にリンク先を差し込んで解決し直す
  local todo="$1" cur="" comp target depth=0
  while [ -n "$todo" ]; do
    comp=${todo%%/*}
    if [ "$comp" = "$todo" ]; then todo=""; else todo=${todo#*/}; fi
    case "$comp" in
      ''|.) continue ;;
      ..) cur=${cur%/*}; continue ;;
    esac
    if [ -L "$cur/$comp" ]; then
      depth=$((depth + 1))
      [ "$depth" -le 80 ] || { error 'シンボリックリンクを解決できません'; return 1; }
      target=$(readlink "$cur/$comp") || { error 'リンク先を取得できません'; return 1; }
      case "$target" in /*) cur="" ;; esac
      todo="$target${todo:+/$todo}"
    else
      cur="$cur/$comp"
    fi
  done
  REAL=${cur:-/}
}

within() {
  [ "$1" = "$2" ] || [[ "$1" = "$2/"* ]]
}

covered() {
  within "$1" "$3" || within "$1" "$4" || within "$2" "$3" || within "$2" "$4"
}

read_list() {
  local file="$1" kind="$2" line number=0 path mode extra normalized real prefix i nul_prefix
  [ -e "$file" ] || [ -L "$file" ] || return 0
  [ -f "$file" ] && [ -r "$file" ] || { LOCATION="$file"; error 'リストを読めません'; return 1; }
  if IFS= read -r -d '' nul_prefix < "$file"; then
    number=1
    while [[ "$nul_prefix" = *$'\n'* ]]; do
      number=$((number + 1))
      nul_prefix=${nul_prefix#*$'\n'}
    done
    LOCATION="$file:$number"
    error 'NUL文字は使えません'; return 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    number=$((number + 1))
    LOCATION="$file:$number"
    line=${line%%#*}
    path=""; mode=""; extra=""
    IFS=$' \t' read -r path mode extra <<< "$line"
    [ -n "$path" ] || continue
    if [ -n "$extra" ] || { [ "$kind" = deny ] && [ -n "$mode" ]; } ||
       { [ -n "$mode" ] && [ "$mode" != rw ]; }; then
      error '第2欄は allowlist の rw のみ指定できます'; return 1
    fi
    normalize "$path" || return 1
    normalized="$NORMALIZED"
    if [ "$kind" = allow ] && [ ! -d "$normalized" ]; then
      warn "$normalized は存在するディレクトリではないため除外します"
      continue
    fi
    real_path "$normalized" || return 1
    real="$REAL"
    if [ "$real" = / ]; then error 'ルートを指すパスは指定できません'; return 1; fi
    if [ -n "$HOME_REAL" ] && [ "$real" = "$HOME_REAL" ]; then
      error 'HOME 全体を指すパスは指定できません'; return 1
    fi
    case "$path" in
      '~/'*)
        lexical_path "${HOME:-}" || return 1
        prefix="~/${normalized#"${NORMALIZED%/}/"}"
        ;;
      *) prefix="/$normalized" ;;
    esac
    if [ "$kind" = deny ]; then
      DENY_PATH[${#DENY_PATH[@]}]="$normalized"
      DENY_REAL[${#DENY_REAL[@]}]="$real"
      DENY_RULE[${#DENY_RULE[@]}]="$prefix"
    else
      i=0
      while [ "$i" -lt "${#ALLOW_PATH[@]}" ] && [ "${ALLOW_PATH[$i]}" != "$normalized" ]; do i=$((i + 1)); done
      if [ "$i" -eq "${#ALLOW_PATH[@]}" ]; then
        ALLOW_PATH[$i]="$normalized"
        ALLOW_REAL[$i]="$real"
        ALLOW_RULE[$i]="$prefix"
        ALLOW_MODE[$i]="${mode:-read}"
        ALLOW_LOCATION[$i]="$LOCATION"
      elif [ "$mode" = rw ]; then
        ALLOW_MODE[$i]=rw
      fi
    fi
  done < "$file"
}

filter_allow() {
  local i j
  for ((i=0; i<${#ALLOW_PATH[@]}; i++)); do
    LOCATION="${ALLOW_LOCATION[$i]}"
    for ((j=0; j<${#DENY_PATH[@]}; j++)); do
      if covered "${ALLOW_PATH[$i]}" "${ALLOW_REAL[$i]}" "${DENY_PATH[$j]}" "${DENY_REAL[$j]}"; then
        warn "${ALLOW_PATH[$i]} は denylist に該当するため除外します"
        ALLOW_MODE[$i]=disabled
        break
      fi
      if covered "${DENY_PATH[$j]}" "${DENY_REAL[$j]}" "${ALLOW_PATH[$i]}" "${ALLOW_REAL[$i]}"; then
        warn "${ALLOW_PATH[$i]} 配下の deny は Codex・agy・シェルでは強制できません"
      fi
    done
  done
}

emit_records() {
  local i
  for ((i=0; i<${#ALLOW_PATH[@]}; i++)); do
    [ "${ALLOW_MODE[$i]}" != disabled ] || continue
    printf 'allow\t%s\t%s\t%s\n' "${ALLOW_MODE[$i]}" "${ALLOW_PATH[$i]}" "${ALLOW_RULE[$i]}"
  done
  for ((i=0; i<${#DENY_PATH[@]}; i++)); do
    printf 'deny\tdeny\t%s\t%s\n' "${DENY_PATH[$i]}" "${DENY_RULE[$i]}"
  done
}

cleanup_sync() {
  local code=$?
  if [ "$ROLLBACK" = yes ]; then
    if [ "$HAD_SETTINGS" = yes ]; then
      mv -f "$STAGE/original.settings" "$SETTINGS" || code=1
    else
      rm -f "$SETTINGS" || code=1
    fi
    if [ "$HAD_MANAGED" = yes ]; then
      mv -f "$STAGE/original.managed" "$MANAGED" || code=1
    else
      rm -f "$MANAGED" || code=1
    fi
  fi
  rm -rf "$STAGE"
  return "$code"
}

sync_settings() {
  local jq_cmd="${DIR_ACCESS_JQ:-jq}" directory settings_source=/dev/null managed_source=/dev/null counts
  LOCATION=sync
  command -v "$jq_cmd" >/dev/null 2>&1 || { error 'jq が見つかりません'; return 1; }
  case "$SETTINGS" in /*) ;; *) SETTINGS="$PWD/$SETTINGS" ;; esac
  real_path "$SETTINGS" || return 1
  SETTINGS="$REAL"
  directory=$(dirname "$SETTINGS")
  MANAGED="$directory/dir-access.managed.json"
  [ "$SETTINGS" != "$MANAGED" ] || { error '設定と管理記録は別ファイルが必要です'; return 1; }
  HAD_SETTINGS=no; HAD_MANAGED=no; ROLLBACK=no
  if [ -e "$SETTINGS" ] || [ -L "$SETTINGS" ]; then
    [ -f "$SETTINGS" ] || { error '設定が通常ファイルではありません'; return 1; }
    settings_source="$SETTINGS"; HAD_SETTINGS=yes
  fi
  if [ -e "$MANAGED" ] || [ -L "$MANAGED" ]; then
    [ -f "$MANAGED" ] || { error '管理記録が通常ファイルではありません'; return 1; }
    managed_source="$MANAGED"; HAD_MANAGED=yes
  fi
  mkdir -p "$directory" || return 1
  STAGE=$(mktemp -d "$directory/.dir-access.XXXXXX") || return 1
  trap cleanup_sync EXIT
  trap 'exit 1' HUP INT TERM
  emit_records | "$jq_cmd" -Rn '
    reduce inputs as $line ({allow: [], deny: [], additionalDirectories: []};
      ($line | split("\t")) as $e |
      (["Read(" + $e[3] + ")", "Read(" + $e[3] + "/**)"]) as $reads |
      (["Edit(" + $e[3] + ")", "Edit(" + $e[3] + "/**)"]) as $edits |
      if $e[0] == "deny" then .deny += ($reads + $edits)
      else .allow += $reads |
        if $e[1] == "rw" then .allow += $edits | .additionalDirectories += [$e[2]] else . end
      end)
    | map_values(reduce .[] as $v ([]; if index($v) == null then . + [$v] else . end))
  ' > "$STAGE/desired.json" || return 1
  "$jq_cmd" -n --slurpfile settings "$settings_source" --slurpfile managed "$managed_source" \
    --slurpfile desired "$STAGE/desired.json" --arg had_settings "$HAD_SETTINGS" --arg had_managed "$HAD_MANAGED" '
    def strings: type == "array" and all(.[]; type == "string");
    def valid_lists: all([.allow, .deny, .additionalDirectories][]; . == null or strings);
    def dedupe: reduce .[] as $v ([]; if index($v) == null then . + [$v] else . end);
    if ($settings | length) != (if $had_settings == "yes" then 1 else 0 end) or
       ($managed | length) != (if $had_managed == "yes" then 1 else 0 end)
      then error("JSONは1オブジェクトが必要です") else . end |
    (if ($settings | length) == 0 then {} else $settings[0] end) as $s |
    (if ($managed | length) == 0 then {} else $managed[0] end) as $m |
    if ($s | type) != "object" or ($m | type) != "object" then error("JSONオブジェクトが必要です") else . end |
    ($s.permissions // {}) as $p |
    if ($p | type) != "object" or ($p | valid_lists | not) or ($m | valid_lists | not)
      then error("権限と管理記録の配列が不正です") else . end |
    reduce ["allow", "deny", "additionalDirectories"][] as $key
      ({settings: $s, managed: {}};
       (($p[$key] // []) - ($m[$key] // [])) as $manual |
       .settings.permissions[$key] = (($manual + $desired[0][$key]) | dedupe) |
       .managed[$key] = ($desired[0][$key] - $manual))
  ' > "$STAGE/result.json" || return 1
  # 新規作成したファイルは umask の権限になり、600 などにしていた個人設定が読めるようになるため、
  # 元のファイルを権限ごと複製してから中身を書き換える
  if [ "$HAD_SETTINGS" = yes ]; then cp -p "$SETTINGS" "$STAGE/new.settings" || return 1; fi
  "$jq_cmd" '.settings' "$STAGE/result.json" > "$STAGE/new.settings" || return 1
  "$jq_cmd" '.managed' "$STAGE/result.json" > "$STAGE/new.managed" || return 1
  counts=$("$jq_cmd" -r '"allow=\(.allow | length) deny=\(.deny | length) additionalDirectories=\(.additionalDirectories | length)"' "$STAGE/desired.json") || return 1
  if [ "$HAD_SETTINGS" = yes ]; then cp -p "$SETTINGS" "$STAGE/original.settings" || return 1; fi
  if [ "$HAD_MANAGED" = yes ]; then cp -p "$MANAGED" "$STAGE/original.managed" || return 1; fi
  ROLLBACK=yes
  mv -f "$STAGE/new.settings" "$SETTINGS" || return 1
  mv -f "$STAGE/new.managed" "$MANAGED" || return 1
  ROLLBACK=no
  printf '反映: %s\nClaude Code を再起動するか /permissions で確認してください。\n' "$counts"
}

command_name="${1:-}"
case "$command_name" in
  check|sync) [ "$#" -eq 1 ] || { usage; exit 1; } ;;
  args) [ "$#" -eq 2 ] && { [ "$2" = codex ] || [ "$2" = agy ]; } || { usage; exit 1; } ;;
  allowed) [ "$#" -eq 2 ] || { usage; exit 3; } ;;
  *) usage; exit 1 ;;
esac
INVALID_CODE=1
[ "$command_name" != allowed ] || INVALID_CODE=3
LOCATION=dir-access
if [ -n "${DIR_ACCESS_DIR:-}" ]; then
  ALLOW_FILE="$DIR_ACCESS_DIR/allowlist.txt"
  DENY_FILE="$DIR_ACCESS_DIR/denylist.txt"
else
  root=$(git rev-parse --show-toplevel) || exit "$INVALID_CODE"
  worktrees=$(git -c core.quotePath=false worktree list --porcelain) || exit "$INVALID_CODE"
  main_line=${worktrees%%$'\n'*}
  main_root=${main_line#worktree }
  ALLOW_FILE="$main_root/.agents/allowlist.txt"
  DENY_FILE="$root/.agents/denylist.txt"
  # 旧パスだけが残っていると allowlist を空として sync し、登録済みの許可を消してしまうため止める
  if [ -f "$main_root/.agent/allowlist.txt" ] && [ ! -e "$ALLOW_FILE" ]; then
    echo "error: .agent/allowlist.txt を .agents/allowlist.txt に移してください" >&2
    exit "$INVALID_CODE"
  fi
fi
if [ "$command_name" = sync ]; then
  if [ -n "${DIR_ACCESS_CLAUDE_SETTINGS:-}" ]; then SETTINGS="$DIR_ACCESS_CLAUDE_SETTINGS";
  else
    root=$(git rev-parse --show-toplevel) || exit 1
    SETTINGS="$root/.claude/settings.local.json"
  fi
fi

HOME_REAL=""
case "${HOME:-}" in /*) real_path "$HOME" && HOME_REAL="$REAL" ;; esac
ALLOW_PATH=(); ALLOW_REAL=(); ALLOW_RULE=(); ALLOW_MODE=(); ALLOW_LOCATION=()
DENY_PATH=(); DENY_REAL=(); DENY_RULE=()
read_list "$DENY_FILE" deny || exit "$INVALID_CODE"
read_list "$ALLOW_FILE" allow || exit "$INVALID_CODE"
filter_allow
case "$command_name" in
  check)
    for ((i=0; i<${#ALLOW_PATH[@]}; i++)); do
      [ "${ALLOW_MODE[$i]}" != disabled ] || continue
      printf 'allow-%s %s\n' "${ALLOW_MODE[$i]}" "${ALLOW_PATH[$i]}"
    done
    for ((i=0; i<${#DENY_PATH[@]}; i++)); do printf 'deny %s\n' "${DENY_PATH[$i]}"; done
    ;;
  args)
    separator=""
    for ((i=0; i<${#ALLOW_PATH[@]}; i++)); do
      [ "${ALLOW_MODE[$i]}" != disabled ] || continue
      [ "$2" = agy ] || [ "${ALLOW_MODE[$i]}" = rw ] || continue
      printf '%s--add-dir %s' "$separator" "${ALLOW_PATH[$i]}"
      separator=' '
    done
    [ -z "$separator" ] || printf '\n'
    ;;
  allowed)
    LOCATION='allowed:1'
    normalize "$2" || exit 3
    query="$NORMALIZED"
    real_path "$query" || exit 3
    query_real="$REAL"
    if [ "$query_real" = / ] || { [ -n "$HOME_REAL" ] && [ "$query_real" = "$HOME_REAL" ]; }; then
      error 'ルートまたは HOME 全体は判定できません'; exit 3
    fi
    for ((i=0; i<${#DENY_PATH[@]}; i++)); do
      if covered "$query" "$query_real" "${DENY_PATH[$i]}" "${DENY_REAL[$i]}"; then echo deny; exit 2; fi
    done
    mode=none
    for ((i=0; i<${#ALLOW_PATH[@]}; i++)); do
      [ "${ALLOW_MODE[$i]}" != disabled ] || continue
      # deny と違い OR にしない: allowlist 内のリンクを辿って外へ出たパスを許可しないため
      if within "$query" "${ALLOW_PATH[$i]}" && within "$query_real" "${ALLOW_REAL[$i]}"; then
        mode="${ALLOW_MODE[$i]}"
        [ "$mode" != rw ] || break
      fi
    done
    echo "$mode"
    [ "$mode" != none ] || exit 1
    ;;
  sync) sync_settings || exit 1 ;;
esac
exit 0
