#!/usr/bin/env bash
set -u
set -o pipefail

invalid() { printf '%s\n' 'scan-sensitive: 引数・対象・リストを確認してください' >&2; exit 2; }
command_name="${1:-}"
[ "$#" -gt 0 ] || invalid
shift
mode=files
in_place=no
base=''
case "$command_name" in
  scan)
    case "${1:-}" in
      --staged) [ "$#" -eq 1 ] || invalid; mode=staged; shift ;;
      --diff) [ "$#" -eq 2 ] && [ -n "$2" ] || invalid; mode=diff; base="$2"; shift 2 ;;
      --commits) [ "$#" -ge 2 ] || invalid; mode=commits; shift ;;
      --) shift ;;
      -?*) invalid ;;
    esac
    ;;
  sanitize)
    if [ "${1:-}" = --in-place ]; then in_place=yes; shift; fi
    if [ "${1:-}" = -- ]; then shift
    else case "${1:-}" in -?*) invalid ;; esac
    fi
    [ "$#" -le 1 ] || invalid
    [ "$in_place" != yes ] || [ "$#" -eq 1 ] || invalid
    ;;
  *) invalid ;;
esac

stage=$(mktemp -d "${TMPDIR:-/tmp}/scan-sensitive.XXXXXX" 2>/dev/null) || invalid
replacement=''
trap 'rm -rf "$stage" 2>/dev/null; [ -z "$replacement" ] || rm -f "$replacement" 2>/dev/null' EXIT
trap 'exit 2' HUP INT TERM

if [ -n "${SCAN_SENSITIVE_DIR:-}" ]; then
  terms="$SCAN_SENSITIVE_DIR/sensitive-terms.txt"
  allow="$SCAN_SENSITIVE_DIR/sensitive-allow.txt"
else
  root=$(git rev-parse --show-toplevel 2>/dev/null) || invalid
  worktrees=$(git -c core.quotePath=false worktree list --porcelain 2>/dev/null) || invalid
  main_line=${worktrees%%$'\n'*}
  terms="${main_line#worktree }/.agents/sensitive-terms.txt"
  allow="$root/.agents/sensitive-allow.txt"
  # 旧パスだけが残っていると語句リストを空として扱い、非公開の語句を見逃すため止める
  legacy="${main_line#worktree }/.agent/sensitive-terms.txt"
  if [ -f "$legacy" ] && [ ! -e "$terms" ]; then
    echo "error: .agent/sensitive-terms.txt を .agents/sensitive-terms.txt に移してください" >&2
    exit 2
  fi
fi
for list in "$terms" "$allow"; do
  if [ -e "$list" ] || [ -L "$list" ]; then
    [ -f "$list" ] && [ -r "$list" ] || invalid
  fi
done
export SENSITIVE_TERMS_FILE="$terms" SENSITIVE_ALLOW_FILE="$allow"
export SENSITIVE_COMMAND="$command_name"
export SENSITIVE_COUNT_FILE="$stage/count"

