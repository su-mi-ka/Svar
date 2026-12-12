set -o pipefail
printf 'before pipeline\n'
(exit 19) | cat
