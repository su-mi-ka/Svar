items=('first item' '' 'last')
items+=('extra *')
printf 'n=%d\n' "${#items[@]}"
printf '<%s>\n' "${items[@]}"
