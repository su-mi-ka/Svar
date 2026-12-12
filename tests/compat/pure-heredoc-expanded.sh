label='two words'
cat <<EXPAND
$label: $((6 * 7))
x = sh("kept: $label")
EXPAND
