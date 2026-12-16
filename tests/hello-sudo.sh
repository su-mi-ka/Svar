#!/usr/bin/env bash
# tests/hello-sudo.sh — Hello, world with the real sudo and the real password, by hand (Linux or WSL, a user whose sudo asks).
# The password comes only from the environment: HP=... bash tests/hello-sudo.sh. It is not written to any file.
# 本物の sudo とパスワードで Hello, world を確かめる（手で回す）。パスワードは環境変数 HP でだけ受け取り、どこにも書かない
set -u
S=$(cd "$(dirname "$0")/.." && pwd)/bin/svar; ME=$(id -un)
[[ -n ${HP:-} ]] || { echo "HP is empty"; exit 2; }
R=/tmp/hchk; rm -rf "$R"; mkdir -p "$R/fake" "$R/out"
# 疑似端末の記録には、先打ちしたパスワードを端末が映した字が残るので、終わる時に必ず消す / the pty transcripts echo the typed-ahead password: always removed
trap 'rm -rf "$R"' EXIT
printf '#!/bin/sh\nexit 0\n' >"$R/fake/sudo"; chmod +x "$R/fake/sudo"
export SVAR_LANG=en TMPDIR=$R/tmp; mkdir -p "$TMPDIR"
pass=0 fail=0
chk() { if eval "$2"; then ((pass++)); printf 'ok   %s\n' "$1"; else ((fail++)); printf 'FAIL %s\n' "$1"; printf '%s\n' "$O" | tail -3; fi; }
# run_tty 名 入力 命令… — 疑似端末（script）の中で命令を走らせる。入力は端末へ打つ字（パスワード）
run_tty() {
  local n=$1 in=$2; shift 2
  printf '%b' "$in" | timeout 60 script -qec "$*" /dev/null >"$R/out/$n.raw" 2>&1; RC=${PIPESTATUS[1]}
  O=$(tr -d '\r' <"$R/out/$n.raw")
}
mk() { mkdir -p "$R/$1" && cd "$R/$1" && printf '%b' "$2" >h.svar; }
PW="$HP\n"; W3='wrong1\nwrong2\nwrong3\n'

mk a 'Hello, world\nt = sh("touch ran")\n@idem r = sh("echo no-reason").again(1)\n@pure s = sh("echo pure")\n'
run_tty a "$PW" "bash $S h.svar"
chk A_correct_password '((RC == 0)) && [[ -e ran ]] && [[ $O == *"\"actor\":\"$ME\""* && $O == *"\"human\":true"* && $O == *"no-reason"* ]]'

for v in 'Hello,world' 'hello, World!' 'Hello, world.'; do
  mk "b${#v}$RANDOM" "$v\nt = sh(\"touch ran\")\n"
  run_tty "b_$RANDOM" "$PW" "bash $S h.svar"
  chk "B_variant[$v]" '((RC == 0)) && [[ -e ran ]]'
done
mk b_no_comma 'Hello world\nt = sh("touch ran")\n'
O=$(bash "$S" h.svar </dev/null 2>&1); RC=$?
chk B_no_comma_is_not_the_chant '((RC == 2)) && [[ ! -e ran ]]'

mk c 'Hello, world\nt = sh("touch ran")\n'
run_tty c "$W3" "bash $S h.svar"
chk C_wrong_password '((RC == 2)) && [[ ! -e ran ]] && [[ $O == *"not confirmed"* ]]'
mk d 'Hello, world\nt = sh("touch ran")\n'
run_tty d '\n\n\n' "bash $S h.svar"
chk D_empty_password '((RC == 2)) && [[ ! -e ran ]]'

# E: sudo の覚え（同じ端末で直前に通した sudo）があっても、svar は使わずにパスワードを訊く
mk e 'Hello, world\nt = sh("touch ran")\n'
printf '%s\n' 'printf "%s\n" "$HP" | sudo -S -v 2>/dev/null; sudo -n true 2>/dev/null && echo CACHE-WAS-THERE' "bash $S h.svar" >inner.sh
run_tty e "$W3" "bash inner.sh"
chk E_cache_not_used '((RC == 2)) && [[ ! -e ran ]] && [[ $O == *CACHE-WAS-THERE* ]]'

# F: 通った後に sudo の覚えを残さない（同じ端末で sudo -n が通らない）
mk f 'Hello, world\nt = sh("touch ran")\n'
printf '%s\n' "bash $S h.svar" 'sudo -n true 2>/dev/null && echo LEFT-A-CACHE || echo NO-CACHE-LEFT' >inner.sh
run_tty f "$PW" "bash inner.sh"
chk F_no_cache_left '[[ -e ran && $O == *NO-CACHE-LEFT* && $O != *LEFT-A-CACHE* ]]'

