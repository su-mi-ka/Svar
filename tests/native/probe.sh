#!/usr/bin/env bash
# 素の bash が受け取った引数を見せる: 数と、一つずつの base64（ASCII だけで返す）
printf '%s' "$#"
for a; do printf ' %s' "$(printf %s "$a" | base64 -w0)"; done
echo
