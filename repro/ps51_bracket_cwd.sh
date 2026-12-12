#!/usr/bin/env bash
# Ledger #17. Windows PowerShell 5.1 started in a directory whose name contains [ ] does not start there:
# its location is another directory, while the current directory of the process is still the real one.
#   bash repro/ps51_bracket_cwd.sh
d=$(mktemp -d)/'[set]'; mkdir -p "$d"; cd "$d" || exit 1
echo "started in        : $(cygpath -w "$PWD" | sed 's/^.*\\Temp\\/...\\Temp\\/')"
trim() { tr -d '\r' | sed 's/^\(.*: \).*\\Temp\\/\1...\\Temp\\/'; }
powershell.exe -NoProfile -Command '"PS " + $PSVersionTable.PSVersion.ToString(); "Get-Location      : " + (Get-Location).Path; "CurrentDirectory  : " + [Environment]::CurrentDirectory' | trim
if command -v pwsh.exe >/dev/null; then pwsh.exe -NoProfile -Command '"PS " + $PSVersionTable.PSVersion.ToString(); "Get-Location      : " + (Get-Location).Path' | trim; fi
