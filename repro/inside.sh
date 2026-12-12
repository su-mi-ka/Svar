#!/usr/bin/env bash
# bash の中から起こす時（MSYS→MSYS／MSYS→Windows の exe）、引数は崩れないか
long="$(printf ' %.0s' 1)$(printf 'x%.0s' $(seq 11999))"
py=${PYTHON:-python}
check() { # $1=名前 $2=引数
  local a="$2" m n
  m=$(printf %s "$a" | wc -c)
  n=$(printf %s "$a" | /usr/bin/printf.exe %s "$(cat)" | wc -c)  # 引数としてではない比較用
  local msys; msys=$(/usr/bin/printf.exe %s "$a" | wc -c)
  local nat; nat=$("$py" -I -c 'import sys;sys.stdout.buffer.write(sys.argv[1].encode())' "$a" | wc -c)
  local same=1
  [ "$("$py" -I -c 'import sys;sys.stdout.buffer.write(sys.argv[1].encode())' "$a")" == "$a" ] || same=0
  echo "$1: 送った=$m  msys=$msys  python=$nat  python中身一致=$same"
}
check "空白入り12000字" "$long"
check "改行" $'a\nb'
check "x\"y" 'x"y'
check "it's" "it's"
check "*.py" '*.py'
check "{x,y}" '{x,y}'
check "~" '~'
check "末尾の逆斜線" 'C:\tmp\'
check '逆斜線と"' 'a\"b'
bash -c 'syntax error ((' "svar:記録" 2>&1 | head -1
