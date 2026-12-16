#!/usr/bin/env bash
# Compare complete Bash scripts to svar JSONL using Bash and coreutils.
# Usage: [SVAR=/path/to/bin/svar] bash tests/compat.sh [--pure]
set -u
here=$(cd -- "$(dirname -- "$0")" && pwd -P) || exit 2
svar=${SVAR:-$here/../bin/svar}
[[ $svar = /* ]] || svar=$PWD/$svar
[[ -r $svar ]] || { printf 'Cannot read %s\n' "$svar" >&2; exit 2; }
source "$here/compat/json.sh" || exit 2
case "$#:${1-}" in 0:|1:--pure) ;; *) echo 'Usage: compat.sh [--pure]' >&2; exit 2 ;; esac
tmp=$(mktemp -d) || exit 2
tmp=$(cd -- "$tmp" && pwd -P) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
cd -- "$tmp" || exit 2
mkdir work || exit 2
export TMPDIR=$tmp/work
unset SVAR_AS SVAR_IN BASH_ENV
json=$tmp/result.jsonl
diag=$tmp/result.err
passed=0 failed=0 RC=0

invoke() {
  bash "$svar" "$@" >"$json" 2>"$diag"
  RC=$?
  json_load "$json" || :
}

check() {
  local label=$1
  shift
  if "$@"; then
    ((++passed))
  else
    ((++failed))
    printf 'FAIL %s (svar exit %s)\n' "$label" "$RC" >&2
    head -c 1400 "$json" >&2
    head -c 600 "$diag" >&2
  fi
}

pure_matches() {
  local f=$1 name=bash:1 expected_out expected_err expected_code state=ok wrapper_code=0
  shift
  bash -n "$f" || return 1
  bash "$f" "$@" </dev/null >"$tmp/bash.out" 2>"$tmp/bash.err"
  expected_code=$?
  expected_out=$(<"$tmp/bash.out")
  # svar removes trailing CR/LF from stdout. Interior CR/LF remain significant.
  while [[ $expected_out == *$'\r' || $expected_out == *$'\n' ]]; do
    expected_out=${expected_out%?}
  done
  expected_err=$(<"$tmp/bash.err")
  # A plain LF file runs from its original path, exactly like bash.
  if ((expected_code != 0)); then state=err; wrapper_code=1; fi
  invoke --as t "$f" "$@" </dev/null
  if ((RC == wrapper_code)) && voices "$name" &&
      voice "$name" "$expected_out" "$expected_err" "$expected_code" && reply "$state"; then
    return 0
  fi
  printf '  Bash expected %s code=%s out=%q err=%q\n' \
    "$name" "$expected_code" "$expected_out" "$expected_err" >&2
  return 1
}

shopt -s nullglob
fixtures=("$here"/compat/pure-*.sh)
if ((${#fixtures[@]} < 20)); then echo 'Expected at least 20 Bash fixtures.' >&2; exit 2; fi
for fixture in "${fixtures[@]}"; do
  check "${fixture##*/}" pure_matches "$fixture" 'b.sh' '' 'two words' '*?[x]' '月🌙' '--as'
done

if [[ ${1-} != --pure ]]; then
  source "$here/compat/mixed.sh" || exit 2
fi
printf 'compat: %d passed, %d did not pass\n' "$passed" "$failed"
((failed == 0))
