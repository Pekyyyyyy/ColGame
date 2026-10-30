param([string]$Godot = '', [switch]$Screenshot)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$testData = Join-Path $projectRoot 'build/test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
$report = Join-Path $projectRoot 'build/solo.json'
if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
$arguments = @('--path', ('"' + $projectRoot + '"'), '--log-file', 'build/solo.log', 'res://tests/solo_probe.tscn')
if ($Screenshot) { $arguments += @('--', '--screenshot') } else { $arguments = @('--headless') + $arguments }
$process = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
try {
    if (-not $process.WaitForExit(35000)) { throw 'Solo probe timeout' }
    if ($process.ExitCode -ne 0) { throw "Solo process failed: $($process.ExitCode)" }
    $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'build/solo.log')
    $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
    if ($errors.Count -gt 0) { throw "Runtime failure: $($errors[0])" }
    $result = Get-Content -Raw -LiteralPath $report | ConvertFrom-Json
    if (-not $result.passed -or $result.reports.Count -ne 2) { throw 'Incomplete solo rounds' }
    Write-Output 'SOLO PASS: main/settings/offline play with occupied LAN port, AI movement/charged kills, 4/8 actors, restart, immediate loading exit'
} finally {
    if (-not $process.HasExited) { Stop-Process -Id $process.Id }
}
