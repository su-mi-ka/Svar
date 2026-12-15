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

# 0.17.0 人間権限: As 名前, plz. で名乗って入り、Hello, world の行から後ろが人間。前の行は名乗ったプログラムのまま
# Human rights: name yourself with As NAME, plz., then the lines after Hello, world are a person's; those before keep the fences
printf 'As t, plz.\nHello, world!\nt = sh("touch up_ran")\n@idem r = sh("true").again(1)\n' >"$T/h/up.svar"
rm -f "$T/h/up_ran"
timeout -k 2 20 "${nt[@]}" bash "$SVAR" "$T/h/up.svar" </dev/null >"$T/h/up_notty.out" 2>&1; RC=$?
OUT=$(<"$T/h/up_notty.out")
ok hello_up_needs_tty '((RC == 2)) && [[ ! -e $T/h/up_ran ]] && has "端末の前の人間" && has "\"line\":2"'
# 計画: 名前は名乗ったまま、人間権限は Hello, world の行から。前の a は人間ではない（印は summary と r・p の三つ）
printf 'As t, plz.\na = sh("true")\nHello, world\n@idem r = sh("true").again(1)\n@pure p = sh("true")\n' >"$T/h/up2.svar"
OUT=$(bash "$SVAR" --plan "$T/h/up2.svar" </dev/null); RC=$?
n_h=$(grep -o '"human":true' <<<"$OUT" | wc -l)
ok hello_up_plan '((RC == 0 && n_h == 3)) && has "\"actor\":\"t\"" && has "\"human_from\":3"'
# Hello, world より前の行は、理由の柵も .again の @idem の柵も残る
printf 'As t, plz.\n@idem a = sh("true")\nHello, world\nb = sh("true")\n' >"$T/h/up3.svar"
OUT=$(bash "$SVAR" --plan "$T/h/up3.svar" </dev/null 2>&1); RC=$?
ok hello_up_before_keeps_reason '((RC == 2)) && has "理由が要る" && has "\"line\":2"'
printf 'As t, plz.\nr = sh("true").again(1)\nHello, world\n' >"$T/h/up4.svar"
OUT=$(bash "$SVAR" --plan "$T/h/up4.svar" </dev/null 2>&1); RC=$?
ok hello_up_before_keeps_again '((RC == 2)) && has "@idem"'
# Hello, world は一度だけ。名乗りは最初の文だけ（後ろの As を bash の命令として走らせない）
printf 'As t, plz.\nHello, world\nHello, world\n' >"$T/h/up5.svar"
OUT=$(bash "$SVAR" --plan "$T/h/up5.svar" </dev/null 2>&1); RC=$?
ok hello_up_twice '((RC == 2)) && has "一度だけ" && has "\"line\":3"'
printf 'Hello, world\nAs t, plz.\nb = sh("touch late_ran")\n' >"$T/h/late.svar"
rm -f "$T/h/late_ran"
OUT=$(bash "$SVAR" "$T/h/late.svar" </dev/null 2>&1); RC=$?
ok hello_actor_late '((RC == 2)) && has "最初の文だけ" && [[ ! -e $T/h/late_ran ]]'
# bash の塊の途中（ヒアドキュメント）と write の中身の Hello, world は、昇格ではなく字
printf 'As t, plz.\ncat <<EOF\nHello, world\nEOF\nb = sh("true")\n' >"$T/h/hd.svar"
OUT=$(bash "$SVAR" --plan "$T/h/hd.svar" </dev/null 2>&1); RC=$?
ok hello_up_heredoc_is_text '((RC == 0)) && [[ $OUT != *"\"human\""* ]]'
printf "As t, plz.\nw = write(\"hw.txt\") <<'END'\nHello, world\nEND\n" >"$T/h/blk.svar"
OUT=$(bash "$SVAR" --plan "$T/h/blk.svar" </dev/null 2>&1); RC=$?
ok hello_up_block_is_text '((RC == 0)) && [[ $OUT != *"\"human\""* ]]'
# 人間権限の行の子（svar の呼び出し）は人間権限を受け継ぐ。計画で子を読む時も（理由の柵で親が止まらない）
printf "As t, plz.\nHello, world\nr = svar <<'END'\n@idem x = sh(\"true\")\nEND\n" >"$T/h/inh.svar"
OUT=$(bash "$SVAR" --plan "$T/h/inh.svar" </dev/null 2>&1); RC=$?
ok hello_up_child_inherits_plan '((RC == 0)) && has "\"human_from\":0"'
# 名乗った側（Hello, world より前）の行の子は受け継がない
printf "As t, plz.\nr = svar <<'END'\n@idem x = sh(\"true\")\nEND\nHello, world\n" >"$T/h/noinh.svar"
OUT=$(bash "$SVAR" --plan "$T/h/noinh.svar" </dev/null 2>&1); RC=$?
ok hello_up_child_before_keeps '((RC == 2)) && has "理由が要る"'
# 受け継いでいない子の Hello, world は、今までどおり断る（行が書いた記術は人間を名乗れない）
printf 'Hello, world\nx = sh("touch kid_ran")\n' >"$T/h/kid.txt"
printf 'As t, plz.\ng = read("kid.txt")\nr = g | svar()\n' >"$T/h/kid.svar"
rm -f "$T/h/kid_ran"
OUT=$(bash "$SVAR" "$T/h/kid.svar" </dev/null 2>&1); RC=$?
ok hello_up_child_needs_parent '((RC == 1)) && field r "名乗れない" && [[ ! -e $T/h/kid_ran ]]'
printf 'As t, plz.\nHello, world\nx = sh("touch kid2_ran")\n' >"$T/h/kid2.txt"
printf 'As t, plz.\ng = read("kid2.txt")\nr = g | svar()\n' >"$T/h/kid2.svar"
rm -f "$T/h/kid2_ran"
OUT=$(bash "$SVAR" "$T/h/kid2.svar" </dev/null 2>&1); RC=$?
ok hello_up_child_mid_needs_parent '((RC == 1)) && field r "名乗れない" && [[ ! -e $T/h/kid2_ran ]]'
# --sub-human は svar の呼び出しの内側の印。--sub なしに直に打っても通らない
OUT=$(bash "$SVAR" --sub-human someone "$T/h/up.svar" </dev/null 2>&1); RC=$?
ok hello_sub_human_alone '((RC == 2)) && has "--sub-human" && [[ ! -e $T/h/up_ran ]]'

