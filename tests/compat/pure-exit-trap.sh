trap 'printf "trap rc=%d\n" "$?" >&2' EXIT
printf 'before exit\n'
exit 17
