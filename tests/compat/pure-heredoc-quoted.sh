cat <<'LITERAL'
x = sh("not a command")
@expect("no interpolation")
$HOME {x.out} "quotes"
LITERAL
