#!/usr/bin/env bash
set -eu
export PATH="/usr/bin:$PATH"
mapfile -d '' -t args < "$1"
rm -- "$1"
exec /usr/bin/bash "${0%/*}/svar" "${args[@]}"
