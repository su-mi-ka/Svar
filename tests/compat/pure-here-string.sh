IFS=: read -r first second <<< 'one:two words'
printf '<%s> <%s>\n' "$first" "$second"
