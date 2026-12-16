#!/usr/bin/env bash
# Exercises the real CLI, including non-execution and the distinction between err and skipped.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
unset SVAR_AS SVAR_IN SVAR_AUTO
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
# A syntax check must reject the complete program before its first step.
reject() {
  local rc=0
  run "$@" > result 2>&1 || rc=$?
  [[ $rc == 2 && ! -e checked-too-early ]] || fail "expected parser error ($rc): $*"
}
no_repair() {
  if grep -Eq '"repair":|Ran after repair|Left for review' "$1"; then fail "unexpected repair output: $1"; fi
}
run --fix input > proposal || fail preview
[[ ! -e started && ! -e repaired && ! -e unconditional ]] || fail 'preview executed a step'
cmp -s input original || fail 'changed input'
for rule in strict_python orphan_rescue success_guard rescue_owner; do grep -q "\"rule\":\"$rule\"" proposal || fail "$rule"; done
grep -Fq '"after":"undo = written!.sh(' proposal || fail 'rescue receiver'
grep -Fq '"after":"checked = written?.sh(' proposal || fail 'condition proposal'
grep -Fq '"after":"restore = written!.sh(' proposal || fail 'upstream recovery proposal'
grep -Fq '"line":12,"name":"restore","call":"sh","wave":1,"waits":["written"]' proposal || fail 'preview wave'

# Use the execution repairs only; retain the unconditional edge and the original rescue owner.
sed -e 's/^@strict$//' -e 's/^!| undo = /undo = written!./' input > manual
for view in --plan --graph; do
  run "$view" manual > expected || fail "manual $view"
  run --auto "$view" input > observed || fail "auto $view"
  cmp -s expected observed || fail "auto $view differs from hand-corrected script"
  SVAR_AUTO=0 run "$view" --auto - <input > observed || fail "$view auto stdin"
  cmp -s expected observed || fail "$view auto stdin differs"
  reject --no-auto "$view" input; no_repair result
  reject --fix "$view" input; no_repair result
  reject "$view" --fix input; no_repair result
done
[[ ! -e started && ! -e repaired && ! -e unconditional && ! -e misplaced ]] || fail 'observation ran steps'
cmp -s input original || fail 'observation changed input'
# 0.22.0: Auto is opt-in. Without --auto or SVAR_AUTO=1 the original syntax is required
reject input; no_repair result
SVAR_AUTO=0 reject input; no_repair result
SVAR_AUTO=1 reject --no-auto input; no_repair result
run --auto input > actual || fail 'auto file run'
[[ -e repaired && -e unconditional && ! -e misplaced ]] || fail 'auto chose wrong execution path'
if [[ ! -e started ]]; then
  # The no-Python suite deliberately makes every interpreter exit with an error.
  # Recovery must still run. With a working interpreter, the marker is required.
  py=${SVAR_PYTHON:-$(command -v python3 || command -v python || command -v py || true)}
  if [[ -n $py ]] && "$py" -c 'pass' >/dev/null 2>&1; then fail 'Python step was not run'; fi
fi
grep -Fxq '{"repair":{"mode":"auto","action":"run","changes":[{"line":2,"rule":"strict_python","selected":true},{"line":9,"rule":"orphan_rescue","selected":true}]}}' actual || fail 'compact applied edits'
if grep -Eq '"source":|"before":|"after":|"plan":|success_guard|rescue_owner|Left for review' actual; then fail 'default printed proposal'; fi
cmp -s input original || fail 'auto overwrote input'

cat > safe-stdin <<'SVAR'
As t, plz.
first = sh("exit 1")
!| recover = sh("echo recovered > stdin-ran")
SVAR
compact='{"repair":{"mode":"auto","action":"run","changes":[{"line":3,"rule":"orphan_rescue","selected":true}]}}'
# Without Auto an orphan rescue is a plain bash line again: it fails as bash, unrepaired
rm -f stdin-ran
rc=0; run - < safe-stdin > actual || rc=$?
[[ $rc == 1 && ! -e stdin-ran ]] || fail "default stdin repaired ($rc)"
no_repair actual
for entry in env explicit; do
  rm -f stdin-ran
  # A failing run must reach the named check below, not end the suite silently under set -e
  if [[ $entry == env ]]; then SVAR_AUTO=1 run < safe-stdin > actual || true
  else SVAR_AUTO=0 run --auto - < safe-stdin > actual || true; fi
  [[ -e stdin-ran ]] && grep -Fxq "$compact" actual || fail "$entry stdin repair"
  if grep -Eq '"source":|"plan":|Left for review' actual; then fail "$entry stdin was verbose"; fi
done

