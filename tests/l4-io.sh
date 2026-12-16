#!/usr/bin/env bash
# Usage: SVAR=/path/to/bin/svar bash tests/l4-io.sh [cwd|write|paths]
set -u
here=$(cd -- "$(dirname -- "$0")/.." && pwd -P) || exit 2
svar=${SVAR:-$here/bin/svar}
[[ $svar = /* || $svar =~ ^[A-Za-z]:/ ]] || svar=$PWD/$svar
[[ -r $svar ]] || { echo "Cannot read $svar" >&2; exit 2; }
group=${1:-all}
case $group in all|cwd|write|paths) ;; *) exit 2 ;; esac
t=$(mktemp -d) || exit 2
t=$(cd -- "$t" && pwd -P) || exit 2
trap 'rm -rf -- "$t"' EXIT
cd -- "$t" || exit 2
mkdir -p base/sub env scratch
export TMPDIR=$t/scratch
unset SVAR_IN SVAR_AS; export SVAR_LANG=ja
pass=0 fail=0 skip=0 rc=0
run() {
  bash "$svar" "$@" >"$t/events" 2>"$t/diagnostics"
  rc=$?
}
check() {
  local label=$1
  shift
  if "$@"; then
    ((++pass))
  else
    ((++fail))
    printf 'FAIL %s (svar exit %s)\n' "$label" "$rc" >&2
    head -c 1600 "$t/events" >&2
    head -c 200 "$t/diagnostics" >&2
  fi
}
field() {
  local line
  while IFS= read -r line; do
    [[ $line == *"\"name\":\"$1\""* && $line == *"$2"* ]] && return 0
  done <"$t/events"
  return 1
}
summary() {
  local line
  while IFS= read -r line; do
    [[ $line == *'"summary":{'* && $line == *"$1"* ]] && return 0
  done <"$t/events"
  return 1
}
reported_126() {
  ((rc == 126)) || { ((rc == 1)) && field "$1" '"code":126,'; }
}
meta() {
  local bytes hash
  bytes=$(wc -c <"$2") || return 1
  hash=$(sha256sum <"$2") || return 1
  field "$1" '"verified":true' &&
    field "$1" "\"wrote\":{\"bytes\":$((bytes)),\"sha256\":\"${hash%% *}\"}"
}
skip_case() { printf 'SKIP %s\n' "$1"; ((++skip)); }

if [[ $group == all || $group == cwd ]]; then
  printf 'base marker' >base/marker
  printf 'env marker' >env/marker
  printf 'sub marker' >base/sub/marker
  cat >where.svar <<'SVAR'
As t, plz.
here = sh("cat marker")
@in("sub") child = read("marker")
SVAR
  SVAR_IN=$t/env run --in base where.svar
  check cwd-cli-over-env test "$rc" -eq 0
  check cwd-base field here '"out":"base marker"'
  check cwd-summary summary "\"cwd\":\"$t/base\""
  check cwd-line field here "\"cwd\":\"$t/base\""
  check cwd-relative field child '"out":"sub marker"'
  check cwd-child-line field child "\"cwd\":\"$t/base/sub\""
  printf 'As t, plz.\nvalue = read("marker")\n' >env.svar
  SVAR_IN=env run env.svar
  check cwd-env-result field value '"out":"env marker"'
  check cwd-env-summary summary "\"cwd\":\"$t/env\""
  SVAR_IN=env run --as t -c 'cat marker'
  check cwd-env-inline field 命令 '"out":"env marker"'
  run --as t --in base -c 'cat marker'
  check cwd-cli-inline field 命令 '"out":"base marker"'
  export SVAR_IO_MARKER=$t/executed
  cat >bad.svar <<'SVAR'
As t, plz.
@in("missing") bad = sh("touch \"$SVAR_IO_MARKER\"")
SVAR
  run --in base bad.svar
  check cwd-missing-local reported_126 bad
  check cwd-missing-local-effects test ! -e "$t/executed"
  # The absolute marker catches execution in any fallback directory.
  printf 'As t, plz.\nbad = sh("touch \\"$SVAR_IO_MARKER\\"")\n' >bad.svar
  run --in missing bad.svar
  # A missing global directory is refused before any line starts (input failure, exit 2).
  check cwd-missing-global test "$rc" -eq 2
  check cwd-missing-global-effects test ! -e "$t/executed"
fi

if [[ $group == all || $group == write ]]; then
  printf 'old' >base/literal
  chmod 751 base/literal
  mode=$(stat -c %a base/literal)
  cat >write.svar <<'SVAR'
As t, plz.
value = say("moon")
literal = write("literal") <<'END'
  literal {value.out} \ $
END
expanded = write("dir/expanded") <<END
{value.out}

end
END
empty = write("dir/empty") <<'END'
END
bytes = sh <<'END'
printf '\000x\377\r\nlast'
END
copied = bytes | write("bytes")
SVAR
  printf '  literal {value.out} \\ $\n' >literal.want
  printf 'moon\n\nend\n' >expanded.want
  printf '\000x\377\r\nlast' >bytes.want
  : >empty.want
  run --in base write.svar
  check write-exit test "$rc" -eq 0
  # A literal 0xff cannot occur in any UTF-8 JSON text, regardless of how
  # the implementation chooses to display a binary producer's stdout.
  valid_binary_display() { ! LC_ALL=C grep -aFq -- $'\xff' "$t/events"; }
  check write-binary-json valid_binary_display
  check write-literal cmp -s literal.want base/literal
  check write-expanded cmp -s expanded.want base/dir/expanded
  check write-empty cmp -s empty.want base/dir/empty
  check write-binary-pipe cmp -s bytes.want base/bytes
  check write-mode test "$(stat -c %a base/literal)" = "$mode"
  for f in literal expanded empty; do
    check "write-metadata-$f" meta "$f" "$f.want"
  done
  check write-metadata-binary meta copied bytes.want
  check write-path-in-out field copied '"out":"bytes"'
  cat >bad-write.svar <<'SVAR'
As t, plz.
bad = write("bad-destination") <<END
body
END
SVAR
  mkdir base/bad-destination
  run --in base bad-write.svar
  check write-directory-err field bad '"state":"err"'
  check write-directory-untouched test -d base/bad-destination
  rmdir base/bad-destination
  if [[ ${OSTYPE:-} == linux* ]] && mkfifo base/bad-destination; then
    run --in base bad-write.svar
    check write-fifo-err field bad '"state":"err"'
    check write-fifo-untouched test -p base/bad-destination
    rm -- base/bad-destination
    # On resume a FIFO can supply the same bytes as the old regular file.
    # Limit both peers so the test also terminates if svar rejects it unopened.
    run --in base bad-write.svar
    previous=$(sed -n 's/.*"work":"\([^"]*\)".*/\1/p' "$t/events")
    check write-resume-setup test -d "$previous"
    rm -- base/bad-destination
    mkfifo base/bad-destination || exit 2
    timeout 4 bash -c 'printf "body\n" > "$1"' _ "$t/base/bad-destination" &
    feeder=$!
    timeout -k 1 6 bash "$svar" --in base --again "$previous" bad-write.svar >"$t/events" 2>"$t/diagnostics"
    rc=$?
    wait "$feeder" || :
    check write-resume-fifo-err field bad '"state":"err"'
    check write-resume-fifo-untouched test -p base/bad-destination
    rm -- base/bad-destination
  else
    skip_case 'FIFO unavailable'
  fi
  if [[ ${OSTYPE:-} == linux* ]] && ln -s missing-file base/bad-destination; then
    run --in base bad-write.svar
    # Like a Bash redirection, write follows a link: the link stays and its target receives the bytes.
    check write-dangling-link-follows field bad '"verified":true'
    check write-dangling-link-kept test -L base/bad-destination
    check write-dangling-link-target test -f base/missing-file
  else
    skip_case 'POSIX symlink unavailable'
  fi
fi

if [[ $group == all || $group == paths ]]; then
  cat >trim.svar <<'SVAR'
As t, plz.
source = sh <<'END'
printf 'first\rsecond\r\n\r\n'
END
text = say("<{source.out}>")
SVAR
  run trim.svar
  check out-trailing-exit test "$rc" -eq 0
  check out-trailing-voice field source '"out":"first\rsecond"'
  check out-trailing-interpolation field text '"out":"<first\rsecond>"'
  # The displayed string is clipped. Every interpreter must open the same full
  # bytes, including the NUL and final CR/LF, independently of display limits.
  printf '12345678901234567890\000tail\r\n' >payload.want
  can_run() {
    case $1 in
      sh) return 0 ;;
      wsl) [[ ${OSTYPE:-} == linux* ]] || command -v wsl.exe >/dev/null ;;
      py) [[ -n ${SVAR_PYTHON:-} ]] || command -v python3 >/dev/null || command -v python >/dev/null ;;
      node) [[ -n ${SVAR_NODE:-} ]] || command -v node >/dev/null ;;
    esac
  }
  for kind in sh wsl py node; do
    if ! can_run "$kind"; then skip_case "$kind unavailable"; continue; fi
    case $kind in
      sh|wsl) reader='cat "{source.path}" > opened';;
      py) reader="from pathlib import Path; Path('opened').write_bytes(Path(r'{source.path}').read_bytes())";;
      node) reader="const fs = require('fs'); fs.copyFileSync('{source.path}', 'opened')";;
    esac
    cat >path.svar <<'SVAR'
As t, plz.
source = sh <<'END'
printf '12345678901234567890\000tail\r\n'
END
SVAR
    # Unquoted delimiter enables svar interpolation.
    printf 'opened = %s <<END\n%s\nEND\n' "$kind" "$reader" >>path.svar
    rm -f -- opened
    SVAR_MAX=14 run path.svar
    check "path-$kind-exit" test "$rc" -eq 0
    check "path-$kind-full-bytes" cmp -s payload.want opened
    if [[ $kind == wsl ]]; then
      mkdir -p "$t/scratch space"
      rm -f -- opened
      TMPDIR="$t/scratch space" run path.svar
      check path-wsl-spaced-temp test "$rc" -eq 0
      check path-wsl-spaced-full-bytes cmp -s payload.want opened
    fi
  done
fi
printf 'l4-io: %d passed, %d did not pass, %d skipped\n' "$pass" "$fail" "$skip"
((fail == 0))
