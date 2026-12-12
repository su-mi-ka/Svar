while IFS= read -r line; do
  printf '[%s]\n' "$line"
done <<'ROWS'
  leading spaces
back\slash

ROWS
