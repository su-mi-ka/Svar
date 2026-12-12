# Sourced by tests/compat.sh. All paths the programs modify are in the test directory.
export SVAR_COMPAT_CASE="$tmp/mixed"
mkdir -p "$SVAR_COMPAT_CASE/subdir"

# A block must wait for *all* earlier named statements, even unrelated ones.
# No data references connect the named writers to the surrounding blocks.
cat >"$tmp/barriers.svar" <<'SVAR'
As t, plz.
sleep 0.15
printf ready > "$SVAR_COMPAT_CASE/ready"
printf first
slow = sh("test -f \"$SVAR_COMPAT_CASE/ready\" && sleep 0.15 && printf slow > \"$SVAR_COMPAT_CASE/slow\"")
fast = sh("test -f \"$SVAR_COMPAT_CASE/ready\" && printf fast > \"$SVAR_COMPAT_CASE/fast\"")
cat "$SVAR_COMPAT_CASE/slow" "$SVAR_COMPAT_CASE/fast" || exit 1
SVAR
invoke "$tmp/barriers.svar"
check barriers-status test "$RC" -eq 0
check barriers-names voices bash:2 slow fast bash:7
check barriers-before voice bash:2 first '' 0
check barriers-after voice bash:7 slowfast '' 0

# A here-document and an open quote each consume full lines that resemble svar.
# Source references work inside a named statement. Raw Bash leaves them literal.
cat >"$tmp/boundaries.svar" <<'SVAR'
As t, plz.
cat <<'TEXT'
x = sh("fake")
@expect("fake")
TEXT
printf '%s' 'quoted
y = sh("fake")'
名 = sh("printf '%s' real")
copy = say("{bash:2.out}")
stream = bash:2 | sh("cat")
printf '%s\n' '{名.out}' "$LINENO"
SVAR
invoke "$tmp/boundaries.svar"
boundary_text=$'x = sh("fake")\n@expect("fake")\nquoted\ny = sh("fake")'
check boundaries-status test "$RC" -eq 0
check boundaries-names voices bash:2 名 copy stream bash:11
check boundaries-raw voice bash:2 "$boundary_text" '' 0
check boundaries-closed voice 名 real '' 0
check boundaries-interpolation voice copy "$boundary_text" '' 0
check boundaries-pipe voice stream "$boundary_text" '' 0
check boundaries-lineno voice bash:11 $'{名.out}\n11' '' 0

# Test every receiver operator at a raw block boundary. The item environment
# distinguishes |* from | even when the producer writes only one item.
cat >"$tmp/operators.svar" <<'SVAR'
As t, plz.
printf 'one\n'
dot = bash:2.sh("printf 'dot-{_.out}'")
maybe = bash:2?.sh("printf 'maybe-{_.out}'")
pipe = bash:2 | sh("cat")
guard = bash:2 ?| sh("cat")
each = bash:2 |* sh("printf '%s/' \"$SVAR_ITEM\"; cat")
guardEach = bash:2 ?|* sh("printf '%s/' \"$SVAR_ITEM\"; cat")
block = bash:2 | sh <<END
cat
END
  @expect("^tagged$") tagged = sh("printf tagged")
SVAR
invoke "$tmp/operators.svar"
check operators-status test "$RC" -eq 0
check operators-names voices bash:2 dot maybe pipe guard each guardEach block tagged
check operators-dot voice dot dot-one '' 0
check operators-guarded-dot voice maybe maybe-one '' 0
check operators-pipe voice pipe one '' 0
check operators-guarded-pipe voice guard one '' 0
check operators-each voice each one/one '' 0
check operators-guarded-each voice guardEach one/one '' 0
check operators-receiver-heredoc voice block one '' 0
check operators-annotation voice tagged tagged '' 0

# Variable and directory changes persist within a block and end at its boundary.
# Supplying input to the caller makes an accidental inherited stdin observable.
cat >"$tmp/process.svar" <<'SVAR'
As t, plz.
printf '%s' "$PWD" > "$SVAR_COMPAT_CASE/start-dir"
local_in_block=luna
cd "$SVAR_COMPAT_CASE/subdir" || exit 1
[[ $PWD == "$SVAR_COMPAT_CASE/subdir" ]] && printf '%s' "$local_in_block"
middle = say("boundary")
[[ $PWD == "$(cat "$SVAR_COMPAT_CASE/start-dir")" ]] || exit 12
[[ ! -v local_in_block ]] || exit 13
if IFS= read -r data; then printf 'inherited <%s>' "$data"; exit 14; fi
printf fresh
SVAR
invoke "$tmp/process.svar" <<< 'caller-input'
check process-status test "$RC" -eq 0
check process-same-block voice bash:2 luna '' 0
check process-fresh-block voice bash:7 fresh '' 0

# A file-looking word, a word with spaces, an empty argument and an option-like
# word following the script are all positional arguments, in the original order.
cat >"$tmp/argv.svar" <<'SVAR'
As t, plz.
printf '%s\n' "$#" "$@"
arg = sh("printf '%s\\n' \"$#\" \"$@\"")
shift
printf '%s\n' "$#" "$@"
SVAR
invoke --as t "$tmp/argv.svar" b.sh '二 words' '' --plan
argv_all=$'4\nb.sh\n二 words\n\n--plan'
check argv-status test "$RC" -eq 0
check argv-raw voice bash:2 "$argv_all" '' 0
check argv-sh voice arg "$argv_all" '' 0
check argv-shift voice bash:4 $'3\n二 words\n\n--plan' '' 0

