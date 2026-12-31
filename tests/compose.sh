# Composition borrowed from berylx (0.14.0): resources (@hold), rescue (!. and !|), transactions (@tx), and --graph.
# Sourced by test.sh after its helper definitions. Messages are checked in Japanese (SVAR_LANG=ja in test.sh).
# ベリルクスから借りた組み立て（0.14.0）の柵: 資源（@hold）・拾い直し（!. と !|）・組の確定（@tx）・図（--graph）。test.sh から読む。
_cw=$PWD
mkdir -p "$T/compose" && cd "$T/compose" || exit 2
nth() { sed -n "${2}p" "$1" | tr -d '\r'; }   # nth ファイル 行番号
pos() { grep -n -x -- "$2" "$1" | head -1 | cut -d: -f1; }  # pos ファイル 字 — その字の行が何行目か

# --- 拾い直し: 通らなかったと決まった受け手だけを、その文脈ごと受け取って別の道へ回す ---
run c_rescue <<'E'
As t, plz.
a = sh("echo boom >&2; exit 3")
r = a!.sh("echo got {_.code} {_.err}")
p = a !| sh("cat")
q = a !. sh("echo spaced")
b = sh("true")
n = b!.sh("echo never")
E
ok rescue_runs '((RC == 0)) && field r "\"out\":\"got 3 boom\"" && field r "\"state\":\"ok\""'
ok rescue_pipe_err 'field p "\"out\":\"boom\""'
ok rescue_spaced 'field q "\"out\":\"spaced\""'
ok rescue_keeps_failure 'field a "\"state\":\"err\"" && has "\"a\":\"err\"" && has "通らなかったが、拾い直した: a（「r」が拾い直した）" && ! has "通らなかった: a"'
ok rescue_not_failed 'field n "\"state\":\"skipped\"" && field n "拾い直さなかった: 「b」は通っている"'
run c_rescue_unknown <<'E'
As t, plz.
@verify(sh("false"))
u = sh("true")
ru = u!.sh("echo picked")
E
ok rescue_not_unknown '((RC == 3)) && field ru "\"state\":\"skipped\"" && field ru "送ったまで" && ! has picked'
run c_rescue_fails <<'E'
As t, plz.
a2 = sh("exit 2")
r2 = a2!.sh("exit 5")
E
ok rescue_also_fails '((RC == 1)) && has "通らなかった: a2、r2" && ! has "拾い直した:"'
OUT=$(bash "$SVAR" --plan "$T/c_rescue.svar"); RC=$?
ok rescue_plan '((RC == 0)) && has "\"name\":\"r\",\"call\":\"sh\",\"wave\":1,\"waits\":[\"a\"],\"effect\":\"外へ効くかもしれない\",\"rescue\":true"'

# --- 資源: 同じ名を握った行は同時に走らない。* は一本だけで走り、走り出すまで後ろの行も起こさない ---
run c_hold <<'E'
As t, plz.
@hold(g)
x = sh("echo s-x >> hold.log; sleep 0.5; echo e-x >> hold.log")
@hold(g, other)
y = sh("echo s-y >> hold.log; sleep 0.5; echo e-y >> hold.log")
E
ok hold_serial '((RC == 0)) && f=$(nth hold.log 1) && [[ $f == s-? && $(nth hold.log 2) == "e-${f#s-}" && $(nth hold.log 3) == s-? ]]'
run c_alone <<'E'
As t, plz.
o1 = sh("echo s-o1 >> alone.log; sleep 0.5; echo e-o1 >> alone.log")
@hold(*)
m = sh("echo s-m >> alone.log; sleep 0.5; echo e-m >> alone.log")
o2 = sh("echo s-o2 >> alone.log; sleep 0.5; echo e-o2 >> alone.log")
E
ok hold_alone '((RC == 0)) && (($(pos alone.log e-m) == $(pos alone.log s-m) + 1)) && (($(pos alone.log s-m) == $(pos alone.log e-o1) + 1))'
ok hold_alone_first '(($(pos alone.log s-m) < $(pos alone.log s-o2)))'
OUT=$(bash "$SVAR" --plan "$T/c_hold.svar"); RC=$?
ok hold_plan '((RC == 0)) && has "\"hold\":[\"g\"]" && has "\"hold\":[\"g\",\"other\"]"'

