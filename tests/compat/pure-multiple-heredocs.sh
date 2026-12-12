cat <<'DISCARDED' <<'TAKEN'
@expect("first body")
DISCARDED
x = sh("second body")
TAKEN
