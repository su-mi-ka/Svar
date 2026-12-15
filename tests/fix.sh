#!/usr/bin/env bash
# Exercises the real CLI, including non-execution and the distinction between err and skipped.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
unset SVAR_AS SVAR_IN
export SVAR_LANG=en
cat > input <<'SVAR'
As t, plz.
@strict
# annotation on its own physical line
  written = py <<'PY'
from pathlib import Path
Path("started").write_text("yes")
raise SystemExit(2)
PY
!| undo = sh("echo undo > repaired")
checked = written.sh("echo ran > unconditional")
later = written?.sh("echo never")
restore = later!.sh("echo incorrect > misplaced")
SVAR
cp input original
fail() { printf '落ちた: fix %s\n' "$*" >&2; exit 1; }
run() { bash "$svar" "$@"; }
run --fix input > proposal || fail preview
[[ ! -e started && ! -e repaired && ! -e unconditional ]] || fail 'preview executed a step'
cmp -s input original || fail 'changed input'
for rule in strict_python orphan_rescue success_guard rescue_owner; do grep -q "\"rule\":\"$rule\"" proposal || fail "$rule"; done
grep -Fq '"after":"undo = written!.sh(' proposal || fail 'rescue receiver'
grep -Fq '"after":"checked = written?.sh(' proposal || fail 'condition proposal'
grep -Fq '"after":"restore = written!.sh(' proposal || fail 'upstream recovery proposal'
grep -Fq '"line":12,"name":"restore","call":"sh","wave":1,"waits":["written"]' proposal || fail 'preview wave'
run --auto input > actual || fail run
[[ -e repaired && -e unconditional && ! -e misplaced ]] || fail 'auto chose wrong execution path'
if [[ ! -e started ]]; then
  # The no-Python suite deliberately makes every interpreter exit with an error.
  # Recovery must still run. With a working interpreter, the marker is required.
  py=${SVAR_PYTHON:-$(command -v python3 || command -v python || command -v py || true)}
  if [[ -n $py ]] && "$py" -c 'pass' >/dev/null 2>&1; then fail 'Python step was not run'; fi
fi
grep -Fq '"class":"review","selected":false' actual || fail 'undisclosed suggestion'
grep -Fq '"line":12,"name":"restore","call":"sh","wave":2,"waits":["later"]' actual || fail 'actual wave'
tail -n 1 actual | grep -Fq 'Ran after repair' || fail 'final repair report'
tail -n 1 actual | grep -Fq 'Left for review' || fail 'final advisory'
cmp -s input original || fail 'auto overwrote input'
cat > literal <<'SVAR'
As t, plz.
copy = say <<'TEXT'
@strict x = py("fail")
!| fake = sh("false")
TEXT
cat <<'TEXT'
!| bare = sh("false")
TEXT
SVAR
run --fix - <literal > result
grep -Fq '"changes":[]' result || fail 'rewrote a literal'
cat > marks <<'SVAR'
As t, plz.
  @expect("@strict") @strict @strict 日本語 = python("print('@strict')")
SVAR
run --fix marks > result
grep -Fq '  @expect(\"@strict\")   日本語 = python' result || fail 'annotation spans'
for mode in --fix --auto; do
  if run "$mode" -c 'touch accidentally-ran' > result 2>&1; then fail 'one-line entry'; fi
  [[ ! -e accidentally-ran ]] || fail 'one-line command ran'
  if printf 'As t, plz.\n!| bad = sh("true")\n' | run "$mode" - > result; then fail 'missing named predecessor'; fi
  if printf 'As t, plz.\n@strict x = node("true")\n' | run "$mode" - > result; then fail 'unsupported repair'; fi
done
printf '%s\n' 'PASS fix: review and run paths, source preservation, parser boundaries and wave plans'
