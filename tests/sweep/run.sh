#!/usr/bin/env bash
# 引数: Svar の本体の道・記術の置き場・結果の置き場。記術を 8 本ずつ並べて走らせ、出力と終了コードを残す
set -u
SV=$1 CASES=$2 RES=$3
rm -rf "$RES"; mkdir -p "$RES"
export SV RES SVAR_LANG=ja
one() {
  local f=$1 id; id=$(basename "$f" .svar)
  local d; d=$(mktemp -d "${TMPDIR:-/tmp}/sweep.XXXXXX")
  ( cd "$d" && timeout 60 bash "$SV" "$f" >"$RES/$id.out" 2>&1; echo $? >"$RES/$id.rc" )
  rm -rf "$d"
}
export -f one
ls "$CASES"/*.svar | xargs -P 8 -I{} bash -c 'one "$1"' _ {}
echo "done $(ls "$RES"/*.rc | wc -l)"
