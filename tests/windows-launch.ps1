$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$exe = Join-Path $repo 'bin/svar.exe'
& (Join-Path $repo 'windows/build.ps1')
$testDir = Join-Path ([IO.Path]::GetTempPath()) ('svar launch ' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $testDir
$previousPath = $env:Path
$previousConsoleEncoding = [Console]::OutputEncoding
Push-Location -LiteralPath $testDir
try {
    $utf8 = New-Object Text.UTF8Encoding($false)
    $OutputEncoding = $utf8
    [Console]::OutputEncoding = $utf8
    $version = & $exe --version
    if ($LASTEXITCODE -ne 0 -or $version -notlike 'svar *') { throw 'version' }
    $env:Path = (Split-Path $exe -Parent) + ';' + $previousPath
    $cmdVersion = & $env:ComSpec /d /c 'svar --version'
    if ($LASTEXITCODE -ne 0 -or $cmdVersion -ne $version) { throw 'cmd lookup' }
    if ((svar --version) -ne $version) { throw 'PowerShell lookup' }
    $program = @'
As test, plz.
a = sh <<'END'
printf '%s' "$1" > received.txt
END
'@
    [IO.File]::WriteAllText((Join-Path $testDir 'two words.svar'), $program, $utf8)
    $payload = ([string][char]0x6708 + ' & ' + ('a' * 12000))
    & $exe --plan 'two words.svar' $payload | Out-Null
    if ($LASTEXITCODE -ne 0 -or (Test-Path received.txt)) { throw 'plan executed the step' }
    & $exe 'two words.svar' $payload | Out-Null
    if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllText((Join-Path $testDir 'received.txt')) -cne $payload) { throw 'cwd or argument changed' }
    $invalid = "As test, plz.`na = py('`n"
    $null = $invalid | & $exe --fix -
    if ($LASTEXITCODE -ne 2) { throw 'invalid input did not return 2' }
    $repaired = "As test, plz.`n@strict a = py <<'END'`nprint(42)`nEND`n"
    $preview = $repaired | & $exe --fix -
    if ($LASTEXITCODE -ne 0 -or !($preview -match '"plan"')) { throw 'stdin or repair plan failed' }
    & node (Join-Path $PSScriptRoot 'native/windows-launch.js') $exe $testDir
    if ($LASTEXITCODE -ne 0) { throw 'native argv or stdin changed' }
    Write-Output 'Windows direct launcher passed'
} finally {
    $env:Path = $previousPath
    [Console]::OutputEncoding = $previousConsoleEncoding
    Pop-Location
    foreach ($name in @('two words.svar','received.txt','argv.bin')) {
        $path = Join-Path $testDir $name
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
    [IO.Directory]::Delete($testDir)
}
