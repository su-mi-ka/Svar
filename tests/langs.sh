#!/usr/bin/env bash
# Languages (0.24.0). One table drives the parser, the runner and --langs. Every row must reach its command with the
# code in a file of the right name: checked with stand-in commands for every row and alias, then with the real commands
# this machine has. No Python.
#   SVAR_LANGS_REAL=0        skip the part that runs real interpreters
#   SVAR_LANGS_SKIP="a b"    skip these languages in that part
# 言語の表（0.24.0）の柵。読む所も走らせる所も --langs も、同じ一つの表を読む。表の全部の行と別名が、その言語の道具へ、
# 正しい名前のファイルで届くことを偽の道具で確かめ、この機体に在る本物でも一度走らせる。Python を使わない。
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
t=$(mktemp -d "${TMPDIR:-/tmp}/svarlangs.XXXXXX")
trap 'rm -rf -- "$t"' EXIT
cd "$t"
unset SVAR_AS SVAR_IN SVAR_AUTO SVAR_BRIEF
export SVAR_LANG=en
N=0
fail() { echo "落ちた: langs $*" >&2; exit 1; }
onwin=0; case $(uname -s) in MINGW*|MSYS*|CYGWIN*) onwin=1 ;; esac
line_of() { grep -F -- "\"name\":\"$1\"," "$2" | head -n 1 || true; }

