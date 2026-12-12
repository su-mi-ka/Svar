declare -A table=([alpha]='A A' [beta]=B)
key=alpha
printf '%s:%s\n' "${table[$key]}" "${table[beta]}"
