# Additional release regressions. Sourced by test.sh after its helper definitions.
OUT=$(bash "$SVAR" --as t <(printf 'printf real-output') 2>&1); RC=$?
ok pure_one_shot '((RC == 0)) && field bash:1 "\"out\":\"real-output\""'
mkdir -p "$T/one" "$T/two"
printf ONE >"$T/one/resource"; printf TWO >"$T/two/resource"
printf '%s\n' 'cat "$(dirname -- "$0")/resource"' >"$T/one/run.sh"
cp "$T/one/run.sh" "$T/two/run.sh"
OUT=$(bash "$SVAR" --as t "$T/one/run.sh"); RC=$?
prev=${OUT##*'"work":"'}; prev=${prev%%'"'*}
OUT=$(bash "$SVAR" --again "$prev" --as t "$T/two/run.sh"); RC=$?
ok pure_again_different_path '((RC == 0)) && field bash:1 "\"out\":\"TWO\"" && ! has "\"reused\":true"'
printf '%s\n' '# A' 'head -n 1 "$0"' >"$T/self.sh"
OUT=$(bash "$SVAR" --as t "$T/self.sh"); prev=${OUT##*'"work":"'}; prev=${prev%%'"'*}
printf '%s\n' '# B' 'head -n 1 "$0"' >"$T/self.sh"
OUT=$(bash "$SVAR" --again "$prev" --as t "$T/self.sh"); RC=$?
ok pure_again_self_bytes '((RC == 0)) && has "\"out\":\"# B\""'
mkdir -p "$T/late-read" "$T/late-term"
if mkfifo "$T/late-read/fifo" 2>/dev/null; then
  # Opening the FIFO pairs the writer with the actual readiness reader. Start
  # the delay at that handshake, independent of how long the CLI takes to boot.
  timeout 30 bash -c 'exec 3>"$1" || exit 1; : >"$2"; sleep 3; printf late >&3 && : >"$3"' \
    _ "$T/late-read/fifo" "$T/late-read/connected" "$T/late-read/delivered" & writer=$!
  cat >"$T/late-read/task.svar" <<'END'
As t, plz.
@timeout(1.5) @serve(read("fifo")) svc = sh("sleep 10")
after = svc?.sh("touch ran")
END
  OUT=$(bash "$SVAR" --in "$T/late-read" "$T/late-read/task.svar" 2>&1); RC=$?
  ok serve_read_deadline '((RC == 1)) && ! test -f "$T/late-read/ran" && ! has "No such file or directory"'
  writer_rc=0; wait "$writer" || writer_rc=$?
  ok serve_read_was_bounded 'test -e "$T/late-read/connected" && ((writer_rc == 141 || writer_rc == 1)) && ! test -e "$T/late-read/delivered"'
else
  ((SKIP++)); SKIPNOTE+=("FIFO unavailable (serve_read_deadline)")
fi
cat >"$T/late-term/task.svar" <<'END'
As t, plz.
@timeout(0.3) @serve(sh("trap '' TERM; sleep 2; touch escaped")) svc = sh("sleep 10")
after = svc?.sh("touch ran")
END
OUT=$(bash "$SVAR" --in "$T/late-term" "$T/late-term/task.svar" 2>&1); RC=$?
sleep 1
ok serve_probe_killed '((RC == 1)) && ! test -e "$T/late-term/escaped" && ! test -e "$T/late-term/ran"'