# --- 組の確定: 組の行が全部 ok の時だけ write を書く先へ置く。一つでも ok でなければ一つも書かない ---
run c_tx <<'E'
As t, plz.
@tx(cfg)
w = write("out/a.txt") <<'END'
hello
END
@tx(cfg)
chk = sh("sleep 0.5; grep -q hello {w.staged} && test ! -e out/a.txt")
after = w.sh("cat out/a.txt")
cat out/a.txt
E
ok tx_commit '((RC == 0)) && [[ $(cat out/a.txt) == hello ]] && field w "組「cfg」が全部 ok だったので書いた" && field w "\"verified\":true"'
ok tx_staged_read 'field chk "\"state\":\"ok\""'
ok tx_outside_waits 'field after "\"out\":\"hello\""'
ok tx_bash_waits 'field bash:9 "\"out\":\"hello\""'
run c_tx_fail <<'E'
As t, plz.
@tx(cfg)
w1 = write("out/b.txt") <<'END'
one
END
@tx(cfg)
w2 = write("out/c.txt") <<'END'
two
END
@tx(cfg)
chk = sh("sleep 0.3; exit 1")
af = w1?.sh("cat out/b.txt")
E
ok tx_rollback '((RC == 1)) && [[ ! -e out/b.txt && ! -e out/c.txt ]] && field w1 "\"state\":\"skipped\"" && field w2 "\"state\":\"skipped\""'
ok tx_rollback_note 'field w1 "書かなかった: 組「cfg」の「chk」が ok ではなかった" && field w1 "\"out\":\"\""'
ok tx_rollback_after 'field af "\"state\":\"skipped\""'
OUT=$(bash "$SVAR" --plan "$T/c_tx.svar"); RC=$?
ok tx_plan '((RC == 0)) && has "\"tx\":\"cfg\""'
printf 'As t, plz.\na = sh("echo x")\nb = sh("cat {a.staged}")\n' >"$T/c_staged.svar"
OUT=$(bash "$SVAR" "$T/c_staged.svar"); RC=$?
ok tx_staged_not_tx '((RC == 2)) && has "は @tx の付いた write の行にだけ使える"'
printf 'As t, plz.\n@tx(a) @tx(b) w = write("x.txt") <<'"'"'END'"'"'\nx\nEND\n' >"$T/c_tx2.svar"
OUT=$(bash "$SVAR" "$T/c_tx2.svar"); RC=$?
ok tx_twice '((RC == 2)) && has "@tx は一行に一つだけ" && [[ ! -e x.txt ]]'
printf 'As t, plz.\n@tx(a) @serve(sh("true")) s = sh("sleep 3")\n' >"$T/c_tx3.svar"
OUT=$(bash "$SVAR" "$T/c_tx3.svar"); RC=$?
ok tx_serve_refused '((RC == 2)) && has "@serve の行に @tx は付けられない"'

# --- 図: 同じ木を Mermaid の図として読む（走らせない） ---
# 足すのは文だけ（二つ目の As 名前, plz. は 0.17.0 から読む前に断る）/ append the statement only: a second actor line is refused
printf 't0 = sh("touch ran.txt")\n' >>"$T/c_rescue.svar"
OUT=$(bash "$SVAR" --graph "$T/c_rescue.svar"); RC=$?
ok graph_edges '((RC == 0)) && has "flowchart TD" && has "L0 -- \"!.\" --> L1" && has "L0 -- \"!|\" --> L2" && has "L4 -- \"!.\" --> L5"'
ok graph_no_run '[[ ! -e ran.txt ]]'
OUT=$(bash "$SVAR" --graph "$T/c_tx.svar"); RC=$?
ok graph_tx '((RC == 0)) && has "subgraph tx0[\"@tx(cfg)\"]" && has "L0 -- \"{}\" --> L1" && has "L0 -- \".\" --> L2" && has "L2 -.-> L3"'
OUT=$(bash "$SVAR" --graph "$T/c_alone.svar"); RC=$?
ok graph_hold '((RC == 0)) && has "m<br/>sh<br/>@hold(*)"'

# --- 展開の子で拾い直した行は、親の行の数に残り、親は通らなかったことにしない ---
run c_expand <<'E'
As t, plz.
run = svar <<'END'
a = sh("exit 2")
r = a!.sh("true")
END
E
ok expand_rescued '((RC == 0)) && field run "\"rescued\":1" && field run "\"state\":\"ok\"" && has "通らなかったが、拾い直した: run/a（「run/r」が拾い直した）"'

