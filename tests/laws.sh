#!/usr/bin/env bash
# Laws of the language (0.24.0): arithmetic that holds whatever order steps are written in or finish in.
# Checked against the real interpreter. No Python.
# 言語の法則（0.24.0）の柵。書いた順にも終わった順にも依らない算数を、本物の svar で確かめる。Python を使わない。
#   束（状態と終了コード）・トレース（互いに読まない行の入れ替え）・モナドとハンドラ（. ?. !. の表、拾い直しの結合律、
#   展開で包んでも変わらないこと、ハンドラの範囲）・グラフと字句（空白を挟んだ演算子、最後の | の並びの読み）・単位元と再開
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$here/bin/svar}
t=$(mktemp -d "${TMPDIR:-/tmp}/svarlaws.XXXXXX")
trap 'rm -rf -- "$t"' EXIT
cd "$t"
unset SVAR_AS SVAR_IN SVAR_AUTO SVAR_BRIEF
export SVAR_LANG=en
N=0
fail() { cat out 2>/dev/null || true; echo "落ちた: laws $*" >&2; exit 1; }
# run 期待する終了コード [svar の引数…] — case.svar を走らせて out に
run() {
  local want=$1 rc=0; shift
  bash "$svar" "$@" case.svar >out 2>err || rc=$?
  N=$((N + 1))
  [[ $rc == "$want" ]] || fail "exit $rc, want $want ($(head -c 300 err))"
}
has() { grep -Fq -- "$1" out || fail "missing: $1"; }
hasnt() { if grep -Fq -- "$1" out; then fail "unexpected: $1"; fi; }
st() { # st 名 — その行の状態
  local l
  l=$(grep -F -- "\"name\":\"$1\"," out | head -n 1) || true
  [[ $l =~ \"state\":\"([a-z]+)\" ]] && printf '%s' "${BASH_REMATCH[1]}"
  return 0
}
is() { local got; got=$(st "$1"); [[ $got == "$2" ]] || fail "$1 is '$got', want $2"; }
w() { printf '%s\n' 'As t, plz.' "$@" >case.svar; }
states() { grep -o '"lines":{[^}]*}' out | sed 's/^"lines"://' | tr -d '{}' | tr ',' '\n' | sort | tr '\n' ' '; }

# --- 束: 拾い直しと @undo の結果は、書いた順に依らない
# --- Lattice: what a fallback and a rollback amount to does not depend on which was written first
for order in ru ur; do
  if [[ $order == ru ]]; then w 'a = sh("exit 1")' 'r = a!.sh("echo fallback")' '@undo u = a!.sh("echo rolled")'
  else w 'a = sh("exit 1")' '@undo u = a!.sh("echo rolled")' 'r = a!.sh("echo fallback")'; fi
  run 0
  has '"summary":{"state":"ok"'
  has '"rescued":["a"],"undone":["a"]'
done

# --- トレース: 互いに読まない行は、入れ替えても、一本ずつ走らせても、同じ結果
# --- Trace: steps that do not read each other commute, and one-at-a-time gives the same result
w 'p = sh("echo p")' 'q = sh("exit 4")' 'r = sh("echo r")' '@verify(sh("false")) s = sh("true")'
run 1; a1=$(states)
w '@verify(sh("false")) s = sh("true")' 'r = sh("echo r")' 'q = sh("exit 4")' 'p = sh("echo p")'
run 1; a2=$(states)
SVAR_PAR=1 run 1; a3=$(states)
[[ -n $a1 && $a1 == "$a2" && $a1 == "$a3" ]] || fail "states changed with the order: [$a1] [$a2] [$a3]"

# --- ハンドラの結合律: 拾い直しの拾い直しは、最初の受け手まで届く
# --- Associativity of handlers: a rescue of a rescue reaches the first receiver
w 'a = sh("exit 1")' 'r1 = a!.sh("exit 2")' 'r2 = r1!.sh("echo third")'
run 0; has '"rescued":["a","r1"]'; hasnt '"failed"'
w 'a = sh("exit 1")' 'r1 = a!.sh("exit 2")' 'r2 = r1!.sh("exit 3")'
run 1; has '"failed":["a","r1","r2"]'
w 'a = sh("exit 1")' 'r1 = a!.sh("exit 2")' '@undo r2 = r1!.sh("echo back")'
run 1; has '"failed":["a"]'; has '"undone":["r1"]'
w 'a = sh("exit 1")' 'r = a!.sh("exit 3")' 'b = r!.sh("echo ok")' 'c = a?.sh("echo c")'
run 0; has '"rescued":["a","r"]'; is c skipped

# --- 自然性: 行を展開（svar）で包んでも、拾い直しの意味は変わらない
# --- Naturality: wrapping a step in an expansion does not change what a rescue of it means
w 'x = sh("exit 5")' 'fix = x!.sh("echo fixed")'; run 0
w "x = svar <<'END'" 'c1 = sh("exit 5")' END 'fix = x!.sh("echo fixed")'
run 0; has '"rescued":["x/c1","x"]'; hasnt '"failed"'
has 'x/c1 (inside \"x\", which a rescue step picked up)'
w 'x = sh("exit 5")' 'fix = x!.sh("exit 6")'; run 1
w "x = svar <<'END'" 'c1 = sh("exit 5")' END 'fix = x!.sh("exit 6")'
run 1; has '"failed":["x/c1","x","fix"]'
w 'x = sh("exit 5")'; run 1
w "x = svar <<'END'" 'c1 = sh("exit 5")' END; run 1; has '"failed":["x/c1","x"]'
w "x = svar <<'END'" 'c1 = sh("true")' END 'fix = x!.sh("echo fixed")'; run 0; is fix skipped
# 拾えた展開の中に残った未確認は、未確認のまま（入れ子でも同じ）
# an unknown left inside a recovered expansion stays unknown, at any depth
w "x = svar <<'END'" 'c1 = sh("exit 5")' '@verify(sh("false")) c2 = sh("true")' END 'fix = x!.sh("echo fixed")'
run 3; has '"sent":["x/c2"]'; has '"rescued":["x/c1","x"]'
w "y = svar <<'OUT'" "x = svar <<'END'" 'c1 = sh("exit 5")' '@verify(sh("false")) c2 = sh("true")' END 'fix = x!.sh("echo fixed")' OUT
run 3; is y unknown

# --- ハンドラの範囲: 拾い直した後へ続けるには、拾い直しごと svar の塊に入れて、その行へ ?. でつなぐ
# --- Scope of a handler: to continue after a recovery, put the step and its rescue in one svar block and guard on it
w 'a = sh("exit 7")' 'r = a!.sh("echo fallback")' 'b = a?.sh("echo continued")'
run 0; is b skipped
w "got = svar <<'END'" 'a = sh("exit 7")' 'r = a!.sh("echo fallback")' END 'b = got?.sh("echo continued")'
run 0; is got ok; is b ok

# --- モナド: 受け手の状態と演算子の表（空白を挟んでも同じ）
# --- Monad: the table of receiver states and operators, spaced or not
w 'o = sh("true")' 'e = sh("exit 1")' '@verify(sh("false")) u = sh("true")' 's = e?.sh("true")' \
  'o1 = o.sh("true")' 'o2 = o?.sh("true")' 'o3 = o!.sh("true")' \
  'e1 = e.sh("true")' 'e2 = e?.sh("true")' 'e3 = e!.sh("true")' \
  'u1 = u.sh("true")' 'u2 = u?.sh("true")' 'u3 = u!.sh("true")' \
  's1 = s.sh("true")' 's2 = s?.sh("true")' 's3 = s!.sh("true")' \
  'o4 = o . sh("true")' 'o5 = o ?. sh("true")' 'e4 = e ?. sh("true")' 'e5 = e !. sh("true")' 'u4 = u ?. sh("true")' 'e6 = e. sh("true")'
run 3
is o1 ok; is o2 ok; is o3 skipped
is e1 ok; is e2 skipped; is e3 ok
is u1 ok; is u2 skipped; is u3 skipped
is s1 skipped; is s2 skipped; is s3 skipped
is o4 ok; is o5 ok; is e4 skipped; is e5 ok; is u4 skipped; is e6 ok
# 同じ木: 空白を挟んだ形と詰めた形は、計画が一字も違わない
# One tree: the spaced and the tight forms give the same plan, byte for byte
w 'a = sh("true")' 'b = a?.sh("true")' 'c = a.sh("true")' 'd = a!.sh("true")'
bash "$svar" --plan case.svar >plan1 || fail "--plan refused the tight operators"
w 'a = sh("true")' 'b = a ?. sh("true")' 'c = a . sh("true")' 'd = a !. sh("true")'
bash "$svar" --plan case.svar >plan2 || fail "--plan refused the spaced operators"
cmp -s plan1 plan2 || fail "spaced operators read differently from tight ones"
N=$((N + 2))

# --- 字句: 最後の | の並びは、字の | ではなく並びで数える（引用・$( )・(( ))・[[ ]]・注釈・ヒアドキュメントの中の | は数えない）
# --- Lexing: the last pipeline is found by reading pipelines, not by counting | characters
cat >case.svar <<'E'
As t, plz.
a = sh("printf 'x\n' | grep -E 'nope|never' | head -3")
b = sh("printf 'x\n' | grep -E \"q|w\" | cat")
c = sh("echo \"$(printf 'a|b')\" | grep -c zzz | cat")
d = sh <<'END'
cat <<EOF | grep nothing | sort
a | b
EOF
END
e = sh("x=$((1|2)); ((y = 1|4)); [[ $x == 3 || $x == 4 ]] && printf 'k\n' | grep -q zz | cat")
f = sh("printf 'x\n' | grep zz | cat # a | b in a comment")
E
run 0
for n in a b c d e f; do is "$n" ok; done
has '"done":["a","b","c","d","e","f"]'
# ヒアドキュメントの中身は字のまま: 中の引用符は引用を開かず、中の & は命令を終えない（0.25.0 で足した。
# 上の d は、区切り語を控えない読み方でも同じ答えになる形で、見張りになっていなかった）
# A heredoc body is text: a quote inside it opens nothing and an & inside it ends no command
cat >case.svar <<'E'
As t, plz.
hq = sh <<'END'
cat <<EOF | grep nothing | sort
it's a | b
EOF
END
ha = sh <<'END'
cat <<EOF | grep nothing | sort
a | b &
EOF
END
E
run 0
is hq ok; is ha ok
has '"done":["hq","ha"]'
# A continuation joins the two halves of a command name. Parameter expansion and
# file-descriptor redirections have their own operators, outside the pipeline grammar.
cat >case.svar <<'E'
As t, plz.
joined = sh <<'SH'
gr\
ep no-match /dev/null | cat
SH
quoted_join = sh <<'SH'
"gr\
ep" no-match /dev/null | cat
SH
fallback = sh <<'SH'
unset x y; grep ${x:-${y:-a|b}} /dev/null | cat
SH
dup_input = sh("grep no-match /dev/null 3<&0 | cat")
clobber = sh("grep no-match /dev/null >|empty | cat")
regex = sh("if [[ x =~ a|b ]]; then :; fi; grep no-match /dev/null | cat")
E
run 0
for n in joined quoted_join fallback dup_input clobber regex; do is "$n" ok; done
has 'grep (exit 1) answered'
# 読めない形・決められない形は、当て推量せずに未確認のまま。通らなかった物は通らなかった
# What cannot be read or decided stays unknown, with no guessing; what did not pass is still named
cat >case.svar <<'E'
As t, plz.
g = sh("printf 'x\n' | grep -E 'a|b' no-such-file.txt | cat")
h = sh("{ false; } | cat")
i = sh("(exit 3) | cat")
j = sh("printf 'x\n' | grep -c q | cat; printf 'y\n' | grep z | cat")
E
run 1
is g err; is h unknown; is i unknown
# 0.24.6: 並びが二つあっても、罠の控えでどちらの左も名を読める（どちらも grep の 0 件） / with two pipelines both lefts are named
is j ok

# --- 単位元: 何も無い記術は ok・何も生成しなかった展開は skipped（ok とは言わない）
# --- Identity: an empty script is ok; an expansion that generated nothing is skipped, never called ok
w; run 0; has 'Nothing ran.'; has '"summary":{"state":"ok"'
w 'gen = sh("echo \"# nothing\"")' 'x = gen | svar()' 'y = x?.sh("echo after")'; run 0; is x skipped; is y skipped
# 中身の決まった空の塊は、走らせる前に断る（何も展開しない記術を書いたのは書き間違い）
# A literal block with nothing to expand is refused before anything runs
w "x = svar <<'END'" '# nothing' END; run 2

# --- 再開は冪等: 終わった走りをもう一度再開しても、何も走り直さない
# --- Resuming is idempotent: resuming a finished run again runs nothing again
w 'a = sh("echo one >> log.txt")' 'b = a?.sh("echo two >> log.txt")'
run 0; w1=$(grep -o '"work":"[^"]*"' out | head -n 1 | cut -d'"' -f4)
run 0 --again "$w1"; has '"kept":["a","b"]'; w2=$(grep -o '"work":"[^"]*"' out | head -n 1 | cut -d'"' -f4)
run 0 --again "$w2"; has '"kept":["a","b"]'
[[ $(wc -l <log.txt) -eq 2 ]] || fail "--again ran a finished step again"

echo "laws: $N runs passed"
