#!/usr/bin/env bash
# A fallback completes the work; a rollback records cleanup. Check each receiver separately.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
t=$(mktemp -d)
trap 'rm -rf -- "$t"' EXIT
cd "$t"
unset SVAR_AS SVAR_IN
export SVAR_LANG=en
check() {
  local expected=$1 rc=0
  shift
  bash "$svar" "$@" case.svar > out || rc=$?
  [[ $rc == "$expected" ]] || { cat out; echo "落ちた: expected $expected, got $rc" >&2; exit 1; }
}
has() { grep -Fq -- "$1" out || { cat out; echo "落ちた: missing: $1" >&2; exit 1; }; }
undo='@undo back = work!.sh("true")'
alternate='other = work!.sh("true")'
start='As t, plz.'
work='work = sh("exit 7")'
for first in undo rescue; do
  if [[ $first == undo ]]; then pair=("$undo" "$alternate"); else pair=("$alternate" "$undo"); fi
  printf '%s\n' "$start" "$work" "${pair[@]}" >case.svar
  check 0
  has '"name":"work","state":"err","code":7'
  has '"rescued":["work"],"undone":["work"]'
  has 'work (picked up by \"other\")'
  has 'work (undone by \"back\")'
done
# More than one successful handler of a kind still counts its receiver once, including across expansion.
printf '%s\n' "$start" "inside = svar <<'END'" "$work" "$undo" "$alternate" \
  '@undo back2 = work !| sh("true")' 'other2 = work!.sh("true")' END >case.svar
check 0
has '"expanded":{"lines":5,"ok":4,"err":0,"unknown":0,"skipped":0,"rescued":1'
has '"rescued":["inside/work"],"undone":["inside/work"]'
for name in other other2; do has "inside/work (picked up by \\\"inside/$name\\\")"; done
for name in back back2; do has "inside/work (undone by \\\"inside/$name\\\")"; done
SVAR_LANG=ja check 0 --brief
has '"rescued":["inside/work"],"undone":["inside/work"]'
has 'inside/work（「inside/other」が拾い直した）'
has 'inside/work（「inside/back」が戻した）'
# The other receiver was only rolled back. It still fails, even with a fallback elsewhere.
printf '%s\n' "$start" "$work" "$alternate" "$undo" 'another = sh("exit 8")' \
  '@undo cleanup = another!.sh("true")' >case.svar
check 1
has '"rescued":["work"],"undone":["work","another"]'
printf '%s\n' 'unhandled = sh("exit 6")' >>case.svar
check 1
has '"failed":["unhandled"],"rescued":["work"],"undone":["work","another"]'
# A failed alternative is its own error; it supplies no evidence of recovery of its receiver.
printf '%s\n' "$start" "$work" "$undo" 'other = work!.sh("exit 9")' >case.svar
check 1
has '"failed":["other"],"undone":["work"]'
if grep -Fq '"rescued":' out; then echo '落ちた: failed alternative recorded as successful' >&2; exit 1; fi
# A fallback on an enclosing call stands for the whole call (0.24.0): a handler around a computation
# handles what did not pass inside it, rolled back or not. The rollback inside is still reported.
printf '%s\n' "$start" "child = svar <<'END'" "$work" "$undo" END \
  'outer = child!.sh("true")' >case.svar
check 0
has '"rescued":["child"],"undone":["child/work"]'
has 'child (picked up by \"outer\")'
has 'child/work (undone by \"child/back\")'
# A rollback on the enclosing call leaves it not done, exactly as it does on a plain step.
printf '%s\n' "$start" "child = svar <<'END'" "$work" "$undo" END \
  '@undo outer = child!.sh("true")' >case.svar
check 1
has '"undone":["child/work","child"]'
if grep -Fq '"rescued":[' out; then echo '落ちた: a rollback on an enclosing call was recorded as a recovery' >&2; exit 1; fi
# A fallback that itself does not pass recovers nothing, inside or outside.
printf '%s\n' "$start" "child = svar <<'END'" "$work" "$undo" END \
  'outer = child!.sh("exit 9")' >case.svar
check 1
has '"failed":["child","outer"],"undone":["child/work"]'

# An intermediate expansion can fail with an unknown inside. A fallback several
# scopes above it covers the failure but cannot confirm that unknown effect.
printf '%s\n' "$start" "outer = svar <<'OUTER'" "inner = svar <<'INNER'" \
  "$work" '@verify(sh("false")) pending = sh("true")' INNER OUTER >case.svar
check 1
has '"name":"outer","state":"err"'
printf '%s\n' 'fallback = outer!.sh("true")' >>case.svar
check 3
has '"state":"unknown","actor":"t"'
has '"sent":["outer/inner/pending"]'
