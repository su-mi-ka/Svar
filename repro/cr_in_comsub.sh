#!/usr/bin/env bash
# 台帳 #13・#14 の再現（2026-12-12）。Git Bash（MSYS の bash）と Linux の bash で同じ台本を走らせて比べる。
#
#   #13 二重引用の中で、前にもう一つ $(…) があり、その後ろの $(…) に CR を作る ANSI-C の書き方
#       （$'\r' か $'\x0d'）があると、Git Bash 5.3.15 は走る前の読みで
#       「unexpected EOF while looking for matching `)'」になる。
#   #14 Git Bash の $(…) は、出力の末尾が CR LF の時、LF と一緒に CR も外す（Linux は CR を残す）。
#
# 中の台本の出力は、ファイルに書いてから od で見る。$(…) で受け取ると、受け取る側の Git Bash が
# #14 で CR を外すので、中で消えたのか外で消えたのかが分からなくなる（この再現を書く時に一度踏んだ）。
set -u
D=$(mktemp -d "${TMPDIR:-/tmp}/svarcr.XXXXXX")

cat > "$D/a1_r_nested.sh" <<'EOF'
echo "a $(echo "b") $(echo $'\r')"
EOF
cat > "$D/a2_r_after_plain.sh" <<'EOF'
echo "a $(echo b) $(echo $'\r')"
EOF
cat > "$D/a3_x0d_nested.sh" <<'EOF'
echo "a $(echo "b") $(echo $'\x0d')"
EOF
cat > "$D/a4_r_in_assign.sh" <<'EOF'
x="a $(echo "b") $(echo $'\r')"; printf '%s\n' "$x"
EOF
cat > "$D/b1_r_first.sh" <<'EOF'
echo "$(echo $'\r') $(echo "b")"
EOF
cat > "$D/b2_r_only.sh" <<'EOF'
echo "$(echo $'\r')"
EOF
cat > "$D/b3_printf_r.sh" <<'EOF'
echo "a $(echo "b") $(printf '\r')"
EOF
cat > "$D/b4_tab.sh" <<'EOF'
echo "a $(echo "b") $(echo $'\t')"
EOF
cat > "$D/c1_comsub_crlf.sh" <<'EOF'
z=$(printf 'a\r\n'); printf '%s' "$z"
EOF
cat > "$D/c2_comsub_bare_cr.sh" <<'EOF'
y=$(printf 'a\r'); printf '%s' "$y"
EOF

printf '%s\n' "$(bash --version | head -1)"
for f in "$D"/*.sh; do
  printf '%-20s ' "$(basename "$f" .sh)"
  bash "$f" > "$D/out" 2> "$D/err"
  rc=$?
  printf 'rc=%s out=[' "$rc"
  od -An -c "$D/out" | tr -s ' ' | tr -d '\n'
  printf ' ]'
  [[ -s $D/err ]] && printf ' err=%s' "$(head -1 "$D/err" | sed 's|^.*/||')"
  echo
done
cat <<'EOF'
読み方:
  a1〜a4 … Git Bash 5.3.15 で rc が 0 でなく err に unexpected EOF が出れば #13 が開いている。Linux では rc=0。
  b1〜b4 … どちらでも rc=0（#13 が起きない形）。b1・b2 の出力の CR は c1 と同じ理由（#14）で Git Bash では消える。
  c1     … Git Bash は out=[ a ]、Linux は out=[ a \r ] なら #14。
  c2     … どちらも out=[ a \r ]（LF の付かない CR は残る）。
EOF
