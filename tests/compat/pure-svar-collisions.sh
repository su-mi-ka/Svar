function @notice { printf 'notice:%s\n' "$1"; }
@notice ok
marker() { printf 'arg:%s\n' "$@"; cat; }
marker = sh <<EOF
heredoc from bash
EOF
printf '%s\n' '
x = sh("printf literal")
'
