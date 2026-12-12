report() {
  local name=$1
  printf '<%s>\n' "$name"
}
name=outer
report inner
printf '%s\n' "$name"
