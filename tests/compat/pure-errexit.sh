set -e
printf 'before false\n'
false
printf 'should be unreachable\n'
