emit() {
  cat <<'BODY'
x = sh("literal")
@expect("literal")
BODY
}
output=$(emit)
printf '%s\n' "$output"
