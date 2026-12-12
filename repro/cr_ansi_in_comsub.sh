#!/usr/bin/env bash
# Ledger #16. On MSYS bash (Git Bash 5.3.15, MSYS2 5.3.20) a CR written as $'\r' inside $( ... ) is
# silently dropped. The same text inside backticks, or in a variable made outside, keeps it. Linux keeps it.
#   bash repro/cr_ansi_in_comsub.sh
echo "bash $BASH_VERSION ($OSTYPE)"
x=$(printf '%s' $'a\r\nb' | od -An -c | tr -s ' ');  echo "e1 \$'a\\r\\nb' inside \$( )     :$x"
z=$(printf '%s' $'a\rb' | od -An -c | tr -s ' ');    echo "e2 \$'a\\rb'   inside \$( )     :$z"
w=`printf '%s' $'a\r\nb' | od -An -c | tr -s ' '`;   echo "e3 \$'a\\r\\nb' inside backticks :$w"
v=$'a\r\nb'; y=$(printf '%s' "$v" | od -An -c | tr -s ' '); echo "e4 variable made outside     :$y"
c=$(printf '%s' "a$(printf '\r')b" | od -An -c | tr -s ' '); echo "e5 CR made by printf         :$c"
