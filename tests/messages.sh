#!/usr/bin/env bash
# Verify the embedded dictionaries and check for untranslated source literals.
set -u
file=$1
source <(sed -n '/^# BEGIN MESSAGE CATALOG$/,/^# END MESSAGE CATALOG$/p' "$file")
((${#MSG_JA[@]} == ${#MSG_EN[@]} && ${#MSG_EN[@]} > 0)) || exit 1
for key in "${!MSG_EN[@]}"; do
  [[ -v MSG_JA[$key] ]] || { echo "Missing Japanese key: $key" >&2; exit 1; }
  en=${MSG_EN[$key]} ja=${MSG_JA[$key]}
  en_count=${en//[!%]/} ja_count=${ja//[!%]/}
  if [[ -z $en || -z $ja || ${en//%s/} == *%* || ${ja//%s/} == *%* || $en_count != "$ja_count" ]]; then
    echo "Message format mismatch: $key" >&2
    exit 1
  fi
done

# bash grammar aliases are source tokens, not messages. Mask only those tokens,
# then reject non-ASCII code outside comments and the two message dictionaries.
LC_ALL=C awk '
  /^# BEGIN MESSAGE CATALOG$/ { catalog=1; next }
  /^# END MESSAGE CATALOG$/ { catalog=0; next }
  catalog || /^[ \t]*#/ { next }
  {
    code=""; quote=""
    for (i=1; i<=length($0); ++i) {
      c=substr($0,i,1)
      if (!quote && c=="#" && (i==1 || substr($0,i-1,1) ~ /[ \t]/)) break
      code=code c
      if (c=="\\" && quote!="\047" && i<length($0)) { code=code substr($0,++i,1); continue }
      if (quote) { if (c==quote) quote="" }
      else if (c=="\047" || c=="\"") quote=c
    }
    gsub(/read\|読む[)|]/, "", code)
    gsub(/say\|声[)|]/, "", code)
    gsub(/svar\|展開[)|]/, "", code)
    gsub(/write\|書く[)\047]/, "", code)
    if (code ~ /[^\t -~]/) { print "Uncatalogued text at line " NR ": " code; bad=1 }
  }
  END { exit bad }
' "$file"
