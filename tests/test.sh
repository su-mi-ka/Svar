#!/usr/bin/env bash
# svar（bash だけで書いた版）の柵。Python を使わない。
#   bash tests/test.sh            # bin/svar を試す
#   SVAR=別の道 bash tests/test.sh # 壊した写しを試す
set -u
unset SVAR_AS SVAR_IN; export SVAR_LANG=ja   # 柵は日本語の文で照らす。名乗りと場所を、呼んだ人の環境から持ち込まない
HERE=$(cd "$(dirname "$0")/.." && pwd)
SVAR=${SVAR:-$HERE/bin/svar}
T=$(mktemp -d "${TMPDIR:-/tmp}/svartest.XXXXXX")
mkdir -p "$T/cwd0" && cd "$T/cwd0" || exit 2   # 柵は木の外で走る（--in を見ない壊れ方をしても、呼んだ場所を汚さない）
PASS=0 FAIL=0 FAILED=() SKIP=0 SKIPNOTE=()
ok() { if eval "$2"; then ((PASS++)); else ((FAIL++)); FAILED+=("$1"); printf 'FAIL %s\n--- 出力 ---\n%s\n' "$1" "$OUT" >&2; if [[ ${SVAR_FAIL_FAST:-0} == 1 ]]; then printf '落ちた: %s\n' "$1"; exit 1; fi; fi; }
run() { # run 記術の名 [引数…] — 標準入力の記術を走らせて OUT と RC に
  cat >"$T/$1.svar"; local n=$1; shift
  OUT=$(bash "$SVAR" "$@" "$T/$n.svar" 2>&1); RC=$?
}
has() { [[ $OUT == *"$1"* ]]; }
line_of() { local l; while IFS= read -r l; do [[ $l == *"\"name\":\"$1\""* ]] && { printf '%s' "$l"; return; }; done <<<"$OUT"; }
field() { [[ $(line_of "$1") == *"$2"* ]]; }

OUT=$(SVAR="$SVAR" bash "$HERE/tests/fix.sh" 2>&1); RC=$?
ok fix_modes '((RC == 0))'

# Human messages follow SVAR_LANG; names, JSON fields and status codes stay stable.
OUT=$(bash "$HERE/tests/messages.sh" "$SVAR" 2>&1); RC=$?
ok lang_catalog '((RC == 0))'
# 0.24.0: the arithmetic of rescue and @undo. The laws (tests/laws.sh) and the language table (tests/langs.sh) are suites
# of their own, like tests/compat.sh: they are run next to this one.
OUT=$(SVAR="$SVAR" bash "$HERE/tests/rescue-trace.sh" 2>&1); RC=$?
ok rescue_trace '((RC == 0))'
cat >"$T/english.svar" <<'SVAR'
As t, plz.
成功 = say("そのまま")
failed = sh("exit 9")
@verify(sh("false")) sent = sh("true")
skipped = failed?.sh("true")
SVAR
OUT=$(SVAR_LANG=en bash "$SVAR" "$T/english.svar"); RC=$?
ok lang_en_states '((RC == 1)) && field 成功 "\"out\":\"そのまま\"" && field failed "\"state\":\"err\"" && field failed "\"code\":9" && field sent "\"state\":\"unknown\"" && field skipped "\"state\":\"skipped\""'
ok lang_en_reply 'has "Completed: 成功" && has "Did not pass: failed" && has "Sent, effect unconfirmed: sent" && has "Skipped: skipped"'
ok lang_en_effect 'field 成功 "\"effect\":\"read only\"" && field failed "\"effect\":\"may have side effects\""'
ok lang_en_note 'field failed "\"note\":\"exit code 9\"" && field sent "@verify"'
OUT=$(SVAR_LANG=en bash "$SVAR" --plan "$T/english.svar")
ok lang_en_plan 'has "\"plan\"" && has "\"effect\":\"read only\"" && has "\"name\":\"成功\""'
OUT=$(SVAR_LANG=en SVAR_MAX=4 bash "$SVAR" --as t -c 'printf ABCDEFGH'); RC=$?
ok lang_en_clip '((RC == 0)) && field command "AB\\n…[4 characters omitted]…\\nGH" && has "\"lines\":{\"command\":\"ok\"}"'
OUT=$(SVAR_LANG=en bash "$SVAR" --as t --len 0 -c 'exit 9'); RC=$?
ok lang_en_integrity '((RC == 4)) && field command "expected 0 bytes" && has "Command not run"'
OUT=$(SVAR_LANG=en bash "$SVAR" --help); RC=$?
ok lang_en_help '((RC == 0)) && has "Usage:" && has "As NAME, plz." && has "SVAR_SERVE_WAIT" && has "{name.path}" && (($(wc -l <<<"$OUT") <= 40))'
OUT=$(SVAR_LANG=ja bash "$SVAR" --help); RC=$?
ok lang_ja_help '((RC == 0)) && has "使い方" && has "--argv-sha256" && (($(wc -l <<<"$OUT") <= 40))'
OUT=$(SVAR_LANG=xx bash "$SVAR" --help); RC=$?
ok lang_invalid '((RC == 2)) && has "\"note\":" && has "SVAR_LANG" && has "xx"'
OUT=$(env -u SVAR_LANG -u LC_ALL -u LC_MESSAGES LANG=ja_JP.UTF-8 bash "$SVAR" --help 2>/dev/null)
ok lang_default_ja 'has "使い方"'
OUT=$(env -u SVAR_LANG -u LC_ALL LC_MESSAGES=ja_JP.UTF-8 LANG=C bash "$SVAR" --help 2>/dev/null)
ok lang_default_messages 'has "使い方"'
OUT=$(env -u SVAR_LANG LC_ALL=C LC_MESSAGES=ja_JP.UTF-8 LANG=ja_JP.UTF-8 bash "$SVAR" --help 2>/dev/null)
ok lang_default_all 'has "Usage:"'
OUT=$(env -u SVAR_LANG -u LC_ALL -u LC_MESSAGES LANG=C bash "$SVAR" --help)
ok lang_default_en 'has "Usage:"'
# Exercise missing keys in both the parser and a background worker.
sed '/^declare -A MSG_EN=(/,/^)/{ /^[[:space:]]*\[parse_no_actor\]=/d; /^[[:space:]]*\[rt_exit_code\]=/d; }' "$SVAR" >"$T/missing.en"
printf 'true\n' >"$T/no-actor.sh"
OUT=$(SVAR_LANG=en bash "$T/missing.en" "$T/no-actor.sh" 2>&1); RC=$?
ok lang_no_fallback '((RC == 4)) && has "parse_no_actor"'
OUT=$(SVAR_LANG=en bash "$T/missing.en" --as t -c 'exit 9' 2>&1); RC=$?
ok lang_missing_worker '((RC == 4)) && has "rt_exit_code"'

# --- 例がそのまま通る ---
OUT=$(bash "$SVAR" "$HERE/examples/声.svar" 2>&1); RC=$?
ok example_rc '((RC == 0))'
ok example_reply 'has "できたと言える: 日付、機体、セラフィム、記録、返事、歌声、書く、柵"'
ok example_verified 'field 書く "\"verified\":true"'

# --- 読めない記術は一行も走らせない（終了 2） ---
run no_actor < <(printf '日付 = sh("touch %s/ran")\n' "$T"); ok no_actor '((RC == 2)) && [[ ! -e $T/ran ]] && has 名乗り'
run bad_call <<'E'
As t, plz.
a = rm("x")
E
ok unknown_call '((RC == 2)) && has 知らない呼び出し'
run bad_mark <<'E'
As t, plz.
@yolo a = sh("true")
E
ok unknown_mark '((RC == 2)) && has 知らない印'
run bad_re <<'E'
As t, plz.
@expect("(") a = sh("true")
E
ok bad_regex '((RC == 2)) && has 読めない正規表現'
run undef <<'E'
As t, plz.
a = sh("echo {b.out}")
E
ok undefined_name '((RC == 2)) && has まだ無い名前'
run dup <<'E'
As t, plz.
a = sh("true")
a = sh("true")
E
ok duplicate_name '((RC == 2)) && has 二度付けられない'
run again_noidem <<'E'
As t, plz.
a = sh("true").again(2)
E
ok again_needs_idem '((RC == 2)) && has @idem'

