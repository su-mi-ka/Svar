piece=interpolated
value="first
@expect(inside)
x = sh('$piece')
last"
printf '%s\n' "$value"