cat > clean <<'SVAR'
As t, plz.
plain = say("unchanged")
SVAR
cat > review-only <<'SVAR'
As t, plz.
work = sh("exit 1")
after = work.sh("touch unconditional-review")
SVAR
for flag in '' --auto; do
  run ${flag:+"$flag"} clean > actual || fail 'clean program'
  no_repair actual
  grep -Fq '"out":"unchanged"' actual || fail 'missing normal output'
  rm -f unconditional-review
  rc=0
  run ${flag:+"$flag"} review-only > actual || rc=$?
  [[ $rc == 1 && -e unconditional-review ]] || fail 'changed review-only semantics'
  no_repair actual
  if grep -Fq '"plan":' actual; then fail 'unexpected plan'; fi
done

cat > strict <<'SVAR'
As t, plz.
before = sh("touch checked-too-early")
@strict unsupported = py("print(42)")
SVAR
for mode in --no-auto --plan --graph; do reject "$mode" strict; no_repair result; done
SVAR_AUTO=0 reject strict
no_repair result
run --no-auto clean > actual || fail 'opt-out rejected a valid file'
no_repair actual
grep -Fq '"out":"unchanged"' actual || fail 'opt-out did not execute'
for other in --fix --auto; do reject --no-auto "$other" clean; reject "$other" --no-auto clean; done
run --as t -c 'printf one-line' > actual || fail 'one-line'
no_repair actual
grep -Fq '"out":"one-line"' actual || fail 'one-line output'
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
cat > invalid <<'SVAR'
As t, plz.
first = sh("touch checked-too-early")
@strict x = node("true")
SVAR
for mode in '' --fix --auto; do
  reject ${mode:+"$mode"} - < invalid
  if [[ -n $mode ]]; then reject "$mode" -c 'touch checked-too-early'; fi
  if [[ -n $mode ]]; then printf 'As t, plz.\n!| bad = sh("true")\n' | reject "$mode" -; fi
done
cat > blocked <<'SVAR'
As t, plz.
first = sh("touch checked-too-early")
!| recover = sh("exit 0")
@strict bad = node("true")
SVAR
reject --auto blocked
grep -Fxq "${compact/\"run\"/\"blocked\"}" result || fail 'partial repair reported as executed'
cat > child-strict <<'SVAR'
As t, plz.
before = sh("touch checked-too-early")
child = svar <<'CHILD'
@strict step = py("print(42)")
CHILD
SVAR
for view in --plan --graph; do
  reject --auto "$view" blocked; no_repair result
  [[ $(wc -l < result) -eq 1 ]] || fail "extra records on $view error"
  reject --auto "$view" child-strict; no_repair result
done
mkdir empty-resume
for preflight in missing-resume empty-resume missing-tmp; do
  if [[ $preflight == missing-tmp ]]; then TMPDIR="$work/missing-tmp" reject --auto strict
  else reject --auto --again "$preflight" strict; fi
  grep -Fxq '{"repair":{"mode":"auto","action":"blocked","changes":[{"line":3,"rule":"strict_python","selected":true}]}}' result ||
    fail "$preflight reported a repair as executed"
  [[ $(grep -c '^{"repair":' result) == 1 ]] || fail "$preflight reported a repair more than once"
done
cat > human <<'SVAR'
As t, plz.
Hello, world
@strict work = py("print(42)")
after = sh("touch checked-too-early")
SVAR
nt=(); type -P setsid >/dev/null && nt=(setsid -w)
rc=0
timeout -k 2 20 "${nt[@]}" bash "$svar" --auto human </dev/null > result 2>&1 || rc=$?
[[ $rc == 2 && ! -e checked-too-early ]] || fail 'noninteractive human check'
grep -Fxq '{"repair":{"mode":"auto","action":"blocked","changes":[{"line":3,"rule":"strict_python","selected":true}]}}' result || fail 'human check reported as executed'
run --fix human </dev/null > proposal || fail 'noninteractive preview'
grep -Fq '"plan":' proposal && [[ ! -e checked-too-early ]] || fail 'preview authentication or execution'

# 0.22.0 literal_backslash: an unknown string escape keeps its backslash, as in a double-quoted shell word.
# The @expect line tells a kept backslash from a dropped one: without it, ^1.2$ would accept 1x2.
rm -f checked-too-early
cat > slash <<'SVAR'
As t, plz.
kept = sh("printf '%s\n' 'a\|b' 'c\.d'")
@expect("^1\.2$") loose = sh("echo 1x2")
@expect("^4\.2$") @strict exact = py("print('4.2')")
SVAR
cp slash slash-original
reject slash; no_repair result
rc=0; run --auto slash > actual || rc=$?
[[ $rc == 1 ]] || fail "literal_backslash run exit $rc"
grep -Fxq '{"repair":{"mode":"auto","action":"run","changes":[{"line":2,"rule":"literal_backslash","selected":true},{"line":2,"rule":"literal_backslash","selected":true},{"line":3,"rule":"literal_backslash","selected":true},{"line":4,"rule":"literal_backslash","selected":true},{"line":4,"rule":"strict_python","selected":true}]}}' actual || fail 'literal_backslash report'
grep -F '"name":"kept"' actual | grep -Fq '"state":"ok","code":0,"out":"a\\|b\nc\\.d"' || fail 'backslash did not reach the command'
grep -F '"name":"loose"' actual | grep -Fq '"state":"err"' || fail '@expect lost its backslash'
py=${SVAR_PYTHON:-$(command -v python3 || command -v python || command -v py || true)}
if [[ -n $py ]] && "$py" -c 'pass' >/dev/null 2>&1; then
  grep -F '"name":"exact"' actual | grep -Fq '"state":"ok"' || fail '@expect with a repaired backslash and @strict'
