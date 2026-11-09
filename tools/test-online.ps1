param([string]$Godot = '', [switch]$UI, [switch]$Exported)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$config = Join-Path $projectRoot 'build/online-test.json'
$testData = Join-Path $projectRoot 'build/test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
$settings = @{
    server_exe = $Godot; project_path = $projectRoot; public_host = '127.0.0.1'
    runtime = 'online-runtime'; bind = '127.0.0.1'; http_port = 18081
    first_port = 24920; max_rooms = 2; empty_timeout = 15
    test_scene = 'res://tests/app_probe.tscn'; test_args = @('--ds', '--index=-1', '--players=4')
}
if ($UI) { $settings.Remove('test_scene'); $settings.Remove('test_args') }
if ($Exported) {
    if (-not $UI) { throw 'Exported DS validation uses -UI' }
    $settings.server_exe = Join-Path $projectRoot 'dist/windows-server/ColGameServer.exe'
    $settings.Remove('project_path')
}
$settings | ConvertTo-Json | Set-Content -LiteralPath $config -Encoding utf8
foreach ($name in @('online-code.txt', 'app--1.json')) {
    $path = Join-Path $projectRoot "build/$name"
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
}
$previousUrl = $env:COLGAME_LOBBY_URL
$env:COLGAME_LOBBY_URL = 'http://127.0.0.1:18081'
$process = $null
try {
    $process = Start-Process -FilePath (Get-Command python).Source -ArgumentList @(('"' + (Join-Path $projectRoot 'server/lobby.py') + '"'), '--config', ('"' + $config + '"')) -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $projectRoot 'build/online-supervisor.log') -RedirectStandardError (Join-Path $projectRoot 'build/online-supervisor-error.log') -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try { $ready = (Invoke-RestMethod "$env:COLGAME_LOBBY_URL/health").ok } catch { }
        if ($ready) { break }
        Start-Sleep -Milliseconds 100
    }
    if (-not $ready) { throw 'Lobby did not start' }
    if ($UI) {
        $arguments = @('--path', ('"' + $projectRoot + '"'), '--log-file', 'build/online-ui.log', 'res://tests/online_ui_probe.tscn')
        $client = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
        try {
            if (-not $client.WaitForExit(30000)) { throw 'Online UI timeout' }
            $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'build/online-ui.log')
            $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
            if ($client.ExitCode -ne 0 -or $errors.Count -or $log -notmatch 'ONLINE UI PASS') { throw "Online UI failed: $($errors -join ', ')" }
            Write-Output 'ONLINE UI PASS: create, room code, list, rejoin, invalid code recovery'
        } finally { if (-not $client.HasExited) { Stop-Process -Id $client.Id } }
    } else {
        & (Join-Path $PSScriptRoot 'test-app.ps1') -Godot $Godot -Online -Players 4
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw 'Online test failed' }
        Write-Output 'ONLINE PASS: HTTP room creation/code join, allocated DS, 4 clients, 2 rounds'
    }
} finally {
    if ($process -and -not $process.HasExited) {
        Set-Content -LiteralPath (Join-Path $projectRoot 'build/online-runtime/stop') -Value 'stop'
        if (-not $process.WaitForExit(8000)) { Stop-Process -Id $process.Id }
    }
    $env:COLGAME_LOBBY_URL = $previousUrl
}
