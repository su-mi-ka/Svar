# Hello, world: a person at a terminal opens the script; sudo checks the password; the fences that ask a program
# for its name and reasons are left out. Sourced by test.sh after its helper definitions (SVAR_LANG=ja).
# 人間の詠唱（Hello, world）の柵。test.sh から読む。
mkdir -p "$T/h" && cd "$T/h" || exit 2
printf 'Hello, world\nt = sh("touch hello_ran")\n@idem r = sh("true").again(1)\n' >"$T/h/hello.svar"

# A program has no terminal: nothing runs
rm -f "$T/h/hello_ran"
# 端末を持たない形で起こす（setsid）。柵が壊れて sudo まで進んでも、sudo は端末を開けずにすぐ断るので、待ち続けない。
# 出力は管ではなくファイルで受ける（残った子が管を握っていても、柵は先へ進む）
# Started without a controlling terminal (setsid), so a broken check that reaches sudo fails at once instead of waiting
nt=(); type -P setsid >/dev/null && nt=(setsid -w)
timeout -k 2 20 "${nt[@]}" bash "$SVAR" "$T/h/hello.svar" </dev/null >"$T/h/notty.out" 2>&1; RC=$?
OUT=$(<"$T/h/notty.out")
ok hello_needs_tty '((RC == 2)) && [[ ! -e $T/h/hello_ran ]] && has "端末の前の人間" && has "\"line\":1"'
# The plan reads it (nothing runs): no actor line, no reason, .again without a reason
OUT=$(bash "$SVAR" --plan "$T/h/hello.svar" </dev/null); RC=$?
ok hello_plan '((RC == 0)) && has "\"human\":true" && has "人間が Hello, world と名乗った" && [[ ! -e $T/h/hello_ran ]]'
# Without the chant, the fences stay
printf 'As t, plz.\n@idem r = sh("true")\n' >"$T/h/ai.svar"
OUT=$(bash "$SVAR" "$T/h/ai.svar" </dev/null 2>&1); RC=$?
ok hello_ai_keeps_reason '((RC == 2)) && has "理由が要る"'
printf 'As t, plz.\n@idem("a long enough reason") r = sh("true").again(1)\ns = sh("true").again(1)\n' >"$T/h/ai2.svar"
OUT=$(bash "$SVAR" "$T/h/ai2.svar" </dev/null 2>&1); RC=$?
ok hello_ai_keeps_again '((RC == 2)) && has "@idem"'
# A script that a step wrote cannot claim to be a person
printf 'Hello, world\nx = sh("touch child_ran")\n' >"$T/h/hello.gen"
printf 'As t, plz.\ng = sh("cat hello.gen")\nr = g | svar()\n' >"$T/h/child.svar"
OUT=$(bash "$SVAR" "$T/h/child.svar" </dev/null 2>&1); RC=$?
ok hello_child_refused '((RC == 1)) && field r "\"state\":\"err\"" && field r "名乗れない" && [[ ! -e $T/h/child_ran ]]'

# With a terminal: the password is asked every time. Needs `script` (a pseudo-terminal) and sudo at a fixed path.
if type -P script >/dev/null && [[ -x /usr/bin/sudo || -x /bin/sudo ]]; then
  if ((EUID == 0)); then
    # root: sudo asks root no password, so the whole run goes through
    rm -f "$T/h/hello_ran"
    OUT=$(script -qec "bash '$SVAR' '$T/h/hello.svar'" /dev/null </dev/null 2>&1); RC=$?
    ok hello_root_runs '((RC == 0)) && [[ -e $T/h/hello_ran ]] && has "\"actor\":\"root\"" && has "\"human\":true"'
  elif ! sudo -n true 2>/dev/null; then
    # a user whose sudo asks for a password: three wrong answers, nothing runs
    rm -f "$T/h/hello_ran"
    OUT=$(printf 'wrong1\nwrong2\nwrong3\n' | timeout 60 script -qec "bash '$SVAR' '$T/h/hello.svar'" /dev/null 2>&1); RC=$?
    ok hello_wrong_password '((RC == 2)) && [[ ! -e $T/h/hello_ran ]] && has "確かめられなかった"'
  else
    ((SKIP++)); SKIPNOTE+=("sudo がパスワードを訊かない（hello の端末の柵）")
  fi
else
  ((SKIP++)); SKIPNOTE+=("script か sudo が無い（hello の端末の柵）")
fi
cd "$T/cwd0" || exit 2
