$ErrorActionPreference = 'Stop'
$framework = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
if (-not (Test-Path -LiteralPath $framework)) {
    $framework = Join-Path $env:WINDIR 'Microsoft.NET/Framework/v4.0.30319/csc.exe'
}
$exe = Join-Path $PSScriptRoot '../bin/svar.exe'
& $framework /nologo /optimize+ /target:exe "/out:$exe" (Join-Path $PSScriptRoot 'Svar.cs')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
