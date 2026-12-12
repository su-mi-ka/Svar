#!/usr/bin/env bash
# Verify service annotations at the boundary that releases dependent steps.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
svar=${SVAR:-$root/bin/svar}
export SVAR_LANG=en
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
run_case() (
  local name=$1 marks=$2 state=$3 expected_rc=$4
  mkdir "$work/$name"
  cd "$work/$name"
  cat > task.svar <<EOF
As t, plz.
@timeout(8) @serve(read("ready")) $marks svc = sh <<'SERVICE'
echo online
echo warning >&2
touch ready
exec sleep 30
SERVICE
after = svc?.sh("touch released")
EOF
  rc=0
  bash "$svar" task.svar > events || rc=$?
  if [[ $rc != "$expected_rc" ]] || ! grep -qF "\"svc\":\"$state\"" events; then
    cat events >&2; exit 1
  fi
  if [[ $state == ok ]]; then
    [[ -e released && -e checked ]]
    grep -qF '"verified":true' events
    grep -qF '"stopped":true' events
  else
    [[ ! -e released ]]
    grep -qF '"after":"skipped"' events
    if [[ $state == unknown ]]; then grep -qF '"verified":false' events; fi
  fi
)
run_case all_pass '@expect("^online$") @reject("fatal") @verify(sh("touch checked"))' ok 0
run_case expect_fails '@expect("missing")' err 1
run_case reject_stdout '@reject("^online$")' err 1
run_case reject_stderr '@reject("^warning$")' err 1
run_case verify_fails '@verify(sh("exit 7"))' unknown 3
