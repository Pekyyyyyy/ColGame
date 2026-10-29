param(
    [string]$Godot = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $projectRoot 'build') | Out-Null
$processes = @()
try {
    foreach ($role in @('host', 'client')) {
        $reportPath = Join-Path $projectRoot "build/m0-$role.json"
        if (Test-Path -LiteralPath $reportPath) { Remove-Item -LiteralPath $reportPath }
        $arguments = @('--headless', '--path', ('"' + $projectRoot + '"'), '--log-file', "build/m0-$role.log", 'res://tests/network_probe.tscn', '--', "--$role")
        $processes += Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden
        if ($role -eq 'host') { Start-Sleep -Milliseconds 700 }
    }
    foreach ($process in $processes) {
        if (-not $process.WaitForExit(25000)) { throw 'M0 process timeout' }
        if ($process.ExitCode -ne 0) { throw 'M0 process failed' }
    }
    foreach ($role in @('host', 'client')) {
        $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/m0-$role.log")
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($errors.Count -gt 0) { throw "M0 runtime failure: $($errors[0])" }
    }
    $hostResult = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'build/m0-host.json') | ConvertFrom-Json
    $clientResult = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'build/m0-client.json') | ConvertFrom-Json
    if (-not $hostResult.passed -or -not $clientResult.passed) { throw 'M0 peer failure; inspect build/m0-*.log' }
    $maxError = 0.0
    for ($index = 0; $index -lt $hostResult.states.Count; $index++) {
        $a = $hostResult.states[$index].position
        $b = $clientResult.states[$index].position
        $distance = [Math]::Sqrt([Math]::Pow($a[0] - $b[0], 2) + [Math]::Pow($a[1] - $b[1], 2))
        $maxError = [Math]::Max($maxError, $distance)
    }
    if ($maxError -gt 1.0) { throw "M0 convergence failed: $maxError pixels" }
    Write-Output "M0 NETWORK PASS: max position error $maxError pixels"
} finally {
    foreach ($process in $processes) {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id }
    }
}
