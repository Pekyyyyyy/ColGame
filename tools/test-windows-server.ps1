param(
    [string]$Godot = '',
    [ValidateRange(1,120)][int]$SimulationSeconds = 1,
    [string]$MemoryReport = 'build/ds-memory.json',
    [ValidateRange(0,4096)][int]$MaxPrivateMiB = 256
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$testData = Join-Path $projectRoot 'build/test-userdata'
$serverLog = Join-Path $projectRoot 'build/export-server.log'
$serverExe = Join-Path $projectRoot 'dist/windows-server/ColGameServer.exe'
if (-not (Test-Path -LiteralPath $serverExe)) { throw 'Export the Windows DS first' }
New-Item -ItemType Directory -Force -Path $testData | Out-Null
$server = $null
$client = $null
$memorySamples = [Collections.Generic.List[object]]::new()
function Record-ServerMemory([string]$Stage) {
    if ($server -and -not $server.HasExited) {
        $server.Refresh()
        $memorySamples.Add([pscustomobject]@{
            time = (Get-Date).ToString('o'); stage = $Stage
            working_set = $server.WorkingSet64; private_bytes = $server.PrivateMemorySize64
            cpu_seconds = $server.TotalProcessorTime.TotalSeconds
        })
    }
}
try {
    $server = Start-Process -FilePath $serverExe -ArgumentList @('--log-file', ('"' + $serverLog + '"'), '--', '--port=24891') -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
    Start-Sleep -Milliseconds 900
    Record-ServerMemory 'startup'
    foreach ($round in 1..2) {
        if ($server.HasExited) { throw 'Exported DS exited' }
        $arguments = @('--headless', '--path', ('"' + $projectRoot + '"'), '--log-file', "build/export-client-$round.log", 'res://tests/ds_export_probe.tscn', '--', "--simulate-seconds=$SimulationSeconds")
        $client = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
        $deadline = (Get-Date).AddSeconds($SimulationSeconds * 3 + 30)
        while (-not $client.WaitForExit(250)) {
            Record-ServerMemory "connection-$round"
            if ((Get-Date) -gt $deadline) { throw 'Export client timeout' }
        }
        if ($client.ExitCode -ne 0) { throw 'Export client failed' }
        $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/export-client-$round.log")
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($errors.Count -or $log -notmatch 'DS EXPORT PASS') { throw "Export client error: $($errors -join ', ')" }
        Start-Sleep -Milliseconds 2500
        Record-ServerMemory "empty-after-$round"
    }
    if ($server.HasExited) { throw 'DS did not persist after clients left' }
    $log = Get-Content -Raw -LiteralPath $serverLog
    $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
    if ($errors.Count -or $log -notmatch 'SERVER room=lobby players=0 owner=0') { throw "Export server error: $($errors -join ', ')" }
    $peakPrivate = ($memorySamples.private_bytes | Measure-Object -Maximum).Maximum / 1MB
    $peakRss = ($memorySamples.working_set | Measure-Object -Maximum).Maximum / 1MB
    @{
        simulation_seconds_per_connection = $SimulationSeconds
        peak_private_mib = $peakPrivate; peak_working_set_mib = $peakRss
        samples = @($memorySamples.ToArray())
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $projectRoot $MemoryReport) -Encoding utf8
    if ($MaxPrivateMiB -gt 0 -and $peakPrivate -gt $MaxPrivateMiB) { throw "DS private memory $peakPrivate MiB exceeds $MaxPrivateMiB MiB; check stripped server resources" }
    Write-Output ("DS MEMORY: private peak {0:N2} MiB, working set peak {1:N2} MiB" -f $peakPrivate, $peakRss)
    Write-Output 'WINDOWS DS EXPORT PASS: custom port, two connections, countdown/simulation, empty-room reuse'
} finally {
    foreach ($process in @($client, $server)) {
        if ($null -ne $process -and -not $process.HasExited) { Stop-Process -Id $process.Id }
    }
}