# With a terminal: the password is asked every time. Needs `script` (a pseudo-terminal) and sudo at a fixed path.
if type -P script >/dev/null && [[ -x /usr/bin/sudo || -x /bin/sudo ]]; then
  if ((EUID == 0)); then
    # root: sudo asks root no password, so the whole run goes through
    rm -f "$T/h/hello_ran"
    OUT=$(script -qec "bash '$SVAR' '$T/h/hello.svar'" /dev/null </dev/null 2>&1); RC=$?
    ok hello_root_runs '((RC == 0)) && [[ -e $T/h/hello_ran ]] && has "\"actor\":\"root\"" && has "\"human\":true"'
    # 名乗りの後で上がる: 名前は名乗ったまま、sudo が確かめた人は sudo_user に。子へ受け継いで理由なしの @idem が走る
    rm -f "$T/h/up_ran"
    printf 'Hello, world\n@idem x = sh("touch inh_ran")\n' >"$T/h/inh_kid.txt"
    printf 'As t, plz.\nHello, world!\nt = sh("touch up_ran")\ng = read("inh_kid.txt")\nr = g | svar()\n' >"$T/h/up_root.svar"
    rm -f "$T/h/inh_ran"
    OUT=$(cd "$T/h" && script -qec "bash '$SVAR' '$T/h/up_root.svar'" /dev/null </dev/null 2>&1); RC=$?
    ok hello_up_root_runs '((RC == 0)) && [[ -e $T/h/up_ran && -e $T/h/inh_ran ]] && has "\"actor\":\"t\"" && has "\"sudo_user\":\"root\"" && has "\"human_from\":2"'
    # Hello, world より前の行の子は受け継がない（root でも）
    printf 'As t, plz.\ng = read("inh_kid.txt")\nr = g | svar()\nHello, world\nz = sh("true")\n' >"$T/h/up_root2.svar"
    rm -f "$T/h/inh_ran"
    OUT=$(cd "$T/h" && script -qec "bash '$SVAR' '$T/h/up_root2.svar'" /dev/null </dev/null 2>&1); RC=$?
    ok hello_up_root_before_child_keeps '((RC == 1)) && [[ ! -e $T/h/inh_ran ]] && field r "名乗れない"'
  elif ! sudo -n true 2>/dev/null; then
    # a user whose sudo asks for a password: three wrong answers, nothing runs
    rm -f "$T/h/hello_ran"
    OUT=$(printf 'wrong1\nwrong2\nwrong3\n' | timeout 60 script -qec "bash '$SVAR' '$T/h/hello.svar'" /dev/null 2>&1); RC=$?
    ok hello_wrong_password '((RC == 2)) && [[ ! -e $T/h/hello_ran ]] && has "確かめられなかった"'
    rm -f "$T/h/up_ran"
    OUT=$(printf 'wrong1\nwrong2\nwrong3\n' | timeout 60 script -qec "bash '$SVAR' '$T/h/up.svar'" /dev/null 2>&1); RC=$?
    ok hello_up_wrong_password '((RC == 2)) && [[ ! -e $T/h/up_ran ]] && has "確かめられなかった"'
  else
    ((SKIP++)); SKIPNOTE+=("sudo がパスワードを訊かない（hello の端末の柵）")
  fi
else
  ((SKIP++)); SKIPNOTE+=("script か sudo が無い（hello の端末の柵）")
fi
cd "$T/cwd0" || exit 2
