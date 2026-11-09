param([Parameter(Mandatory)][string]$KeyPath, [ValidateRange(1,6)][int]$Rooms = 2, [string]$Run = '', [int]$LaunchIntervalSeconds = 0, [string]$Remote = 'Peky@74.225.168.233')
$ErrorActionPreference = 'Stop'
& ssh -i $KeyPath -o BatchMode=yes $Remote 'systemctl is-active colgame-probe'
if ($LASTEXITCODE -ne 0) { throw 'Capacity testing requires the temporary colgame-probe service' }
$root = Split-Path -Parent $PSScriptRoot
if (-not $Run) { $Run = "rooms-$Rooms" }
$directory = Join-Path $root "build/capacity/$Run"
New-Item -ItemType Directory -Force $directory | Out-Null
$oldUrl = $env:COLGAME_LOBBY_URL
$env:COLGAME_LOBBY_URL = 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com'
$workers = @()
try {
    for ($i = 0; $i -lt $Rooms; $i++) {
        $reportDir = "build/capacity/$Run/room-$i"
        New-Item -ItemType Directory -Force (Join-Path $root $reportDir) | Out-Null
        Remove-Item (Join-Path $root "$reportDir/online-code.txt") -ErrorAction SilentlyContinue
        $arguments = @('-NoProfile','-File', ('"' + (Join-Path $PSScriptRoot 'test-app.ps1') + '"'), '-Online','-ExternalServer','-StrictNetwork','-Players','4','-ReportDirectory', $reportDir)
        $workers += Start-Process (Join-Path $PSHOME 'pwsh.exe') -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput "$directory/worker-$i.out" -RedirectStandardError "$directory/worker-$i.err"
        if ($LaunchIntervalSeconds -gt 0) { Start-Sleep -Seconds $LaunchIntervalSeconds }
    }
    foreach ($worker in $workers) { if (-not $worker.WaitForExit(90000)) { throw 'Capacity client timeout' } }
    & ssh -i $KeyPath -o BatchMode=yes $Remote 'sudo python3 /home/Peky/capacity-monitor.py collect' > "$directory/servers.json"
    if ($LASTEXITCODE -ne 0) { throw 'Failed collecting server reports' }
    $servers = Get-Content "$directory/servers.json" -Raw | ConvertFrom-Json
    $failures = @()
    for ($i = 0; $i -lt $Rooms; $i++) {
        $reportDir = "build/capacity/$Run/room-$i"
        try {
            $code = Get-Content (Join-Path $root "$reportDir/online-code.txt") -Raw
            $server = $servers | Where-Object { $_.code -eq $code } | Select-Object -Last 1
            if (-not $server -or -not $server.report) { throw "Missing DS report for $code" }
            $server.report | ConvertTo-Json -Depth 50 | Set-Content (Join-Path $root "$reportDir/app--1.json")
            $server.log | Set-Content (Join-Path $root "$reportDir/app--1.log")
            & (Join-Path $PSScriptRoot 'test-app.ps1') -Dedicated -ValidateOnly -StrictNetwork -Players 4 -ReportDirectory $reportDir
        } catch { $failures += "Room ${i}: $_" }
    }
    if ($failures.Count) { $failures | Set-Content "$directory/failures.txt"; throw ($failures -join '; ') }
    "CAPACITY PASS: $Rooms rooms / $($Rooms * 4) clients, 2 rounds each"
} finally {
    foreach ($worker in $workers) { if (-not $worker.HasExited) { Stop-Process -Id $worker.Id } }
    $env:COLGAME_LOBBY_URL = $oldUrl
}