cat > "$stage/detect.awk" <<'AWK' || invalid
function repeat(atom, n,    out,i) {
  out=""; for (i=0;i<n;i++) out=out atom
  return out
}
function chars(value,    i,n,c) {
  n=length(value)
  for (i=1;i<=length(value);i++) {
    c=substr(value,i,1)
    if (c in continuation) n--
  }
  return n
}
function excluded(value,    i) {
  if (index(value,"[REDACTED:")) return 1
  return allowed(value)
}
function allowed(value,    i) {
  for (i=1;i<=na;i++) if (value ~ ("^(" allows[i] ")$")) return 1
  return 0
}
function add(start, size, kind,    value) {
  value=substr(line,start,size)
  if (!size || excluded(value)) return
  span(start+line_offset,size,kind)
}
function span(start,size,kind) {
  ns++; starts[ns]=start; ends[ns]=start+size-1; kinds[ns]=kind
}
function patterns(re, kind,    offset,part,start,size) {
  offset=1
  while (match(substr(line,offset),re)) {
    start=offset+RSTART-1; size=RLENGTH
    if (kind!="OPENAI_KEY" || substr(line,start,7)!="sk-ant-") add(start,size,kind)
    offset=start+size
  }
}
function boundary(start,size,    a,b) {
  a=substr(line,start-1,1); b=substr(line,start+size,2)
  return (start==1 || a !~ /[0-9A-Za-z._-]/) && b !~ /^([0-9]|\.[0-9])/
}
function placeholder(value,    v) {
  v=tolower(value)
  return v ~ /^[$<]/ || v ~ /(process\.env|os\.environ|xxx|changeme|example|dummy|placeholder|your_)/
}
function assignments(    offset,start,part,q,v,n) {
  offset=1
  while (match(tolower(substr(line,offset)), /[a-z0-9_.-]*(password|passwd|pwd|secret|token|api_?key|access_?key|private_?key)["\047]?[[:space:]]*[:=][[:space:]]*/)) {
    start=offset+RSTART+RLENGTH-1
    part=substr(line,start); q=substr(part,1,1); n=0
    if (q=="\"" || q=="\047") {
      start++; part=substr(line,start)
      if (match(part,/^[^"\047[:space:]]+/) && substr(part,RLENGTH+1,1)==q) n=RLENGTH
    } else if (match(part,/^[!-~]+/)) {
      n=RLENGTH; v=substr(part,1,n)
      if (match(v,/["\047,;]/)) n=RSTART-1
      if (substr(part,n+1,1) ~ /[^[:space:]"\047,;]/) n=0
    }
    v=substr(line,start,n)
    if (n>=8 && v !~ /[^ -~]/ && !placeholder(v)) add(start,n,"SECRET_ASSIGN")
    offset=start+(n?n:1)
  }
}
function urls(    offset,start,size,value,col) {
  offset=1
  while (match(substr(line,offset),/[a-z][a-z0-9+.-]*:\/\/[A-Za-z0-9._%-]+:[^]\/@[:space:]"\047<>(),;]+@/)) {
    start=offset+RSTART-1; size=RLENGTH; value=substr(line,start,size)
    col=index(value,"://")+3
    col+=index(substr(value,col),":")
    add(start+col-1,size-col,"URL_CREDENTIAL")
    offset=start+size
  }
}
function emails(    offset,start,size,value,domain,prefix) {
  offset=1
  # RFC の全文字は許さない: curl の -d@file や -F name=@file をメールと誤認するため
  while (match(substr(line,offset),/[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z][A-Za-z]+/)) {
    start=offset+RSTART-1; size=RLENGTH; value=tolower(substr(line,start,size))
    domain=substr(value,index(value,"@")+1)
    prefix=substr(line,1,start-1)
    # URL の user:password@host はメールではない(URL_CREDENTIAL がパスワードだけを扱う)
    if (prefix !~ /[a-z][a-z0-9+.-]*:\/\/[^\/@[:space:]]*$/ && domain !~ /\.(csv|sql|json|txt|log|ya?ml|png|jpe?g|gz|tgz|zip|tar|xml|html?|js|ts)$/ && value !~ /^noreply@/ && domain !~ /^(example\.(com|org|net)|localhost|users\.noreply\.github\.com)$/ && domain !~ /\.(invalid|test)$/)
      add(start,size,"EMAIL")
    offset=start+size
  }
}
function numbers(re,kind,    offset,start,size,value,digits,n,i,total,digit,ok) {
  offset=1
  while (match(substr(line,offset),re)) {
    start=offset+RSTART-1; size=RLENGTH; value=substr(line,start,size)
    digits=value; gsub(/[^0-9]/,"",digits); n=length(digits); ok=boundary(start,size)
    if (kind=="PHONE_JP") {
      if (substr(value,1,1)!="+") ok=ok && (n==10 || n==11)
      else ok=ok && (n==11 || n==12)
    } else if (kind=="CREDIT_CARD") {
      total=0
      for (i=n;i>=1;i--) {
        digit=substr(digits,i,1)+0
        if ((n-i)%2==1) { digit*=2; if (digit>9) digit-=9 }
        total+=digit
      }
      ok=ok && n>=15 && n<=16 && total%10==0
    } else ok=ok && (index(line,"マイナンバー") || index(line,"個人番号"))
    if (ok) add(start,size,kind)
    offset=start+size
  }
}
function ips(    offset,start,size,value,n,a,i,ok) {
  offset=1
  while (match(substr(line,offset),/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
    start=offset+RSTART-1; size=RLENGTH; value=substr(line,start,size)
    n=split(value,a,".")
    ok=(start==1 || substr(line,start-1,1) !~ /[0-9.]/) && substr(line,start+size,1) !~ /[0-9.]/
    for (i=1;i<=n;i++) if (a[i]+0>255) ok=0
    if (a[1]==0 || a[1]==10 || a[1]==127 || (a[1]==172 && a[2]>=16 && a[2]<=31) || \
      (a[1]==192 && a[2]==168) || (a[1]==192 && a[2]==0 && a[3]==2) || \
      (a[1]==198 && a[2]==51 && a[3]==100) || (a[1]==203 && a[2]==0 && a[3]==113)) ok=0
    if (ok) add(start,size,"IPV4")
    offset=start+size
  }
}
function term_matches(    i,offset,start,low) {
  low=tolower(line)
  for (i=1;i<=nt;i++) {
    offset=1
    while ((start=index(substr(low,offset),terms[i]))>0) {
      start+=offset-1; add(start,length(terms[i]),"TERM"); offset=start+1
    }
  }
}
function masked(value,    i,start,size,best,bsize,out,offset,low,finish,changed,search) {
  out=""; offset=1; low=tolower(value)
  while (offset<=length(value)) {
    best=0; bsize=0
    for (i=1;i<=nt;i++) {
      start=index(substr(low,offset),terms[i]); size=length(terms[i])
      if (start && (!best || start<best || (start==best && size>bsize))) { best=start; bsize=size }
    }
    if (!best) return out substr(value,offset)
    start=offset+best-1
    finish=start+bsize-1
    do {
      changed=0
      for (i=1;i<=nt;i++) {
        search=start
        while ((best=index(substr(low,search),terms[i]))>0) {
          best+=search-1
          if (best>finish) break
          size=best+length(terms[i])-1
          if (size>finish) { finish=size; changed=1 }
          search=best+1
        }
      }
    } while (changed)
    out=out substr(value,offset,start-offset) "[REDACTED:TERM]"; offset=finish+1
  }
  return out
}
function report(kind,size,num) {
  printf "%s:%d: %s (len=%d)\n", safe_path,num,kind,size
  found=1
}
function priority(kind) {
  if (kind=="PRIVATE_KEY") return 4
  if (kind=="TERM") return 1
  if (kind ~ /^(EMAIL|PHONE_JP|CREDIT_CARD|MY_NUMBER|IPV4)$/) return 2
  return 3
}
function emit(    i,j,tmp,start,finish,kind,out,offset) {
  for (i=2;i<=ns;i++) {
    j=i
    while (j>1 && starts[j]<starts[j-1]) {
      tmp=starts[j]; starts[j]=starts[j-1]; starts[j-1]=tmp
      tmp=ends[j]; ends[j]=ends[j-1]; ends[j-1]=tmp
      tmp=kinds[j]; kinds[j]=kinds[j-1]; kinds[j-1]=tmp; j--
    }
  }
  out=""; offset=1; i=1
  while (i<=ns) {
    start=starts[i]; finish=ends[i]; kind=kinds[i]; i++
    while (i<=ns && starts[i]<=finish) {
      if (ends[i]>finish) finish=ends[i]
      if (priority(kinds[i])>priority(kind)) kind=kinds[i]
      i++
    }
    if (command_name=="scan") report(kind,chars(substr(line,start,finish-start+1)),line_number)
    else { out=out substr(line,offset,start-offset) "[REDACTED:" kind "]"; sanitized++ }
    offset=finish+1
  }
  if (command_name=="sanitize") printf "%s",out substr(line,offset)
}
function keys(    offset,start,size,marker,tail,finish,first,last,i,num,value) {
  offset=1; first=1
  while (match(substr(text,offset),/-----BEGIN [A-Z ]*PRIVATE KEY-----/)) {
    start=offset+RSTART-1; size=RLENGTH
    marker=substr(text,start,size); sub(/BEGIN/,"END",marker)
    tail=substr(text,start+size)
    finish=index(tail,marker)
    if (finish) finish=start+size+finish+length(marker)-2
    else finish=length(text)
    while (first<line_count && line_starts[first+1]<=start) first++
    last=first
    while (last<line_count && line_starts[last+1]<=finish) last++
    value=substr(text,start,finish-start+1)
    if (index(lines[first],"sensitive-scan:allow") || index(lines[first],"[REDACTED:") || allowed(value)) {
      # 除外した BEGIN 行のブロックは飛ばさない: 後続に本物の鍵があると見逃すため
      offset=start+size; continue
    }
    {
      if (command_name=="sanitize") span(start,finish-start+1,"PRIVATE_KEY")
      else {
        num=0
        for (i=first;i<=last;i++) if (all_lines || (i in selected)) { num=i; break }
        if (num) report("PRIVATE_KEY",chars(value),num)
      }
    }
    offset=finish+1
  }
}
BEGIN {
  command_name=ENVIRON["SENSITIVE_COMMAND"]
  for (i=128;i<=191;i++) continuation[sprintf("%c",i)]=1
  file=ENVIRON["SENSITIVE_ALLOW_FILE"]
  while ((getline value < file)>0) {
    sub(/\r$/,"",value)
    if (value ~ /^[ \t]*(#|$)/) continue
    allows[++na]=value
    dummy=("" ~ ("^(" value ")$"))
  }
  close(file)
  file=ENVIRON["SENSITIVE_TERMS_FILE"]
  while ((getline value < file)>0) {
    sub(/\r$/,"",value)
    if (value ~ /^[ \t]*(#|$)/) continue
    terms[++nt]=tolower(value)
  }
  close(file)
  safe_path=masked(ENVIRON["SENSITIVE_PATH"])
  file=ENVIRON["SENSITIVE_LINES"]
  all_lines=(file=="")
  if (!all_lines) { while ((getline value < file)>0) selected[value]=1; close(file) }
  az="[A-Za-z0-9_-]"; an="[A-Za-z0-9]"
  aws="(AKIA|ASIA)" repeat("[A-Z0-9]",16)
  gh="gh[pousr]_" repeat(an,36) "|github_pat_" repeat("[A-Za-z0-9_]",22) "[A-Za-z0-9_]*"
  slack="xox[abprs]-" repeat("[A-Za-z0-9-]",10) "[A-Za-z0-9-]*"
  ant="sk-ant-" repeat(az,20) az "*"
  openai="sk-(proj-)?" repeat(az,20) az "*"
  google="AIza" repeat(az,35)
  jwt="eyJ" repeat(az,8) az "*\\." repeat(az,8) az "*\\." repeat(az,8) az "*"
  short_digits="[0-9]" repeat("[0-9]?",3)
  phone="0" short_digits "-" short_digits "-" repeat("[0-9]",4) "|0[789]0" repeat("[0-9]",8) \
    "|\\+81[- ]?" short_digits "[- ]?" short_digits "[- ]?" repeat("[0-9]",4)
  card="[3-6](" repeat("[0-9]",14) "[0-9]?|" repeat("[0-9]",3) \
    repeat("[ -]" repeat("[0-9]",4),2) "[ -]" repeat("[0-9]",3) "[0-9]?)"
}
{
  if (FNR>1) text=text "\n"
  line_starts[FNR]=length(text)+1; lines[FNR]=$0; line_count=FNR
  text=text $0
}
END {
  if (line_count && ENVIRON["SENSITIVE_FINAL_NL"]=="yes") text=text "\n"
  keys()
  for (line_number=1;line_number<=line_count;line_number++) {
    line=lines[line_number]
    if ((!all_lines && !(line_number in selected)) || index(line,"sensitive-scan:allow")) continue
    if (command_name=="scan") { ns=0; line_offset=0 }
    else line_offset=line_starts[line_number]-1
    patterns(aws,"AWS_KEY"); patterns(gh,"GITHUB_TOKEN"); patterns(slack,"SLACK_TOKEN")
    patterns(ant,"ANTHROPIC_KEY"); patterns(openai,"OPENAI_KEY"); patterns(google,"GOOGLE_KEY"); patterns(jwt,"JWT")
    assignments(); urls(); emails()
    numbers(phone,"PHONE_JP"); numbers(card,"CREDIT_CARD"); numbers(repeat("[0-9]",12),"MY_NUMBER")
    ips(); term_matches()
    if (command_name=="scan") emit()
  }
  if (command_name=="sanitize") { line=text; emit() }
  if (command_name=="sanitize") print sanitized+0 > ENVIRON["SENSITIVE_COUNT_FILE"]
  if (command_name=="scan" && found) exit 1
}
AWK

export SENSITIVE_PATH='' SENSITIVE_LINES=''
LC_ALL=C awk -f "$stage/detect.awk" /dev/null > /dev/null 2>"$stage/error" || invalid
result=0
process() {
  local source="$1" label="$2" selected="${3:-}" code count
  case "$source" in -*) source="./$source" ;; esac
  [ -f "$source" ] && [ -r "$source" ] || invalid
  LC_ALL=C tr -d '\000' < "$source" > "$stage/text" 2>"$stage/error" || invalid
  cmp -s "$source" "$stage/text"; code=$?
  [ "$code" -le 1 ] || invalid
  if [ "$code" -eq 0 ]; then
    export SENSITIVE_PATH="$label" SENSITIVE_LINES="$selected"
    export SENSITIVE_FINAL_NL=no
    if [ -s "$source" ] && [ -z "$(tail -c 1 "$source")" ]; then SENSITIVE_FINAL_NL=yes; fi
    # ファイル名を awk の引数にしない: name=value 形式を変数代入と解釈して標準入力を読むため
    LC_ALL=C awk -f "$stage/detect.awk" < "$source" > "$stage/output" 2>"$stage/error"
    code=$?
    [ "$code" -le 1 ] || invalid
    [ "$code" -eq 0 ] || result=1
  else
    printf '0\n' > "$stage/count" || invalid
    if [ "$command_name" = sanitize ]; then cp "$source" "$stage/output" 2>"$stage/error" || invalid
    else : > "$stage/output" || invalid
    fi
  fi
  if [ "$in_place" = yes ]; then
    [ ! -L "$source" ] || invalid
    replacement=$(mktemp "$(dirname "$source")/.scan-sensitive.XXXXXX" 2>"$stage/error") || invalid
    cp -p "$source" "$replacement" 2>"$stage/error" &&
      cat "$stage/output" > "$replacement" 2>"$stage/error" &&
      mv -f "$replacement" "$source" 2>"$stage/error" || invalid
    replacement=''
  else
    cat "$stage/output" || invalid
  fi
  if [ "$command_name" = sanitize ]; then
    IFS= read -r count < "$stage/count" || invalid
    printf 'sanitized: %s\n' "$count" >&2
  fi
}

scan_changes() {
  local snapshot="$1" path file_mode rest source
  shift
  local diff_options=(--no-ext-diff --no-textconv --no-renames --text --no-color)
  git --literal-pathspecs "$@" "${diff_options[@]}" --name-only -z -- > "$stage/files" 2>"$stage/error" || invalid
  while IFS= read -r -d '' path; do
    case "$mode" in
      staged)
        git --literal-pathspecs ls-files --stage -- "$path" > "$stage/entry" 2>"$stage/error" || invalid
        source=":$path"
        ;;
      commits)
        git --literal-pathspecs ls-tree "$snapshot" -- "$path" > "$stage/entry" 2>"$stage/error" || invalid
        source="$snapshot:$path"
        ;;
      diff)
        [ -f "$path" ] && [ ! -L "$path" ] || continue
        ;;
    esac
    if [ "$mode" != diff ]; then
      IFS=' ' read -r file_mode rest < "$stage/entry" || continue
      case "$file_mode" in 100644|100755) ;; *) continue ;; esac
    fi
    git --literal-pathspecs "$@" "${diff_options[@]}" --unified=0 --output-indicator-new=+ -- "$path" > "$stage/patch" 2>"$stage/error" || invalid
    awk '
      /^@@ / { split($3,a,","); number=substr(a[1],2)+0; hunk=1; next }
      hunk && /^\+/ { print number; number++; next }
      hunk && /^ / { number++ }
    ' "$stage/patch" > "$stage/lines" || invalid
    [ -s "$stage/lines" ] || continue
    if [ "$mode" != diff ]; then
      git cat-file blob "$source" > "$stage/blob" 2>"$stage/error" || invalid
      process "$stage/blob" "$path" "$stage/lines"
    else
      process "$path" "$path" "$stage/lines"
    fi
  done < "$stage/files"
}

if [ "$mode" = files ]; then
  if [ "$#" -eq 0 ]; then
    cat > "$stage/stdin" || invalid
    process "$stage/stdin" '-'
  else
    for path in "$@"; do process "$path" "$path"; done
  fi
else
  root=$(git rev-parse --show-toplevel 2>/dev/null) || invalid
  cd "$root" || invalid
  case "$mode" in
    staged) scan_changes '' diff --cached ;;
    commits)
      git rev-list "$@" -- > "$stage/commits" 2>"$stage/error" || invalid
      while IFS= read -r commit; do
        [[ "$commit" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || invalid
        # 親のないコミットやマージで導入された行も、検査対象に含める必要がある。
        scan_changes "$commit" diff-tree --root --diff-merges=first-parent -r --no-commit-id "$commit"
      done < "$stage/commits"
      ;;
    diff)
      git rev-parse --verify --end-of-options "$base^{commit}" > /dev/null 2>&1 || invalid
      scan_changes '' diff "$base"
      git ls-files --others --exclude-standard -z > "$stage/files" 2>"$stage/error" || invalid
      while IFS= read -r -d '' path; do
        [ -f "$path" ] && [ ! -L "$path" ] || continue
        process "$path" "$path"
      done < "$stage/files"
      ;;
  esac
fi
exit "$result"
