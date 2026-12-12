#!/usr/bin/env bash
# Ledger #15. On MSYS bash (Git Bash 5.3.15, MSYS2 5.3.20) a compound array assignment made through a
# declaration builtin (local, declare, readonly) silently drops CR characters inside the elements.
# A plain assignment keeps them. Linux bash keeps them everywhere.
#   bash repro/cr_in_array_decl.sh
show() { printf '%-26s' "$1"; printf '%s' "$2" | od -An -c | tr -s ' '; }
f() {
  local a=("$@");          show 'local a=("$@")' "${a[0]}"
  local -a b=("$1");       show 'local -a b=("$1")' "${b[0]}"
  declare -a c=("$1");     show 'declare -a c=("$1")' "${c[0]}"
  local -A h=([k]="$1");   show 'local -A h=([k]="$1")' "${h[k]}"
  local d; d=("$@");       show 'local d; d=("$@")' "${d[0]}"
  local e=(); e+=("$1");   show 'local e=(); e+=("$1")' "${e[0]}"
  local s="$1";            show 'local s="$1"  (scalar)' "$s"
}
echo "bash $BASH_VERSION ($OSTYPE)"
v=$'a\r\nb' w=$'a\rb'
echo '--- the element is: a CR LF b'; f "$v"
echo '--- the element is: a CR b';    f "$w"
readonly -a r=("$v"); show 'readonly -a r=("$v")' "${r[0]}"
