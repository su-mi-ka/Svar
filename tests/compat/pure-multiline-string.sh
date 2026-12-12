value='first line
x = sh("still in quotes")
@expect("inside")
{x.out}
final line'
printf '%s\n' "$value"
