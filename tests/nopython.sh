#!/usr/bin/env bash
# python を呼べない環境で柵を回す。python3 / python / py を「呼んでも通らない物」に差し替える。
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
D=$(mktemp -d "${TMPDIR:-/tmp}/nopy.XXXXXX")
for n in python python3 py; do printf '#!/bin/sh\necho "python が呼ばれた: $0 $*" >&2\nexit 99\n' >"$D/$n"; chmod +x "$D/$n"; done
export PATH="$D:$PATH"
printf 'python3 を呼ぶと: '; python3 -c 1 2>&1; echo "（終了 $?）"
bash "$HERE/tests/test.sh" 2>&1 | grep -E "通過 /|飛ばした訳|落ちた:"
