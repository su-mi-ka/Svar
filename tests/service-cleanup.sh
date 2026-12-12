#!/usr/bin/env bash
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
SVAR=${SVAR:-$here/bin/svar}
[[ -s $SVAR ]] || exit 2
T=$(mktemp -d)
trap 'touch "$T/halt"' EXIT
cat >"$T/task.svar" <<'END'
As t, plz.
@serve(sh("false")) svc = sh <<'SH'
( trap '' TERM; while [[ ! -e halt ]] && ((SECONDS < 12)); do printf x >>beat; sleep 0.1; done ) &
sleep 0.3
exit 9
SH
END
timeout 20 bash "$SVAR" --in "$T" "$T/task.svar" >"$T/result" 2>&1
rc=$?
((rc == 1)) && [[ -s $T/beat ]] || exit 2
a=$(wc -c <"$T/beat"); sleep 0.7; b=$(wc -c <"$T/beat")
touch "$T/halt"
if ((rc == 1 && a > 0 && a == b)); then
 echo "service-cleanup: passed"; exit 0
fi
printf '落ちた: serve_orphan_synchronous (exit=%s before=%s after=%s)\n' "$rc" "$a" "$b"
exit 1
