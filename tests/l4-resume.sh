#!/usr/bin/env bash
# Black-box checks for resume and item mapping. Set SVAR to the core under test.
set -u
root=$(cd -- "$(dirname -- "$0")/.." && pwd) || exit 1
svar=${SVAR:-$root/bin/svar}
svar=$(cd -- "$(dirname -- "$svar")" && printf '%s/%s' "$PWD" "$(basename -- "$svar")") || exit 1
tmp=$(mktemp -d "${TMPDIR:-/tmp}/svar-l4.XXXXXX") || exit 1
trap 'rm -rf -- "$tmp"' EXIT
mkdir -- "$tmp/state" "$tmp/runs" || exit 1
cd -- "$tmp/state" || exit 1
export TMPDIR=$tmp/runs SVAR_PAR=3 SVAR_EACH_MAX=100 SVAR_LANG=ja
unset SVAR_IN SVAR_AS
pass=0 fail=0 work='' result='' rc=0

check() {
  local label=$1
  shift
  if "$@"; then
    ((pass++))
  else
    ((fail++))
    printf 'FAIL %s\n%s\n' "$label" "$result" >&2
  fi
}
run() {
  local expected=$1
  shift
  result=$(bash "$svar" "$@" scenario.svar 2>&1); rc=$?
  check "exit $expected ($rc; $*)" test "$rc" -eq "$expected"
  work=$(sed -n 's/^.*"summary":{.*"work":"\([^"]*\)".*$/\1/p' <<<"$result")
  if [[ -z $work || ! -d $work ]]; then
    printf 'Missing summary.work, cannot continue this run.\n' >&2
    exit 1
  fi
}
voice_has() {
  local name=$1 field=$2 line
  while IFS= read -r line; do
    [[ $line == *"\"name\":\"$name\""* && $line == *"$field"* ]] && return 0
  done <<<"$result"
  return 1
}
reply_has() { [[ ${result##*$'\n'} == *"$1"* ]]; }
bytes_are() { [[ -f $1 ]] && cmp -s -- "$1" <(printf '%s' "$2"); }

# All reuse decisions are observable through both the voices and real side effects.
cat >scenario.svar <<'SCENARIO'
As t, plz.
stable = sh("printf s >> stable")
source = sh("printf p >> source; printf first")
reader = source | sh("printf r >> reader; cat")
printf b >> raw
after = sh("printf a >> after")
SCENARIO
run 0
first=$work
run 0 --again "$first"
for name in stable source reader bash:5 after; do
  check "unchanged: $name" voice_has "$name" '"reused":true'
done
check 'raw side effect ran once' bytes_are raw b
check 'unchanged reply' reply_has '前の走りで確かめた'
sed 's/printf first/printf second/' scenario.svar >updated
mv -- updated scenario.svar
run 0 --again "$first"
check 'independent line reused' bytes_are stable s
check 'changed line reran' bytes_are source pp
check 'changed input reran reader' bytes_are reader rr
check 'reader saw new output' voice_has reader '"out":"second"'
check 'raw block reran after prior work' bytes_are raw bb
check 'line after raw block reran' bytes_are after aa
check 'reply names fresh observations' reply_has 'できたと言える: source、reader、bash:5、after'
check 'reply names the reused line separately' reply_has '前の走りで確かめた（今回は走らせ直していない）: stable'

# Even when a previous line's output is unchanged, its hidden side effects matter.
sed 's/printf p >> source/printf P >> source/' scenario.svar >updated
mv -- updated scenario.svar
run 3 --again "$work"
check 'raw reruns after same-output reexecution' bytes_are raw bbb
# 0.11.0: reader reads source by name and gets the same output, but source may have side effects and ran
# again. reader is not run twice; its earlier result is kept as unknown.
check 'reader not run twice after same-output reexecution' bytes_are reader rr
check 'reader kept as unknown' voice_has reader '"state":"unknown"'
check 'reply names the possibly stale line' reply_has '前の走りの結果のまま（上の行が走り直したので、まだ正しいかは分からない）: reader'

# A changed retry policy makes this a changed instruction.
cat >scenario.svar <<'SCENARIO'
As t, plz.
@idem("count invocations in this fixture") policy = sh("printf p >> policy").again(1)
SCENARIO
run 0
sed 's/again(1)/again(2)/' scenario.svar >updated
mv -- updated scenario.svar
run 0 --again "$work"
check 'changed .again count invalidates previous ok' bytes_are policy pp

# Both forms below have the same receiver. Changing the delimiter changes whether
# {_.out} is copied literally. No dependency name was added by the edit.
cat >scenario.svar <<'SCENARIO'
As t, plz.
r = say("observed")
named = r.sh <<'CMD'
printf '%s' '{_.out}'
CMD
literal = r.write("quote.txt") <<'BODY'
{_.out}
BODY
other = write("named.txt") <<'BODY'
{r.out}
BODY
SCENARIO
run 0
first=$work
check 'quoted sh body' voice_has named '"out":"{_.out}"'
check 'quoted write body' bytes_are quote.txt $'{_.out}\n'
sed -e "s/<<'BODY'/<<BODY/" -e "s/<<'CMD'/<<CMD/" scenario.svar >updated
mv -- updated scenario.svar
run 0 --again "$first"
check 'changed quoting refreshes named sh body' voice_has named '"out":"observed"'
check 'changed quoting repairs write with same dependencies' bytes_are quote.txt $'observed\n'
check 'changed quoting repairs write with added dependency' bytes_are named.txt $'observed\n'

# Do not trust a remembered write without checking the target's current bytes.
cat >scenario.svar <<'SCENARIO'
As t, plz.
saved = write("saved.txt") <<'BODY'
expected
BODY
SCENARIO
run 0
first=$work
touch -t 200002020304 saved.txt || exit 1
before=$(stat -c %Y saved.txt)
run 0 --again "$first"
check 'write reused when bytes already match' voice_has saved '"reused":true'
check 'reused write verified now' voice_has saved '"verified":true'
check 'matching file was not rewritten' test "$(stat -c %Y saved.txt)" = "$before"
printf 'changed\n' >saved.txt
run 0 --again "$first"
check 'changed file rewritten' bytes_are saved.txt $'expected\n'
check 'repaired write verified' voice_has saved '"verified":true'
rm -- saved.txt
run 0 --again "$first"
check 'missing file rebuilt' bytes_are saved.txt $'expected\n'

cat >scenario.svar <<'SCENARIO'
As t, plz.
@verify(sh("test -f write-receipt")) checked = write("checked.txt") <<'BODY'
content
BODY
SCENARIO
touch write-receipt
run 0
first=$work
rm -- write-receipt
run 3 --again "$first"
check 'cached write still honors explicit verify' voice_has checked '"state":"unknown"'
run 3
first=$work
touch -t 200002020304 checked.txt || exit 1
before=$(stat -c %Y checked.txt)
run 3 --again "$first"
check 'previous unknown write without idem is not sent again' test "$(stat -c %Y checked.txt)" = "$before"

# Exercise no resend, later successful readback, and explicit idempotent resend.
cat >scenario.svar <<'SCENARIO'
As t, plz.
@verify(sh("test -f receipt")) once = sh("printf x >> once")
@idem("same receipt") @verify(sh("test -f ack")) retry = sh("printf x >> retry; if test -e allow; then touch ack; fi")
SCENARIO
run 3
first=$work
touch allow
run 3 --again "$first"
check 'unconfirmed without idem remains unknown' voice_has once '"state":"unknown"'
check 'without idem no second send' bytes_are once x
check 'idem permits resending' bytes_are retry xx
check 'resend produced verifiable receipt' voice_has retry '"verified":true'
touch receipt
run 0 --again "$work"
check 'late verification recovers unknown' voice_has once '"state":"ok"'
check 'late verification did not resend' bytes_are once x
check 'already confirmed retry not repeated' bytes_are retry xx
rm -- receipt
run 3 --again "$work"
check 'lost verification prevents claiming success' voice_has once '"state":"unknown"'
check 'lost verification without idem did not resend' bytes_are once x

# No @verify at all: timeout alone does not authorize a second send.
cat >scenario.svar <<'SCENARIO'
As t, plz.
@timeout(1) timed = sh("printf x >> timed; sleep 4")
@idem("same timeout effect") @timeout(1) permitted = sh("printf x >> permitted; if [[ $(cat permitted) == x ]]; then sleep 4; fi")
SCENARIO
run 3
run 3 --again "$work"
check 'timeout without verification is not resent' bytes_are timed x
check 'timeout remains unknown' voice_has timed '"state":"unknown"'
check 'idem permits resend after timeout without verify' bytes_are permitted xx
check 'resend recovered after timeout without verify' voice_has permitted '"state":"ok"'

# Include CRLF, empty lines, a duplicate, shell punctuation and spaces. Validate
# stdout, stderr, stdin and both environment variables while workers finish out of order.
printf 'two words\r\n\n* ; ()\r\n\r\n  end  \r\ntwo words' >input
cat >scenario.svar <<'SCENARIO'
As t, plz.
source = sh("cat input")
mapped = source ?|* sh <<'ITEM'
IFS= read -r line || exit 11
[[ $line == "$SVAR_ITEM" ]] || exit 12
if IFS= read -r extra; then exit 13; fi
[[ $SVAR_INDEX != 0 ]] || sleep 0.2
printf '<%s:%s>\n' "$SVAR_INDEX" "$line"
printf 'err%s' "$SVAR_INDEX" >&2
printf x >> "item-$SVAR_INDEX"
ITEM
SCENARIO
run 0
check 'map counts exclude only empty lines' voice_has mapped '"total":4,"ok":4,"err":0,"unknown":0'
check 'output preserves input order, duplicates and spaces' voice_has mapped '"out":"<0:two words>\n<1:* ; ()>\n<2:  end  >\n<3:two words>"'
check 'stderr is assembled in input order' voice_has mapped '"err":"err0\nerr1\nerr2\nerr3"'
for i in 0 1 2 3; do check "item $i ran once" bytes_are "item-$i" x; done
SVAR_EACH_MAX=3 run 1
check 'over the item limit' voice_has mapped '"total":4,"ran":0'
for i in 0 1 2 3; do check "over cap did not run item $i" bytes_are "item-$i" x; done
printf '\r\n\n' >input
run 0
check 'zero items skipped' voice_has mapped '"state":"skipped"'
check 'zero items counted' voice_has mapped '"total":0'
for i in 0 1 2 3; do check "empty input did not run item $i" bytes_are "item-$i" x; done

# Unconditional mapping uses available output after an error. Conditional mapping skips it.
cat >scenario.svar <<'SCENARIO'
As t, plz.
broken = sh("printf usable; exit 7")
always = broken |* sh("printf x >> always; cat")
guarded = broken ?|* sh("printf x >> guarded; cat")
SCENARIO
run 1
check '|* took output of failed receiver' voice_has always '"out":"usable"'
check '|* ran after receiver failure' bytes_are always x
check '?|* skipped failed receiver' voice_has guarded '"state":"skipped"'
check 'guarded payload was not executed' test ! -e guarded

# Fail item 1 only on its first try. No other item should be submitted twice.
cat >scenario.svar <<'SCENARIO'
As t, plz.
source = say("a\nb\nc")
@idem("retry same item") mapped = source |* sh("printf x >> attempt-$SVAR_INDEX; if [[ $SVAR_INDEX == 1 && $(cat attempt-1) == x ]]; then exit 21; fi; cat").again(1)
SCENARIO
run 0
check 'retry totals count items, not invocations' voice_has mapped '"total":3,"ok":3,"err":0,"unknown":0'
check 'successful first item once' bytes_are attempt-0 x
check 'failed middle item twice' bytes_are attempt-1 xx
check 'successful last item once' bytes_are attempt-2 x
check 'retry result remains in position' voice_has mapped '"out":"a\nb\nc"'

cat >scenario.svar <<'SCENARIO'
As t, plz.
source = say("good\nbad\ntimeout")
@timeout(1) mapped = source |* sh("case $SVAR_ITEM in bad) exit 7 ;; timeout) sleep 4 ;; esac; cat")
SCENARIO
run 1
check 'mixed outcomes counted by category' voice_has mapped '"total":3,"ok":1,"err":1,"unknown":1'
check 'err item identified' voice_has mapped '"index":1,"item":"bad","state":"err"'
check 'unknown item identified' voice_has mapped '"index":2,"item":"timeout","state":"unknown"'
printf 'l4-resume: %d passed, %d did not pass\n' "$pass" "$fail"
(( fail == 0 ))
