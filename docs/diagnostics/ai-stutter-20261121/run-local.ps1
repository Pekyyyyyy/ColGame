param(
    [ValidateRange(0, 3)][int]$AI = 0,
    [ValidateRange(1, 4)][int]$Players = 2,
    [ValidateRange(0, 1000)][int]$Latency = 0,
    [ValidateRange(0, 1000)][int]$Jitter = 0,
    [string]$Godot = '',
    [string]$ReportDirectory = ''
)
$ErrorActionPreference = 'Stop'
if ($Players + $AI -gt 4) { throw 'The profile supports up to four participants.' }
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
. (Join-Path $root 'tools/godot-path.ps1')
$engine = Resolve-ColGameGodot $Godot
if (-not $ReportDirectory) {
    $run = 'local-{0}-{1}-latency{2}-{3}' -f $Players, $AI, $Latency, (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $ReportDirectory = Join-Path $root "build/ai-stutter-review/$run"
}
$report = [System.IO.Path]::GetFullPath($ReportDirectory)
if (Test-Path -LiteralPath $report) { throw "Use a new report directory: $report" }
$userdata = Join-Path $report 'userdata'
New-Item -ItemType Directory -Force -Path $userdata | Out-Null
$procs = @()
try {
    foreach ($index in -1..($Players - 1)) {
        $launchArgs = @('--headless', '--max-fps', '60', '--path', ('"' + $root + '"'), '--log-file', ('"' + $report + "/app-$index.log" + '"'), 'res://docs/diagnostics/ai-stutter-20261121/app_profile.tscn', '--', '--ds', "--index=$index", "--players=$Players", "--ai=$AI", "--latency=$Latency", "--jitter=$Jitter", '--port=25140', ('"--report-dir=' + $report + '"'))
        if ($index -eq -1) { $launchArgs += '--server' }
        $proc = Start-Process -FilePath $engine -ArgumentList $launchArgs -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $userdata; LOCALAPPDATA = $userdata }
        $procs += $proc
        if ($index -eq -1) {
            $listening = $false
            for ($attempt = 0; $attempt -lt 30 -and -not $proc.HasExited; $attempt++) {
                Start-Sleep -Milliseconds 300
                $serverLog = Join-Path $report 'app--1.log'
                if ((Test-Path -LiteralPath $serverLog) -and (Get-Content -LiteralPath $serverLog -Raw) -match 'DS listening UDP 25140') {
                    $listening = $true
                    break
                }
            }
            if (-not $listening) { throw 'Isolated local server failed to start' }
        }
    }
    foreach ($proc in $procs) {
        if (-not $proc.WaitForExit(60000)) { throw 'Local profile timeout' }
        if ($proc.ExitCode -ne 0) { throw 'Local profile process failed' }
    }
    foreach ($index in -1..($Players - 1)) {
        $log = Get-Content -LiteralPath (Join-Path $report "app-$index.log") -Raw
        if ($log -match 'SCRIPT ERROR|(?m)^ERROR:|APP PROBE:') { throw "Profile diagnostics: app-$index" }
        if (-not (Test-Path -LiteralPath (Join-Path $report "app-$index.json"))) { throw 'No profile report' }
    }
    Write-Output "PROFILE COMPLETE: $Players humans + $AI AI"
    Write-Output "Reports: $report"
} finally {
    foreach ($proc in $procs) { if (-not $proc.HasExited) { Stop-Process -Id $proc.Id } }
}
