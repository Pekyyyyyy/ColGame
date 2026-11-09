param(
    [string]$Godot = '',
    [ValidateRange(2,4)][int]$Players = 4,
    [ValidateRange(0,2)][int]$AI = 0,
    [int]$Latency = 0,
    [double]$Loss = 0,
    [int]$Jitter = 0,
    [switch]$Dedicated,
    [switch]$Online,
    [switch]$StrictNetwork,
    [switch]$ExternalServer,
    [switch]$ValidateOnly,
    [string]$ReportDirectory = 'build',
    [switch]$Screenshot,
    [switch]$MapFixture,
    [switch]$PlatformFixture,
    [switch]$ItemsFixture
)
$ErrorActionPreference = 'Stop'
if ($Online) { $Dedicated = $true }
if ($Players + $AI -gt 4) { throw 'Humans and AI together must not exceed 4 actors' }
if ($Dedicated -and ($AI -gt 0 -or $PlatformFixture -or $ItemsFixture -or $Latency -gt 0 -or $Loss -gt 0)) { throw 'DS probe currently supports direct human clients only' }
if ($PlatformFixture -and ($Players -ne 4 -or $AI -ne 0)) { throw 'Platform fixture requires 4 peers without AI' }
if ($ItemsFixture -and ($Players -ne 4 -or $AI -ne 0 -or $PlatformFixture)) { throw 'Items fixture requires 4 peers without AI or platform fixture' }
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$reportRoot = Join-Path $projectRoot $ReportDirectory
$testData = Join-Path $reportRoot 'test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
$processes = @()
$reportName = if ($ItemsFixture) { 'items-app' } else { 'app' }
try {
    for ($index = $(if ($Dedicated -and -not $Online) { -1 } else { 0 }); $index -lt $Players -and -not $ValidateOnly; $index++) {
        $report = Join-Path $reportRoot "$reportName-$index.json"
        if (Test-Path -LiteralPath $report) { Remove-Item -LiteralPath $report }
        $probeLog = Join-Path $reportRoot "$reportName-$index.log"
        if (Test-Path -LiteralPath $probeLog) { Remove-Item -LiteralPath $probeLog }
        $arguments = @('--max-fps', '60', '--path', ('"' + $projectRoot + '"'), '--log-file', ('"' + $probeLog + '"'), 'res://tests/app_probe.tscn', '--', "--index=$index", "--players=$Players", "--ai=$AI", "--latency=$Latency", "--loss=$Loss", "--jitter=$Jitter", ('"--report-dir=' + $reportRoot + '"'))
        if ($Online) { $arguments += '--online' }
        if ($Dedicated) { $arguments += '--ds'; if ($index -eq -1) { $arguments += '--server' } }
        if ($MapFixture) { $arguments += '--map-fixture' }
        if ($PlatformFixture) { $arguments += '--platform-fixture' }
        if ($ItemsFixture) { $arguments += '--items-fixture' }
        if ($Screenshot -and ($index -eq 0 -or $ItemsFixture)) { $arguments += '--screenshot' } else { $arguments = @('--headless') + $arguments }
        $processes += Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
        if ($index -eq $(if ($Dedicated) { -1 } else { 0 })) { Start-Sleep -Milliseconds 700 }
    }
    foreach ($process in $processes) {
        if (-not $process.WaitForExit(60000)) { throw 'Application probe timeout' }
        if ($process.ExitCode -ne 0) { throw "Probe process failed: $($process.ExitCode)" }
    }
    $baseline = $null
    $baselineReports = $null
    $maximumError = 0.0
    for ($index = $(if ($Dedicated -and -not $ExternalServer) { -1 } else { 0 }); $index -lt $Players; $index++) {
        $log = if ($Online -and $index -eq -1) {
            $serverLog = Get-ChildItem -Path (Join-Path $projectRoot 'build/online-runtime/*/server.log') | Sort-Object LastWriteTime -Descending | Select-Object -First 1
            Get-Content -Raw -LiteralPath $serverLog.FullName
        } else { Get-Content -Raw -LiteralPath (Join-Path $reportRoot "$reportName-$index.log") }
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($errors.Count -gt 0) { throw "Runtime failure in $reportName-$index.log : $($errors[0])" }
        if ($StrictNetwork -and $log -match 'past the history limit|Reference tick .+ missing') {
            throw "Rollback history warning in $reportName-$index.log"
        }
        $result = Get-Content -Raw -LiteralPath (Join-Path $reportRoot "$reportName-$index.json") | ConvertFrom-Json
        if (-not $result.passed -or $result.reports.Count -ne 2) { throw 'Incomplete rounds' }
        $summary = @($result.reports | ForEach-Object { $_.result | ConvertTo-Json -Compress -Depth 10 }) -join '|'
        if ($null -eq $baseline) { $baseline = $summary; $baselineReports = $result.reports } elseif ($summary -ne $baseline) { throw 'Peers disagree on results' }
        for ($roundIndex = 0; $roundIndex -lt 2; $roundIndex++) {
            if ($result.reports[$roundIndex].layout_hash -ne $baselineReports[$roundIndex].layout_hash -or $result.reports[$roundIndex].map_seed -ne $baselineReports[$roundIndex].map_seed) { throw 'Peers loaded different maps' }
            if ($PlatformFixture -and (($result.reports[$roundIndex].pads | ConvertTo-Json -Compress) -ne ($baselineReports[$roundIndex].pads | ConvertTo-Json -Compress))) { throw 'Peers disagree on platform timers' }
            if ($ItemsFixture -and (($result.reports[$roundIndex].item_events | ConvertTo-Json -Compress) -ne ($baselineReports[$roundIndex].item_events | ConvertTo-Json -Compress))) { throw 'Peers disagree on confirmed item events' }
            if ($ItemsFixture -and (($result.reports[$roundIndex].spectator_supply | ConvertTo-Json -Compress) -ne ($baselineReports[$roundIndex].spectator_supply | ConvertTo-Json -Compress))) { throw 'Peers disagree on spectator supply' }
        }
        # A one-map library must repeat; dynamic generators and larger libraries must change.
        if (-not $ExternalServer -and $baselineReports[0].map_count -ne 1 -and $result.reports[0].layout_hash -eq $result.reports[1].layout_hash) { throw 'Map did not change between rounds' }
        if ($Players + $AI -gt 2) {
            for ($roundIndex = 0; $roundIndex -lt 2; $roundIndex++) {
                for ($actorIndex = 0; $actorIndex -lt ($Players + $AI); $actorIndex++) {
                    $a = $baselineReports[$roundIndex].states[$actorIndex].position
                    $b = $result.reports[$roundIndex].states[$actorIndex].position
                    $distance = [Math]::Sqrt([Math]::Pow($a[0] - $b[0], 2) + [Math]::Pow($a[1] - $b[1], 2))
                    $maximumError = [Math]::Max($maximumError, $distance)
                }
            }
        }
        foreach ($round in $result.reports) {
            if ($round.deaths -lt 1) { throw 'Confirmed elimination was not exercised' }
        }
    }
    if ($maximumError -gt 1.0) { throw "Final physics did not converge: $maximumError pixels" }
    Write-Output "APP PASS: DS=$Dedicated, $Players peers + $AI AI, 2 rounds, matching maps, map fixture $MapFixture, platform fixture $PlatformFixture, error $maximumError px, latency $Latency ms / jitter $Jitter ms / loss $Loss percent"
} finally {
    foreach ($process in $processes) { if (-not $process.HasExited) { Stop-Process -Id $process.Id } }
}
