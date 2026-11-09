param([string]$Godot = '')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$testData = Join-Path $projectRoot 'build/test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
$processes = @()
try {
    foreach ($index in -1..3) {
        $arguments = @('--headless', '--path', ('"' + $projectRoot + '"'), '--log-file', "build/ds-lobby-$index.log", 'res://tests/ds_lobby_probe.tscn', '--', "--index=$index")
        $processes += Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
        if ($index -eq -1) { Start-Sleep -Milliseconds 700 }
    }
    foreach ($process in $processes) {
        if (-not $process.WaitForExit(25000)) { throw 'DS lobby timeout' }
        if ($process.ExitCode -ne 0) { throw 'DS lobby process failed' }
    }
    foreach ($index in -1..3) {
        $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/ds-lobby-$index.log")
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($errors.Count) { throw "DS lobby error: $($errors[0])" }
        if ($index -eq -1 -and $log -notmatch 'DS LOBBY PASS') { throw 'Missing DS lobby completion' }
    }
    Write-Output 'DS LOBBY PASS: 4 seats, authorization, owner transfer, AI capacity, empty reset'
} finally {
    foreach ($process in $processes) { if (-not $process.HasExited) { Stop-Process -Id $process.Id } }
}
