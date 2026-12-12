printf 'alpha\nbeta\n' | while IFS= read -r word; do
  printf '[%s]\n' "$word"
done
