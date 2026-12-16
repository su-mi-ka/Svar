# The svar call: statements written by one step run as another Svar (shells expanded from shells).
# Sourced by test.sh after its helper definitions. Messages are checked in Japanese (SVAR_LANG=ja in test.sh).
# svar の呼び出し（行が書いた記術を、もう一つの svar で走らせる）の柵。test.sh から読む。
mkdir -p "$T/x" && cd "$T/x" || exit 2

# --- A generated script runs; its lines join the voices as "line/child"; the line is ok only when they are ---
run x_pipe <<'E'
As t, plz.
gen = sh <<'END'
printf '%s\n' 'a = sh("echo A")' 'b = a?.sh("echo B{a.out}")'
END
run = gen | svar()
after = run?.sh("echo '{run.out}' | wc -l")
E
ok expand_pipe_lines '((RC == 0)) && field run/a "\"out\":\"A\"" && field run/b "\"out\":\"BA\"" && field run/b "\"state\":\"ok\""'
ok expand_pipe_line '((RC == 0)) && field run "\"expanded\":{\"lines\":2,\"ok\":2,\"err\":0,\"unknown\":0,\"skipped\":0," && field run "\"out\":\"できたと言える: run/a、run/b\""'
# 0.16.0: after の | は一つで、罠で左（echo）が 0 で終わったのを見たので、「できたと言える」に入る（0.15.0 は形だけで外していた）
ok expand_pipe_reply 'has "できたと言える: gen、run/a、run/b、run、after" && ! has "でもよい）: after" && has "\"run/a\":\"ok\",\"run/b\":\"ok\",\"run\":\"ok\""'
ok expand_pipe_out 'field after "\"out\":\"1\""'
ok expand_order '[[ $OUT == *"\"name\":\"run/b\""*"\"name\":\"run\""* ]]'

# --- Fixed scripts are read before anything runs, nested ones too ---
rm -f "$T/x/ran"
run x_refuse <<'E'
As t, plz.
first = sh("touch ran")
outer = svar <<'END'
a = sh("true")
inner = svar <<'IN'
b = shh("true")
IN
END
E
ok expand_static_refused '((RC == 2)) && [[ ! -e $T/x/ran ]] && has "\"line\":3" && has "その 2 行目" && has "その 1 行目" && has "shh"'
OUT=$(env -u SVAR_LANG -u LC_ALL -u LC_MESSAGES LANG=ja_JP.UTF-8 bash "$SVAR" "$T/x_refuse.svar" 2>&1); RC=$?
ok expand_static_refused_lang '((RC == 2)) && has "その 2 行目" && has "知らない呼び出し"'
run x_nested <<'E'
As t, plz.
outer = svar <<'END'
a = sh("echo A")
inner = svar <<'IN'
b = sh("echo B")
IN
END
E
ok expand_nested '((RC == 0)) && field outer/a "\"out\":\"A\"" && field outer/inner/b "\"out\":\"B\"" && field outer/inner "\"state\":\"ok\"" && has "outer/inner/b、outer/inner、outer"'
OUT=$(bash "$SVAR" --plan "$T/x_nested.svar"); RC=$?
ok expand_plan_nested '((RC == 0)) && has "\"name\":\"outer\",\"call\":\"svar\"" && has "\"expands\":{\"actor\":\"t\"" && has "\"name\":\"inner\",\"call\":\"svar\"" && has "\"name\":\"b\",\"call\":\"sh\""'
OUT=$(bash "$SVAR" --plan "$T/x_pipe.svar"); RC=$?
ok expand_plan_at_run '((RC == 0)) && has "\"name\":\"run\",\"call\":\"svar\"" && has "\"expands\":\"at run\""'

# --- A generated script that cannot be read runs nothing; the line says why ---
run x_dyn <<'E'
As t, plz.
gen = sh <<'END'
printf '%s\n' 'a = sh("touch made")' 'b = shh("true")'
END
run = gen | svar()
next = run?.sh("touch next")
E
ok expand_dynamic_refused '((RC == 1)) && field run "\"state\":\"err\"" && field run "走らせる前に断られた" && field run "shh" && [[ ! -e $T/x/made && ! -e $T/x/next ]] && field next "\"state\":\"skipped\""'