# --- 1. 表: --langs は一行に一言語。名前と別名は一つずつで、組み込みの呼び出しとも、SVAR_ の設定の名とも重ならない
# --- 1. The table: one language per line of --langs; every name and alias is unique and shadows nothing
bash "$svar" --langs >langs.jsonl || fail "--langs: exit $?"
re='^\{"lang":"([a-z0-9]+)","aliases":\[([^]]*)\],"suffix":"([^"]*)","how":"([a-z]+)","commands":"([^"]*)","found":(null|".+")\}$'
names=(); declare -A SUF=() HOW=() CMDS=() ALI=() FOUND=() SEEN=()
while IFS= read -r l; do
  [[ $l =~ $re ]] || fail "--langs: a line is not of the documented shape: $l"
  n=${BASH_REMATCH[1]}; names+=("$n")
  ALI[$n]=${BASH_REMATCH[2]//\"/}; SUF[$n]=${BASH_REMATCH[3]}; HOW[$n]=${BASH_REMATCH[4]}
  CMDS[$n]=${BASH_REMATCH[5]}; FOUND[$n]=${BASH_REMATCH[6]}
done <langs.jsonl
[[ "${names[*]:0:4}" == "sh wsl py node" ]] || fail "--langs: the four built-in calls do not come first: ${names[*]:0:4}"
((${#names[@]} >= 41)) || fail "--langs: only ${#names[@]} languages"
reserved=' AS AUTO BRIEF EACH_MAX EXPAND_DEPTH EXPAND_MAX IN INDEX ITEM LANG MAX NODE PAR PIPE_OUT PYTHON SELF SERVE_WAIT TX_UP TX_UP_DIR USER_BASH_ENV VERSION WSL_DISTRO LANGS_REAL LANGS_SKIP FAIL_FAST MUT_SUITE MUT_TIMEOUT '
for n in "${names[@]}"; do
  for a in "$n" ${ALI[$n]//,/ }; do
    [[ -z ${SEEN[$a]-} ]] || fail "the name '$a' is in the table twice (${SEEN[$a]} and $n)"
    SEEN[$a]=$n
    case $a in say|read|write|svar) fail "the name '$a' shadows a built-in call" ;; esac
  done
  [[ ${HOW[$n]} == builtin || $reserved != *" ${n^^} "* ]] || fail "SVAR_${n^^} is a setting, so '$n' could not be overridden"
done
N=$((N + 1))
# 組み込みの別名も読める / the aliases of the built-in calls parse too
printf '%s\n' 'As t, plz.' 'a = python("1")' 'b = js("1")' 'c = linux("true")' >p.svar
bash "$svar" --plan p.svar >p.out 2>&1 || fail "the aliases python, js, linux do not parse: $(head -c 300 p.out)"
N=$((N + 1))

# --- 2. 偽の道具: 表の全部の行と別名が、道具へ届く。中身はファイルで渡り、引数には載らない
# --- 2. Stand-ins: every row and alias reaches its command; the code is in the file, never among the arguments
mkdir stub
cat >stub/run <<'E'
#!/usr/bin/env bash
# a stand-in for an interpreter: says how it was called and what the file it was handed holds
last=${!#}; n=$(($# - 1))
m=$(grep -ao 'MARK-[A-Za-z0-9_]*' "$last" | head -n 1) || true
h=$(head -c 5 "$last" | od -An -tx1 | tr -d ' \n')
printf 'STUB args=[%s] file=%s mark=%s head=%s\n' "${*:1:n}" "${last##*[/\\]}" "$m" "$h"
E
cat >stub/cc <<'E'
#!/usr/bin/env bash
# a stand-in for a compiler, called as  cc [args…] -o BIN SRC : writes a program that says how it was built
n=$#; src=${!n}; bin=${@:n-1:1}; flag=${@:n-2:1}
[[ $flag == -o ]] || { echo "stand-in compiler: expected -o before the output, got '$flag'" >&2; exit 64; }
m=$(grep -ao 'MARK-[A-Za-z0-9_]*' "$src" | head -n 1) || true
printf '#!/usr/bin/env bash\necho "STUB args=[%s] file=%s mark=%s head=built"\n' "${*:1:n-3}" "${src##*[/\\]}" "$m" >"$bin"
chmod +x "$bin"
E
chmod +x stub/run stub/cc
stubenv=()
{
  echo 'As t, plz.'
  for n in "${names[@]}"; do
    [[ ${HOW[$n]} == builtin ]] && continue
    if [[ ${HOW[$n]} == build ]]; then stubenv+=("SVAR_${n^^}=$t/stub/cc"); else stubenv+=("SVAR_${n^^}=$t/stub/run"); fi
    printf 'l_%s = %s("MARK-%s")\n' "$n" "$n" "$n"
    for a in ${ALI[$n]//,/ }; do printf 'a_%s = %s("MARK-%s")\n' "$a" "$a" "$a"; done
  done
} >all.svar
rc=0; env "${stubenv[@]}" bash "$svar" all.svar >all.out 2>all.err || rc=$?
[[ $rc == 0 ]] || { tail -n 5 all.out | cut -c1-600; fail "the run with stand-ins: exit $rc ($(head -c 300 all.err))"; }
check_stub() { # check_stub 行の名 言語 印に書いた名
  local l o first w want sfx mark head
  l=$(line_of "$1" all.out)
  [[ $l == *'"state":"ok"'* ]] || fail "$1 ($2) did not reach its command: ${l:0:400}"
  [[ $l =~ \"out\":\"([^\"]*)\" ]] || fail "$1 ($2): no output"
  o=${BASH_REMATCH[1]}
  first=${CMDS[$2]%%;*}; read -r -a w <<<"$first"; want="${w[*]:1}"
  [[ $o == "STUB args=[$want] "* ]] || fail "$1 ($2): the command was not called with '$want' and then the file: $o"
  sfx=${SUF[$2]}; mark="MARK-$3"; head=4d41524b2d
  case $2 in
    cs) sfx=.csx ;;             # stub/run stands in for the first candidate, dotnet-script
    pwsh) head=efbbbf2467 ;;   # BOM, then the statement that makes the output UTF-8
    php) head=3c3f706870 ;;    # <?php
    cmd) if ((onwin)); then sfx=_run.cmd mark='' head=406563686f; fi ;;   # the wrapper that sets and restores the code page
  esac
  [[ ${HOW[$2]} == build ]] && head=built
  [[ $o =~ \ file=svar_[0-9]+${sfx//./\\.}\ mark=${mark}\ head=${head}$ ]] || fail "$1 ($2): wrong file, content or first bytes (want suffix $sfx, mark '$mark', head $head): $o"
  N=$((N + 1))
}
for n in "${names[@]}"; do
  [[ ${HOW[$n]} == builtin ]] && continue
  check_stub "l_$n" "$n" "$n"
  for a in ${ALI[$n]//,/ }; do check_stub "a_$a" "$n" "$a"; done
done
# --langs も SVAR_<名> を見る / --langs honours SVAR_<NAME> too
l=$(env SVAR_ZIG="$t/stub/run" bash "$svar" --langs | grep -F '"lang":"zig"')
[[ $l == *'"found":"'*'/stub/run"'* ]] || fail "--langs does not show the command given in SVAR_ZIG: $l"
N=$((N + 1))
# First-position PowerShell declarations can follow comments or attributes. Keep their original bytes.
cat >headers.svar <<'EOF'
As t, plz.
comment = pwsh <<'PS'
<# MARK-comment #>
using namespace System
[Console]::WriteLine("header-ok")
PS
attribute = pwsh <<'PS'
[OutputType([string])]
param([string]$value = "MARK-attribute")
Write-Output $value
PS
EOF
env SVAR_PWSH="$t/stub/run" bash "$svar" headers.svar >headers.out || fail "PowerShell header fixture"
[[ $(line_of comment headers.out) == *'head=efbbbf3c23'* ]] || fail "text before the leading PowerShell block comment"
[[ $(line_of attribute headers.out) == *'head=efbbbf5b4f'* ]] || fail "text before the PowerShell parameter attribute"
N=$((N + 2))
# The dotnet CLI takes a .cs file directly. The script hosts take a .csx file.
mkdir cs-hosts
printf '%s\n' 'As t, plz.' 'x = cs("MARK-CS")' >csfile.svar
for host in dotnet csi; do
  cp stub/run "cs-hosts/$host"; chmod +x "cs-hosts/$host"
  if [[ $host == dotnet ]]; then suffix=.cs; else suffix=.csx; fi
  meta=$(env SVAR_CS="$t/cs-hosts/$host" bash "$svar" --langs | grep -F '"lang":"cs"')
  [[ $meta == *"\"suffix\":\"$suffix\""* ]] || fail "$host: --langs suffix: $meta"
  env SVAR_CS="$t/cs-hosts/$host" bash "$svar" csfile.svar >csfile.out || fail "$host: cannot run C#"
  [[ $(line_of x csfile.out) == *"args=[] file=svar_0$suffix mark=MARK-CS"* ]] || fail "$host: file or arguments"
  N=$((N + 2))
done
# 候補は書いた順。見つかった候補の引数を使う / candidates are tried in order, each with its own arguments
mkdir pathbin
cp stub/run pathbin/scala-cli; chmod +x pathbin/scala-cli
printf '%s\n' 'As t, plz.' 'x = scala("MARK-scala")' >q.svar
PATH="$t/pathbin:$PATH" bash "$svar" q.svar >q.out 2>&1 || fail "scala through PATH: exit $? ($(tail -n 2 q.out | cut -c1-300))"
l=$(line_of x q.out); [[ $l == *'STUB args=[run] file=svar_0.scala mark=MARK-scala'* ]] || fail "the first candidate (scala-cli run) was not used: ${l:0:300}"
N=$((N + 1))
if ! type -P kotlinc >/dev/null 2>&1; then
  cp stub/run pathbin/kotlin; chmod +x pathbin/kotlin
  printf '%s\n' 'As t, plz.' 'x = kotlin("MARK-kotlin")' >q.svar
  PATH="$t/pathbin:$PATH" bash "$svar" q.svar >q.out 2>&1 || fail "kotlin through PATH: exit $?"
  l=$(line_of x q.out); [[ $l == *'STUB args=[] file=svar_0.kts mark=MARK-kotlin'* ]] || fail "the second candidate (kotlin, no arguments) was not used: ${l:0:300}"
  N=$((N + 1))
fi

# --- 3. 読みの決まり: @strict は sh と wsl だけ・注釈だけの中身は断る（注釈の印は言語ごと）・知らない名は断る
# --- 3. Reading: @strict is for sh and wsl; a body of comments only is refused, by each language's own comment sign
refuse() { # refuse 文 期待する文の一部
  printf '%s\n' 'As t, plz.' "$1" >r.svar
  rc=0; env "${stubenv[@]}" bash "$svar" r.svar >r.out 2>&1 || rc=$?
  [[ $rc == 2 ]] || fail "'$1' was not refused before running (exit $rc)"
  grep -Fq -- "$2" r.out || fail "'$1' was refused with another reason: $(head -c 300 r.out)"
  N=$((N + 1))
}
refuse '@strict x = perl("1")' '@strict supports only sh and wsl'
refuse 'x = ruby("# only a comment")' 'only blank lines or comments'
refuse 'x = lua("-- only a comment")' 'only blank lines or comments'
refuse 'x = go("// only a comment")' 'only blank lines or comments'
refuse 'x = cmd(":: only a comment")' 'only blank lines or comments'
refuse 'x = cobol("DISPLAY 1.")' "Unknown call 'cobol'"
# ほかの言語の注釈の印は、その言語では中身 / another language's comment sign is code here
printf '%s\n' 'As t, plz.' 'x = go("# MARK-go is not a comment in Go")' 'y = lua("// MARK-lua")' >r.svar
env "${stubenv[@]}" bash "$svar" r.svar >r.out 2>&1 || fail "a body that starts with another language's comment sign was refused: $(tail -n 1 r.out | cut -c1-300)"
N=$((N + 1))

# --- 4. 道具が無い言語は、終了 127 で、差し替える環境変数の名を言う。拾い直しで別の道へ行ける
# --- 4. A language whose command is not installed ends with 127 and names the variable to set; a rescue can take over
miss=''
for n in "${names[@]}"; do if [[ ${HOW[$n]} != builtin && ${FOUND[$n]} == null ]]; then miss=$n; break; fi; done
if [[ -n $miss ]]; then
  printf '%s\n' 'As t, plz.' "x = $miss(\"MARK\")" 'y = x!.sh("echo another way")' >m.svar
  rc=0; bash "$svar" m.svar >m.out 2>&1 || rc=$?
  l=$(line_of x m.out)
  [[ $rc == 0 && $l == *'"state":"err","code":127'* && $l == *"SVAR_${miss^^}"* ]] || fail "$miss is not installed, but the step did not say so (exit $rc): ${l:0:400}"
  N=$((N + 1))
else
  echo "langs: every language of the table is installed here, so the 'not installed' case was not checked" >&2
fi

# --- 5. 本物: この機体に在る道具で、一度ずつ走らせる
# --- 5. Real: once with each command this machine has
real=()
if [[ ${SVAR_LANGS_REAL:-1} != 0 ]]; then
  declare -A BODY=()
  BODY[ruby]='puts "real-ruby"'
  BODY[perl]='print "real-perl\n";'
  BODY[php]='echo "real-php\n";'
  BODY[lua]='print("real-lua")'
  BODY[rscript]='cat("real-rscript\n")'
  BODY[julia]='println("real-julia")'
  BODY[pwsh]='Write-Output "real-pwsh 日本語"'
  BODY[cmd]='echo real-cmd 日本語'
  BODY[deno]='const s: string = "real-deno"; console.log(s);'
  BODY[bun]='const s: string = "real-bun"; console.log(s);'
  BODY[ts]='const s: string = "real-ts"; console.log(s);'
  BODY[go]=$'package main\nimport "fmt"\nfunc main() { fmt.Println("real-go") }'
  BODY[java]='public class Main { public static void main(String[] a) { System.out.println("real-java"); } }'
  BODY[kotlin]='println("real-kotlin")'
  BODY[swift]='print("real-swift")'
  BODY[dart]='void main() { print("real-dart"); }'
  BODY[cs]='System.Console.WriteLine("real-cs");'
  BODY[fsharp]='printfn "real-fsharp"'
  BODY[haskell]='main = putStrLn "real-haskell"'
  BODY[ocaml]='print_endline "real-ocaml"'
  BODY[elixir]='IO.puts("real-elixir")'
  BODY[nim]='echo "real-nim"'
  BODY[zig]=$'const std = @import("std");\npub fn main() void { std.debug.print("real-zig\\n", .{}); }'
  BODY[crystal]='puts "real-crystal"'
  BODY[tcl]='puts "real-tcl"'
  BODY[groovy]='println "real-groovy"'
  BODY[scala]='@main def m() = println("real-scala")'
  BODY[awk]='BEGIN { print "real-awk" }'
  BODY[zsh]='echo real-zsh'
  BODY[fish]='echo real-fish'
  BODY[dash]='echo real-dash'
  BODY[ksh]='echo real-ksh'
  BODY[c]=$'#include <stdio.h>\nint main(void) { puts("real-c"); return 0; }'
  BODY[cpp]=$'#include <iostream>\nint main() { std::cout << "real-cpp" << std::endl; return 0; }'
  BODY[rust]='fn main() { println!("real-rust"); }'
  want_real() { # この機体に在って、飛ばすと言われておらず、この柵が中身を用意できる道具か
    local n=$1 f=${FOUND[$1]-null} v
    [[ $f != null ]] || return 1
    [[ " ${SVAR_LANGS_SKIP:-} " != *" $n "* ]] || return 1
    f=${f#\"}; f=${f%\"}
    case $n in
      cmd) ((onwin)) || return 1 ;;
      fsharp) "$f" --list-sdks 2>/dev/null | grep -q . || return 1 ;;   # dotnet without an SDK has no fsi
      ts) if [[ ${f##*/} == node* ]]; then
            v=$("$f" --version 2>/dev/null) || return 1
            [[ $v =~ ^v([0-9]+)\.([0-9]+) ]] || return 1
            ((BASH_REMATCH[1] > 22 || (BASH_REMATCH[1] == 22 && BASH_REMATCH[2] >= 6))) || return 1
          fi ;;
      java) if "$f" -version 2>&1 | head -n 1 | grep -q '"1\.'; then return 1; fi ;;
    esac
    return 0
  }
  {
    echo 'As t, plz.'
    for n in "${names[@]}"; do
      [[ -n ${BODY[$n]-} ]] && want_real "$n" || continue
      real+=("$n")
      printf '@timeout(240) r_%s = %s <<'"'"'SVAREND'"'"'\n%s\nSVAREND\n' "$n" "$n" "${BODY[$n]}"
    done
    if want_real sed; then real+=(sed); printf '%s\n' 'in_sed = say("x")' '@timeout(60) r_sed = in_sed | sed("s/x/real-sed/")'; fi
    if want_real jq; then real+=(jq); printf '%s\n' 'in_jq = say("{\"a\":\"real-jq\"}")' '@timeout(60) r_jq = in_jq | jq(".a")'; fi
    # 終了コードは、その言語の終了コード / the exit code is the language's own
    if want_real awk; then printf '%s\n' '@timeout(60) x_awk = awk("BEGIN { exit 7 }")' 'in_each = say("a\nb")' '@timeout(60) e_awk = in_each |* awk("{ print \"<\" $0 \">\" }")'; fi
    if want_real c; then
      printf '%s\n' "@timeout(240) x_c = c <<'SVAREND'" 'int main(void) { return 7; }' SVAREND
      printf '%s\n' "@timeout(240) y_c = c <<'SVAREND'" 'int main(void) { return }' SVAREND
    fi
    if ((onwin)); then
      # コンソールの文字コードは、PowerShell と cmd の行の後で元のまま / the console code page is as it was afterwards
      printf '%s\n' "cp0 = sh(\"chcp.com | tr -cd '0-9'\")"
      prev=cp0
      if want_real pwsh; then printf '%s\n' "@timeout(240) cpp1 = $prev.pwsh(\"Write-Output 1\")"; prev=cpp1; fi
      if want_real cmd; then printf '%s\n' "@timeout(240) cpc1 = $prev.cmd(\"echo 1\")" '@timeout(240) x_cmd = cmd("exit /b 5")'; prev=cpc1; fi
      printf '%s\n' "cp1 = $prev.sh(\"chcp.com | tr -cd '0-9'\")"
    fi
  } >real.svar
  rc=0; bash "$svar" real.svar >real.out 2>real.err || rc=$?
  ((rc == 0 || rc == 1)) || { tail -n 3 real.out | cut -c1-600; fail "the run with real commands: exit $rc ($(head -c 300 real.err))"; }
  for n in "${real[@]}"; do
    l=$(line_of "r_$n" real.out)
    [[ $l == *'"state":"ok"'* && $l == *"real-$n"* ]] || fail "$n ($(printf '%s' "${FOUND[$n]}")) did not run its code: ${l:0:600}"
    case $n in pwsh|cmd) [[ $l == *'日本語'* ]] || fail "$n: the text did not come back as UTF-8: ${l:0:400}" ;; esac
    N=$((N + 1))
  done
  if want_real awk; then
    l=$(line_of x_awk real.out); [[ $l == *'"state":"err","code":7'* ]] || fail "awk's exit code 7 is not the step's code: ${l:0:300}"
    l=$(line_of e_awk real.out); [[ $l == *'"state":"ok"'* && $l == *'<a>\n<b>'* ]] || fail "|* with awk did not run once per item: ${l:0:300}"
    N=$((N + 2))
  fi
  if want_real c; then
    l=$(line_of x_c real.out); [[ $l == *'"state":"err","code":7'* ]] || fail "the built program's exit code 7 is not the step's code: ${l:0:300}"
    l=$(line_of y_c real.out); [[ $l == *'"state":"err"'* && $l == *'svar:y_c'* ]] || fail "code that does not compile: the step is not err, or the message does not name the step: ${l:0:500}"
    N=$((N + 2))
  fi
  if ((onwin)); then
    if want_real cmd; then l=$(line_of x_cmd real.out); [[ $l == *'"state":"err","code":5'* ]] || fail "cmd's exit /b 5 is not the step's code: ${l:0:300}"; N=$((N + 1)); fi
    a=$(line_of cp0 real.out); b=$(line_of cp1 real.out)
    if [[ $a == *'"state":"ok"'* && $b == *'"state":"ok"'* ]]; then
      [[ $a =~ \"out\":\"([0-9]+)\" ]] && a=${BASH_REMATCH[1]} || a=?
      [[ $b =~ \"out\":\"([0-9]+)\" ]] && b=${BASH_REMATCH[1]} || b=??
      [[ $a == "$b" ]] || fail "the console code page changed from $a to $b"
      N=$((N + 1))
    fi
  fi
fi
echo "langs: $N checks passed (real: ${real[*]:-none})"