fi
cmp -s slash slash-original || fail 'literal_backslash changed the input'
reject --no-auto slash; no_repair result
grep -Fq 'Unknown string escape' result || fail 'no-auto lost the escape error'
run --fix slash > proposal || fail 'literal_backslash preview'
grep -Fq '"after":"kept = sh(\"printf '"'"'%s\\n'"'"' '"'"'a\\\\|b'"'"' '"'"'c\\\\.d'"'"'\")"' proposal || fail 'two edits on one line'
grep -Fq '"after":"@expect(\"^4\\\\.2$\")  exact = py(\"print('"'"'4.2'"'"')\")"' proposal || fail 'edits in either order on one line'
sed -e 's/a\\|b/a\\\\|b/' -e 's/c\\\.d/c\\\\.d/' -e 's/1\\\.2/1\\\\.2/' -e 's/4\\\.2/4\\\\.2/' -e 's/ @strict / /' slash > slash-manual
for view in --plan --graph; do
  run "$view" slash-manual > expected || fail "manual $view backslash"
  run --auto "$view" slash > observed || fail "auto $view backslash"
  cmp -s expected observed || fail "auto $view backslash differs from hand-corrected script"
done
printf '%s\n' 'As t, plz.' '!| undo = sh("echo a\|b")' > orphan-slash
sed -i '1a first = sh("exit 1")' orphan-slash
run --fix orphan-slash > proposal || fail 'orphan and backslash preview'
grep -Fq '"after":"undo = first!.sh(\"echo a\\\\|b\")"' proposal || fail 'backslash after an orphan rewrite'
child='As t, plz.
c = svar <<'"'"'C'"'"'
x = sh("echo a\|b")
C'
printf '%s\n' "$child" > child-slash
# A child script keeps the original syntax: the parent refuses it before anything runs
reject --auto child-slash; no_repair result
grep -Fq 'Unknown string escape' result || fail 'expanded child is repaired'

# 0.22.0 pipe_known: under Auto the command on the left of the last | is named from the script text and judged
# by its own exit contract. Unreadable names, partial-result commands and early-closing readers stay unknown.
cat > pipes <<'SVAR'
As t, plz.
none = sh("printf 'a\nb\n' | grep zzz | wc -l")
missing = sh("grep ERROR no-such-log.txt | wc -l")
crash = sh("sh -c 'echo 1; exit 3' | tail -1")
listing = sh("ls no-such-dir 2>/dev/null | wc -l")
dynamic = sh("x=false; $x | cat")
closed = sh("sh -c 'echo a; exit 4' | head -1")
reader = sh("sh -c 'echo x; echo Broken pipe >&2; exit 1' | cat")
quoted = sh("sh -c 'echo \"a|b\"; exit 3' | cat")
SVAR
state_of() { grep -F "\"name\":\"$1\"" actual | grep -Eo '"state":"[a-z]+"' | head -1; }
rc=0; run --auto pipes > actual || rc=$?
[[ $rc == 1 ]] || fail "pipe_known exit $rc"
[[ $(state_of none) == '"state":"ok"' ]] && grep -F '"name":"none"' actual | grep -Fq 'grep (exit 1) answered' || fail 'grep with no match is an answer'
[[ $(state_of missing) == '"state":"err"' ]] && grep -F '"name":"missing"' actual | grep -Fq 'grep (exit 2) failed' || fail 'grep exit 2 is a failure'
[[ $(state_of crash) == '"state":"err"' ]] && grep -F '"name":"crash"' actual | grep -Fq 'sh (exit 3) failed' || fail 'a failed command on the left'
for k in listing dynamic closed quoted; do [[ $(state_of "$k") == '"state":"unknown"' ]] || fail "$k must stay unknown"; done
[[ $(state_of reader) == '"state":"ok"' ]] || fail 'Broken pipe means the reader closed'
grep -F '"name":"listing"' actual | grep -Fq 'exited 2' || fail 'unknown keeps its note'
for flag in --no-auto ''; do
  rc=0; run ${flag:+"$flag"} pipes > actual || rc=$?
  [[ $rc == 3 ]] || fail "${flag:-default} pipe exit $rc"
  for k in none missing crash; do [[ $(state_of "$k") == '"state":"unknown"' ]] || fail "${flag:-default} $k"; done
done
printf '%s\n' 'PASS fix: review and run paths, source preservation, parser boundaries and wave plans'