# --- 0.15.0: 組の write も @expect・@reject を通す（控える時）。通らなければ組は一つも書かない ---
run c_tx_expect <<'E'
As t, plz.
@tx(cfg) @expect("NOPE")
w = write("out/e.txt") <<'END'
x
END
@tx(cfg)
w2 = write("out/f.txt") <<'END'
y
END
E
ok tx_expect_checked '((RC == 1)) && [[ ! -e out/e.txt && ! -e out/f.txt ]] && field w "\"state\":\"err\"" && field w "@expect に合わない" && field w2 "\"state\":\"skipped\""'
run c_tx_reject <<'E'
As t, plz.
@tx(rj) @reject("out/")
w = write("out/r.txt") <<'END'
x
END
E
ok tx_reject_checked '((RC == 1)) && [[ ! -e out/r.txt ]] && field w "\"state\":\"err\""'
run c_tx_expect_ok <<'E'
As t, plz.
@tx(ok1) @expect("out/g")
w = write("out/g.txt") <<'END'
x
END
E
ok tx_expect_pass '((RC == 0)) && [[ $(cat out/g.txt) == x ]] && field w "\"state\":\"ok\""'

# --- 0.15.0: 組の確定（書く瞬間）は、同じ資源を握る行が走っていない時にだけ。待つ間は新しく握らせない ---
run c_tx_hold <<'E'
As t, plz.
@tx(g) @hold(r)
w = write("out/h.txt") <<'END'
new
END
@tx(g)
slow = sh("sleep 1")
@hold(r)
other = sh("cat out/h.txt 2>/dev/null || echo none; sleep 2; cat out/h.txt 2>/dev/null || echo none")
E
ok tx_hold_covers_commit '((RC == 0)) && field other "\"out\":\"none\\nnone\"" && [[ $(cat out/h.txt) == new ]]'

run c_tx_alone <<'E'
As t, plz.
@tx(a) @hold(*)
w = write("out/s.txt") <<'END'
new
END
@tx(a)
slow = sh("sleep 1")
bg = sh("sleep 2")
mid = sh("sleep 1.3")
late = mid.sh("cat out/s.txt 2>/dev/null || echo none; sleep 1; cat out/s.txt 2>/dev/null || echo none")
E
ok tx_alone_waits_for_all '((RC == 0)) && field late "\"out\":\"new\\nnew\"" && [[ $(cat out/s.txt) == new ]]'

# --- 0.15.0: 終了 0 でも、| の後ろに終了コードが隠れる行は「できたと言える」に混ぜない ---
# 0.23.0: 命令の名を読めない左（走るまで決まらない $x）は 0.16.0 と同じ unknown。名を読める左は下の pipe_known_* が見る
run c_piped --no-auto <<'E'
As t, plz.
hidden = sh("x=false; $x | tail -1")
seen = sh("echo fine")
@strict strict = sh("echo fine | tail -1")
@expect("fine") ex = sh("echo fine | tail -1")
alt = sh("false || echo fine")
multi = sh("f() { echo a | sort -u; }; f; echo b | tail -1")
blk = sh <<'END'
(
echo a | cat
)
true
END
E
# 0.16.0: 左が落ちた最後の | は unknown（返事の文も別）。罠で読めなかった | は、今までどおり形で名指す
# 0.24.6: 一番外の | は途中の物も読めるようになったので、読めない形は関数と ( ) の中で作る
ok reply_piped_named '((RC == 3)) && field hidden "\"state\":\"unknown\"" && has "できたと言える: seen、strict、ex、alt" && has "| の左が通らなくても、この行の状態には出ない" && has "でもよい）: multi、blk" && has "hidden（左が終了 1）"'