# G: PATH に偽の sudo（いつも通る）を置いても、決まった道の本物の sudo を使う
mk g 'Hello, world\nt = sh("touch ran")\n'
run_tty g "$W3" "PATH=$R/fake:\$PATH bash $S h.svar"
chk G_fake_sudo_in_path '((RC == 2)) && [[ ! -e ran ]]'

# H: --as が確かめた人と同じなら通り、違えば一行も走らせない
mk h1 'Hello, world\nt = sh("touch ran")\n'
run_tty h1 "$PW" "bash $S --as $ME h.svar"
chk H_as_same_user '((RC == 0)) && [[ -e ran ]]'
mk h2 'Hello, world\nt = sh("touch ran")\n'
run_tty h2 "$PW" "bash $S --as someone h.svar"
chk H_as_other_name '((RC == 2)) && [[ ! -e ran ]] && [[ $O == *someone* ]]'

# I: 端末が無い（プログラムから）・J: 記術を標準入力から読む（標準入力が端末ではない）
mk i 'Hello, world\nt = sh("touch ran")\n'
O=$(bash "$S" h.svar </dev/null 2>&1); RC=$?
chk I_no_terminal '((RC == 2)) && [[ ! -e ran ]] && [[ $O == *"not a terminal"* ]]'
mk j 'Hello, world\nt = sh("touch ran")\n'
run_tty j "$PW" "bash $S - < h.svar"
chk J_script_from_stdin '((RC == 2)) && [[ ! -e ran ]]'

# L: 計画はパスワードを訊かずに読む・N: 結果のための柵は残る（パスワードを訊く前に断る）
mk l 'Hello, world\nt = sh("touch ran")\n'
O=$(bash "$S" --plan h.svar </dev/null 2>&1); RC=$?
chk L_plan_without_password '((RC == 0)) && [[ ! -e ran && $O == *"\"human\":true"* ]]'
mk n 'Hello, world\nt = sh("touch ran")\nx = shh("true")\n'
run_tty n "$PW" "bash $S h.svar"
chk N_unknown_call_still_refused '((RC == 2)) && [[ ! -e ran ]] && [[ $O != *"sudo password"* ]]'
mk o 'Hello, world\nt = sh("touch ran")\ny = sh("# only a comment")\n'
run_tty o "$PW" "bash $S h.svar"
chk O_empty_command_still_refused '((RC == 2)) && [[ ! -e ran ]]'

# M: 行が書いた記術は Hello, world と名乗れない（人間が詠唱した記術の中でも）
mk m 'Hello, world\ng = sh("cat hello.gen")\nr = g | svar()\n'
printf 'Hello, world\nx = sh("touch child_ran")\n' >hello.gen
run_tty m "$PW" "bash $S h.svar"
chk M_child_cannot_chant '((RC == 1)) && [[ ! -e child_ran ]] && [[ $O == *"cannot say Hello, world"* ]]'

# P: 名乗りの後の Hello, world。名前は名乗ったまま、確かめた人は sudo_user、上の行は柵が残り、子へ受け継ぐ（0.17.0）
mk p 'As someone, plz.\nHello, world!\nt = sh("touch ran")\n@idem r = sh("echo no-reason").again(1)\ng = read("kid.txt")\nk = g | svar()\n'
printf 'Hello, world\n@idem x = sh("touch kid_ran")\n' >kid.txt
run_tty p "$PW" "bash $S h.svar"
chk P_after_actor '((RC == 0)) && [[ -e ran && -e kid_ran ]] && [[ $O == *"\"actor\":\"someone\""* && $O == *"\"sudo_user\":\"$ME\""* && $O == *"\"human_from\":2"* ]]'
# Q: 名乗りの後でも、外れたパスワードなら上の行も含めて一行も走らせない
mk q 'As someone, plz.\nt0 = sh("touch above")\nHello, world\nt = sh("touch ran")\n'
run_tty q "$W3" "bash $S h.svar"
chk Q_after_actor_wrong '((RC == 2)) && [[ ! -e ran && ! -e above ]]'

# K: パスワードが、出力にも作業の置き場にも残っていない
cd "$R"
# svar の記録（作業の置き場）と、svar が出した JSON の行。疑似端末の記録の一行目は、先打ちした字を端末が映した物で、svar の記録ではない
leaks=$(grep -rlF -- "$HP" "$TMPDIR" 2>/dev/null | wc -l)
jsonleaks=$(cat "$R"/out/*.raw | tr -d '\r' | grep '^{' | grep -cF -- "$HP")
chk K_password_not_in_svar_records '((leaks == 0 && jsonleaks == 0))'
printf '\n%s ok / %s did not pass\n' "$pass" "$fail"
((fail == 0))