# --- The parent agrees with the child's records: a failure or an unconfirmed line below is not ok above ---
run x_fail <<'E'
As t, plz.
run = svar <<'END'
good = sh("echo fine")
bad = sh("exit 7")
@verify(sh("false")) sent = sh("true")
END
E
ok expand_failed '((RC == 1)) && field run "\"state\":\"err\"" && field run "3 行のうち 1 行が通らなかった" && field run/bad "\"code\":7" && has "通らなかった: run/bad、run"'
ok expand_failed_counts 'field run "\"ok\":1,\"err\":1,\"unknown\":1"'
run x_unk <<'E'
As t, plz.
run = svar <<'END'
@verify(sh("false")) sent = sh("true")
END
E
ok expand_unknown '((RC == 3)) && field run "\"state\":\"unknown\"" && field run "確かめられていない" && has "送ったまで（効いたかは分からない）: run/sent、run"'

# --- Nothing to expand is not ok ---
run x_empty <<'E'
As t, plz.
gen = sh("echo '# nothing here'")
run = gen | svar()
E
ok expand_empty '((RC == 0)) && field run "\"state\":\"skipped\"" && field run "\"code\":null" && field run "svar の記術が空"'

# --- Depth and size limits stop runaway expansion before it runs ---
cat >"$T/x/gen.sh" <<'G'
n=$(cat count 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > count
if ((n < 6)); then printf '%s\n' "g = sh(\"bash $0\")" 'r = g | svar()'; else echo 'bottom = say("bottom")'; fi
G
rm -f "$T/x/count"
printf 'As t, plz.\ng = sh("bash %s")\nr = g | svar()\n' "$T/x/gen.sh" >"$T/x/deep.svar"
OUT=$(SVAR_EXPAND_DEPTH=3 bash "$SVAR" "$T/x/deep.svar" 2>&1); RC=$?
ok expand_depth '((RC == 1)) && [[ $(cat "$T/x/count") == 4 ]] && has "3 段より深い" && field r "\"state\":\"err\""'
rm -f "$T/x/count"
OUT=$(bash "$SVAR" "$T/x/deep.svar" 2>&1); RC=$?
ok expand_depth_ok '((RC == 0)) && [[ $(cat "$T/x/count") == 6 ]] && field r/r/r/r/r/r/bottom "\"out\":\"bottom\""'
cat >"$T/x_max.svar" <<'E'
As t, plz.
gen = sh("for i in 1 2 3 4 5; do echo \"l$i = sh(\\\"touch m$i\\\")\"; done")
run = gen | svar()
E
OUT=$(SVAR_EXPAND_MAX=3 bash "$SVAR" "$T/x_max.svar" 2>&1); RC=$?
ok expand_max '((RC == 1)) && has "SVAR_EXPAND_MAX" && [[ ! -e $T/x/m1 ]]'

# --- Retries and --again: lines that were ok in the child do not run twice ---
rm -f "$T/x/log" "$T/x/flaky"
run x_retry <<'E'
As t, plz.
@idem("the child script is safe to send again") run = svar("first = sh(\"echo first >> log\")\nflaky = sh(\"n=$(cat flaky 2>/dev/null || echo 0); echo $((n + 1)) > flaky; echo flaky >> log; [ $n -ge 1 ]\")").again(2)
E
ok expand_retry '((RC == 0)) && [[ $(grep -c first log) == 1 && $(grep -c flaky log) == 2 ]] && field run "\"attempts\":2" && field run/first "\"reused\":true"'
rm -f "$T/x/log2" "$T/x/ok2"
cat >"$T/x/resume.svar" <<'E'
As t, plz.
gen = sh("printf '%s\\n' 'a = sh(\"echo a >> log2\")' 'b = sh(\"echo b >> log2; test -f ok2\")'")
run = gen | svar()
E
OUT=$(bash "$SVAR" "$T/x/resume.svar"); prev=${OUT##*'"work":"'}; prev=${prev%%'"'*}
touch "$T/x/ok2"
OUT=$(bash "$SVAR" --again "$prev" "$T/x/resume.svar"); RC=$?
ok expand_resume '((RC == 0)) && [[ $(grep -c a log2) == 1 && $(grep -c b log2) == 2 ]] && field run/a "\"reused\":true" && field run "\"state\":\"ok\""'
rm -f "$T/x/log3"
cat >"$T/x/stale.svar" <<'E'
As t, plz.
up = sh("echo up >> log3")
gen = sh("printf '%s\\n' 'a = sh(\"echo a >> log3\")' '@pure(\"only reads the log file\") b = sh(\"cat log3\")'")
run = gen | svar()
E
OUT=$(bash "$SVAR" "$T/x/stale.svar"); prev=${OUT##*'"work":"'}; prev=${prev%%'"'*}
sed -i 's/echo up/echo UP/' "$T/x/stale.svar"
OUT=$(bash "$SVAR" --again "$prev" "$T/x/stale.svar"); RC=$?
ok expand_stale '((RC == 3)) && [[ $(grep -c "^a$" log3) == 1 ]] && field run/a "\"stale_after\":\"up\"" && field run/b "\"out\":\"up\\na\\nUP\"" && field run "\"state\":\"unknown\""'

# --- Brief replies, places, arguments, the actor, time limits, aliases ---
OUT=$(SVAR_BRIEF=1 bash "$SVAR" "$T/x_pipe.svar"); RC=$?
ok expand_brief '((RC == 0)) && has "{\"name\":\"run/a\",\"state\":\"ok\",\"out_path\":" && field gen "\"out_path\":" && field run "\"expanded\":2"'
mkdir -p "$T/x/sub"
cat >"$T/x/in.svar" <<'E'
As t, plz.
@in("sub") run = svar("p = sh(\"basename \\\"$PWD\\\"; echo $1\")")
E
OUT=$(bash "$SVAR" "$T/x/in.svar" a1); RC=$?
ok expand_in_args '((RC == 0)) && field run/p "\"out\":\"sub\\na1\""'
run x_actor <<'E'
As t, plz.
run = svar("As someone, plz.\na = sh(\"touch actor_ran\")")
E
ok expand_actor '((RC == 2)) && has "someone" && [[ ! -e $T/x/actor_ran ]]'
T0=$EPOCHSECONDS
run x_time <<'E'
As t, plz.
@timeout(1) run = svar("a = sh(\"sleep 8; echo never\")")
E
ok expand_timeout '((RC == 3)) && field run "\"state\":\"unknown\"" && field run "\"code\":124" && ((EPOCHSECONDS - T0 < 7))'
run x_alias <<'E'
As t, plz.
run = 展開 <<'END'
a = say("日本語")
END
E
ok expand_alias '((RC == 0)) && field run/a "\"out\":\"日本語\""'
run x_serve <<'E'
As t, plz.
run = svar <<'END'
@serve(sh("test -s beat")) tick = sh("while :; do date +%s > beat; sleep 0.3; done")
heard = tick.read("beat")
END
E
ok expand_serve_stops '((RC == 0)) && has "{\"line\":1,\"name\":\"run/tick\",\"stopped\":true" && has "起こしておいて、終わりに止めた: run/tick"'

# --- Refused before running: forms the svar call does not take ---
nbad=0
for bad in 'r = svar()' 'g = say("x")\nr = g | svar("a = sh(\\"true\\")")' 'g = say("x")\nr = g |* svar("a = sh(\\"true\\")")' \
  '@verify(svar("a = sh(\\"true\\")")) r = sh("true")' 'r = svar("")' '@strict r = svar("a = sh(\\"true\\")")' \
  '@serve(svar("a = sh(\\"true\\")")) r = sh("sleep 1")'; do
  ((++nbad))
  printf "As t, plz.\nfirst = sh(\"touch refused_ran\")\n$bad\n" >"$T/x/bad.svar"
  OUT=$(bash "$SVAR" "$T/x/bad.svar" 2>&1); RC=$?
  ok "expand_refuse_$nbad" '((RC == 2)) && [[ ! -e $T/x/refused_ran ]]'
done

# --- Children get the caller's locale back (no env(1) between) ---
OUT=$(LC_ALL=C.UTF-8 bash "$SVAR" --as t -c 'echo "[${LC_ALL-unset}]"'); RC=$?
ok locale_child_set '((RC == 0)) && field 命令 "\"out\":\"[C.UTF-8]\""'
OUT=$(env -u LC_ALL bash "$SVAR" --as t -c 'echo "[${LC_ALL-unset}]"'); RC=$?
ok locale_child_unset '((RC == 0)) && field 命令 "\"out\":\"[unset]\""'
printf 'As t, plz.\nrun = svar("a = sh(\\"echo [${LC_ALL-unset}]\\")")\n' >"$T/x/loc.svar"
OUT=$(LC_ALL=C.UTF-8 bash "$SVAR" "$T/x/loc.svar"); RC=$?
ok locale_expanded '((RC == 0)) && field run/a "\"out\":\"[C.UTF-8]\""'
cd "$T/cwd0" || exit 2
# --- The example runs as it is ---
OUT=$(bash "$SVAR" "$HERE/examples/expand.svar" 2>&1); RC=$?
ok example_expand '((RC == 0)) && field counts/len_gamma "\"out\":\"5\"" && field check/again/done "\"out\":\"nested\"" && field check "\"state\":\"ok\""'
cd "$T/cwd0" || exit 2
