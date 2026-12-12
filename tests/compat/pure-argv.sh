printf 'count=%d\n' "$#"
for value in "$@"; do
  printf '<%s>\n' "$value"
done
if (( $# )); then shift; fi
printf 'remaining=%d\n' "$#"