# Other language calls have their own argv. Exercise installed interpreters
# individually so the suite also runs on machines without Python or Node.
check_foreign_argv() {
  local kind=$1 body=$2
  printf "As t, plz.\nforeign = %s <<'BODY'\n%s\nBODY\n" "$kind" "$body" >"$tmp/foreign.svar"
  invoke --as t "$tmp/foreign.svar" should-not-leak
  check "argv-$kind-status" test "$RC" -eq 0
  check "argv-$kind-count" voice foreign "${3:-0}" '' 0
}
if [[ ${OSTYPE-} == linux* ]] || command -v wsl.exe >/dev/null; then
  # wsl is the same shell on the Linux side: like sh, it receives the script's arguments.
  check_foreign_argv wsl 'printf "%s" "$#"' 1
fi
if command -v python3 >/dev/null; then
  check_foreign_argv py 'import sys; print(len(sys.argv[1:]))'
fi
if command -v node >/dev/null; then
  check_foreign_argv node 'console.log(process.argv.slice(2).length)'
fi

# Identical lexical prefixes ending in a here-document have two readings.
# Only a known svar call is a named statement. An ordinary Bash function can
# genuinely accept '=' and an arbitrary word as arguments while reading stdin.
cat >"$tmp/heredoc-dispatch.svar" <<'SVAR'
As t, plz.
sink() { printf '<%s>' "$@"; cat; }
sink = other <<'END'
raw
END
named = sh <<END
printf named
END
SVAR
invoke "$tmp/heredoc-dispatch.svar"
check heredoc-dispatch-status test "$RC" -eq 0
check heredoc-dispatch-bash voice bash:2 '<=><other>raw' '' 0
check heredoc-dispatch-svar voice named named '' 0

# The first newline is escaped, so the next physical line supplies arguments
# to printf and its heredoc. An even number of slashes ends the Bash command.
cat >"$tmp/continuation.svar" <<'SVAR'
As t, plz.
function @notice { printf 'notice:%s\n' "$1"; }
printf '<%s>\n' \
marker = sh <<'END'
:
END
@notice ok
printf 'slash:%s\n' \\
real = sh("printf closed")
SVAR
invoke "$tmp/continuation.svar"
check continuation-status test "$RC" -eq 0
check continuation-names voices bash:2 real
check continuation-bash voice bash:2 $'<marker>\n<=>\n<sh>\nnotice:ok\nslash:\\' '' 0
check continuation-closed voice real closed '' 0

# With no actor line, even text that would be a valid svar statement receives
# Bash's ordinary syntax error. Observe Bash's actual diagnostic and streams.
cat >"$tmp/bare-invalid.sh" <<'BASH'
printf before
x = sh("printf reinterpreted")
printf after
BASH
bash "$tmp/bare-invalid.sh" >"$tmp/bare.out" 2>"$tmp/bare.err"
bare_code=$?
bare_err=$(<"$tmp/bare.err")
# Keep the original filename in diagnostics, as bash does.
invoke --as t "$tmp/bare-invalid.sh"
check bare-invalid-baseline test "$bare_code" -ne 0
check bare-invalid-wrapper test "$RC" -eq 1
check bare-invalid-names voices bash:1
check bare-invalid-streams voice bash:1 "$(<"$tmp/bare.out")" "$bare_err" "$bare_code"

# A comment-only run between statements and another at EOF must emit no voice.
cat >"$tmp/comments.svar" <<'SVAR'
#!/usr/bin/env bash
# description before the actor

As t, plz.
first = say("1")
# just a comment

second = say("2")
#
SVAR
invoke "$tmp/comments.svar"
check comments-status test "$RC" -eq 0
check comments-voices voices first second

cat >"$tmp/no-actor.sh" <<'BASH'
printf ran > "$SVAR_COMPAT_CASE/no-actor-ran"
BASH
SVAR_AS='' invoke "$tmp/no-actor.sh"
check missing-actor-status test "$RC" -eq 2
check missing-actor-no-side-effects test ! -e "$SVAR_COMPAT_CASE/no-actor-ran"
SVAR_AS=t invoke "$tmp/no-actor.sh"
check environment-actor-status test "$RC" -eq 0
check environment-actor-executed test -e "$SVAR_COMPAT_CASE/no-actor-ran"

cat >"$tmp/declared-actor.svar" <<'SVAR'
As t, plz.
printf ran > "$SVAR_COMPAT_CASE/declared-actor-ran"
SVAR
invoke --as other "$tmp/declared-actor.svar"
check conflicting-actor-status test "$RC" -eq 2
check conflicting-actor-no-side-effects test ! -e "$SVAR_COMPAT_CASE/declared-actor-ran"
invoke --as t --plan "$tmp/declared-actor.svar"
check plan-status test "$RC" -eq 0
check plan-no-side-effects test ! -e "$SVAR_COMPAT_CASE/declared-actor-ran"
invoke --as t "$tmp/declared-actor.svar"
check matching-actor-status test "$RC" -eq 0
check matching-actor-executed test -e "$SVAR_COMPAT_CASE/declared-actor-ran"
