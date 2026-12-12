mapfile -t rows < <(printf '%s\n' 'row one' 'row two')
printf '<%s>\n' "${rows[@]}"
