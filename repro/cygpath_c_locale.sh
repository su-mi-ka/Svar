#!/usr/bin/env bash
# Ledger #18. cygpath under LC_ALL=C silently drops non-ASCII characters from the path it prints
# (MSYS2 / Git Bash). The exit status is 0.
#   bash repro/cygpath_c_locale.sh
d=$(mktemp -d)/'sp ace 日本'; mkdir -p "$d"
printf 'LC_ALL=C       : '; LC_ALL=C cygpath -m "$d"; echo "  (exit $?)"
printf 'LC_ALL=C.UTF-8 : '; LC_ALL=C.UTF-8 cygpath -m "$d"; echo "  (exit $?)"
