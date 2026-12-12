{ printf 'one\n'; printf 'two\n' >&2; } 2>&1
printf 'three\n' >&2