# --- 状態は観測が決める ---
run expect <<'E'
As t, plz.
@expect("passed") 柵 = sh("echo 3 failed")
E
ok expect_mismatch_err '((RC == 1)) && field 柵 "\"state\":\"err\"" && field 柵 "@expect"'
run reject <<'E'
As t, plz.
@reject("Traceback") 柵 = sh("echo Traceback >&2; exit 0")
E
ok reject_stderr_err '((RC == 1)) && field 柵 "@reject"'
run guard <<'E'
As t, plz.
前 = sh("exit 7")
後 = 前?.say("起きた")
読む人 = sh("echo {後.out}")
E
ok guard_skips '((RC == 1)) && field 後 "\"state\":\"skipped\"" && field 読む人 "\"state\":\"skipped\"" && has "起こさなかった: 後、読む人"'
run verify <<'E'
As t, plz.
@verify(sh("test -s /nonexistent/{_.out}")) 送る = sh("echo x")
E
ok verify_unknown '((RC == 3)) && field 送る "\"state\":\"unknown\"" && field 送る "\"verified\":false" && has "送ったまで（効いたかは分からない）: 送る"'
run tmo <<'E'
As t, plz.
@timeout(1) 待つ = sh("sleep 5")
E
# Bound the timed step itself. CLI startup and final formatting are outside @timeout.
tmo_times='"started":([0-9]+[.][0-9]+),"ended":([0-9]+[.][0-9]+)'
ok timeout_unknown '((RC == 3)) && field 待つ "\"state\":\"unknown\"" && field 待つ "時間切れ" && [[ $(line_of 待つ) =~ $tmo_times ]] && awk -v start="${BASH_REMATCH[1]}" -v end="${BASH_REMATCH[2]}" "BEGIN{exit !(end - start >= 1 && end - start < 4)}"'
run timeout_child_status <<'E'
As t, plz.
@timeout(10) a = sh("echo timeout: diagnostic >&2; exit 124")
@timeout(10) b = sh("exit 137")
recover = a!.sh("echo recovered")
E
ok timeout_child_exit '((RC == 1)) && field a "\"state\":\"err\"" && field a "\"code\":124" && field a "\"err\":\"timeout: diagnostic\"" && field b "\"state\":\"err\"" && field b "\"code\":137" && field recover "\"out\":\"recovered\""'
run timeout_missing_exit_record <<'E'
As t, plz.
@timeout(10) job = sh("trap - EXIT; exit 137")
retry = job!.sh("echo wrong")
E
ok timeout_uncertain_monitor '((RC == 3)) && field job "\"state\":\"unknown\"" && field retry "\"state\":\"skipped\""'
run timeout_trapped_status <<'E'
As t, plz.
@timeout(1) hit = sh("trap 'exit 124' TERM; echo ready; sleep 5")
rescue = hit!.sh("echo wrong")
E
ok timeout_beats_child_exit '((RC == 3)) && field hit "\"out\":\"ready\"" && field hit "\"state\":\"unknown\"" && field rescue "\"state\":\"skipped\""'
# TERM を無視するシェルを実際に起こし、準備・KILL の送信・終了を確かめる。
# 有限の待機 は KILL を外した変異も自力で終了させる。実行にかかった秒数は合否に使わない。
run tmo_ign <<'E'
As t, plz.
@timeout(2) 粘る = sh <<'SH'
trap '' TERM
printf 'ready=%s\n' "$BASHPID"
limit=$((SECONDS + 30))
while ((SECONDS < limit)); do sleep 1; done
echo finished
SH
E
tmo_line=$(line_of 粘る)
tmo_pids='"out":"ready=([0-9]+)"'
tmo_ended=0
if [[ $tmo_line =~ $tmo_pids ]]; then
  tmo_ended=1
  tmo_pid=${BASH_REMATCH[1]}
  if kill -0 "$tmo_pid" 2>/dev/null; then
    # 終了直後の zombie はすでに停止している。stat の取得中に消えた時は PID を再確認。
    tmo_stat=$(cat "/proc/$tmo_pid/stat" 2>/dev/null) || tmo_stat=''
    if [[ ${tmo_stat##*) } != Z\ * ]] && kill -0 "$tmo_pid" 2>/dev/null; then tmo_ended=0; fi
  fi
fi
tmo_work=''
[[ $OUT =~ \"work\":\"([^\"]+)\" ]] && tmo_work=${BASH_REMATCH[1]}
ok timeout_kills_term_ignoring_child '((RC == 3 && tmo_ended == 1)) && field 粘る "\"state\":\"unknown\"" && field 粘る "時間切れ" && [[ -n $tmo_work ]] && grep -q KILL "$tmo_work/0.deadline"'
# 0.24.1: Git Bash の timeout は KILL で子と自分ごと落ちる。その時の bash の「Killed」の知らせ（svar の中身のコードを含む）を
# svar の標準エラーへ出さない。知らせは記録の .notice に残る（WSL の timeout は自分では落ちないので、ここは Git Bash でだけ効く）
ok timeout_kill_no_job_notice '! has "Killed"'
# 印だけの行は次の文に付く（0.13.0）。印が続いても、間に空行や注釈があっても同じ文に付く
run anno_own_line <<'E'
As t, plz.
@timeout(1)
待つ = sh("sleep 5")
E
ok anno_own_line '((RC == 3)) && field 待つ "時間切れ"'
run anno_stack <<'E'
As t, plz.
@idem("同じ行を足すだけで何度やっても困らない")
# 注釈
@timeout(5)

足す = sh("echo a")
E
ok anno_stack '((RC == 0)) && field 足す "\"out\":\"a\""'
OUT=$(bash "$SVAR" --plan "$T/anno_stack.svar" 2>&1)
ok anno_stack_idem 'has "\"idem\":\"同じ行を足すだけで何度やっても困らない\""'
# 印の後に文でない行が来たら、何も走らせずに印の行を名指して止める（黙って bash へ流さない）
run anno_alone <<'E'
As t, plz.
@timeout(1)
echo ここは走らない
E
ok anno_alone '((RC == 2)) && has "印だけの行（2 行目）" && ! has "ここは走らない"'
run anno_eof <<'E'
As t, plz.
前 = sh("echo 前")
@timeout(1)
E
ok anno_eof '((RC == 2)) && has "印だけの行（3 行目）" && ! field 前 "\"out\":\"前\""'
# 書き間違えた印の行も、素の bash へ流さずに印の行を名指して止める（流すと下の文が印なしで走る）
run anno_typo <<'E'
As t, plz.
@timout(5)
x = sh("echo x")
E
ok anno_typo '((RC == 2)) && has "知らない印「@timout」" && has "\"line\":2" && ! has "\"name\":\"x\""'
# bash の関数の名前が @ で始まっても、印ではなく bash のまま走る（Svar は bash の上位互換）
run at_func <<'E'
As t, plz.
function @notice { printf 'n:%s\n' "$1"; }
@notice ok
x = sh("echo x")
E
ok bash_at_function '((RC == 0)) && has "n:ok" && field x "\"out\":\"x\""'
t0=$EPOCHREALTIME
run par <<'E'
As t, plz.
a = sh("sleep 1")
b = sh("sleep 1")
c = sh("sleep 1")
d = sh("sleep 1")
E
t1=$EPOCHREALTIME
parallel_overlap() {
  local l start end max_start=0 min_end=9999999999999999
  for n in a b c d; do
    l=$(line_of "$n")
    [[ $l =~ \"started\":([0-9]+[.][0-9]+) ]] || return 1
    start=${BASH_REMATCH[1]/./}
    [[ $l =~ \"ended\":([0-9]+[.][0-9]+) ]] || return 1
    end=${BASH_REMATCH[1]/./}
    ((start > max_start)) && max_start=$start
    ((end < min_end)) && min_end=$end
  done
  ((max_start < min_end))
}
ok parallel '((RC == 0)) && parallel_overlap'
cnt=$T/cnt
run again <<E
As t, plz.
@idem("数え直しても同じ数を書くだけ") 二度 = sh("n=\$(cat $cnt 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > $cnt; test \$n -ge 2").again(3)
E
ok again_retries '((RC == 0)) && field 二度 "\"attempts\":2"'

# --- 長い出力は黙って切らない。後ろには切る前の全文 ---
OUT=$(printf 'As t, plz.\n長 = sh("printf %%050d 0")\n数 = sh("printf %%s {長.out} | wc -c")\n' >"$T/clip.svar"; SVAR_MAX=10 bash "$SVAR" "$T/clip.svar" 2>&1); RC=$?
ok truncation_marked 'field 長 "\"truncated\":{\"out\":{\"chars\":50"'
ok truncation_full_passed '[[ $(line_of 数) =~ \"out\":\"[[:space:]]*50\" ]]'

# --- 文字の書き方 ---
run esc <<'E'
As t, plz.
ユ = say("ム\t終")
制 = sh("printf 'a\\001b'")
E
ok unicode_escape 'field ユ "\"out\":\"ム\\t終\""'
ok control_char_json 'field 制 "a\\u0001b"'
# 0.23.0: 逃がしは \" \\ \n \t \uXXXX の五つ。ほかの \X は書いたまま届く（何も逃がさない \ は残る）
run bs <<'E'
As t, plz.
道 = say("C:\fio\bin\repo\users a\|b c\.d e\/f g\xh")
同 = say("a\\|b")
逃 = say("q\"r\\s\nt\u3042")
E
ok backslash_run '((RC == 0))'
ok backslash_kept 'field 道 "\"out\":\"C:\\\\fio\\\\bin\\\\repo\\\\users a\\\\|b c\\\\.d e\\\\/f g\\\\xh\""'
ok backslash_doubled_same 'field 同 "\"out\":\"a\\\\|b\""'
ok five_escapes 'field 逃 "\"out\":\"q\\\"r\\\\s\\ntあ\""'
# ASCII の 128 字を、生で書いた時と \ の後ろに書いた時の両方で（NUL は断る）
OUT=$(SVAR="$SVAR" bash "$HERE/tests/ascii.sh" 2>&1); RC=$?
ok ascii_strings '((RC == 0))'
run mu <<'E'
As t, plz.
セラフィム = say("名前の中のム（E3 83 A0）を空白と読まない")
E
ok name_with_A0_byte '((RC == 0)) && field セラフィム ok'

# --- 境目の四つの穴: 長さ・展開・改行・引用符を sh と wsl に通す ---
long=$(printf 'a%.0s' {1..9000})
long2=$(printf 'b%.0s' {1..40000})
hard() { # hard 呼び出しの名
  cat <<E
As t, plz.
長さ = $1("printf %s $long | wc -c")
上限 = $1("printf %s $long2 | wc -c")
展開 = $1("printf '%s' '*?[ab]{c,d}~'")
改行 = $1("x=第二行\necho \$x")
引用 = $1("echo 'x\"y' \"it's\"")
E
}
run hard_sh < <(hard sh)
ok sh_len9000 '[[ $(line_of 長さ) =~ \"out\":\"[[:space:]]*9000\" ]]'
ok sh_len40000 '[[ $(line_of 上限) =~ \"out\":\"[[:space:]]*40000\" ]]'
ok sh_glob 'field 展開 "\"out\":\"*?[ab]{c,d}~\""'
ok sh_newline 'field 改行 "\"out\":\"第二行\""'
ok sh_quotes 'field 引用 "\"out\":\"x\\\"y it'"'"'s\""'
if [[ ${OSTYPE:-} == msys* || ${OSTYPE:-} == cygwin* ]] && command -v wsl.exe >/dev/null && [[ ${SVAR_TEST_WSL:-1} == 1 ]]; then
  run hard_wsl < <(hard wsl)
  ok wsl_len9000 '[[ $(line_of 長さ) =~ \"out\":\"[[:space:]]*9000\" ]]'
  ok wsl_len40000 '[[ $(line_of 上限) =~ \"out\":\"[[:space:]]*40000\" ]]'
  ok wsl_glob 'field 展開 "\"out\":\"*?[ab]{c,d}~\""'
  ok wsl_newline 'field 改行 "\"out\":\"第二行\""'
  ok wsl_quotes 'field 引用 "\"out\":\"x\\\"y it'"'"'s\""'
  run wsl_is_linux <<'E'
As t, plz.
機体 = wsl("uname -s")
E
  ok wsl_runs_linux 'field 機体 "\"out\":\"Linux\""'
fi

# --- 子へは呼んだ人のロケールを返す（svar の C を漏らさない） ---
run lc_unset <<'E'
As t, plz.
l = sh("echo [${LC_ALL-unset}]")
E
OUT=$(env -u LC_ALL bash "$SVAR" "$T/lc_unset.svar" 2>&1)
ok child_lc_unset 'field l "\"out\":\"[unset]\""'
OUT=$(LC_ALL=C.UTF-8 bash "$SVAR" "$T/lc_unset.svar" 2>&1)
ok child_lc_kept 'field l "\"out\":\"[C.UTF-8]\""'

# --- 計画は走らせない ---
run plan --plan <<E
As t, plz.
a = sh("touch $T/plan_ran")
b = sh("echo {a.out}")
E
ok plan_no_run '((RC == 0)) && [[ ! -e $T/plan_ran ]] && has "\"waits\":[\"a\"]"'

# --- 0.7.0 塊（<<区切り）: 引用・\・バッククォート・# の行・空の行・行の頭の空白を一字も変えない ---
run blk <<'E'
As t, plz.
塊 = sh <<'END'
# 注釈も空の行もそのまま
a='C:\Users\x\\y'; b="it's"; c='x"y'
x=$(cat <<'X'
  indented
X
)

printf '%s|%s|%s|%s|%s\n' "${#a}" "$b" "$c" "$(echo `echo bq`)" "${#x}"
END
後 = say("塊の後ろの行も読む")
E
ok block_verbatim '((RC == 0)) && field 塊 "13|it" && has "x\\\"y|bq|10" && field 後 "塊の後ろの行も読む"'
run blk_i <<'E'
As t, plz.
甲 = say("天使")
乙 = sh <<END
printf '%s\n' "{甲.out}の声" 'a\b'
END
丙 = sh <<'END'
echo '{甲.out}'
END
E
ok block_interp '((RC == 0)) && field 乙 "天使の声\\na\\\\b" && field 乙 "\"wave\":1"'
ok block_quoted_no_interp '((RC == 0)) && field 丙 "\"out\":\"{甲.out}\"" && field 丙 "\"wave\":0"'
run blk_open <<'E'
As t, plz.
a = sh <<END
echo 閉じない
E
ok block_unclosed '((RC == 2)) && has 閉じていない'

# --- 0.7.0 パイプ（|・?|）: 受け手の出力の全文を標準入力へ。文字へ埋めないので引用で崩れない ---
run pipe <<'E'
As t, plz.
元 = sh("printf 'b\\na\\nc\\n'")
並べ = 元 | sh("sort | tr '\\n' ,")
落 = sh("echo 残り; exit 3")
受け = 落 | sh("cat")
守り = 落 ?| sh("cat")
E
ok pipe_stdin '((RC == 1)) && field 並べ "\"out\":\"a,b,c,\"" && field 並べ "\"wave\":1"'
ok pipe_runs_after_err 'field 受け "\"state\":\"ok\"" && field 受け "\"out\":\"残り\""'
ok pipe_guard_skips 'field 守り "\"state\":\"skipped\"" && field 守り "?|"'
run pipe_plan --plan <<'E'
As t, plz.
元 = sh("echo x")
先 = 元 | sh("cat")
E
ok plan_stdin '((RC == 0)) && has "\"stdin\":\"元\""'
run pipe_say <<'E'
As t, plz.
元 = sh("echo x")
先 = 元 | say("y")
E
ok pipe_needs_runner '((RC == 2)) && has パイプ'

# --- 0.7.0 @strict: パイプの途中で通らない命令があれば止まる ---
run strict <<'E'
As t, plz.
@strict 厳 = sh("false | true; echo 走った")
緩 = sh("false | true; echo 走った")
E
ok strict_pipefail '((RC == 1)) && field 厳 "\"state\":\"err\"" && ! field 厳 走った && field 緩 "\"out\":\"走った\""'
run strict_say <<'E'
As t, plz.
@strict x = say("y")
E
ok strict_only_shell '((RC == 2)) && has @strict'

# --- 0.7.0 py / node: 中身はファイルで渡す（-c で渡さない）。道具が無い機体では飛ばす ---
py_ok() { [[ $(timeout 15 "$1" -c 'print(6*7)' 2>/dev/null | tr -d '\r') == 42 ]]; }
node_ok() { [[ $(timeout 15 "$1" -e 'process.stdout.write(String(6*7))' 2>/dev/null | tr -d '\r') == 42 ]]; }
pick() { # pick 確かめ 候補… — ストアの殻（WindowsApps）を外し、本物かを短い上限で確かめる
  local f=$1 c p; shift
  for c in "$@"; do
    [[ -n $c ]] || continue
    p=$(type -P "$c") || continue
    [[ $p == *WindowsApps* ]] && continue
    "$f" "$p" && { printf '%s' "$p"; return 0; }
  done
  return 1
}
if PYX=$(pick py_ok ${SVAR_TEST_PYTHON:-} python3 python py); then
  export SVAR_PYTHON=$PYX
  run py <<'E'
As t, plz.
数 = py <<'END'
import sys
s = 'C:\\Users "q"'
print(sum(range(10)), "日本語", s, sep="|")
END
元 = sh("printf 'b\\na\\n'")
並べ = 元 | py("import sys; print(','.join(sorted(sys.stdin.read().split())))")
E
  ok py_block '((RC == 0)) && field 数 "45|日本語|C:\\\\Users \\\"q\\\""'
  ok py_pipe 'field 並べ "\"out\":\"a,b\""'
  OUT=$(bash "$SVAR" "$HERE/examples/chain.svar" 2>&1); RC=$?
  ok example_chain_rc '((RC == 0))'
  ok example_chain_reply 'has "できたと言える: day、host、tally、names、ordered、count、note、roll"'
  ok example_chain_waves 'field ordered "\"wave\":1" && field roll "\"wave\":0" && field note "\"verified\":true"'
  run py_path <<'E'
As t, plz.
元 = sh("printf 'q q\\n'")
読 = py("print(open(r'{元.path}', encoding='utf-8').read().count('q'))")
E
  ok path_py 'field 読 "\"out\":\"2\""'
  unset SVAR_PYTHON
else ((SKIP += 6)); SKIPNOTE+=("Python が無い（py_block・py_pipe・example_chain_rc・example_chain_reply・example_chain_waves・path_py）"); fi
if NDX=$(pick node_ok ${SVAR_TEST_NODE:-} node); then
  export SVAR_NODE=$NDX
  run nd <<'E'
As t, plz.
節 = node <<'END'
const s = 'C:\\Users "q"';
console.log([[1, 2, 3].reduce((a, b) => a + b), '日本語', s].join('|'));
END
E
  ok node_block '((RC == 0)) && field 節 "6|日本語|C:\\\\Users \\\"q\\\""'
  unset SVAR_NODE
else ((SKIP += 1)); SKIPNOTE+=("Node が無い（node_block）"); fi

# --- rye-fences: 許しには理由を・一度も走らない柵を緑にしない・観測の時刻 ---
run why_none <<'E'
As t, plz.
@idem a = sh("true").again(1)
E
ok idem_needs_reason '((RC == 2)) && has 理由が要る'
run why_short <<'E'
As t, plz.
@pure("短い") a = sh("true")
E
ok reason_too_short '((RC == 2)) && has 理由が短い'
run why_ok --plan <<'E'
As t, plz.
@pure("ファイルを読むだけで何も書かない") a = sh("cat /dev/null")
E
ok allow_in_plan '((RC == 0)) && has "\"allow\":{\"pure\":\"ファイルを読むだけで何も書かない\"}"'
run empty_sh <<'E'
As t, plz.
a = sh <<'END'
# 注釈だけ

END
E
ok empty_command_refused '((RC == 2)) && has 中身の無い'
run empty_verify <<'E'
As t, plz.
@verify(sh("# 何もしない")) a = sh("echo x")
E
ok empty_verify_refused '((RC == 2)) && has 中身が無い'
run say_verify <<'E'
As t, plz.
@verify(say("x")) a = sh("echo x")
E
ok say_verify_refused '((RC == 2)) && has "say は使えない"'
OUT=$(bash "$SVAR" --as t -c '# 注釈だけ' 2>&1); RC=$?
ok c_empty_refused '((RC == 2)) && has 中身の無い'
OUT=$(bash "$SVAR" --as t -c 'echo x' 2>&1); RC=$?
ok summary_observed '((RC == 0)) && has "\"observed\":\"20"'

# ===== 0.8.0 =====
work_of() { [[ $OUT =~ \"work\":\"([^\"]+)\" ]] && printf '%s' "${BASH_REMATCH[1]}"; }
CR=$'\r'

# --- bash の上位互換: 名乗りの行が無いファイルは、丸ごと素の bash。一字も変えずに bash へ渡す ---
cat >"$T/pure.sh" <<'E'
#!/usr/bin/env bash
# 素の bash の台本（svar の文に見える行が、ヒアドキュメントの中にも外にもある）
name=value; n=0
f() { printf '%s|' "$@"; }
for x in a 'b c' "$name"; do n=$((n + 1)); done
cat <<EOF
x = sh("これは bash の字")
@expect("これも")
EOF
function @notice { echo "notice:$1"; }
@notice ok
marker() { printf 'marker:%s|' "$@"; cat; }
marker = sh <<EOF
body
EOF
f "$1" "$#" "$n" "$LINENO"
exit 7
E
bash "$T/pure.sh" 'p q' r >"$T/pure.want" 2>/dev/null; want_rc=$?
OUT=$(bash "$SVAR" --as t "$T/pure.sh" 'p q' r 2>&1); RC=$?
ok bash_pure_script '((RC == 1 && want_rc == 7)) && field bash:3 "\"code\":7" && cmp -s "$(work_of)/0.out" "$T/pure.want" && has "\"args\":2"'
OUT=$(bash "$SVAR" "$T/pure.sh" 2>&1); RC=$?
ok bash_needs_actor '((RC == 2)) && has 名乗り'
OUT=$(SVAR_AS=t bash "$SVAR" "$T/pure.sh" x 2>&1); RC=$?
ok actor_from_env '((RC == 1)) && has "\"actor\":\"t\""'
printf 'As 別人, plz.\necho x\n' >"$T/actor2.svar"
OUT=$(bash "$SVAR" --as t "$T/actor2.svar" 2>&1); RC=$?
ok actor_mismatch_refused '((RC == 2)) && has 名乗りが食い違う'
OUT=$(printf 'echo 標準入力の bash; exit 3\n' | bash "$SVAR" --as t 2>&1); RC=$?
ok bash_from_stdin '((RC == 1)) && field bash:1 "\"out\":\"標準入力の bash\"" && field bash:1 "\"code\":3"'
# 名乗りの行がある記術では、svar の文と素の bash を混ぜられる。塊は書いた順を守る
cat >"$T/mixed.svar" <<'E'
As t, plz.
v=first; echo "$v:$1"
甲 = sh("echo 並ぶ")
乙 = sh("echo {bash:2.out}")
echo "[${v-unset}]" \
  続き
丙 = bash:5 | sh("tr a-z A-Z")
cat <<EOF
丁 = sh("塊の中")
EOF
E
OUT=$(bash "$SVAR" "$T/mixed.svar" 引数 2>&1); RC=$?
ok bash_mixed '((RC == 0)) && field bash:2 "\"out\":\"first:引数\"" && field 乙 "\"out\":\"first:引数\"" && field bash:5 "\"out\":\"[unset] 続き\"" && field 丙 "\"out\":\"[UNSET] 続き\""'
ok bash_barrier_waves 'field bash:2 "\"wave\":0" && field 甲 "\"wave\":1" && field bash:5 "\"wave\":2" && field 丙 "\"wave\":3" && field bash:8 "\"wave\":4"'
ok bash_heredoc_keeps_stmt_like 'field bash:8 "丁 = sh(\\\"塊の中\\\")"'
OUT=$(bash "$SVAR" --plan "$T/mixed.svar" 2>&1); RC=$?
ok plan_bash_chunks '((RC == 0)) && has "\"name\":\"bash:2\",\"call\":\"sh\",\"wave\":0" && has "\"bash\":true"'
printf 'As t, plz.\n\n\necho $LINENO; nosuchcmd_svar\n' >"$T/lineno.svar"
# bash の「line 4:」は LANG=ja_JP の環境で「行 4:」に訳される（WSL の login シェルで落ちた・2026-12-14 に測った）。行番号だけを見る柵なので、
# この一本だけ言葉を C.UTF-8 にする（svar は呼んだ人の LC_ALL を子へそのまま渡す）
OUT=$(LC_ALL=C.UTF-8 bash "$SVAR" "$T/lineno.svar" 2>&1); RC=$?
ok bash_line_numbers 'field bash:4 "\"out\":\"4\"" && field bash:4 "svar:bash:4: line 4:"'
cat >"$T/cont.svar" <<'E'
As t, plz.
printf '%s\n' \
z = q | sh <<EOF
echo inner
EOF
E
OUT=$(bash "$SVAR" "$T/cont.svar" 2>&1); RC=$?
ok bash_backslash_continues '((RC == 0)) && field bash:2 "\"out\":\"inner\""'
OUT=$(bash "$SVAR" --bogus "$T/mixed.svar" 2>&1); RC=$?
ok unknown_option_refused '((RC == 2)) && has 知らない印'

# --- 場所（@in・--in）: 入れなければ一字も走らせない。実際の場所を声と summary に残す ---
mkdir -p "$T/site/d1"
run in_mark --in "$T/site" <<'E'
As t, plz.
@in("d1") 中 = sh("pwd; echo x > here.txt")
外 = sh("pwd")
@in("nope") 無 = sh("echo ran > ../ran_marker")
E
ok in_relative_to_in '((RC == 1)) && [[ -e $T/site/d1/here.txt ]] && field 中 "/site/d1\",\"err\"" && field 中 "\"cwd\":" && field 外 "/site\",\"err\""'
ok in_missing_runs_nothing 'field 無 "\"state\":\"err\"" && field 無 "\"code\":126" && [[ ! -e $T/site/ran_marker ]]'
ok summary_cwd 'has "\"cwd\":\"$T/site\""'
OUT=$(bash "$SVAR" --in "$T/nonexistent" "$T/in_mark.svar" 2>&1); RC=$?
ok in_missing_refuses '((RC == 2)) && has 作業の場所が無い'
OUT=$(bash "$SVAR" --as t --in "$T/site/d1" -c 'pwd' 2>&1); RC=$?
ok c_in '((RC == 0)) && field 命令 "/site/d1\",\"err\""'

# --- write: 一字も変えずに書き、読み戻して初めて ok ---
run wr --in "$T/site" <<'E'
As t, plz.
書 = write("w/a b.txt") <<'END'
  C:\\Users "q" $HOME {x.out} `bt`
# 注釈も残る

END
空 = write("w/empty.txt") <<'END'
END
元 = sh("printf 'x\\ny'")
管 = 元 | write("w/piped.txt")
甲 = say("天使")
埋 = write("w/{甲.out}.txt") <<END
{甲.out}の声 'a\b'
END
E
printf '  C:\\\\Users "q" $HOME {x.out} `bt`\n# 注釈も残る\n\n' >"$T/w.want"
ok write_verbatim '((RC == 0)) && cmp -s "$T/site/w/a b.txt" "$T/w.want" && field 書 "\"verified\":true" && field 書 "\"wrote\":{\"bytes\":"'
ok write_empty '[[ -f $T/site/w/empty.txt && ! -s $T/site/w/empty.txt ]]'
ok write_piped_bytes '[[ $(od -An -c "$T/site/w/piped.txt" | tr -d " \n") == "x\\ny" ]]'
ok write_interp '[[ $(<"$T/site/w/天使.txt") == "天使の声 '"'"'a\\b'"'"'" ]] && field 埋 "\"wave\":1"'
run wr_nobody <<'E'
As t, plz.
a = write("x.txt")
E
ok write_needs_body '((RC == 2)) && has 書く中身'
run wr_dir --in "$T/site" <<'E'
As t, plz.
a = write("d1") <<'END'
x
END
E
ok write_not_regular '((RC == 1)) && field a ふつうのファイルではない && [[ -d $T/site/d1 ]]'
if [[ ${OSTYPE:-} != msys* && ${OSTYPE:-} != cygwin* ]]; then
  printf 'old\n' >"$T/site/w/mode.sh"; chmod 750 "$T/site/w/mode.sh"
  run wr_mode --in "$T/site" <<'E'
As t, plz.
a = write("w/mode.sh") <<'END'
echo new
END
E
  ok write_keeps_mode '[[ $(stat -c %a "$T/site/w/mode.sh") == 750 && $(<"$T/site/w/mode.sh") == "echo new" ]]'
fi

# --- {名.path}: 値を命令の字へ埋めずに、全文のファイルの道を渡す ---
run pth <<'E'
As t, plz.
元 = sh("printf 'a b\\n$x \"q\"\\n'")
数 = sh("wc -l < '{元.path}'")
@verify(sh("test -s '{_.path}'")) 戻 = sh("echo y")
E
ok path_sh '((RC == 0)) && [[ $(line_of 数) =~ \"out\":\"[[:space:]]*2\" ]] && field 戻 "\"verified\":true"'

# --- --again: 前の走りで ok だった行は走らせ直さない。送ったまでの行は、読み戻しか @idem が無ければ送り直さない ---
mkdir -p "$T/ag"
cat >"$T/ag.svar" <<'E'
As t, plz.
一 = sh("echo x >> cnt1; echo one")
@pure("印のファイルがあるかを見るだけで何も書かない") 二 = sh("test -e flag")
三 = 一 | sh("cat; echo y >> cnt3")
E
OUT=$(bash "$SVAR" --in "$T/ag" "$T/ag.svar" 2>&1); RC=$?; W1=$(work_of)
ok again_first_run '((RC == 1)) && [[ -d $W1 ]] && field 二 "\"state\":\"err\""'
: >"$T/ag/flag"
OUT=$(bash "$SVAR" --in "$T/ag" --again "$W1" "$T/ag.svar" 2>&1); RC=$?; W2=$(work_of)
ok again_reuses_ok '((RC == 0)) && [[ $(wc -l <"$T/ag/cnt1") -eq 1 && $(wc -l <"$T/ag/cnt3") -eq 1 ]] && field 一 "\"reused\":true" && field 三 "\"reused\":true" && field 三 "\"out\":\"one\""'
ok again_reruns_failed 'field 二 "\"state\":\"ok\"" && ! field 二 reused'
ok again_reply_splits 'has "できたと言える: 二" && has "前の走りで確かめた（今回は走らせ直していない）: 一、三" && has "\"again\":"'
sed -i 's/echo one/echo one; true/' "$T/ag.svar"
OUT=$(bash "$SVAR" --in "$T/ag" --again "$W2" "$T/ag.svar" 2>&1); RC=$?
# 一は字が変わって走り直す（出力は同じ one）。三は一を名前で読み、一が外へ効きうる行なので、使い回さずに前の結果のまま unknown（二度やらない）
ok again_changed_line_reruns '((RC == 3)) && [[ $(wc -l <"$T/ag/cnt1") -eq 2 && $(wc -l <"$T/ag/cnt3") -eq 1 ]] && ! field 一 reused && field 三 "\"reused\":true" && field 三 "\"state\":\"unknown\"" && field 三 "上の行「一」が走り直した"'
OUT=$(bash "$SVAR" --again "$T/nonexistent" "$T/ag.svar" 2>&1); RC=$?
ok again_missing_refuses '((RC == 2)) && has "--again の置き場"'
# 先に送信記録を書き、その後のパイプまたは読み戻しで unknown にする。再開の検査を起動時間に依存させない。
cat >"$T/un.svar" <<'E'
As t, plz.
送 = sh("echo s >> sent; (exit 1) | cat")
@verify(sh("test -e arrived")) 確 = sh("echo s >> sent_v")
@idem("同じ行を足すだけで、何度やっても困らない") 度 = sh("echo s >> sent_i; (exit 1) | cat")
E
OUT=$(bash "$SVAR" --in "$T/ag" "$T/un.svar" 2>&1); RC=$?; W1=$(work_of)
ok unknown_first '((RC == 3)) && field 送 "\"state\":\"unknown\"" && field 確 "\"state\":\"unknown\"" && field 度 "\"state\":\"unknown\"" && [[ $(wc -l <"$T/ag/sent") -eq 1 && $(wc -l <"$T/ag/sent_v") -eq 1 && $(wc -l <"$T/ag/sent_i") -eq 1 ]]'
: >"$T/ag/arrived"
OUT=$(bash "$SVAR" --in "$T/ag" --again "$W1" "$T/un.svar" 2>&1); RC=$?
ok again_unknown_not_resent '[[ $(wc -l <"$T/ag/sent") -eq 1 ]] && field 送 "\"state\":\"unknown\"" && field 送 送り直さない'
ok again_unknown_verified '[[ $(wc -l <"$T/ag/sent_v") -eq 1 ]] && field 確 "\"state\":\"ok\"" && field 確 "\"verified\":true"'
ok again_unknown_idem_resent '[[ $(wc -l <"$T/ag/sent_i") -eq 2 ]]'
# 素の bash の塊は、前の行が一つでも走り直したら走り直す。何も走り直さなければ使い回す
mkdir -p "$T/agb"
cat >"$T/agb.svar" <<'E'
As t, plz.
一 = sh("test -e flag2 && echo ok1")
echo b >> cntb
E
OUT=$(bash "$SVAR" --in "$T/agb" "$T/agb.svar" 2>&1); W1=$(work_of)
: >"$T/agb/flag2"
OUT=$(bash "$SVAR" --in "$T/agb" --again "$W1" "$T/agb.svar" 2>&1); W2=$(work_of)
ok again_chunk_reruns_after_rerun '[[ $(wc -l <"$T/agb/cntb") -eq 2 ]]'
OUT=$(bash "$SVAR" --in "$T/agb" --again "$W2" "$T/agb.svar" 2>&1); RC=$?
ok again_chunk_reused_when_nothing_ran '((RC == 0)) && [[ $(wc -l <"$T/agb/cntb") -eq 2 ]] && field bash:3 "\"reused\":true"'
cat >"$T/agw.svar" <<'E'
As t, plz.
書 = write("w.txt") <<'END'
同じ中身
END
E
OUT=$(bash "$SVAR" --in "$T/agb" "$T/agw.svar" 2>&1); W1=$(work_of)
OUT=$(bash "$SVAR" --in "$T/agb" --again "$W1" "$T/agw.svar" 2>&1); RC=$?; W2=$(work_of)
ok again_write_same_kept '((RC == 0)) && field 書 "\"reused\":true" && field 書 "\"verified\":true"'
echo 別 >"$T/agb/w.txt"
OUT=$(bash "$SVAR" --in "$T/agb" --again "$W2" "$T/agw.svar" 2>&1); RC=$?
ok again_write_rewrites_changed '((RC == 0)) && ! field 書 reused && [[ $(<"$T/agb/w.txt") == 同じ中身 ]]'
# 上の外へ効きうる行が走り直したら、名前で読んでいない下の行も使い回さない（0.11.0）。
# 外へ効きうる行は二度やらずに前の結果のまま unknown。読むだけの行と @idem の行は、上が終わってから走り直す
mkdir -p "$T/agu"; printf 'v1\n' >"$T/agu/calc.txt"
cat >"$T/agu.svar" <<'E'
As t, plz.
作 = sh("sleep 1; printf 'v1\n' > calc.txt")
検 = sh("cat calc.txt; echo x >> cnt_k")
@pure("ファイルを読むだけで何も書かない") 見 = sh("cat calc.txt")
@idem("数えるファイルに足すだけで、何度やっても困らない") 数 = sh("echo x >> cnt_i")
E
OUT=$(bash "$SVAR" --in "$T/agu" "$T/agu.svar" 2>&1); RC=$?; W1=$(work_of)
ok again_upstream_first '((RC == 0))'
sed -i 's/v1/v2/' "$T/agu.svar"
OUT=$(bash "$SVAR" --in "$T/agu" --again "$W1" "$T/agu.svar" 2>&1); RC=$?
ok again_upstream_stale '((RC == 3)) && [[ $(wc -l <"$T/agu/cnt_k") -eq 1 ]] && field 検 "\"state\":\"unknown\"" && field 検 "\"reused\":true" && field 検 "\"stale_after\":\"作\"" && has "前の走りの結果のまま（上の行が走り直したので、まだ正しいかは分からない）: 検（上の「作」が走り直した）"'
ok again_upstream_pure_after '! field 見 reused && field 見 "\"out\":\"v2\""'
ok again_upstream_idem_reruns '[[ $(wc -l <"$T/agu/cnt_i") -eq 2 ]] && ! field 数 reused'
# 中身の変わらなかった write は走り直したと数えない（何も直していない再開で、下が unknown にならない）。中身が変われば数える
mkdir -p "$T/agv"
cat >"$T/agv.svar" <<'E'
As t, plz.
設 = write("conf.txt") <<'END'
同じ設定
END
使 = sh("cat conf.txt; echo x >> cnt_u")
E
OUT=$(bash "$SVAR" --in "$T/agv" "$T/agv.svar" 2>&1); W1=$(work_of)
OUT=$(bash "$SVAR" --in "$T/agv" --again "$W1" "$T/agv.svar" 2>&1); RC=$?; W2=$(work_of)
ok again_upstream_write_kept '((RC == 0)) && field 設 "\"reused\":true" && field 使 "\"state\":\"ok\"" && field 使 "\"reused\":true" && [[ $(wc -l <"$T/agv/cnt_u") -eq 1 ]]'
echo 別 >"$T/agv/conf.txt"
OUT=$(bash "$SVAR" --in "$T/agv" --again "$W2" "$T/agv.svar" 2>&1); RC=$?
ok again_upstream_write_changed '((RC == 3)) && ! field 設 reused && field 使 "\"state\":\"unknown\"" && field 使 "\"stale_after\":\"設\"" && has "使（上の「設」が走り直した）" && [[ $(wc -l <"$T/agv/cnt_u") -eq 1 ]]'
# 今回飛ばした上の行は、走り直したと数えない
mkdir -p "$T/ags"
cat >"$T/ags.svar" <<'E'
As t, plz.
@pure("印のファイルがあるかを見るだけで何も書かない") 前 = sh("test -e g")
後 = 前?.sh("echo y >> c2")
別 = sh("echo z >> c3")
E
OUT=$(bash "$SVAR" --in "$T/ags" "$T/ags.svar" 2>&1); W1=$(work_of)
OUT=$(bash "$SVAR" --in "$T/ags" --again "$W1" "$T/ags.svar" 2>&1); RC=$?
ok again_upstream_skipped_not_counted '((RC == 1)) && field 後 "\"state\":\"skipped\"" && field 別 "\"state\":\"ok\"" && field 別 "\"reused\":true" && [[ $(wc -l <"$T/ags/c3") -eq 1 ]]'

# --- 終了 0 でも標準エラーに出力があり、成功の条件を書いていない行は、返事で「できたと言える」に混ぜない（0.11.0）---
run noisy --no-auto <<'E'
As t, plz.
件 = sh <<'SH'
grep 'ERROR' 存在しないログ.txt | wc -l
SH
静 = sh("echo fine")
@expect("x") 条 = sh("echo x; echo warn >&2")
@strict 厳 = sh("echo fine; echo note >&2")
雑 = sh("echo note >&2")
E
# 0.23.0: 件 は grep が終了 2（読めないファイル）で落ちた | の左。grep の決まりで通らなかったと判じ、左の札で名指す（標準エラーの札ではない）
ok reply_noisy_named '((RC == 1)) && field 件 "\"state\":\"err\"" && field 件 "最後の | の左の grep（終了 2）が通らなかった" && has "できたと言える: 静、条、厳" && has "終了 0 だが標準エラーに出力がある（成功の条件を書いていない。@strict・@expect・@reject・@verify のどれかを置けば判じる）: 雑"'
# 0.23.0: Auto を入れても同じ（構文の直しではないので、旗で状態を変えない）
OUT=$(bash "$SVAR" --auto "$T/noisy.svar" 2>&1); RC=$?
ok pipe_known_grep_error '((RC == 1)) && field 件 "\"state\":\"err\"" && field 件 "最後の | の左の grep（終了 2）が通らなかった"'

# --- |*: 受け手の出力の一行ごとに、同じ命令を並列で走らせる。項目は環境変数と標準入力で渡す ---
run each --in "$T/site" <<'E'
As t, plz.
元 = sh("printf 'b c\\n\\n$HOME\\n*\\n'")
各 = 元 |* sh("printf '<%s:%s>' \"$SVAR_INDEX\" \"$SVAR_ITEM\"; cat >/dev/null")
口 = 元 |* sh("cat")
順 = sh("printf '3\\n1\\n2\\n'")
並 = 順 |* sh("sleep 0.$SVAR_ITEM; echo $SVAR_ITEM")
E
ok each_env '((RC == 0)) && field 各 "\"out\":\"<0:b c>\\n<1:\$HOME>\\n<2:*>\"" && field 各 "\"items\":{\"total\":3,\"ok\":3,\"err\":0"'
ok each_stdin 'field 口 "\"out\":\"b c\\n\$HOME\\n*\""'
ok each_input_order 'field 並 "\"out\":\"3\\n1\\n2\""'
run each_bad <<'E'
As t, plz.
元 = sh("printf 'a\\nb\\nc\\n'")
各 = 元 |* sh("test \"$SVAR_ITEM\" != b")
無 = sh("true")
零 = 無 |* sh("echo ran")
後 = sh("echo {零.out}")
E
ok each_item_fails '((RC == 1)) && field 各 "\"state\":\"err\"" && field 各 "\"err\":1" && field 各 "\"item\":\"b\""'
ok each_zero_skips 'field 零 "\"state\":\"skipped\"" && field 零 "0 個" && field 後 "\"state\":\"skipped\""'
run each_cap <<'E'
As t, plz.
元 = sh("printf 'a\\nb\\nc\\n'")
各 = 元 |* sh("echo ran-$SVAR_ITEM")
E
OUT=$(SVAR_EACH_MAX=2 bash "$SVAR" "$T/each_cap.svar" 2>&1); RC=$?
ok each_over_cap_runs_none '((RC == 1)) && field 各 "\"state\":\"err\"" && field 各 上限 && field 各 "\"out\":\"\""'
run each_say <<'E'
As t, plz.
元 = sh("echo a")
各 = 元 |* say("x")
E
ok each_needs_runner '((RC == 2)) && has "|*"'
run each_plan --plan <<'E'
As t, plz.
元 = sh("echo a")
各 = 元 ?|* sh("cat")
E
ok plan_each '((RC == 0)) && has "\"each\":\"元\""'
run each_again --in "$T/site" <<'E'
As t, plz.
元 = sh("printf 'p\\nq\\n'")
@idem("数を数えるファイルに足すだけで、やり直しても困らない") 各 = 元 |* sh("echo x >> n_$SVAR_ITEM; test \"$SVAR_ITEM\" = p || test $(wc -l < n_q) -ge 2").again(2)
E
ok each_retries_item '((RC == 0)) && [[ $(wc -l <"$T/site/n_p") -eq 1 && $(wc -l <"$T/site/n_q") -eq 2 ]]'

# --- 長い出力は頭と尻を残す（通らなかった訳は尻に出る）・CRLF だけを LF にする（単独の CR は残す） ---
OUT=$(printf 'As t, plz.\n長 = sh("printf HEAD; printf %%060d 0; printf TAIL")\n' >"$T/clip2.svar"; SVAR_MAX=20 bash "$SVAR" "$T/clip2.svar" 2>&1); RC=$?
ok truncation_keeps_tail 'field 長 "\"out\":\"HEAD" && field 長 "TAIL\"" && field 長 "\"cut\":48"'
printf 'As t, plz.\r\n書 = write("cr.bin") <<%sEND%s\r\na\rb\r\nEND\r\n' "'" "'" >"$T/cr.svar"
OUT=$(bash "$SVAR" --in "$T/site" "$T/cr.svar" 2>&1); RC=$?
ok load_crlf_only '((RC == 0)) && [[ $(od -An -c "$T/site/cr.bin" | tr -d " \n") == "a\\rb\\n" ]]'
OUT=$(printf 'cd /tmp\r\necho hi\r\n' | bash "$SVAR" --as t -s 2>&1); RC=$?
ok s_crlf_normalized '((RC == 0)) && field 命令 "\"out\":\"hi\"" && field 命令 "\"normalized\":\"crlf\"" && ! grep -q "$CR" "$(work_of)/0.cmd"'

# --- @serve: 起こしたままにして、確かめが通ったら先へ進む。終わりに必ず止める（複数のシェルが同時に生きて渡し合う） ---
run serve --in "$T/site" <<'E'
As t, plz.
@serve(sh("test -s beat")) 鼓動 = sh("echo $$ > srv.pid; while :; do date +%s%N > beat; sleep 0.2; done")
読む = 鼓動.sh("wc -l < srv.pid")
E
ok serve_ready_then_dependents '((RC == 0)) && field 鼓動 "\"serving\":true" && [[ $(line_of 読む) =~ \"out\":\"[[:space:]]*1\" ]] && has "起こしておいて、終わりに止めた: 鼓動"'
sleep 0.4; b1=$(<"$T/site/beat"); sleep 0.6; b2=$(<"$T/site/beat")
ok serve_stopped_at_end '[[ $b1 == "$b2" ]] && has "\"stopped\":true" && ! kill -0 "$(<"$T/site/srv.pid")" 2>/dev/null'
kill "$(<"$T/site/srv.pid")" 2>/dev/null
run serve_dead <<'E'
As t, plz.
@serve(sh("false")) 落 = sh("sleep 0.5; exit 5")
後 = 落?.sh("echo 起きない")
E
ok serve_dies_early '((RC == 1)) && field 落 "\"state\":\"err\"" && field 落 起きる前に終わった && field 後 "\"state\":\"skipped\""'
run serve_slow --in "$T/site" <<'E'
As t, plz.
@timeout(1) @serve(sh("false")) 遅 = sh("echo $$ > slow.pid; sleep 30")
E
ok serve_never_ready_is_stopped '((RC == 1)) && field 遅 起きなかった && ! kill -0 "$(<"$T/site/slow.pid")" 2>/dev/null'
# 起きなかった時、確かめの最後の結果が最初の返りの err に載る（0.11.0）
run serve_probe_last --in "$T/site" <<'E'
As t, plz.
@timeout(1) @serve(sh("echo 'HTTP 503 準備中' >&2; false")) 遅い = sh("echo $$ > slow2.pid; sleep 30")
E
probe_record="$(work_of)/0.s"
probe_code=$(<"$probe_record.code"); probe_error=$(<"$probe_record.err")
# The final attempt can hit the deadline before its shell writes the 503.
# Compare the public message with the actual final attempt in both cases.
ok serve_probe_last_in_err '((RC == 1)) && field 遅い 起きなかった && { [[ $probe_code == 1 && $probe_error == "HTTP 503 準備中" ]] || [[ $probe_code == 124 && -z $probe_error ]]; } && field 遅い "確かめの最後（終了 $probe_code）: $probe_error" && ! kill -0 "$(<"$T/site/slow2.pid")" 2>/dev/null'
kill "$(<"$T/site/slow.pid")" 2>/dev/null
run serve_say <<'E'
As t, plz.
@serve(say("x")) a = sh("sleep 1")
E
ok serve_check_must_read '((RC == 2)) && has "@serve"'
run serve_plan --plan <<'E'
As t, plz.
@serve(sh("true")) a = sh("sleep 1")
E
ok plan_serve '((RC == 0)) && has "\"serve\":true"'

# --- 独立の検証（ルナ）で見つかった穴。0.8.0 の中で塞いだ ---
printf 'As t, plz.\necho "[$1]"\n' >"$T/resv.svar"
OUT=$(bash "$SVAR" "$T/resv.svar" --argv-sha256 2>&1); RC=$?
ok script_arg_may_look_like_option '((RC == 0)) && field bash:2 "\"out\":\"[--argv-sha256]\""'
if command -v iconv >/dev/null; then
  run badutf <<'E'
As t, plz.
汚 = sh("printf 'ok\\377\\n'")
E
  ok invalid_utf8_marked '((RC == 0)) && field 汚 "\"out\":\"ok\"" && field 汚 "\"invalid_utf8\":true" && [[ $(od -An -tx1 "$(work_of)/0.out" | tr -d " \n") == 6f6bff0a ]]'
fi
OUT=$(SVAR_MAX=4 bash "$SVAR" --as t -c "printf '壱🌙abcdefgh弐終'" 2>&1); RC=$?
ok clip_counts_code_points 'field 命令 "\"chars\":12,\"cut\":8" && field 命令 "\"out\":\"壱🌙\\n" && field 命令 "弐終\""'
CRC=$'echo a\r\necho b'; OUT=$(bash "$SVAR" --as t -c "$CRC" 2>&1); RC=$?   # CR を作る $'…' は $(…) の外に書く（中に書くと MSYS の bash が CR を落とす・台帳 #16）
ok c_crlf_normalized '((RC == 0)) && field 命令 "\"normalized\":\"crlf\"" && field 命令 "\"out\":\"a\\nb\""'
cat >"$T/agm.svar" <<'E'
As t, plz.
@idem("数えるだけで、やり直しても困らない") 数 = sh("echo x >> cntm").again(1)
E
OUT=$(bash "$SVAR" --in "$T/agb" "$T/agm.svar" 2>&1); W1=$(work_of)
sed -i 's/again(1)/again(2)/' "$T/agm.svar"
OUT=$(bash "$SVAR" --in "$T/agb" --again "$W1" "$T/agm.svar" 2>&1); RC=$?
ok again_sees_mark_change '((RC == 0)) && [[ $(wc -l <"$T/agb/cntm") -eq 2 ]] && ! field 数 reused'
if [[ ${OSTYPE:-} != msys* && ${OSTYPE:-} != cygwin* ]]; then
  echo old >"$T/site/w/real.txt"; ln -s real.txt "$T/site/w/link.txt"
  run wr_link --in "$T/site" <<'E'
As t, plz.
a = write("w/link.txt") <<'END'
new
END
E
  ok write_through_link '[[ -L $T/site/w/link.txt && $(<"$T/site/w/real.txt") == new ]]'
fi
# WSL のような限界を作らない: 空白と日本語の入った一時フォルダでも、引数に何が入っていても、仮想 Linux へそのまま届く
if [[ ${OSTYPE:-} == msys* || ${OSTYPE:-} == cygwin* ]] && command -v wsl.exe >/dev/null && [[ ${SVAR_TEST_WSL:-1} == 1 ]]; then
  mkdir -p "$T/sp ace 日本"
  printf 'As t, plz.\n機 = wsl("printf \\"<%%s>\\" \\"$@\\"; uname -s")\n' >"$T/wslsp.svar"
  OUT=$(TMPDIR="$T/sp ace 日本" bash "$SVAR" "$T/wslsp.svar" 'a b' '*' '$HOME' 2>&1); RC=$?
  ok wsl_spaced_tmp_and_args '((RC == 0)) && field 機 "<a b><*><\$HOME>Linux"'
fi

# --- @serve の点検（L6）: 確かめの後で生きているか・締切・残した子・自分で終わった物・svar が殺された時 ---
mkdir -p "$T/sv6a" "$T/sv6b" "$T/sv6c" "$T/sv6d" "$T/sv7" "$T/sv8"
cat >"$T/svd.svar" <<'E'
As t, plz.
@timeout(3) @serve(sh("sleep 0.6; true")) svc = sh("sleep 0.1; exit 9")
after = svc?.sh("echo ran > after_ran")
E
OUT=$(bash "$SVAR" --in "$T/sv6a" "$T/svd.svar" 2>&1); RC=$?
ok serve_dead_during_check '((RC == 1)) && field svc "\"state\":\"err\"" && [[ ! -e $T/sv6a/after_ran ]]'
cat >"$T/svl.svar" <<'E'
As t, plz.
@timeout(1) @serve(sh("sleep 2; true")) svc = sh("echo $BASHPID > late.pid; sleep 30")
after = svc?.sh("echo ran > late_ran")
E
OUT=$(bash "$SVAR" --in "$T/sv6b" "$T/svl.svar" 2>&1); RC=$?
ok serve_check_within_deadline '((RC == 1)) && field svc "\"state\":\"err\"" && [[ ! -e $T/sv6b/late_ran ]] && { [[ ! -e $T/sv6b/late.pid ]] || ! kill -0 "$(<"$T/sv6b/late.pid")" 2>/dev/null; }'
cat >"$T/svo.svar" <<'E'
As t, plz.
@serve(sh("false")) svc = sh <<'SH'
( while [[ ! -e halt ]] && ((SECONDS < 8)); do printf x >>beat_o; sleep 0.1; done ) &
sleep 0.3
exit 9
SH
E
OUT=$(bash "$SVAR" --in "$T/sv6c" "$T/svo.svar" 2>&1); RC=$?
A=$(wc -c <"$T/sv6c/beat_o"); sleep 0.7; B=$(wc -c <"$T/sv6c/beat_o"); touch "$T/sv6c/halt"
ok serve_orphan_child_stopped '((RC == 1)) && ((A > 0 && A == B))'
cat >"$T/svx.svar" <<'E'
As t, plz.
@serve(sh("test -s up")) svc = sh <<'SH'
echo "$BASHPID" > up
until [[ -e release ]]; do sleep .05; done
SH
late = svc.sh <<'SH'
pid=$(cat up)
touch release
for ((i=0; i<200; i++)); do kill -0 "$pid" 2>/dev/null || break; sleep .05; done
! kill -0 "$pid" 2>/dev/null && echo done
SH
E
OUT=$(bash "$SVAR" --in "$T/sv6d" "$T/svx.svar" 2>&1); RC=$?
ok serve_died_later_is_err '((RC == 1)) && has "\"stopped\":false,\"exited\":0" && has "\"svc\":\"err\"" && field late "\"out\":\"done\""'
cat >"$T/svk.svar" <<'E'
As t, plz.
@serve(sh("test -s beat_k")) svc = sh("while [[ ! -e halt ]]; do printf x >> beat_k; sleep 0.1; done")
hold = svc.sh("echo 1 > holding; for i in $(seq 150); do [[ -e halt ]] && break; sleep 0.1; done")
E
bash "$SVAR" --in "$T/sv7" "$T/svk.svar" >/dev/null 2>&1 & SP=$!
for ((k = 0; k < 100; k++)); do [[ -s $T/sv7/holding ]] && break; sleep 0.1; done
kill -KILL "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
sleep 2.5; A=$(wc -c <"$T/sv7/beat_k"); sleep 0.6; B=$(wc -c <"$T/sv7/beat_k"); touch "$T/sv7/halt"
ok serve_parent_killed '[[ -s $T/sv7/holding ]] && ((A > 0 && A == B))'
cat >"$T/svt.svar" <<'E'
As t, plz.
@serve(sh("test -s beat_t")) svc = sh <<'SH'
trap '' TERM
while :; do printf x >> beat_t; sleep 0.1; done
SH
hold = svc.sh("echo 1 > holding; for i in $(seq 150); do [[ -e halt ]] && break; sleep 0.1; done")
E
bash "$SVAR" --in "$T/sv8" "$T/svt.svar" >/dev/null 2>&1 & SP=$!
for ((k = 0; k < 100; k++)); do [[ -s $T/sv8/holding ]] && break; sleep 0.1; done
kill -TERM "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
A=$(wc -c <"$T/sv8/beat_t"); sleep 0.6; B=$(wc -c <"$T/sv8/beat_t"); touch "$T/sv8/halt"
ok serve_term_ignoring_child '[[ -s $T/sv8/holding ]] && ((A > 0 && A == B))'

# --- 名乗りの行が無いファイルは、元の道で走る（$0 と BASH_SOURCE が台本自身を指す） ---
mkdir -p "$T/id"; printf 'marker' >"$T/id/resource"
printf '%s\n' 'cat "$(dirname -- "${BASH_SOURCE[0]}")/resource"; printf "|%s" "${0##*/}"' >"$T/id/id.sh"
OUT=$(bash "$SVAR" --as t "$T/id/id.sh" 2>&1); RC=$?
ok pure_runs_from_its_path '((RC == 0)) && field bash:1 "\"out\":\"marker|id.sh\""'
OUT=$(cd "$T/id" && bash "$SVAR" --as t --in "$T" id.sh 2>&1); RC=$?
ok pure_path_with_in '((RC == 0)) && field bash:1 "\"out\":\"marker|id.sh\""'
printf 'printf "%%s" "${0##*/}"\r\necho\r\n' >"$T/id/crlf.sh"
OUT=$(bash "$SVAR" --as t "$T/id/crlf.sh" 2>&1); RC=$?
ok pure_crlf_runs_a_copy '((RC == 0)) && field bash:1 "\"state\":\"ok\"" && ! field bash:1 "crlf.sh"'

# --- README の最初の例は、このまま走る ---
mkdir -p "$T/exs"
OUT=$(bash "$SVAR" --in "$T/exs" "$HERE/examples/superset.svar" 2>&1); RC=$?
ok example_superset '((RC == 0)) && field sizes "alpha has 5 letters\\nbeta has 4 letters\\ngamma has 5 letters" && field page "\"verified\":true" && has "\"name\":\"ticker\",\"stopped\":true" && field bash:30 "\"out\":\"3\\nbuilt on "'

source "$HERE/tests/l6-review.sh"
source "$HERE/tests/expand.sh"
source "$HERE/tests/hello.sh"
source "$HERE/tests/compose.sh"
OUT=$(SVAR="$SVAR" bash "$HERE/tests/serve-marks.sh" 2>&1); RC=$?
ok serve_annotations '((RC == 0))'

# --- 一行の口（bash -c の代わり）: 受け取りが壊れていたら一字も走らせない ---
OUT=$(bash "$SVAR" --as t -c 'echo hi' 2>&1); RC=$?
ok c_runs '((RC == 0)) && field 命令 "\"out\":\"hi\""'
OUT=$(bash "$SVAR" --as t -c 'echo {x.out}' 2>&1); RC=$?
ok c_raw_no_interp '((RC == 0)) && field 命令 "{x.out}"'
OUT=$(bash "$SVAR" --as t --len 999 -c "touch $T/c_len_ran" 2>&1); RC=$?
ok c_len_refuses '((RC == 4)) && [[ ! -e $T/c_len_ran ]] && has "受け取ったのは"'
c="echo 指紋"; h=$(printf '%s' "$c" | sha256sum)
OUT=$(bash "$SVAR" --as t --sha256 "${h%% *}" -c "$c" 2>&1); RC=$?
ok c_sha_ok '((RC == 0)) && field 命令 "\"out\":\"指紋\""'
OUT=$(bash "$SVAR" --as t --sha256 "${h%% *}" -c "$c; touch $T/c_sha_ran" 2>&1); RC=$?
ok c_sha_refuses '((RC == 4)) && [[ ! -e $T/c_sha_ran ]]'
OUT=$(bash "$SVAR" --as t -c "touch $T/c_split_ran" 第二行 2>&1); RC=$?
ok c_split_refuses '((RC == 4)) && [[ ! -e $T/c_split_ran ]] && has "args_after\":1"'
OUT=$(bash "$SVAR" -c 'echo x' 2>&1); RC=$?
ok c_needs_actor '((RC == 2)) && has 名乗り'
OUT=$(printf 'printf %%s %s | wc -c\necho 二行目' "$long2" | bash "$SVAR" --as t -s 2>&1); RC=$?
ok s_stdin_long '((RC == 0)) && has "40000\\n二行目"'
OUT=$(printf 'touch %s/s_nul_ran\0echo x' "$T" | bash "$SVAR" --as t -s 2>&1); RC=$?
ok s_nul_refuses '((RC == 4)) && [[ ! -e $T/s_nul_ran ]] && has NUL'
OUT=$(bash "$SVAR" --as t --expect passed -c 'echo 3 failed' 2>&1); RC=$?
ok c_expect '((RC == 1)) && has "@expect"'

# --- 引数の並びの指紋（--argv-sha256）: どの機体でも ---
asha() { local h; h=$(printf '%s\0' "$@" | sha256sum); printf '%s' "${h%% *}"; }
a=(--as t -c 'echo 並び')
OUT=$(bash "$SVAR" --argv-sha256 "$(asha "${a[@]}")" "${a[@]}" 2>&1); RC=$?
ok argv_sha_ok '((RC == 0)) && field 命令 "\"out\":\"並び\""'
OUT=$(bash "$SVAR" --argv-sha256 "$(asha "${a[@]}")" --as t -c "touch $T/argv_bad_ran" 2>&1); RC=$?
ok argv_sha_refuses '((RC == 4)) && [[ ! -e $T/argv_bad_ran ]] && has "\"argv_sha256\":"'
b=(-c "touch $T/argv_nf_ran")
OUT=$(bash "$SVAR" --as t --argv-sha256 "$(asha "${b[@]}")" "${b[@]}" 2>&1); RC=$?
ok argv_sha_not_first_refuses '((RC == 4)) && [[ ! -e $T/argv_nf_ran ]] && has 先頭に無い'
OUT=$(bash "$SVAR" --argv-sha256 xyz --as t -c 'echo x' 2>&1); RC=$?
ok argv_sha_malformed '((RC == 2)) && has 十六進'
printf 'As t, plz.\n記 = sh("echo 記術")\n' >"$T/argsha.svar"
OUT=$(bash "$SVAR" --argv-sha256 "$(asha "$T/argsha.svar")" "$T/argsha.svar" 2>&1); RC=$?
ok argv_sha_file_mode '((RC == 0)) && field 記 "\"out\":\"記術\""'
OUT=$(printf 'echo 標準入力' | bash "$SVAR" --argv-sha256 "$(asha --as t -s)" --as t -s 2>&1); RC=$?
ok argv_sha_stdin '((RC == 0)) && field 命令 "\"out\":\"標準入力\""'

# --- 本物の境目の柵: Windows のネイティブの親から MSYS の bash へ渡す ---
# 親ごとに包み方が違う（tests/native/driver.*）。穴が開いていれば「開いている」と「svar が走らせない」を見る。
# その親で穴が開かない物は「この親では起きない」と書いて飛ばし、svar が走らせることだけを見る。
PARENTS=() NOUT=''
NATIVE_HOLES=(brace star bs bs2 newline quote at)  # 展開{}・展開*・\・\\・改行・引用符・@ の差し込み
nv() { local l; while IFS= read -r l; do [[ $l == "$1="* ]] && { printf '%s' "${l#*=}"; return; }; done <<<"$NOUT"; }
native_fences() { # native_fences 親の名 標準入力の柵もあるか(0/1) — $NOUT の鍵を照らす
  local p=$1 hs=$2 h raw
  for h in "${NATIVE_HOLES[@]}"; do
    raw=$(nv "raw_$h")
    if [[ $raw == altered* ]]; then
      OUT="raw_$h=$raw"; ok "native_${p}_${h}_open" 'true'
      OUT="sv_$h=$(nv "sv_$h") sv_${h}_h=$(nv "sv_${h}_h")"
      ok "native_${p}_${h}_refused" '[[ $(nv "sv_$h") == 4 && $(nv "sv_${h}_h") == 4 ]]'
    elif [[ $raw == intact* ]]; then
      ((SKIP++)); SKIPNOTE+=("$p の $h は起きない")
      OUT="sv_$h=$(nv "sv_$h") sv_${h}_h=$(nv "sv_${h}_h")"
      ok "native_${p}_${h}_intact_runs" '[[ $(nv "sv_$h") == 4 && $(nv "sv_${h}_h") != 4 ]]'
    else
      OUT="raw_$h が読めない: $NOUT"; ok "native_${p}_${h}_open" 'false'
    fi
  done
  OUT=$NOUT
  ok "native_${p}_ok_hash" '[[ $(nv sv_ok_h) == 0 && $(nv sv_ok_h_hi) == 1 ]]'
  ok "native_${p}_nohash_refused" '[[ $(nv sv_ok) == 4 ]]'
  ok "native_${p}_hop_refused" '[[ $(nv sv_hop) == 4 && $(nv sv_hop_h) == 0 ]]'
  ok "native_${p}_len_hash_refused" '[[ $(nv sv_len_h) == 4 ]]'
  ((hs)) && ok "native_${p}_stdin_hash" '[[ $(nv sv_s) == 4 && $(nv sv_s_h) == 0 && $(nv sv_s_h_intact) == 1 ]]'
  return 0
}
skip_parent() { SKIP=$((SKIP + $2)); SKIPNOTE+=("$1 が無い（$2 本）"); }
find_cmd() { # find_cmd 確かめの式 候補… — ストアの殻のように返らない物があるので、短い上限で本物かを確かめる
  local probe=$1 c; shift
  for c in "$@"; do
    [[ -n $c ]] && command -v "$c" >/dev/null || continue
    [[ $(timeout 15 "$c" "${probe%% *}" "${probe#* }" 2>/dev/null | tr -d '\r') == win32 ]] && { printf '%s' "$c"; return 0; }
  done
  return 1
}
if [[ ${OSTYPE:-} == msys* || ${OSTYPE:-} == cygwin* ]]; then
  # 模擬（MSYS→MSYS）: 照らす手の無い -c は上限ちょうどを走らせない・MSYS の親からは指紋が要らない
  OUT=$(bash "$SVAR" --as t -c "$(printf 'x%.0s' {1..8186})" 2>&1); RC=$?
  ok c_edge_refuses '((RC == 4)) && has 見分けられない'
  OUT=$(bash "$SVAR" --as t -c "$(printf 'あ%.0s' {1..3000}); touch $T/c_ja_ran" 2>&1); RC=$?
  ok c_ja_refuses '((RC == 4)) && [[ ! -e $T/c_ja_ran ]]'
  OUT=$(bash "$SVAR" --as t -c 'echo 親' 2>&1); RC=$?
  ok msys_parent_needs_no_hash '((RC == 0)) && field 命令 "\"out\":\"親\""'
  if [[ ${SVAR_TEST_NATIVE:-1} == 1 ]]; then
    mkdir -p "$T/native/g" "$T/native/actor"; : >"$T/native/g/failed.log"; printf Raphael >"$T/native/actor/note"
    NARGS=("$(cygpath -w "$(command -v bash)")" "$(cygpath -m "$SVAR")" "$(cygpath -m "$HERE/tests/native/probe.sh")" \
      "$(cygpath -m "$T/native")" "$(cygpath -w "$(command -v timeout)")")
    if command -v powershell.exe >/dev/null && [[ ${SVAR_TEST_PARENTS:-ps py node} == *ps* ]]; then
      ps=$T/native_len.ps1
      { printf '$b = %s\n' "'$(cygpath -w "$(command -v bash)")'"
        printf '$s = %s\n' "'$(cygpath -m "$SVAR")'"
        printf '$t = %s\n' "'$(cygpath -m "$T")'"
        printf '%s\n' '$cmd = "echo START " + ("a" * 9000) + " ; touch $t/native_end"' \
          '$n = [Text.Encoding]::UTF8.GetByteCount($cmd)' \
          '& $b -c $cmd | Out-Null; "bash_c=$LASTEXITCODE"' \
          '& $b $s --as ps --len $n -c $cmd | Out-Null; "svar_len=$LASTEXITCODE"' \
          '& $b $s --as ps -c $cmd | Out-Null; "svar_nolen=$LASTEXITCODE"'; } >"$ps"
      OUT=$(powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$ps")" 2>&1 | tr -d '\r')
      ok native_bash_c_silently_cut 'has "bash_c=0" && [[ ! -e $T/native_end ]]'
      ok native_svar_len_refuses 'has "svar_len=4"'
      ok native_svar_nolen_refuses 'has "svar_nolen=4"'
      NOUT=$(powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$HERE/tests/native/driver.ps1")" "${NARGS[@]}" 2>&1 | tr -d '\r')
      PARENTS+=("PowerShell $(nv ps_version)"); native_fences ps 0
    else skip_parent PowerShell 21; fi
    if [[ ${SVAR_TEST_PARENTS:-ps py node} == *py* ]] && pyx=$(find_cmd '-c import sys;print(sys.platform)' ${SVAR_TEST_PYTHON:-} py python); then
      NOUT=$("$pyx" "$(cygpath -w "$HERE/tests/native/driver.py")" "${NARGS[@]}" 2>&1 | tr -d '\r')
      PARENTS+=("Python $(nv py_version)"); native_fences py 1
    else skip_parent Python 19; fi
    if [[ ${SVAR_TEST_PARENTS:-ps py node} == *node* ]] && ndx=$(find_cmd '-e process.stdout.write(process.platform)' ${SVAR_TEST_NODE:-} node); then
      NOUT=$("$ndx" "$(cygpath -w "$HERE/tests/native/driver.js")" "${NARGS[@]}" 2>&1 | tr -d '\r')
      PARENTS+=("Node $(nv node_version)"); native_fences node 1
    else skip_parent Node 19; fi
  else
    skip_parent 'ネイティブの親（SVAR_TEST_NATIVE=0）' 59
  fi
fi

# --- 複数の殻から同時に打つ（2026-12-13 加速の指示書 2.0）。返事と置き場が混ざらない ---
mkdir -p "$T/par"
PIDS=()
for ((k = 1; k <= 24; k++)); do
  bash "$SVAR" --as t -c "echo run-$k; sleep 0.2; echo done-$k" >"$T/par/out.$k" 2>"$T/par/err.$k" & PIDS[k]=$!
done
par_ok=1; declare -A WORKS=()
for ((k = 1; k <= 24; k++)); do
  wait "${PIDS[k]}" || par_ok=0
  OUT=$(<"$T/par/out.$k"); [[ -s $T/par/err.$k ]] && par_ok=0
  field 命令 '"state":"ok"' && field 命令 "\"out\":\"run-$k\\ndone-$k\"" || par_ok=0
  # One step record and one reply. Paths in the reply may also contain run- or done-.
  mapfile -t records <<<"$OUT"
  ((${#records[@]} == 2)) && [[ ${records[0]} == '{"line":'* && ${records[1]} == '{"reply":'* ]] || par_ok=0
  w=${OUT##*\"work\":\"}; w=${w%%\"*}; [[ -d $w ]] && WORKS[$w]=1
done
ok multi_shell_one_line '((par_ok && ${#WORKS[@]} == 24))'
# 8 本の殻が同時に同じファイルへ write。残るのは一人分で、その書き手は ok。err の殻の中身は残らない
mkdir -p "$T/wr"
writer_line() { local _k _s=''; for ((_k = 0; _k < 400; _k++)); do _s+="writer-$1"; done; printf '%s' "$_s"; }
for ((k = 1; k <= 8; k++)); do
  printf 'As w%s, plz.\n共有 = write("shared.txt") <<END\n%s\nEND\n' "$k" "$(writer_line "$k")" >"$T/wr/w$k.svar"
done
PIDS=()
for ((k = 1; k <= 8; k++)); do bash "$SVAR" --in "$T/wr" "$T/wr/w$k.svar" >"$T/wr/o.$k" 2>&1 & PIDS[k]=$!; done
wr_ok=1 owner=0 nok=0
for ((k = 1; k <= 8; k++)); do
  wait "${PIDS[k]}"; rc=$?
  OUT=$(<"$T/wr/o.$k")
  if field 共有 '"state":"ok"'; then ((rc == 0)) || wr_ok=0; ((nok++))
  elif field 共有 '"state":"err"'; then ((rc == 1)) || wr_ok=0
  else wr_ok=0; fi
done
shared=$(<"$T/wr/shared.txt")
for ((k = 1; k <= 8; k++)); do [[ $shared == "$(writer_line "$k")" ]] && owner=$k; done
if ((owner)); then OUT=$(<"$T/wr/o.$owner"); field 共有 '"state":"ok"' || wr_ok=0; else wr_ok=0; fi
ok multi_shell_same_write '((wr_ok && owner && nok >= 1))'

# --- 軽い返り（--brief / SVAR_BRIEF=1）。ok でない行は今と同じだけ見え、全文の在りかは必ず返る ---
# Compare the protocol overhead using the default spelling of the temp root.
# Other checks below open the actual paths returned by the interpreter.
bytes() {
  local root=${TMPDIR:-/tmp}
  printf '%s\n' "${OUT//"${root%/}"/\/tmp}" | wc -c
}
OUT=$(SVAR_LANG=en bash "$SVAR" --brief --as t -c 'echo hi'); RC=$?
ok brief_one_line '((RC == 0 && $(bytes) <= 200)) && [[ $OUT == *"\"out\":\"hi\""* && $OUT == *"\"work\":"* ]]'
printf 'As t, plz.\n声 = read("README.ja.md")\n行数 = 声 | sh("wc -l")\n' >"$T/brief_pipe.svar"
OUT=$(SVAR_LANG=en bash "$SVAR" --brief --in "$HERE" "$T/brief_pipe.svar"); RC=$?
held=$(line_of 声); f=${held##*\"out_path\":\"}; f=${f%%\"*}
ok brief_pipe '((RC == 0 && $(bytes) <= 500)) && [[ $held != *"\"out\":"* && $held == *"\"out_path\":"* ]] && cmp -s "$f" "$HERE/README.ja.md" && field 行数 "\"out\":\"$(wc -l <"$HERE/README.ja.md")\"" && has "\"actor\":\"t\",\"work\":"'
mkdir -p "$T/exs_brief"
OUT=$(SVAR_LANG=en bash "$SVAR" --brief --in "$T/exs_brief" "$HERE/examples/superset.svar"); RC=$?
# ok の行は既定と同じ字の欄を出さない: 行番号・試した数 1・書いた指紋・全部 ok の項目の内訳は出ない
ok brief_superset '((RC == 0 && $(bytes) <= 1000)) && field sizes "alpha has 5 letters" && field sizes "\"items\":3" && field page "\"verified\":true" && field page "\"wrote\":" && has "{\"name\":\"ticker\",\"stopped\":true" && [[ $OUT != *"\"line\":"* && $OUT != *"\"sha256\":"* && $OUT != *"\"attempts\":1"* ]]'
# ok でない行は、既定の声から actor・effect・wave・started・ended・allow だけを外した物と一字も違わない
cat >"$T/brief_bad.svar" <<'E'
As t, plz.
元 = sh("echo 読まれる")
落ち = 元.sh("echo before-fail; echo oops >&2; exit 9")
@verify(sh("false")) 送り = sh("true")
飛ばし = 落ち?.sh("echo never")
長い = sh("printf ABCDEFGHIJKLMNOPQRSTUVWXYZ")
@expect("^yes$") 合わず = sh("echo no")
@idem("同じ数を返すだけで、やり直しても困らない") 許し = sh("exit 4")
品 = say("alpha\nbeta")
項目 = 品 |* sh <<'END'
[ "$SVAR_ITEM" = beta ] && exit 7
echo "$SVAR_ITEM ok"
END
E
six_off() { sed -E -e 's/,"actor":"[^"]*","effect":"[^"]*","wave":[0-9]+,"started":[0-9.]+,"ended":[0-9.]+//' -e 's/,"allow":\{[^}]*\}//'; }
OUT=$(SVAR_MAX=20 bash "$SVAR" "$T/brief_bad.svar"); RC_FULL=$?; FULL=$OUT
OUT=$(SVAR_MAX=20 SVAR_BRIEF=1 bash "$SVAR" "$T/brief_bad.svar"); RC=$?; BRIEF=$OUT
six_ok=1 nbad=0
for nm in 落ち 送り 飛ばし 合わず 許し 項目; do
  OUT=$FULL; fl=$(line_of "$nm"); f6=$(printf '%s' "$fl" | six_off)
  OUT=$BRIEF; b6=$(line_of "$nm")
  [[ -n $b6 && $b6 == "$f6" && $fl != "$f6" && $fl == *'"actor":'* ]] || six_ok=0
  [[ $b6 == *'"actor":'* || $b6 == *'"effect":'* || $b6 == *'"wave":'* || $b6 == *'"started":'* || $b6 == *'"ended":'* || $b6 == *'"allow":'* ]] && six_ok=0
  [[ $b6 == *'"state":"ok"'* ]] && six_ok=0
  ((nbad++))
done
OUT=$FULL; field 許し '"allow":{"idem":' || six_ok=0
OUT=$BRIEF
ok brief_not_ok_six '((RC == RC_FULL && RC == 1 && six_ok && nbad == 6)) && field 落ち "\"code\":9" && field 落ち "before-fail" && field 落ち "oops" && field 許し "\"code\":4" && field 項目 "\"not_ok\":"'
# 順番だけの . で読まれた行は、出力を出す。渡した先が落ちた行も、出力を出す（落ちた訳を一度で読めるように）
held=$(line_of 元)
ok brief_order_only_shown '[[ $held == *"\"out\":\"読まれる\""* && $held != *"out_path"* ]] && field 長い "\"full\":" && field 長い "…" && has "\"state\":\"err\",\"actor\":\"t\",\"work\":"'
ok brief_failed_reader_shown 'field 品 "\"out\":\"alpha\\nbeta\"" && [[ $(line_of 品) != *"out_path"* ]]'
printf 'As t, plz.\n先 = sh("echo first")\n後 = 先.sh("echo second")\n' >"$T/brief_order.svar"
OUT=$(SVAR_BRIEF=1 bash "$SVAR" "$T/brief_order.svar"); RC=$?
ok brief_order_ok_shown '((RC == 0)) && field 先 "\"out\":\"first\"" && [[ $(line_of 先) != *out_path* ]] && field 後 "\"out\":\"second\""'
# {名.out} で読まれ、読んだ行が ok なら隠して道を返す。{名.state} だけ・@verify の {_.out} は読む相手に数えない。
# 場所は、走りの場所と違う時だけ出す
cat >"$T/brief_read.svar" <<'E'
As t, plz.
値 = sh("echo 42")
使う = sh("sleep 0.5; echo got {値.out}")
状 = sh("echo state")
見る = sh("sleep 0.5; echo {状.state}")
@verify(sh("echo {_.out}")) 自分 = sh("echo me")
@in("sub") 場所 = sh("echo here")
E
mkdir -p "$T/brief_read_in/sub"
OUT=$(SVAR_BRIEF=1 bash "$SVAR" --in "$T/brief_read_in" "$T/brief_read.svar"); RC=$?
held=$(line_of 値); f=${held##*\"out_path\":\"}; f=${f%%\"*}
ok brief_ref_held '((RC == 0)) && [[ $held != *"\"out\":"* && $held == *"out_path"* && -n $f && $(<"$f") == 42 ]] && field 使う "\"out\":\"got 42\""'
ok brief_state_ref_shown 'field 状 "\"out\":\"state\"" && field 見る "\"out\":\"ok\""'
ok brief_verify_self_shown 'field 自分 "\"out\":\"me\"" && field 自分 "\"verified\":true"'
ok brief_cwd_only_when_moved 'field 場所 "\"cwd\":" && [[ $(line_of 値) != *"\"cwd\":"* && $(line_of 使う) != *"\"cwd\":"* ]]'
# 受け取りを断った行も、軽い返りでは actor を外し、返事に名乗りを残す
OUT=$(bash "$SVAR" --brief --as t --len 1 -c 'echo hi' 2>&1); RC=$?
ok brief_refused '((RC == 4)) && has "\"line\":0," && [[ $OUT != *"\"actor\":\"t\",\"received\""* ]] && has "\"summary\":{\"state\":\"err\",\"actor\":\"t\"}}"'
OUT=$(SVAR_BRIEF=2 bash "$SVAR" --as t -c 'echo hi' 2>&1); RC=$?
ok brief_bad_value '((RC == 2)) && has SVAR_BRIEF'

# --- 波の壁を外す（2.2）。待つ相手が終われば、関係の無い行を待たずに始まる。塊の前後の順は守る ---
cat >"$T/wave.svar" <<'E'
As t, plz.
遅い = sh("sleep 2; echo slow")
速い = sh("echo fast")
次 = 速い.sh("echo next")
その次 = 次.sh("echo after")
E
OUT=$(bash "$SVAR" "$T/wave.svar"); RC=$?
t_of() { local v; v=$(line_of "$1"); v=${v##*\"$2\":}; v=${v%%,*}; printf '%s' "${v%%\}*}"; }
ok wave_no_wall '((RC == 0)) && awk -v a="$(t_of 速い ended)" -v b="$(t_of 次 started)" -v c="$(t_of 遅い ended)" "BEGIN{exit !(b - a <= 0.5 && b < c)}" && field 次 "\"wave\":1"'
mkdir -p "$T/chain-cwd"
cat >"$T/chain.svar" <<'E'
As t, plz.
@timeout(8) 遅い = sh("touch slow.started; until test -f third.finished; do sleep 0.05; done; echo slow")
@timeout(8) 一 = sh("until test -f slow.started; do sleep 0.05; done; echo 1")
二 = 一.sh("echo 2")
三 = 二.sh("echo 3; touch third.finished")
E
OUT=$(bash "$SVAR" --in "$T/chain-cwd" "$T/chain.svar"); RC=$?
ok chain_no_wall '((RC == 0)) && field 遅い "\"out\":\"slow\"" && field 三 "\"out\":\"3\""'
mkdir -p "$T/order"
cat >"$T/order/before.svar" <<'E'
As t, plz.
遅 = sh("sleep 0.5; echo late > late.txt")
cat late.txt
E
OUT=$(bash "$SVAR" --in "$T/order" "$T/order/before.svar"); RC=$?
ok chunk_waits_above '((RC == 0)) && field bash:3 "\"out\":\"late\""'
cat >"$T/order/after.svar" <<'E'
As t, plz.
sleep 0.5; echo made > made.txt
後 = sh("cat made.txt")
E
OUT=$(bash "$SVAR" --in "$T/order" "$T/order/after.svar"); RC=$?
ok line_waits_chunk '((RC == 0)) && field 後 "\"out\":\"made\""'

# --- 走らせる前に分かる誤り（2.3）。bash の塊の {名.欄} は埋まらない。そのことを計画と声と返事に出す ---
printf 'As t, plz.\nv = sh("echo 42")\necho "value is {v.out}"\n' >"$T/ref.svar"
OUT=$(bash "$SVAR" "$T/ref.svar"); RC=$?
ok literal_ref_run '((RC == 0)) && field bash:3 "\"out\":\"value is {v.out}\"" && field bash:3 "\"literal\":[{\"line\":3,\"ref\":\"{v.out}\"}]" && has "{v.out}（3 行目）"'
OUT=$(SVAR_LANG=en bash "$SVAR" --plan "$T/ref.svar"); RC=$?
ok literal_ref_plan '((RC == 0)) && has "\"literal\":[{\"line\":3,\"ref\":\"{v.out}\"}]"'
OUT=$(SVAR_LANG=en SVAR_BRIEF=1 bash "$SVAR" "$T/ref.svar"); RC=$?
ok literal_ref_brief '((RC == 0)) && has "{v.out} (line 3)" && field bash:3 "\"literal\":"'
printf 'As t, plz.\nv = sh("echo 42")\n\necho one\necho "{v.state} {_.out} {w.out}"\n' >"$T/ref2.svar"
OUT=$(bash "$SVAR" "$T/ref2.svar"); RC=$?
ok literal_ref_lineno '((RC == 0)) && field bash:4 "\"literal\":[{\"line\":5,\"ref\":\"{v.state}\"}]" && field bash:4 "\"out\":\"one\\n{v.state} {_.out} {w.out}\""'
printf 'As t, plz.\nv = sh("echo 42")\necho "value is {w.out}"\n' >"$T/ref3.svar"
OUT=$(bash "$SVAR" "$T/ref3.svar"); RC=$?
ok literal_ref_unknown_name '((RC == 0)) && ! has literal && ! has "埋めずに"'
printf 'echo "{v.out}"\n' >"$T/ref4.sh"
OUT=$(bash "$SVAR" --as t "$T/ref4.sh"); RC=$?
OUT2=$(bash "$SVAR" --as t -c 'echo "{v.out}"'); RC2=$?
ok literal_ref_pure_and_c '((RC == 0 && RC2 == 0)) && ! has literal && [[ $OUT2 != *literal* ]]'

# --- 0.18.0: 道具を十個作って困った所の直し（svar-tools・2026-12-15） ---
# 1. Windows のネイティブの道具へ道を渡す口。svar_path は C:/ の形に、svar_native は MSYS の変換をその一つの命令にだけ入れる
cat >"$T/native18.svar" <<'E'
As t, plz.
p = sh("svar_path /tmp/x")
n = sh("if [[ ${OSTYPE:-} == msys* || ${OSTYPE:-} == cygwin* ]]; then svar_native cmd.exe //c echo /dev/null; else svar_native echo /dev/null; fi")
E
OUT=$(bash "$SVAR" "$T/native18.svar"); RC=$?
pv=$(line_of p)
case ${OSTYPE:-} in
  msys*|cygwin*) ok native18_win '((RC == 0)) && [[ $pv == *\"out\":\"[A-Za-z]:/* ]] && field n "\"out\":\"nul"' ;;
  *) ok native18_unix '((RC == 0)) && field p "\"out\":\"/tmp/x\"" && field n "\"out\":\"/dev/null\""' ;;
esac
# 2. @after(…) は読まない行を待つ。--again では、書いた行だけがこの行の前の結果を古くする
mkdir -p "$T/after18" "$T/after18b"
cat >"$T/after18/a.svar" <<'E'
As t, plz.
a = sh("sleep 0.5; echo made > f.txt")
@after(a) b = sh("cat f.txt")
@after(a, b) c = sh("echo done")
E
OUT=$(bash "$SVAR" --in "$T/after18" "$T/after18/a.svar"); RC=$?
ok after18_waits '((RC == 0)) && field b "\"out\":\"made\"" && field c "\"out\":\"done\""'
OUT=$(bash "$SVAR" --plan "$T/after18/a.svar"); RC=$?
ok after18_plan '((RC == 0)) && has "\"after\":[\"a\"]" && has "\"after\":[\"a\",\"b\"]"'
printf 'As t, plz.\n@after(zz) b = sh("true")\n' >"$T/after18/bad.svar"
OUT=$(bash "$SVAR" "$T/after18/bad.svar"); RC=$?
ok after18_undefined '((RC == 2))'
cat >"$T/after18b/a.svar" <<'E'
As t, plz.
x = sh("test -f go")
@pure("echo だけで外には何も書かない") @after() y = sh("echo y")
@pure("echo だけで外には何も書かない") z = sh("echo z")
E
OUT=$(bash "$SVAR" --in "$T/after18b" "$T/after18b/a.svar"); RC=$?
w18=$(printf '%s\n' "$OUT" | sed -n 's/.*"work":"\([^"]*\)".*/\1/p' | tail -1)
: >"$T/after18b/go"
OUT=$(bash "$SVAR" --in "$T/after18b" --again "$w18" "$T/after18b/a.svar"); RC=$?
ok after18_again_scope '((RC == 0)) && has "\"done\":[\"x\",\"z\"]" && has "\"kept\":[\"y\"]"'
# 3. @undo: 戻しただけの拾い直しは、走り全体を通らなかったままにする。ふつうの拾い直しは今までどおり
cat >"$T/undo18.svar" <<'E'
As t, plz.
m = sh("exit 3")
@undo back = m!.sh("echo restored")
E
OUT=$(SVAR_LANG=en bash "$SVAR" "$T/undo18.svar"); RC=$?
ok undo18_fails '((RC == 1)) && has "\"summary\":{\"state\":\"err\"" && has "\"undone\":[\"m\"]" && has "Did not pass, so undone: m" && field back "\"state\":\"ok\""'
OUT=$(bash "$SVAR" --plan "$T/undo18.svar"); RC=$?
ok undo18_plan '((RC == 0)) && has "\"undo\":true"'
printf 'As t, plz.\n@undo m = sh("true")\n' >"$T/undo18b.svar"
OUT=$(bash "$SVAR" "$T/undo18b.svar"); RC=$?
ok undo18_needs_rescue '((RC == 2))'
cat >"$T/undo18c.svar" <<'E'
As t, plz.
m = sh("exit 3")
back = m!.sh("echo used the cache")
E
OUT=$(bash "$SVAR" "$T/undo18c.svar"); RC=$?
ok undo18_rescue_still_ok '((RC == 0)) && has "\"rescued\":[\"m\"]"'
# 4. @tx は展開の子をまたぐ。子の同じ名の組の write は親へ渡り、親の組の全部が ok の時だけ書く
mkdir -p "$T/txup18a" "$T/txup18b" "$T/txup18c"
cat >"$T/txup18a/a.svar" <<'E'
As t, plz.
@tx(pages) b1 = svar <<'END'
As t, plz.
@tx(pages) p1 = write("p1.txt") <<'EOT'
one
EOT
END
@tx(pages) b2 = svar <<'END'
As t, plz.
@tx(pages) p2 = write("p2.txt") <<'EOT'
two
EOT
bad = sh("exit 1")
END
E
OUT=$(SVAR_LANG=en bash "$SVAR" --in "$T/txup18a" "$T/txup18a/a.svar"); RC=$?
ok tx18_none_when_one_fails '((RC == 1)) && [[ ! -e $T/txup18a/p1.txt && ! -e $T/txup18a/p2.txt ]] && has "not written"'
sed '/^bad = /d' "$T/txup18a/a.svar" >"$T/txup18b/a.svar"
OUT=$(SVAR_LANG=en bash "$SVAR" --in "$T/txup18b" "$T/txup18b/a.svar"); RC=$?
ok tx18_all_when_all_ok '((RC == 0)) && [[ $(<"$T/txup18b/p1.txt") == one && $(<"$T/txup18b/p2.txt") == two ]] && field b1/p1 "of the parent"'
cat >"$T/txup18c/a.svar" <<'E'
As t, plz.
@tx(pages) b1 = svar <<'END'
As t, plz.
@verify(sh("test -s p1.txt")) @tx(pages) p1 = write("p1.txt") <<'EOT'
one
EOT
END
E
OUT=$(bash "$SVAR" --in "$T/txup18c" "$T/txup18c/a.svar"); RC=$?
ok tx18_child_verify_refused '((RC == 1)) && [[ ! -e $T/txup18c/p1.txt ]]'
# 5. 返事の分け方を鍵で（summary.said）。軽い返りにも lines と said。--lang は SVAR_LANG と同じ
cat >"$T/said18.svar" <<'E'
As t, plz.
a = sh("echo hi")
b = sh("false")
c = b!.sh("echo picked")
d = b?.sh("echo never")
E
OUT=$(SVAR_BRIEF=1 bash "$SVAR" "$T/said18.svar"); RC=$?
ok said18_brief '((RC == 0)) && has "\"said\":{\"done\":[\"a\",\"c\"],\"rescued\":[\"b\"],\"skipped\":[\"d\"]}"'
OUT=$(bash "$SVAR" "$T/said18.svar"); RC=$?
ok said18_full '((RC == 0)) && has "\"lines\":{\"a\":\"ok\",\"b\":\"err\",\"c\":\"ok\",\"d\":\"skipped\"}" && has "\"said\":{\"done\":[\"a\",\"c\"],\"rescued\":[\"b\"],\"skipped\":[\"d\"]}"'
OUT=$(env -u LC_ALL -u LC_MESSAGES -u SVAR_LANG LANG=ja_JP.UTF-8 bash "$SVAR" --lang en "$T/said18.svar"); RC=$?
ok lang18_en '((RC == 0)) && has "Completed: a"'
OUT=$(env -u LC_ALL -u LC_MESSAGES -u SVAR_LANG LANG=C bash "$SVAR" --lang ja "$T/said18.svar"); RC=$?
ok lang18_ja '((RC == 0)) && has "できたと言える: a"'
OUT=$(bash "$SVAR" --lang xx "$T/said18.svar" 2>&1); RC=$?
ok lang18_bad '((RC == 2))'
# --- 0.25.0 途中が返り値: 置き場（summary.work）を渡せば続きから走る・--with は直す文だけを書く ---
mkdir -p "$T/rv"
cat >"$T/rv.svar" <<'E'
As t, plz.
一 = sh("echo x >> c1; echo one")
二 = sh("echo x >> c2; test -e flag && echo two")
三 = 二?.sh("echo x >> c3; echo three")
E
OUT=$(bash "$SVAR" --in "$T/rv" "$T/rv.svar" 2>&1); RC=$?; RV1=$(work_of)
ok resume_keeps_script '((RC == 1)) && cmp -s "$RV1/.script" "$T/rv.svar" && field 三 "\"state\":\"skipped\""'
# 置き場だけを渡す。どこから打っても、同じ場所で、同じ記術の続きが走る。通った行は走らせ直さない
: >"$T/rv/flag"
OUT=$(cd / && bash "$SVAR" "$RV1" 2>&1); RC=$?
ok resume_from_work '((RC == 0)) && [[ $(wc -l <"$T/rv/c1") -eq 1 && $(wc -l <"$T/rv/c2") -eq 2 && $(wc -l <"$T/rv/c3") -eq 1 ]] && field 一 "\"reused\":true" && field 二 "\"out\":\"two\"" && field 三 "\"out\":\"three\""'
# --with: 直す文だけを書く。名前の合う文だけが置き換わり、通っていた行は走らない。直した行の後ろで止まっていた行は走る
rm -f "$T/rv/flag" "$T/rv"/c?
OUT=$(bash "$SVAR" --in "$T/rv" "$T/rv.svar" 2>&1); RC=$?; RV1=$(work_of)
printf '%s\n' '二 = sh("echo x >> c2; echo fixed")' >"$T/rv.fix"
OUT=$(cd / && bash "$SVAR" --with "$T/rv.fix" "$RV1" 2>&1); RC=$?; RV2=$(work_of)
ok with_replaces_one '((RC == 0)) && [[ $(wc -l <"$T/rv/c1") -eq 1 && $(wc -l <"$T/rv/c2") -eq 2 && $(wc -l <"$T/rv/c3") -eq 1 ]] && field 一 "\"reused\":true" && field 二 "\"out\":\"fixed\"" && ! field 二 reused && field 三 "\"out\":\"three\""'
ok with_keeps_composed 'grep -q "echo fixed" "$RV2/.script" && ! grep -q "test -e flag" "$RV2/.script" && [[ $(grep -c "" "$RV2/.script") -eq 4 ]]'
# 直した走りも途中の走り。直しの上に、もう一度直しを重ねられる。新しい名前の文は末尾へ足す
printf '%s\n' '四 = 三.sh("echo x >> c4; echo four:{_.out}")' >"$T/rv.fix2"
OUT=$(bash "$SVAR" --with "$T/rv.fix2" "$RV2" 2>&1); RC=$?; RV3=$(work_of)
ok with_appends_new '((RC == 0)) && [[ $(wc -l <"$T/rv/c1") -eq 1 && $(wc -l <"$T/rv/c2") -eq 2 && $(wc -l <"$T/rv/c3") -eq 1 && $(wc -l <"$T/rv/c4") -eq 1 ]] && field 四 "\"out\":\"four:three\"" && field 三 "\"reused\":true" && [[ $(tail -n 1 "$RV3/.script") == "四 = "* ]]'
OUT=$(bash "$SVAR" --plan --with "$T/rv.fix2" "$RV2" 2>&1); RC=$?
ok with_plan_reads_composed '((RC == 0)) && has "\"name\":\"四\"" && [[ $(wc -l <"$T/rv/c4") -eq 1 ]]'
# 文の切れ目は同じ読み手が読む: 印だけの行から、ヒアドキュメントの終わりまでが一つの文。中身の「文に見える行」は文ではない
mkdir -p "$T/rh"
cat >"$T/rh.svar" <<'E'
As t, plz.
頭 = say("head")
@timeout(20)
# between the mark and the statement
中 = sh <<'END'
echo x >> h2
cat >/dev/null <<'IN'
name = sh("not a statement")
IN
exit 3
END
尻 = 中.say("tail:{_.code}")
E
OUT=$(bash "$SVAR" --in "$T/rh" "$T/rh.svar" 2>&1); RC=$?; RH1=$(work_of)
cat >"$T/rh.fix" <<'E'
# a comment in the fix
@timeout(30)
中 = sh <<'END'
echo x >> h2
cat >/dev/null <<'IN'
尻 = sh("still not a statement")
IN
echo mended
END
E
OUT=$(bash "$SVAR" --with "$T/rh.fix" "$RH1" 2>&1); RC=$?; RH2=$(work_of)
ok with_heredoc_and_marks '((RC == 0)) && field 中 "\"out\":\"mended\"" && field 尻 "\"out\":\"tail:0\"" && [[ $(wc -l <"$T/rh/h2") -eq 2 ]] && ! grep -q "exit 3" "$RH2/.script" && grep -q "@timeout(30)" "$RH2/.script" && ! grep -q "@timeout(20)" "$RH2/.script" && ! grep -q "between the mark" "$RH2/.script" && [[ $(grep -c "^尻 = " "$RH2/.script") -eq 2 ]]'
# 直しに書けるのは名前つきの文だけ。断る時は、直しの行番号で言い、一行も走らせない
printf '%s\n' 'echo plain >> c4' >"$T/rv.bad"
OUT=$(bash "$SVAR" --with "$T/rv.bad" "$RV3" 2>&1); RC=$?
ok with_refuses_bash_line '((RC == 2)) && has "--with" && has "\"line\":1" && [[ $(wc -l <"$T/rv/c4") -eq 1 ]]'
mkdir -p "$T/rb"
printf '%s\n' 'As t, plz.' 'a = sh("true")' 'echo block >> b1' >"$T/rb.svar"
OUT=$(bash "$SVAR" --in "$T/rb" "$T/rb.svar" 2>&1); RC=$?; RB1=$(work_of)
printf '%s\n' 'echo sneaky >> b1' >"$T/rb.bad"
OUT=$(bash "$SVAR" --with "$T/rb.bad" "$RB1" 2>&1); RC=$?
ok with_seam_closes_block '((RC == 2)) && has "--with" && [[ $(wc -l <"$T/rb/b1") -eq 1 ]]'
printf '%s\n' '二 = sh("true")' '二 = sh("false")' >"$T/rv.dup"
OUT=$(bash "$SVAR" --with "$T/rv.dup" "$RV3" 2>&1); RC=$?
ok with_refuses_name_twice '((RC == 2)) && has "二" && has "\"line\":2"'
printf '%s\n' '五 = 無い.sh("true")' >"$T/rv.undef"
OUT=$(bash "$SVAR" --with "$T/rv.undef" "$RV3" 2>&1); RC=$?
ok with_refuses_undefined '((RC == 2)) && has "無い"'
OUT=$(bash "$SVAR" --with "$T/rv.fix" "$T/rv.svar" 2>&1); RC=$?
ok with_needs_work '((RC == 2)) && has "--with"'
mkdir -p "$T/notwork"
OUT=$(bash "$SVAR" "$T/notwork" 2>&1); RC=$?
ok resume_refuses_other_dir '((RC == 2)) && has "notwork"'
# 記術の引数と名乗りも、前の走りの物で続く
mkdir -p "$T/rg"
cat >"$T/rg.svar" <<'E'
As t, plz.
a = sh("printf '%s|%s\\n' \"$1\" \"$2\" >> args; test -e flag2")
E
OUT=$(bash "$SVAR" --in "$T/rg" "$T/rg.svar" one "t w o" 2>&1); RC=$?; RG1=$(work_of)
: >"$T/rg/flag2"
OUT=$(bash "$SVAR" "$RG1" 2>&1); RC=$?
ok resume_keeps_args '((RC == 0)) && [[ $(sed -n 2p "$T/rg/args") == "one|t w o" ]]'
printf '%s\n' 'echo plain-run' >"$T/rp.sh"
OUT=$(bash "$SVAR" --as t "$T/rp.sh" 2>&1); RC=$?; RP1=$(work_of)
OUT=$(bash "$SVAR" "$RP1" 2>&1); RC=$?
ok resume_plain_script '((RC == 0)) && has "plain-run" && has "\"actor\":\"t\""'
OUT=$(bash "$SVAR" --with "$T/rv.fix" "$RP1" 2>&1); RC=$?
ok with_refuses_plain_script '((RC == 2)) && has "--with"'
# --with に書いた文は、字が前と同じでも必ず走る（名指しで「もう一度」と言った行）
printf '%s\n' '一 = sh("echo x >> c1; echo one")' >"$T/rv.same"
OUT=$(bash "$SVAR" --with "$T/rv.same" "$RV3" 2>&1); RC=$?
ok with_same_text_runs '[[ $(wc -l <"$T/rv/c1") -eq 2 ]] && ! field 一 reused && field 一 "\"out\":\"one\""'

# --- 0.18.1: 止められた svar（TERM）は、走っている行の子と孫も止める ---
mk=$((RANDOM % 9000 + 1000))$((RANDOM % 900 + 100)); re="3${mk}[.]5"
cat >"$T/term181.svar" <<E
As t, plz.
a = sh("sleep 3$mk.5 | cat")
E
# 0.24.1: 柵が途中で抜けても（SVAR_FAIL_FAST の時・上限で止められた時）、この柵の sleep を残さない
clean181() { local f; for f in $(grep -lsaE "$re" /proc/[0-9]*/cmdline 2>/dev/null); do f=${f#/proc/}; kill -KILL "${f%%/*}" 2>/dev/null; done; }
trap clean181 EXIT
bash "$SVAR" "$T/term181.svar" >"$T/term181.out" 2>&1 & sp=$!
for ((k = 0; k < 100; k++)); do grep -lsaE "$re" /proc/[0-9]*/cmdline >/dev/null 2>&1 && break; sleep 0.1; done
seen181=$k
kill -TERM "$sp"
# 0.24.1: 止まらない svar（壊した写し）を、壊した写しの上限（240 秒）まで待たない。10 秒で KILL して trc を 137 にする
for ((k = 0; k < 100; k++)); do kill -0 "$sp" 2>/dev/null || break; sleep 0.1; done
kill -KILL "$sp" 2>/dev/null; wait "$sp"; trc=$?
for ((k = 0; k < 50; k++)); do grep -lsaE "$re" /proc/[0-9]*/cmdline >/dev/null 2>&1 || break; sleep 0.1; done
left181=$(grep -lsaE "$re" /proc/[0-9]*/cmdline 2>/dev/null | wc -l)
OUT="seen=$seen181 rc=$trc left=$left181"
ok term181_stops_lines '((seen181 < 100 && trc == 143 && left181 == 0))'
clean181; trap - EXIT
# --- 0.25.0: 止められた svar も、最後の一行で途中（置き場）を返す。渡せば続きから走る ---
mkdir -p "$T/st"
cat >"$T/st.svar" <<E
As t, plz.
先 = sh("echo x >> $T/st/c1; echo first")
@pure("waits for the flag and writes nothing") 待 = 先.sh("for k in \$(seq 200); do test -e $T/st/go && break; sleep 0.1; done; test -e $T/st/go && echo went")
E
bash "$SVAR" "$T/st.svar" >"$T/st.out" 2>&1 & sp=$!
for ((k = 0; k < 100; k++)); do [[ -s $T/st/c1 ]] && break; sleep 0.1; done
# 先 の声が出る（先 の波が終わる）まで待ってから止める
for ((k = 0; k < 100; k++)); do grep -q '"name":"先"' "$T/st.out" 2>/dev/null && break; sleep 0.1; done
sleep 0.5
kill -TERM "$sp"
for ((k = 0; k < 100; k++)); do kill -0 "$sp" 2>/dev/null || break; sleep 0.1; done
kill -KILL "$sp" 2>/dev/null; wait "$sp"; trc=$?
OUT=$(<"$T/st.out"); ST1=$(work_of)
ok stopped_returns_work '((trc == 143)) && has "\"interrupted\":true" && has "\"state\":\"unknown\"" && [[ -n $ST1 && -f $ST1/.script ]]'
# もう出した声は二度出さない。止められた時に走っていた行は、名前を返事と summary.running に並べる
ok stopped_voice_once '[[ $(grep -c "\"name\":\"先\"" <<<"$OUT") -eq 1 ]] && has "\"running\":[\"待\"]" && has "止められた時に走っていた行"'
: >"$T/st/go"
OUT=$(bash "$SVAR" "$ST1" 2>&1); RC=$?
ok stopped_resumes '((RC == 0)) && [[ $(wc -l <"$T/st/c1") -eq 1 ]] && field 先 "\"reused\":true" && field 待 "\"out\":\"went\"" && ! has "No such file"'
# 止められた走りの返りは、終わっていた行の声も持つ（同じ波に走っている行が居て、まだ出していなかった声）。
# 置き場を TMPDIR で名指して、速 が結果を残したこと（0.done）を見てから止める
mkdir -p "$T/st2" "$T/st2tmp"
cat >"$T/st2.svar" <<E
As t, plz.
速 = sh("echo q >> $T/st2/c1; echo quick")
遅 = sh("echo s >> $T/st2/started; for k in \$(seq 200); do test -e $T/st2/go && break; sleep 0.1; done; test -e $T/st2/go && echo slow")
E
TMPDIR="$T/st2tmp" bash "$SVAR" "$T/st2.svar" >"$T/st2.out" 2>&1 & sp=$!
for ((k = 0; k < 150; k++)); do [[ -s $T/st2/started ]] && compgen -G "$T/st2tmp/svar.*/0.done" >/dev/null && break; sleep 0.1; done
kill -TERM "$sp"
for ((k = 0; k < 100; k++)); do kill -0 "$sp" 2>/dev/null || break; sleep 0.1; done
kill -KILL "$sp" 2>/dev/null; wait "$sp"; trc=$?
OUT=$(<"$T/st2.out"); ST2=$(work_of)
ok stopped_says_finished '((trc == 143)) && field 速 "\"state\":\"ok\"" && field 速 "\"out\":\"quick\"" && ! has "\"name\":\"遅\""'
ok stopped_names_running 'has "\"running\":[\"遅\"]" && has "止められた時に走っていた行" && has "\"interrupted\":true"'
: >"$T/st2/go"
OUT=$(bash "$SVAR" "$ST2" 2>&1); RC=$?
ok stopped_says_resumes '((RC == 0)) && [[ $(wc -l <"$T/st2/c1") -eq 1 ]] && field 速 "\"reused\":true" && field 遅 "\"out\":\"slow\""'
# 組（@tx）が決まる前に止められたら、控えた write の声は出さない（まだ書いていない）。続きで組が決まって、書く
mkdir -p "$T/stx" "$T/stxtmp"
cat >"$T/stx.svar" <<E
As t, plz.
@tx(G) 控 = write("$T/stx/artifact") <<'EOF'
ready
EOF
@tx(G) 待 = sh("echo s >> $T/stx/started; for k in \$(seq 200); do test -e $T/stx/go && break; sleep 0.1; done; test -e $T/stx/go")
E
TMPDIR="$T/stxtmp" bash "$SVAR" "$T/stx.svar" >"$T/stx.out" 2>&1 & sp=$!
for ((k = 0; k < 150; k++)); do [[ -s $T/stx/started ]] && compgen -G "$T/stxtmp/svar.*/0.done" >/dev/null && break; sleep 0.1; done
kill -TERM "$sp"
for ((k = 0; k < 100; k++)); do kill -0 "$sp" 2>/dev/null || break; sleep 0.1; done
kill -KILL "$sp" 2>/dev/null; wait "$sp"; trc=$?
OUT=$(<"$T/stx.out"); STX=$(work_of)
ok stopped_holds_tx '((trc == 143)) && ! has "\"name\":\"控\"" && has "\"running\":[\"待\"]" && [[ ! -e $T/stx/artifact ]]'
: >"$T/stx/go"
OUT=$(bash "$SVAR" "$STX" 2>&1); RC=$?
ok stopped_tx_resumes '((RC == 0)) && [[ $(<"$T/stx/artifact") == ready ]] && field 控 "\"state\":\"ok\"" && field 待 "\"state\":\"ok\""'
# --- 0.24.1: 空の値（イシュー #1）。値を取る印に空の値を渡すと、何も走らせずに終了 2。値の付け忘れも 2 ---
# 0.24.1: an option given an empty value stops before anything runs (exit 2); so does an option given no value at all (issue #1)
mkdir -p "$T/ev"
cat >"$T/ev.svar" <<'E'
As t, plz.
印 = sh("printf x >> evmark")
E
OUT=$(bash "$SVAR" --in "$T/ev" "$T/ev.svar" 2>&1); RC=$?
ok empty_values_first '((RC == 0)) && [[ $(<"$T/ev/evmark") == x ]]'
# イシューの手順: --again "" は新しい走りとして最初から走り、印が xx になっていた
for o in --again --in --as; do
  OUT=$(bash "$SVAR" --in "$T/ev" "$o" "" "$T/ev.svar" 2>&1); RC=$?
  ok "empty_main_${o##*-}" '((RC == 2)) && has "値が空" && [[ $(<"$T/ev/evmark") == x ]]'
done
# 一行の口: 空の --expect・--len・--sha256 などは、柵が黙って外れて走っていた
for o in --expect --reject --timeout --len --sha256 --in --as; do
  OUT=$(cd "$T/ev" && bash "$SVAR" --as t "$o" "" -c 'printf y >> evone' 2>&1); RC=$?
  ok "empty_one_${o##*-}" '((RC == 2)) && has "値が空" && [[ ! -e $T/ev/evone ]]'
done
# 値の付け忘れ: shift 2 が通らずに回り続けていた（--sha256 は unbound で終了 1）。待つ上限を付ける
for o in --expect --reject --timeout --len --sha256 --in -c; do
  OUT=$(cd "$T/ev" && timeout 10 bash "$SVAR" --as t "$o" 2>&1); RC=$?
  ok "missing_one_${o##*-}" '((RC == 2)) && has "値が要る"'
done
# 記術の @expect("")・@reject("") は、何にでも当たって何も確かめない柵の形だけが残っていた
run ev_expect --in "$T/ev" <<'E'
As t, plz.
@expect("") 一 = sh("printf z >> evdeco")
E
ok empty_pattern_expect '((RC == 2)) && has "型が空" && [[ ! -e $T/ev/evdeco ]]'
run ev_reject --in "$T/ev" <<'E'
As t, plz.
@reject("") 一 = sh("printf z >> evdeco")
E
ok empty_pattern_reject '((RC == 2)) && has "型が空" && [[ ! -e $T/ev/evdeco ]]'
# 環境変数（SVAR_AS・SVAR_IN）は今までどおり、空なら無いのと同じ（ここは変えていない）
OUT=$(cd "$T/ev" && SVAR_AS= SVAR_IN= bash "$SVAR" "$T/ev.svar" 2>&1); RC=$?
ok empty_env_unset '((RC == 0)) && [[ $(<"$T/ev/evmark") == xx ]]'
# --- 0.24.2: 記術の頭の UTF-8 BOM は一つだけ読み飛ばす。前は名乗りが読めず、Missing actor の終了 2 だった
mkdir -p "$T/bom"
printf '\xef\xbb\xbfAs t, plz.\nb = sh("printf q")\n' >"$T/bom/bom.svar"
OUT=$(bash "$SVAR" "$T/bom/bom.svar" 2>&1); RC=$?
ok bom_first '((RC == 0)) && field b "\"out\":\"q\""'
OUT=$(bash "$SVAR" - <"$T/bom/bom.svar" 2>&1); RC=$?
ok bom_stdin '((RC == 0)) && field b "\"out\":\"q\""'
printf '\xef\xbb\xbf#!/usr/bin/env svar\nAs t, plz.\nb = sh("printf q")\n' >"$T/bom/shebang.svar"
OUT=$(bash "$SVAR" "$T/bom/shebang.svar" 2>&1); RC=$?
ok bom_shebang '((RC == 0)) && has "\"shebang\":\"/usr/bin/env svar\""'
# 名乗りの無い素の bash のファイル: BOM を外したので写しで走る（元の道で走ると、bash が BOM を命令の名に読む）
printf '\xef\xbb\xbfprintf p\n' >"$T/bom/pure.sh"
OUT=$(bash "$SVAR" --as t "$T/bom/pure.sh" 2>&1); RC=$?
ok bom_pure '((RC == 0)) && has "\"out\":\"p\""'
# 読み飛ばすのは頭の一つだけ。二つ目は字のまま残るので、今までどおり名乗りが読めずに止まる
printf '\xef\xbb\xbf\xef\xbb\xbfAs t, plz.\nb = sh("printf q")\n' >"$T/bom/two.svar"
OUT=$(bash "$SVAR" "$T/bom/two.svar" 2>&1); RC=$?
ok bom_only_one '((RC == 2))'
# --- 0.24.2: sh の行の頭の $_ は、bash が始まった時の値。前は罠を置いた trap の最後の引数「EXIT」だった。呼んだ人の BASH_ENV があれば、その最後の命令が残した値（素の bash と同じ）
mkdir -p "$T/us"
cat >"$T/us/u.svar" <<'E'
As t, plz.
u = sh("printf '%s' \"$_\"")
E
OUT=$(bash "$SVAR" "$T/us/u.svar" 2>&1); RC=$?
ok underscore_start '((RC == 0)) && [[ $(line_of u) == *"\"out\":\""*"bash\""* ]]'
printf ': fromuser\n' >"$T/us/f.sh"
OUT=$(BASH_ENV="$T/us/f.sh" bash "$SVAR" "$T/us/u.svar" 2>&1); RC=$?
ok underscore_user_env '((RC == 0)) && field u "\"out\":\"fromuser\""'
# 呼んだ人の BASH_ENV が自分で置いた RETURN の罠は、svar が拾い終えた後も残す（素の bash と同じ）
printf "trap ': userret' RETURN\n" >"$T/us/r.sh"
cat >"$T/us/r.svar" <<'E'
As t, plz.
r = sh("trap -p RETURN")
E
OUT=$(BASH_ENV="$T/us/r.sh" bash "$SVAR" "$T/us/r.svar" 2>&1); RC=$?
ok underscore_user_trap '((RC == 0)) && field r "userret"'
# --- 0.24.3: 外からの報告（issue #2〜#6）。--again の write の出力の検査・Broken pipe の字と終了・照合の道具の欠けと誤り・組の確定を待つ行の再開・単独の行の @undo と @after()
mkdir -p "$T/i243"
# #2: 書き直さない write でも、@expect・@reject は今回も通す。前に通らなかったなら今回も通らず、成功の側（?.）は動かない
for chk in '@expect("^approved$")' '@reject("^draft$")'; do
  rm -rf "$T/i243/w"; mkdir -p "$T/i243/w"
  cat >"$T/i243/w.svar" <<E
As t, plz.
$chk w = write("draft") <<'EOF'
text
EOF
next = w?.say("accepted")
E
  OUT=$(bash "$SVAR" --in "$T/i243/w" "$T/i243/w.svar" 2>&1); RC=$?; W1=$(work_of)
  ok i243_write_check_first '((RC == 1)) && field w "\"state\":\"err\"" && field next "\"state\":\"skipped\""'
  OUT=$(bash "$SVAR" --in "$T/i243/w" --again "$W1" "$T/i243/w.svar" 2>&1); RC=$?
  ok i243_write_check_again '((RC == 1)) && field w "\"state\":\"err\"" && field w "\"reused\":true" && field next "\"state\":\"skipped\"" && ! field next accepted'
done
# 通る条件では書き直さず、@verify は今回も読み戻す（読み戻すたびに印のファイルへ一行足す）
rm -rf "$T/i243/v"; mkdir -p "$T/i243/v"
cat >"$T/i243/v.svar" <<'E'
As t, plz.
@expect("^draft$") @verify(sh("echo r >> vcount; grep -q text draft")) w = write("draft") <<'EOF'
text
EOF
E
OUT=$(bash "$SVAR" --in "$T/i243/v" "$T/i243/v.svar" 2>&1); RC=$?; W1=$(work_of)
ok i243_write_pass_first '((RC == 0)) && field w "\"state\":\"ok\"" && [[ $(wc -l <"$T/i243/v/vcount") -eq 1 ]]'
OUT=$(bash "$SVAR" --in "$T/i243/v" --again "$W1" "$T/i243/v.svar" 2>&1); RC=$?
ok i243_write_pass_again '((RC == 0)) && field w "\"state\":\"ok\"" && field w "\"reused\":true" && field w "\"attempts\":0" && [[ $(wc -l <"$T/i243/v/vcount") -eq 2 ]]'
# #3: Broken pipe の字が免じるのは、読み手に閉じられた書き手の終わり方（1・101・120）だけ。終了 7 は字があっても通らない
cat >"$T/i243/p.svar" <<'E'
As t, plz.
early = sh("echo EPIPE >&2; bash -c 'exit 7' | cat")
go = early?.say("accepted")
plain = sh("bash -c 'exit 7' | cat")
writer = sh("sh -c 'echo x; echo Broken pipe >&2; exit 1' | cat")
rust = sh("sh -c 'echo x; echo Broken pipe >&2; exit 101' | cat")
E
OUT=$(bash "$SVAR" "$T/i243/p.svar" 2>&1); RC=$?
ok i243_epipe_status '((RC == 1)) && field early "\"state\":\"err\"" && field go "\"state\":\"skipped\"" && field plain "\"state\":\"err\""'
ok i243_epipe_writer 'field writer "\"state\":\"ok\"" && field rust "\"state\":\"ok\""'
# #4: grep の終了 2 以上は「当たらない」ではない。確かめられなかったので ok と言わない（成功の側は動かない）
REALGREP=$(type -P grep)
mkdir -p "$T/i243/fg"
printf '%s\n' '#!/bin/bash' 'for a; do [[ $a == zz243 && $# -gt 3 ]] && exit 2; done' "exec \"$REALGREP\" \"\$@\"" >"$T/i243/fg/grep"
chmod +x "$T/i243/fg/grep"
cat >"$T/i243/g.svar" <<'E'
As t, plz.
@expect("zz243") e = say("hello")
@reject("zz243") r = say("hello")
go2 = e?.say("ran")
E
OUT=$(PATH="$T/i243/fg:$PATH" bash "$SVAR" "$T/i243/g.svar" 2>&1); RC=$?
ok i243_judge_unchecked '((RC == 3)) && field e "\"state\":\"unknown\"" && field e "確かめられなかった" && field r "\"state\":\"unknown\"" && field go2 "\"state\":\"skipped\""'
# 前の走りと同じ仕事かを cmp で比べられない時は、外へ効く行を二度走らせず、前の結果のまま unknown。読むだけの行は走り直す
mkdir -p "$T/i243/fc" "$T/i243/s2"
printf '%s\n' '#!/bin/bash' 'exit 2' >"$T/i243/fc/cmp"; chmod +x "$T/i243/fc/cmp"
cat >"$T/i243/s2.svar" <<'E'
As t, plz.
submit = sh("printf x >> count")
look = say("seen")
E
OUT=$(bash "$SVAR" --in "$T/i243/s2" "$T/i243/s2.svar" 2>&1); RC=$?; W1=$(work_of)
ok i243_cmp_first '((RC == 0)) && [[ $(wc -c <"$T/i243/s2/count") -eq 1 ]]'
OUT=$(PATH="$T/i243/fc:$PATH" bash "$SVAR" --in "$T/i243/s2" --again "$W1" "$T/i243/s2.svar" 2>&1); RC=$?
ok i243_cmp_unchecked '((RC == 3)) && [[ $(wc -c <"$T/i243/s2/count") -eq 1 ]] && field submit "\"state\":\"unknown\"" && field submit "比べられなかった" && field look "\"state\":\"ok\"" && ! field look reused'
# 道具そのものが無ければ、記術を読む前に止める（終了 2・欠けた名前を JSON に）。PATH から一つだけ外す試しは Linux だけ
# （Windows では msys の DLL ごと写さないと bash が起きない）
case ${OSTYPE:-} in
  msys*|cygwin*) ((SKIP += 2)); SKIPNOTE+=("i243_missing_grep・i243_missing_cmp（PATH から道具を一つだけ外す試しは Windows では組めない）") ;;
  *)
    mkdir -p "$T/i243/tools" "$T/i243/s3"
    for tool in bash basename cat chmod cp cut date dirname env grep head id ln mkdir mktemp mv od readlink rm sed sha256sum sort tail timeout tr uname wc cmp sleep stat touch; do
      p=$(type -P "$tool") && ln -sf "$p" "$T/i243/tools/$tool"
    done
    printf '%s\n' 'As t, plz.' '@reject("blocked") gate = say("blocked")' >"$T/i243/gate.svar"
    printf '%s\n' 'As t, plz.' 'submit = sh("printf x >> count")' >"$T/i243/send.svar"
    rm -f "$T/i243/tools/grep"
    OUT=$(PATH="$T/i243/tools" bash "$SVAR" "$T/i243/gate.svar" 2>&1); RC=$?
    ok i243_missing_grep '((RC == 2)) && has "\"missing\":[\"grep\"]" && ! has "\"name\":\"gate\""'
    ln -sf "$REALGREP" "$T/i243/tools/grep"; rm -f "$T/i243/tools/cmp"
    OUT=$(PATH="$T/i243/tools" bash "$SVAR" --in "$T/i243/s3" "$T/i243/send.svar" 2>&1); RC=$?
    ok i243_missing_cmp '((RC == 2)) && has "\"missing\":[\"cmp\"]" && [[ ! -e $T/i243/s3/count ]]' ;;
esac
# #5: 組（@tx）の行の間に組の確定を待つ行があっても、--again で待ちが輪にならない。a・b・c と a・c・b、並べる数 1 と 4
for order in abc acb; do
  for par in 1 4; do
    rm -rf "$T/i243/x"; mkdir -p "$T/i243/x"
    {
      printf '%s\n' 'As t, plz.' "@tx(G) a = write(\"artifact\") <<'EOF'" 'ready' 'EOF'
      if [[ $order == abc ]]; then
        printf '%s\n' 'b = a?.sh("cat artifact; echo b >> bcount")' '@tx(G) c = sh("echo c >> ccount")'
      else
        printf '%s\n' '@tx(G) c = sh("echo c >> ccount")' 'b = a?.sh("cat artifact; echo b >> bcount")'
      fi
    } >"$T/i243/x.svar"
    OUT=$(SVAR_PAR=$par bash "$SVAR" --in "$T/i243/x" "$T/i243/x.svar" 2>&1); RC=$?; W1=$(work_of)
    ok i243_tx_wait_first '((RC == 0)) && field b "\"out\":\"ready\""'
    OUT=$(SVAR_PAR=$par bash "$SVAR" --in "$T/i243/x" --again "$W1" "$T/i243/x.svar" 2>&1); RC=$?
    ok i243_tx_wait_again '((RC == 0)) && field a "\"attempts\":0" && field b "\"reused\":true" && field c "\"reused\":true" && [[ $(wc -l <"$T/i243/x/bcount") -eq 1 && $(wc -l <"$T/i243/x/ccount") -eq 1 ]]'
  done
done
# 組の確定を待つ行と組の行の間に、ほかの外へ効く行があっても輪にならない
rm -rf "$T/i243/y"; mkdir -p "$T/i243/y"
cat >"$T/i243/y.svar" <<'E'
As t, plz.
@tx(H) h = write("f") <<'EOF'
x
EOF
k = h?.sh("cat f")
m = sh("echo m >> mcount")
@tx(H) u = sh("echo u >> ucount")
E
OUT=$(bash "$SVAR" --in "$T/i243/y" "$T/i243/y.svar" 2>&1); RC=$?; W1=$(work_of)
ok i243_tx_wait_between_first '((RC == 0)) && field k "\"out\":\"x\""'
OUT=$(bash "$SVAR" --in "$T/i243/y" --again "$W1" "$T/i243/y.svar" 2>&1); RC=$?
ok i243_tx_wait_between_again '((RC == 0)) && field k "\"reused\":true" && field m "\"reused\":true" && field u "\"reused\":true" && [[ $(wc -l <"$T/i243/y/mcount") -eq 1 && $(wc -l <"$T/i243/y/ucount") -eq 1 ]]'
# #6: 単独の行の @undo と @after() は次の文に付く。行の番号のほかは、同じ行に書いた時と同じ計画と結果
printf '%s\n' 'As t, plz.' 'work = sh("exit 7")' '@undo back = work!.say("rolled back")' >"$T/i243/u1.svar"
printf '%s\n' 'As t, plz.' 'work = sh("exit 7")' '@undo' 'back = work!.say("rolled back")' >"$T/i243/u2.svar"
P1=$(bash "$SVAR" --plan "$T/i243/u1.svar" 2>&1 | sed 's/"line":[0-9]*//g'); OUT=$(bash "$SVAR" --plan "$T/i243/u2.svar" 2>&1); RC=$?
ok i243_undo_alone_plan '((RC == 0)) && has "\"undo\":true" && ! has "\"name\":\"bash:" && [[ $(sed "s/\"line\":[0-9]*//g" <<<"$OUT") == "$P1" ]]'
OUT=$(bash "$SVAR" "$T/i243/u2.svar" 2>&1); RC=$?
ok i243_undo_alone_run '((RC == 1)) && has "\"undone\":[\"work\"]" && ! has "\"rescued\":[\"work\"]" && ! has "\"code\":127"'
for pair in 'work = sh("true")|@after()' 'seed = sh("true")|@after(seed)'; do
  first=${pair%%|*} mark=${pair#*|}
  printf '%s\n' 'As t, plz.' "$first" "$mark next = say(\"next\")" >"$T/i243/a1.svar"
  printf '%s\n' 'As t, plz.' "$first" "$mark" 'next = say("next")' >"$T/i243/a2.svar"
  P1=$(bash "$SVAR" --plan "$T/i243/a1.svar" 2>&1 | sed 's/"line":[0-9]*//g'); OUT=$(bash "$SVAR" --plan "$T/i243/a2.svar" 2>&1); RC=$?
  ok i243_after_alone_plan '((RC == 0)) && has "\"after\":" && ! has "\"name\":\"bash:" && [[ $(sed "s/\"line\":[0-9]*//g" <<<"$OUT") == "$P1" ]]'
  OUT=$(bash "$SVAR" "$T/i243/a2.svar" 2>&1); RC=$?
  ok i243_after_alone_run '((RC == 0)) && field next "\"out\":\"next\""'
done
# 後ろに文の無い印だけの行は、今までどおり止める（終了 2・印の行を名指す）
printf '%s\n' 'As t, plz.' 'work = sh("true")' '@after()' >"$T/i243/a3.svar"
OUT=$(bash "$SVAR" "$T/i243/a3.svar" 2>&1); RC=$?
ok i243_after_alone_eof '((RC == 2)) && has "3 行目"'
printf '%s\n' 'As t, plz.' 'work = sh("exit 7")' '@undo' >"$T/i243/u3.svar"
OUT=$(bash "$SVAR" "$T/i243/u3.svar" 2>&1); RC=$?
ok i243_undo_alone_eof '((RC == 2)) && has "3 行目"'
# --- 0.24.4: 名前が - のファイル・救済へ渡す標準エラーの末尾 ---
mkdir -p "$T/i244"
printf 'the file' >"$T/i244/-"
printf '%s\n' 'As t, plz.' 'a = read("-")' >"$T/i244/dash.svar"
OUT=$(printf 'the stdin' | bash "$SVAR" --in "$T/i244" "$T/i244/dash.svar" 2>&1); RC=$?
ok i244_read_dash '((RC == 0)) && field a "\"out\":\"the file\""'
cat >"$T/i244/tail.svar" <<'E'
As t, plz.
none = sh("printf x >&2; exit 1")
two = sh("printf 'y\n\n' >&2; exit 1")
n0 = none !| sh("wc -c | tr -d ' '")
n2 = two !| sh("wc -c | tr -d ' '")
E
OUT=$(bash "$SVAR" "$T/i244/tail.svar" 2>&1); RC=$?
ok i244_rescue_no_newline '((RC == 0)) && field n0 "\"out\":\"1\""'
ok i244_rescue_two_newlines '((RC == 0)) && field n2 "\"out\":\"3\""'
# 道を行の名前に替える時も、末尾は書いたまま（bash の構文エラーの知らせに台本の道が載る）
printf '%s\n' 'As t, plz.' 'bad = sh("nosuchcommand244")' 'seen = bad !| sh("cat")' >"$T/i244/name.svar"
OUT=$(bash "$SVAR" "$T/i244/name.svar" 2>&1); RC=$?
ok i244_err_names_line '((RC == 0)) && field seen "svar:bad: line 1: nosuchcommand244"'
# --- 0.24.5: = のすぐ後に書いた印（名 = @strict sh(…)）は、文の頭に書いた印と同じ ---
# 前は文と認めずに素の bash の行になり、「名: command not found」の 127 になって、ほかの行はそのまま走った
mkdir -p "$T/i245"
head_and_after() { # head_and_after 名 頭に書いた文 = の後に書いた文 — 計画が一字も違わない
  printf '%s\n' 'As t, plz.' 'seed = sh("true")' "$2" >"$T/i245/h.svar"
  printf '%s\n' 'As t, plz.' 'seed = sh("true")' "$3" >"$T/i245/a.svar"
  P1=$(bash "$SVAR" --plan "$T/i245/h.svar" 2>&1); OUT=$(bash "$SVAR" --plan "$T/i245/a.svar" 2>&1); RC=$?
  ok "i245_plan_$1" '((RC == 0)) && [[ $OUT == "$P1" ]] && ! has "\"name\":\"bash:"'
}
head_and_after call '@strict a = sh("echo hi")' 'a = @strict sh("echo hi")'
head_and_after recv '@timeout(5) a = seed ?. sh("echo hi")' 'a = @timeout(5) seed ?. sh("echo hi")'
head_and_after pipe '@strict a = seed | sh("cat")' 'a = @strict seed | sh("cat")'
head_and_after two '@strict @after(seed) a = sh("echo hi")' 'a = @strict @after(seed) sh("echo hi")'
head_and_after both '@strict @expect("hi") a = sh("echo hi")' '@strict a = @expect("hi") sh("echo hi")'
printf '%s\n' 'As t, plz.' "a = @strict sh <<'END'" 'false | true' 'echo "after"' 'END' >"$T/i245/block.svar"
OUT=$(bash "$SVAR" "$T/i245/block.svar" 2>&1); RC=$?
ok i245_block_strict '((RC == 1)) && field a "\"state\":\"err\"" && ! has "\"name\":\"bash:"'
# 書き間違えた印は、ほかの行を一つも走らせずに断る
printf '%s\n' 'As t, plz.' 'ran = sh("echo RAN245")' 'a = @strcit sh("echo hi")' >"$T/i245/typo.svar"
OUT=$(bash "$SVAR" "$T/i245/typo.svar" 2>&1); RC=$?
ok i245_typo '((RC == 2)) && has "知らない印「@strcit」" && ! has RAN245'
# 文の終わりに書いた印は、置く所を言って断る
printf '%s\n' 'As t, plz.' 'ran = sh("echo RAN245")' 'a = sh("echo hi") @strict' >"$T/i245/tail.svar"
OUT=$(bash "$SVAR" "$T/i245/tail.svar" 2>&1); RC=$?
ok i245_tail '((RC == 2)) && has "印は文の頭か = のすぐ後に書く" && ! has RAN245'
printf '%s\n' 'As t, plz.' "a = sh <<'END' @strict" 'echo hi' 'END' >"$T/i245/tail2.svar"
OUT=$(bash "$SVAR" "$T/i245/tail2.svar" 2>&1); RC=$?
ok i245_tail_block '((RC == 2)) && has "印は文の頭か = のすぐ後に書く"'
# = の後が @ でも、印の形でなければ素の bash のまま（bash の関数 a を呼ぶ）
printf '%s\n' 'As t, plz.' 'a() { printf "<%s>" "$@"; }; a = @notice x' >"$T/i245/fn.svar"
printf '%s\n' 'As t, plz.' 'a() { printf "<%s>" "$@"; }' 'a = @notice x' >"$T/i245/fn2.svar"
for f in fn fn2; do OUT=$(bash "$SVAR" "$T/i245/$f.svar" 2>&1); RC=$?; ok "i245_bash_$f" '((RC == 0)) && has "<=><@notice><x>"'; done
# --- 0.24.6: イシュー #7・#8・#9（2026-12-31・別の Claude が作者の頼みで動かして見つけた三件） ---
mkdir -p "$T/i246/script" "$T/i246/sb" "$T/i246/w"
printf 'echo "12 tests, 1 failed"\nexit 1\n' >"$T/i246/check.sh"; cp "$T/i246/check.sh" "$T/i246/run_unit.sh"
printf 'echo "12 tests, 0 failed"\n' >"$T/i246/good.sh"; cp "$T/i246/good.sh" "$T/i246/run_integration.sh"
printf '#!/bin/sh\necho "12 tests, 1 failed"\nexit 1\n' >"$T/i246/script/test"; printf '#!/bin/sh\nexit 1\n' >"$T/i246/sb/sudo"
chmod +x "$T/i246/script/test" "$T/i246/sb/sudo"; printf 'all good\n' >"$T/i246/app.log"
# #7: 途中の | の左も見る。後ろに命令があっても、for や if の中でも、通らなかった検査は ok にならず ?. は走らない
run i246_mid --in "$T/i246" <<'E'
As t, plz.
b1 = sh("bash check.sh | tail -n 1; echo done")
b2 = sh("bash check.sh | tail -n 1 && echo done")
b3 = sh("bash check.sh | tail -n 1\necho done")
b4 = sh("bash check.sh | sed s/x/y/; echo done")
b5 = sh("for t in unit integration; do bash run_$t.sh | tail -n 1; done")
b6 = sh("if bash check.sh | tail -1; then echo yes; fi")
b7 = sh("case a in a) bash check.sh 2>/dev/null | tail -1;; esac; true")
b8 = sh("bash check.sh 2>&1 | tail -1; bash good.sh | tail -1")
ship = b1?.sh("echo shipped > release.txt")
E
for k in b1 b2 b3 b4 b5 b6 b7 b8; do ok "i246_mid_$k" 'field "$k" "\"state\":\"err\"" && field "$k" "| の左の bash（終了 1）が通らなかった"'; done
ok i246_mid_ship '((RC == 1)) && field ship "\"state\":\"skipped\"" && [[ ! -e $T/i246/release.txt ]]'
# 通った検査・grep の 0 件・読むのをやめた左は ok のまま。どの左も見たので、形の警告も出さない
run i246_good --in "$T/i246" <<'E'
As t, plz.
g1 = sh("bash good.sh | tail -n 1; echo done")
g2 = sh("grep -c zzz app.log | tail -1; grep good app.log | head -1; grep zzz app.log | wc -l")
g3 = sh("seq 1 100000 | head -1; echo ok")
g4 = sh("grep zzz app.log | wc -l; grep yyy app.log | wc -l; true")
g5 = sh <<'SH'
cat <<EOF 2>/dev/null | grep nothing | sort
a | b
EOF
grep zzz app.log >&2 | cat
echo done
SH
E
ok i246_good '((RC == 0)) && has "できたと言える: g1、g2、g3、g4、g5" && ! has "| の左が"'
# 名を読めない左は、途中でも当て推量しない。{ } が並びの一つなら罠の控えがずれるので、控えた字を名に使わない
run i246_dark --in "$T/i246" <<'E'
As t, plz.
u1 = sh("x=false; $x | tail -1; echo done")
u2 = sh("{ false; } | cat; echo done")
u3 = sh("true | cat; { false; } | cat; echo a; echo b")
E
ok i246_dark '((RC == 3)) && field u1 "\"state\":\"unknown\"" && field u2 "\"state\":\"unknown\"" && field u3 "\"state\":\"unknown\"" && has "u3（左が終了 1）"'
# 罠から見えない | （関数・( )・$( )・裏・パイプの中の while）と、自分で PIPESTATUS を読む台本は、形で名指す
run i246_hidden --in "$T/i246" <<'E'
As t, plz.
n1 = sh("f() { echo a | cat; }; f; echo done")
n2 = sh("(echo a | cat); echo done")
n3 = sh("y=$(echo a | cat); echo done")
n4 = sh("echo a | cat & wait; echo done")
n5 = sh("echo a | while read -r l; do echo $l | cat; done; echo done")
n6 = sh("bash check.sh | tail -1; echo ${PIPESTATUS[0]}")
E
ok i246_hidden '((RC == 0)) && has "でもよい）: n1、n2、n3、n4、n5、n6"'
# 見張りの罠は、台本から見える値を変えない
run i246_quiet --in "$T/i246" <<'E'
As t, plz.
o1 = sh("echo a b; echo \"[$_]\"; false; echo \"$?\"; [[ abc =~ b ]]; true | true; echo \"${BASH_REMATCH[0]}\"")
o2 = sh("set -eu; true | cat; false || true; echo alive")
o3 = sh("set -x; true | cat")
E
ok i246_quiet '((RC == 0)) && field o1 "\"out\":\"a b\\n[b]\\n1\\nb\"" && field o2 "\"out\":\"alive\"" && ! has "__svar_pd"'
# #8: 道つきの名は自分の台本。sudo の終了 1 は、後ろの命令の答えと読まない
run i246_name --in "$T/i246" <<'E'
As t, plz.
p1 = sh("script/test | tail -n 1")
p2 = sh("/usr/bin/grep zzz app.log | tail -n 1")
p3 = sh("PATH=$PWD/sb:$PATH; sudo -u nouser grep -c ERROR app.log | tail -n 1")
p4 = sh("PATH=$PWD/sb:$PATH; sudo -n grep -c ERROR app.log | tail -n 1")
E
ok i246_name_path 'field p1 "\"state\":\"err\"" && field p1 "script/test（終了 1）が通らなかった" && field p2 "\"state\":\"ok\""'
ok i246_name_sudo 'field p3 "\"state\":\"unknown\"" && field p4 "\"state\":\"unknown\""'
# #9: --fix は | と |* にも ?| と ?|* を勧める。読むだけの受け手には勧めない
cat >"$T/i246/fix.svar" <<'E'
As t, plz.
gen = sh("echo a; exit 1")
conf = gen | write("app.conf")
each = gen |* sh("echo $SVAR_ITEM")
kids = gen | svar()
seen = read("app.log")
page = seen | sh("cat")
E
OUT=$(bash "$SVAR" --fix "$T/i246/fix.svar" 2>&1); RC=$?
ok i246_fix 'has "conf = gen ?| write(" && has "each = gen ?|* sh(" && has "kids = gen ?| svar()" && has "page = seen | sh(" && ! has "page = seen ?|"'
bash "$SVAR" --fix "$T/i246/fix.svar" 2>/dev/null | head -1 | sed 's/.*"source":"//; s/"}}$//; s/\\n/\n/g; s/\\"/"/g' >"$T/i246/w/fixed.svar"
printf 'port = 8080\n' >"$T/i246/w/app.conf"; cp "$T/i246/app.log" "$T/i246/w/"
OUT=$(bash "$SVAR" --in "$T/i246/w" "$T/i246/w/fixed.svar" 2>&1); RC=$?
ok i246_fix_kept '((RC == 1)) && field conf "\"state\":\"skipped\"" && [[ $(<"$T/i246/w/app.conf") == "port = 8080" ]]'
printf '\n%s 通過 / %s 通らなかった / %s 飛ばした（%s・%s）\n' "$PASS" "$FAIL" "$SKIP" "$(bash --version | head -1)" "$SVAR"
((${#PARENTS[@]})) && printf '本物の境目の親: %s\n' "$(IFS=/; echo "${PARENTS[*]}")"
((${#SKIPNOTE[@]})) && printf '飛ばした訳: %s\n' "$(IFS=/; echo "${SKIPNOTE[*]}")"
((FAIL == 0)) || { printf '落ちた: %s\n' "${FAILED[*]}"; exit 1; }