# --- 0.16.0: sh の行は BASH_ENV の EXIT の罠で、最後の | の終了コードを読む。終了 0 でも左が落ちていれば ok と言わない ---
run c_pipe_left --no-auto <<'E'
As t, plz.
gone = sh("x=false; $x | tail -1")
sig = sh("seq 1 200000 | head -1")
fine = sh("echo ok | tail -1")
two = sh("cd . && f=false && $f | cat")
leak = sh("echo \"[${BASH_ENV-}][${SVAR_PIPE_OUT-}][${SVAR_USER_BASH_ENV-}]\"")
nest = sh("bash -c 'false | cat'; echo done")
lastok = sh("grep zzz /dev/null | cat; true")
endcat = sh("echo a; echo b | cat")
sigq = sh("true | cat; seq 1 200000 | head -1")
quo = sh("echo '|' >/dev/null; seq 1 200000 | head -1")
E
ok pipe_left_unknown '((RC == 3)) && field gone "\"state\":\"unknown\"" && field gone "最後の | の左が終了 1 で終わった" && field two "\"state\":\"unknown\"" && has "でもよい）: gone（左が終了 1）、two（左が終了 1）"'
# 0.23.0: 名を読めない左でも、SIGPIPE の 141 は通らなかった数に入れない（名を読める左は pipe_known も外すので、こちらで見る）
# 0.24.0: 引用の中の | は並びではないと読めるようになった（quo は名を読めて「できたと言える」）。名を読めない左は、並びが二つある台本（sigq）で作る
ok pipe_left_sigpipe 'field sig "\"state\":\"ok\"" && field sig "\"out\":\"1\"" && field sigq "\"state\":\"ok\""'
ok pipe_left_env_clean 'field leak "\"out\":\"[][][]\"" && field nest "\"state\":\"ok\""'
ok pipe_left_observed_done 'has "できたと言える: sig、fine、leak、nest、lastok、endcat、sigq、quo" && ! has "でもよい）: sigq" && field quo "\"state\":\"ok\""'
# 0.23.0: 名を読める左は、Auto に関わらず命令の決まりで判じる（false は通らない、SIGPIPE は通らなかったことにしない）
for flag in --auto ''; do
run c_pipe_known ${flag:+"$flag"} <<'E'
As t, plz.
gone = sh("false | tail -1")
two = sh("cd . && false | cat")
sig = sh("seq 1 200000 | head -1")
fine = sh("echo ok | tail -1")
E
ok "pipe_known_failed${flag}" '((RC == 1)) && field gone "\"state\":\"err\"" && field gone "最後の | の左の false（終了 1）が通らなかった" && field two "\"state\":\"err\"" && field two "最後の | の左の false（終了 1）が通らなかった" && has "通らなかった: gone、two"'
ok "pipe_known_rest${flag}" 'field sig "\"state\":\"ok\"" && has "できたと言える: sig、fine"'
done
printf 'FROMENV=from-user-env\n' >"$T/compose/uenv.sh"   # export しない（svar 自身が読んだ値は子へ渡らない）
BASH_ENV=$T/compose/uenv.sh run c_user_env <<'E'
As t, plz.
fromenv = sh("echo \"[${FROMENV-}]\"")
E
ok pipe_left_keeps_user_env 'field fromenv "\"out\":\"[from-user-env]\""'
# --- 0.18.2: 講義の手元から届いたイシュー五件（2026-12-15・su-mi-ka/Svar a430840） ---
# 1. 握る名に $ や ] があっても、名は字のまま握る（実行だけが声を出さずに落ちない）
run c_hold_odd <<'E'
As t, plz.
@hold($safe)
d1 = sh("echo s-1 >> odd.log; sleep 0.3; echo e-1 >> odd.log")
@hold($safe)
d2 = sh("echo s-2 >> odd.log; sleep 0.3; echo e-2 >> odd.log")
@hold(a]b, `x`, ~y)
d3 = sh("true")
E
ok hold_odd_name '((RC == 0)) && field d3 "\"state\":\"ok\"" && f=$(nth odd.log 1) && [[ $f == s-? && $(nth odd.log 2) == "e-${f#s-}" ]]'
OUT=$(bash "$SVAR" --plan "$T/c_hold_odd.svar"); RC=$?
ok hold_odd_plan '((RC == 0)) && has "\"hold\":[\"\$safe\"]" && has "\"hold\":[\"a]b\",\"\`x\`\",\"~y\"]"'
# 2. @hold(*) の行が受け手を待っている間も、後ろに書いた行に先を越されない
run c_alone_wait <<'E'
As t, plz.
pre = sh("echo s-pre >> aw.log; sleep 0.4; echo e-pre >> aw.log")
@hold(*)
meas = pre.sh("echo s-m >> aw.log; sleep 0.1; echo e-m >> aw.log")
post = sh("echo s-post >> aw.log; sleep 0.1; echo e-post >> aw.log")
E
ok hold_alone_not_overtaken '((RC == 0)) && (($(pos aw.log s-post) > $(pos aw.log e-m)))'
# 2b. ただし、その行が待つ後ろの行（組の後ろの行）は先に起こす（起こさないと待ちが終わらない）
run c_alone_need <<'E'
As t, plz.
@tx(A)
a = write("need.txt") <<'X'
1
X
@hold(*)
m = a.sh("cat need.txt")
@tx(A)
c = sh("true")
E
ok hold_alone_need '((RC == 0)) && field m "\"state\":\"ok\"" && field m "\"out\":\"1\""'
# 3. 互い違いの二組は、待ちが輪になる。計画の時に輪を名指して断り、一行も走らせない
run c_cycle <<'E'
As t, plz.
@tx(A)
a = write("cyc.txt") <<'X'
1
X
@tx(B)
b = a.sh("true")
@tx(A)
c = b.sh("true")
E
ok wait_cycle '((RC == 2)) && [[ ! -e cyc.txt ]] && has "待ちが輪になる: 「b」 → 組「A」の「c」 → 「b」" && has "\"line\":7"'
OUT=$(bash "$SVAR" --plan "$T/c_cycle.svar"); RC=$?
ok wait_cycle_plan '((RC == 2)) && has "待ちが輪になる"'
# 3b. 塊を挟んでも輪は見える（塊は上の全部を待つ）
run c_cycle_block <<'E'
As t, plz.
@tx(A)
a = write("cyc2.txt") <<'X'
1
X
b = a.sh("true")
echo between
@tx(A)
c = sh("true")
E
ok wait_cycle_block '((RC == 2)) && [[ ! -e cyc2.txt ]] && has "待ちが輪になる: 「b」 → 組「A」の「c」 → 「bash:7」 → 「b」"'
# 4. 図と計画は、素の bash の塊が待つ相手を全部出す（上の行のうち、ほかの上の行に待たれていない物）
run c_block <<'E'
As t, plz.
a = sh("sleep 0.4; echo a >> blk.log")
b = sh("true")
echo blk >> blk.log
c = sh("true")
E
ok block_waits_a '((RC == 0)) && [[ $(nth blk.log 1) == a && $(nth blk.log 2) == blk ]]'
OUT=$(bash "$SVAR" --graph "$T/c_block.svar"); RC=$?
ok graph_block_waits_all '((RC == 0)) && has "L0 -.-> L2" && has "L1 -.-> L2" && has "L2 -.-> L3"'
OUT=$(bash "$SVAR" --plan "$T/c_block.svar"); RC=$?
ok plan_block_waits_all '((RC == 0)) && has "\"name\":\"bash:4\",\"call\":\"sh\",\"wave\":1,\"waits\":[\"a\",\"b\"]" && has "\"name\":\"c\",\"call\":\"sh\",\"wave\":2,\"waits\":[\"bash:4\"]"'
run c_block_chain <<'E'
As t, plz.
a = sh("true")
b = a.sh("true")
echo blk
E
OUT=$(bash "$SVAR" --plan "$T/c_block_chain.svar"); RC=$?
ok plan_block_waits_frontier '((RC == 0)) && has "\"name\":\"bash:4\",\"call\":\"sh\",\"wave\":2,\"waits\":[\"b\"]"'
# 5. 中身の決まった子が握る名は、子を呼ぶ行が親の中で握る（親の同じ名の行と重ならない）
run c_child_hold <<'E'
As t, plz.
@hold(rec)
p = sh("echo s-p >> ch.log; sleep 0.5; echo e-p >> ch.log")
k = svar <<'CHILD'
@hold(rec)
inner = sh("echo s-in >> ch.log; sleep 0.5; echo e-in >> ch.log")
CHILD
E
ok child_hold_lifted '((RC == 0)) && f=$(nth ch.log 1) && [[ $(nth ch.log 2) == "e-${f#s-}" ]]'
OUT=$(bash "$SVAR" --plan "$T/c_child_hold.svar"); RC=$?
ok child_hold_plan '((RC == 0)) && has "\"name\":\"k\",\"call\":\"svar\",\"wave\":0,\"waits\":[],\"effect\":\"外へ効くかもしれない\",\"hold\":[\"rec\"]"'
cd "$_cw" || exit 2
