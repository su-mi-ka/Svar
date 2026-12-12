# Real-boundary fences for svar (parent = Windows PowerShell, native). Called from tests/test.sh.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File driver.ps1 BASH SVAR PROBE WORK TIMEOUT
#
# ASCII only on purpose: Windows PowerShell 5.1 reads a BOM-less UTF-8 script as the ANSI code page.
# PowerShell builds the command line itself (5.1: quotes an argument with white space, passes " raw,
# keeps a newline inside the quotes). A bare @note would be splatting, so it is written '@note'.
# No stdin case here: the 5.1 pipe re-encodes text and adds CRLF (measured separately).
# Output: key=value lines, ASCII only. See native_fences in tests/test.sh.
param([string]$Bash, [string]$Svar, [string]$Probe, [string]$Work, [string]$Timeout)
$ErrorActionPreference = 'Continue'
$CMD = 'printf ''%s\n'' ''C:\\Users\\seraph'''   # 33 bytes (P1 of the instructions)
$LONG = 'echo START ' + ('a' * 9000) + ' ; echo END'
$NL = [string][char]10
$cases = [ordered]@{
  brace   = @('', @('--as', 't', '--reject', 'E[0-9]{3}', '-c', 'echo E501 line too long'), @('E[0-9]{3}'))
  star    = @('g', @('--as', 't', '--reject', 'fail*', '-c', 'echo 3 failed'), @('fail*'))
  bs      = @('', @('--as', 't', '--reject', '\[ERROR\]', '-c', 'echo all OK'), @('\[ERROR\]'))
  bs2     = @('', @('--as', 't', '-c', $CMD), @($CMD))
  newline = @('', @('--as', 't', '-c', ('a' + $NL + 'b')), @(('a' + $NL + 'b')))
  quote   = @('', @('--as', 't', '--reject', 'x"y', '-c', 'echo hi'), @('x"y'))
  at      = @('actor', @('--as', '@note', '-c', 'echo hi'), @('@note', 'tail'))
}
function Sha([string[]]$a) {
  $ms = New-Object System.IO.MemoryStream
  foreach ($x in $a) { $b = [Text.Encoding]::UTF8.GetBytes($x); $ms.Write($b, 0, $b.Length); $ms.WriteByte(0) }
  $h = [Security.Cryptography.SHA256]::Create().ComputeHash($ms.ToArray())
  ($h | ForEach-Object { $_.ToString('x2') }) -join ''
}
function Run([string]$sub, [string[]]$argv) {
  $dir = $Work; if ($sub) { $dir = $Work + '/' + $sub }
  Push-Location $dir
  $exe = $argv[0]; $rest = @($argv | Select-Object -Skip 1)
  $o = & $exe @rest 2>$null
  $rc = $LASTEXITCODE
  Pop-Location
  return @{ rc = $rc; out = (($o | Out-String)) }
}
if ([Text.Encoding]::UTF8.GetByteCount($CMD) -ne 33) { throw 'CMD must be 33 bytes' }
foreach ($name in $cases.Keys) {
  $sub = $cases[$name][0]; $args1 = [string[]]$cases[$name][1]; $seed = [string[]]$cases[$name][2]
  $r = Run $sub (@($Bash, $Probe) + $seed)
  $got = ($r.out.Trim() -split '\s+')
  $arrived = @($got | Select-Object -Skip 1 | ForEach-Object { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($_)) })
  $intact = ($arrived.Count -eq $seed.Count)
  if ($intact) { for ($i = 0; $i -lt $seed.Count; $i++) { if ($arrived[$i] -cne $seed[$i]) { $intact = $false } } }
  $state = 'altered'; if ($intact) { $state = 'intact' }
  "raw_$name=$state " + ($got -join ' ')
  "sv_$name=" + (Run $sub (@($Bash, $Svar) + $args1)).rc
  "sv_${name}_h=" + (Run $sub (@($Bash, $Svar, '--argv-sha256', (Sha $args1)) + $args1)).rc
}
$ok = [string[]]@('--as', 't', '-c', 'echo hi')
$r = Run '' (@($Bash, $Svar, '--argv-sha256', (Sha $ok)) + $ok)
"sv_ok_h=" + $r.rc
$hi = 0; if ($r.out.Contains('"out":"hi"')) { $hi = 1 }
"sv_ok_h_hi=$hi"
"sv_ok=" + (Run '' (@($Bash, $Svar) + $ok)).rc
"sv_hop=" + (Run '' (@($Timeout, '60', $Bash, $Svar) + $ok)).rc
"sv_hop_h=" + (Run '' (@($Timeout, '60', $Bash, $Svar, '--argv-sha256', (Sha $ok)) + $ok)).rc
$lng = [string[]]@('--as', 't', '-c', $LONG)
"sv_len_h=" + (Run '' (@($Bash, $Svar, '--argv-sha256', (Sha $lng)) + $lng)).rc
"ps_version=" + $PSVersionTable.PSVersion.ToString()
