printf 'first=%d\n' "$LINENO"

# A comment consumes a source line.
where() {
  printf 'function=%d\n' "$LINENO"
}
where
printf 'last=%d\n' "$LINENO"
