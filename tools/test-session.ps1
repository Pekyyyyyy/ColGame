param([string]$Godot = '', [ValidateRange(0,6)][int]$AI = 0)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
foreach ($mode in @('client-leaves', 'host-leaves')) {
    $processes = @()
    try {
        for ($index = 0; $index -lt 2; $index++) {
            $report = Join-Path $projectRoot "build/session-$index.json"
            if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
            $arguments = @('--headless','--path',('"' + $projectRoot + '"'),'--log-file',"build/session-$index.log",'res://tests/session_probe.tscn','--',"--index=$index","--mode=$mode","--ai=$AI")
            $processes += Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden
            if ($index -eq 0) { Start-Sleep -Milliseconds 700 }
        }
        foreach ($process in $processes) {
            if (-not $process.WaitForExit(20000)) { throw "Session timeout: $mode" }
            if ($process.ExitCode -ne 0) { throw "Session failure: $mode" }
        }
        for ($index = 0; $index -lt 2; $index++) {
            $report = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/session-$index.json") | ConvertFrom-Json
            $errors = @(Get-Content -LiteralPath (Join-Path $projectRoot "build/session-$index.log") | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
            if (-not $report.passed -or $errors.Count -gt 0) { throw "Session error: $mode $($errors[0])" }
        }
        Write-Output "SESSION PASS: $mode, $AI AI"
    } finally {
        foreach ($process in $processes) { if (-not $process.HasExited) { Stop-Process -Id $process.Id } }
    }
}
