#!/usr/bin/env bash
# Independent checks of displayed output, source bytes, and script arguments.
# Run individual regressions with: SVAR=/path/to/bin/svar bash tests/l4-text.sh CASE
set -u
here=$(cd -- "$(dirname -- "$0")" && pwd -P) || exit 2
svar=${SVAR:-$here/../bin/svar}
svar=$(cd -- "$(dirname -- "$svar")" && pwd -P)/$(basename -- "$svar")
[[ -r $svar ]] || exit 2
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
cd -- "$tmp" || exit 2
mkdir work || exit 2
export TMPDIR=$PWD/work
unset SVAR_AS SVAR_IN SVAR_MAX BASH_ENV
selection=${1-}
pass=0 fail=0

check() {
  local label=$1
  if [[ -n $selection && $selection != "$label" ]]; then return; fi
  if "$label"; then
    ((++pass))
  else
    ((++fail))
    printf 'FAIL %s\n' "$label" >&2
    cat result.jsonl >&2
  fi
}

script_crlf() {
  printf 'As t, plz.\r\nx = write("copied") <<\x27BODY\x27\r\nx\ry\r\nBODY\r\n' >test.svar
  printf 'x\ry\n' >expected
  bash "$svar" test.svar >result.jsonl && cmp -s -- expected copied
}

emitted_command() {
  local key='"work":"([^"]+)"' row
  while IFS= read -r row; do
    if [[ $row =~ $key ]]; then printf '%s/0.cmd' "${BASH_REMATCH[1]}"; return 0; fi
  done <result.jsonl
  return 1
}

script_final_cr() {
  # Last byte is CR and there is no LF. It belongs to the last argument.
  printf "printf '<%%s>' final\r" >test.sh
  printf "printf '<%%s>' final\r\n" >expected
  bash "$svar" --as t test.sh >result.jsonl && cmp -s -- expected "$(emitted_command)"
}

one_crlf() {
  local cmd=$'v=comma\r\nprintf \x27<%s>\x27 "$v"\r\nprintf \x27<%s>\x27 \x27a\rb\x27\r\n'
  printf '%s\n' "${cmd//$'\r\n'/$'\n'}" >expected
  printf '%s' "$cmd" | bash "$svar" --as t -s >result.jsonl &&
    cmp -s -- expected "$(emitted_command)" &&
    grep -Fq '"normalized":"crlf"' result.jsonl
}

one_final_cr() {
  printf "printf '<%%s>' final\r\n" >expected
  printf "printf '<%%s>' final\r" | bash "$svar" --as t -s >result.jsonl &&
    cmp -s -- expected "$(emitted_command)" &&
    ! grep -Fq '"normalized":' result.jsonl
}

one_c_crlf() {
  bash "$svar" --as t -c $'n=ok\r\nprintf "<%s>" "$n"' >result.jsonl &&
    grep -Fq '"out":"<ok>"' result.jsonl && grep -Fq '"normalized":"crlf"' result.jsonl
}

clipped_fields() {
  local o e row display
  printf '%s' '壱🌙abcdefgh弐終' >expected.out
  printf '%s\n' 'AB0123456789YZ' >expected.err
  cat >test.svar <<'SVAR'
As t, plz.
long = sh("cat expected.out; cat expected.err >&2")
SVAR
  SVAR_MAX=4 bash "$svar" test.svar >result.jsonl || return 1
  IFS= read -r row <result.jsonl || return 1
  display=${row#*'"out":"'}
  [[ ${display%%'","err":'*} == '壱🌙'*'弐終' && $row == *'"err":"AB'*'YZ"'* ]] || return 1
  [[ $row != *abcdefgh* && $row != *0123456789* ]] || return 1
  local out_meta='"out":\{"chars":12,"cut":8,"full":"([^"]+)"\}'
  local err_meta='"err":\{"chars":14,"cut":10,"full":"([^"]+)"\}'
  [[ $row =~ $out_meta ]] || return 1
  o=${BASH_REMATCH[1]}
  [[ $row =~ $err_meta ]] || return 1
  e=${BASH_REMATCH[1]}
  cmp -s -- expected.out "$o" && cmp -s -- expected.err "$e"
}

reserved_arg() {
  printf 'printf "arg=<%%s>" "$1"\n' >test.sh
  bash "$svar" --as t test.sh --argv-sha256 >result.jsonl &&
    grep -Fq '"out":"arg=<--argv-sha256>"' result.jsonl
}

script_args() {
  cat >test.svar <<'SVAR'
As t, plz.
printf '<%s>' "$@" >raw-output
named = sh("printf '<%s>' \"$@\" >sh-output")
SVAR
  printf '<%s>' 'b.sh' '' '--as' 'a b' '日本語🌙' >expected.args
  bash "$svar" --as t test.svar 'b.sh' '' '--as' 'a b' '日本語🌙' >result.jsonl &&
    cmp -s -- expected.args raw-output && cmp -s -- expected.args sh-output &&
    grep -F '"summary":' result.jsonl | grep -Eq '"args":5[,}]'
}

for c in script_crlf script_final_cr one_crlf one_final_cr one_c_crlf clipped_fields script_args reserved_arg; do check "$c"; done
((pass + fail > 0)) || { printf 'Unknown case %s\n' "$selection" >&2; exit 2; }
printf 'l4-text: %d passed, %d did not pass\n' "$pass" "$fail"
((fail == 0))
