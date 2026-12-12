item='left:blue'
case "$item" in
  left:*) printf 'left %s\n' "${item#*:}" ;;
  *) printf 'unexpected\n' ;;
esac
