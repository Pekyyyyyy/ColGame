param(
    [string]$LobbyUrl,
    [string]$PublicHost,
    [switch]$UI,
    [switch]$StrictNetwork
)
# Run only while the normal demo host is stopped; use its existing frpc settings.
$ErrorActionPreference = 'Stop'
if ($UI -and $StrictNetwork) { throw 'StrictNetwork requires the two-round application probe, without -UI' }
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$godot = Resolve-ColGameGodot ''
$root = Split-Path -Parent $PSScriptRoot
$hostDir = Join-Path $root 'dist/demo-host'
$configPath = Join-Path $root 'build/public-test.json'
$settings = @{
    server_exe = $godot; project_path = $root; public_host = $PublicHost
    runtime = 'online-runtime'; bind = '127.0.0.1'; http_port = 8080
    first_port = 24900; max_rooms = 4; empty_timeout = 15
    test_scene = 'res://tests/app_probe.tscn'; test_args = @('--ds', '--index=-1', '--players=4')
}
if ($UI) {
    $settings.Remove('project_path'); $settings.Remove('test_scene'); $settings.Remove('test_args')
    $settings.server_exe = Join-Path $hostDir 'server/ColGameServer.exe'
}
$settings | ConvertTo-Json | Set-Content $configPath -Encoding utf8
Remove-Item (Join-Path $root 'build/online-code.txt') -ErrorAction SilentlyContinue
$oldUrl = $env:COLGAME_LOBBY_URL
$env:COLGAME_LOBBY_URL = $LobbyUrl
$lobby = $null; $tunnel = $null; $client = $null
try {
    $tunnel = Start-Process (Join-Path $hostDir 'frpc.exe') -ArgumentList '-c','frpc.toml' -WorkingDirectory $hostDir -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $root 'build/public-tunnel.log') -RedirectStandardError (Join-Path $root 'build/public-tunnel-error.log')
    $lobby = Start-Process (Get-Command python).Source -ArgumentList @(('"' + (Join-Path $root 'server/lobby.py') + '"'), '--config', ('"' + $configPath + '"')) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $root 'build/public-lobby.log') -RedirectStandardError (Join-Path $root 'build/public-lobby-error.log')
    $ready = $false
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        if ($lobby.HasExited -or $tunnel.HasExited) { throw 'Public test service exited' }
        try { $ready = (Invoke-RestMethod "$LobbyUrl/health" -TimeoutSec 3).ok } catch {}
        if ($ready) { break }
        Start-Sleep -Milliseconds 500
    }
    if (-not $ready) { throw 'Public HTTPS lobby unavailable' }
    if ($UI) {
        $client = Start-Process $godot -ArgumentList @('--max-fps','60','--path',('"' + $root + '"'),'--log-file','build/public-ui.log','res://tests/online_ui_probe.tscn') -WindowStyle Hidden -PassThru
        if (-not $client.WaitForExit(55000)) { throw 'Public UI test timeout' }
        $log = Get-Content (Join-Path $root 'build/public-ui.log') -Raw
        if ($client.ExitCode -ne 0 -or $log -notmatch 'ONLINE UI PASS') { throw 'Public UI test failed; see build/public-ui.log' }
        Write-Output 'PUBLIC UI PASS: HTTPS allocation and ENet UDP admission through Azure, exported DS'
    } else {
        & (Join-Path $PSScriptRoot 'test-app.ps1') -Godot $godot -Online -Players 4 -StrictNetwork:$StrictNetwork
    }
} finally {
    if ($client -and -not $client.HasExited) { Stop-Process -Id $client.Id }
    if ($lobby -and -not $lobby.HasExited) {
        Set-Content (Join-Path $root 'build/online-runtime/stop') 'stop'
        if (-not $lobby.WaitForExit(8000)) { Stop-Process -Id $lobby.Id }
    }
    if ($tunnel -and -not $tunnel.HasExited) { Stop-Process -Id $tunnel.Id }
    $env:COLGAME_LOBBY_URL = $oldUrl
}
