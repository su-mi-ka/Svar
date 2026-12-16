#!/usr/bin/env bash
# 0.23.0: every ASCII character inside a Svar string, written raw ("aXb") and after a backslash ("a\Xb"), compared
# byte for byte with the reading the spec states: \" \\ \n \t \uXXXX are the escapes and every other character
# arrives as written. A raw LF ends the line and a raw " ends the string, so those two are not written raw.
# NUL cannot live in a Bash string; a script that holds one is refused (exit 2), from a file and from stdin.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
unset SVAR_AS SVAR_IN SVAR_AUTO
export SVAR_LANG=en
fail() { printf '落ちた: ascii %s\n' "$*" >&2; exit 1; }
chr() { printf -v "$1" "\\$(printf '%03o' "$2")"; }
{
  printf 'As t, plz.\n'
  for ((c = 1; c < 128; c++)); do
    chr x "$c"
    ((c == 10)) || printf 'e%02x = say("a\\%sb")\n' "$c" "$x"
    ((c == 10 || c == 34 || c == 92)) || printf 'r%02x = say("a%sb")\n' "$c" "$x"
  done
  printf 'copy = sh <<END\n'
  for ((c = 1; c < 128; c++)); do
    ((c == 10)) || printf 'cp {e%02x.path} got/e%02x\n' "$c" "$c"
    ((c == 10 || c == 34 || c == 92)) || printf 'cp {r%02x.path} got/r%02x\n' "$c" "$c"
  done
  printf 'END\n'
} > all.svar
mkdir got
rc=0; bash "$svar" all.svar > result 2>&1 || rc=$?
[[ $rc == 0 ]] || { tail -5 result >&2; fail "the script with every character exit $rc"; }
bad=()
for ((c = 1; c < 128; c++)); do
  chr x "$c"
  if ((c != 10)); then
    case $c in
      34) want='a"b' ;; 92) want='a\b' ;; 110) want=$'a\nb' ;; 116) want=$'a\tb' ;;
      *) want="a\\${x}b" ;;
    esac
    printf '%s' "$want" > want
    cmp -s want "got/$(printf 'e%02x' "$c")" || bad+=("$(printf '\\x%02x' "$c")")
  fi
  if ((c != 10 && c != 34 && c != 92)); then
    printf '%s' "a${x}b" > want
    cmp -s want "got/$(printf 'r%02x' "$c")" || bad+=("$(printf 'raw-x%02x' "$c")")
  fi
done
((${#bad[@]} == 0)) || fail "read differently from the spec: ${bad[*]}"
# NUL: refused before anything runs, from a file and from stdin
printf 'As t, plz.\ntouch ran\nk = say("a\000b")\n' > nul.svar
rc=0; bash "$svar" nul.svar > result 2>&1 || rc=$?
[[ $rc == 2 && ! -e ran ]] || fail "a NUL in a file: exit $rc"
grep -Fq 'NUL' result || fail 'the NUL refusal does not name NUL'
rc=0; bash "$svar" - < nul.svar > result 2>&1 || rc=$?
[[ $rc == 2 && ! -e ran ]] || fail "a NUL on stdin: exit $rc"
rc=0; bash "$svar" <(cat nul.svar) > result 2>&1 || rc=$?
[[ $rc == 2 && ! -e ran ]] || fail "a NUL through a pipe: exit $rc"
printf 'As t, plz.\nk = say("ab")\n' | bash "$svar" - > result 2>&1 || fail 'stdin without NUL'
grep -Fq '"out":"ab"' result || fail 'stdin without NUL lost its text'
echo ok
