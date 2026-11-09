param(
    [string]$PublicHost = '127.0.0.1',
    [string]$LobbyUrl = 'http://127.0.0.1:8080',
    [string]$OutputDirectory = '',
    [string]$ClientDirectory = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$destination = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { Join-Path $projectRoot 'dist/demo-host' }
$clientDestination = if ($ClientDirectory) { [IO.Path]::GetFullPath($ClientDirectory) } else { Join-Path $projectRoot 'dist/windows' }
if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'dist/windows-server/ColGameServer.exe'))) { throw 'Run export-windows.ps1 -Dedicated first' }
if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'dist/windows/ColGame.exe'))) { throw 'Run export-windows.ps1 first' }
$uri = [Uri]$LobbyUrl
if (-not $uri.IsAbsoluteUri -or $uri.Scheme -notin @('http', 'https')) { throw 'LobbyUrl must be an absolute HTTP(S) URL' }
if ($PublicHost -match '[^a-zA-Z0-9.\-]') { throw 'PublicHost must be an IPv4 address or DNS hostname' }
$localOnly = $PublicHost -in @('127.0.0.1', 'localhost')
if (-not $localOnly -and $uri.Scheme -ne 'https') { throw 'Use an HTTPS lobby URL for the public demo' }
if ($uri.AbsolutePath -ne '/' -or $uri.Query -or $uri.Fragment -or $uri.UserInfo) { throw 'LobbyUrl must be a site root without credentials, query or fragment' }
if ($localOnly -and (Test-Path -LiteralPath (Join-Path $destination 'frpc.toml'))) { throw 'This package already has public tunnel settings. Use the same public parameters when rebuilding.' }
New-Item -ItemType Directory -Force -Path $destination | Out-Null
New-Item -ItemType Directory -Force -Path $clientDestination | Out-Null
$serverDirectory = Join-Path $destination 'server'
New-Item -ItemType Directory -Force -Path $serverDirectory | Out-Null
Get-ChildItem -LiteralPath (Join-Path $projectRoot 'dist/windows-server') | Copy-Item -Destination $serverDirectory -Recurse -Force
foreach ($file in @('lobby.py', 'Start-Demo.ps1', 'README.md')) {
    Copy-Item -LiteralPath (Join-Path $projectRoot "server/$file") -Destination $destination -Force
}
@{
    server_exe = 'server/ColGameServer.exe'; runtime = 'runtime'; bind = '127.0.0.1'
    http_port = 8080; public_host = $PublicHost; first_port = 24900; max_rooms = 4; empty_timeout = 60
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $destination 'lobby.json') -Encoding utf8
# Ship the configured endpoint with the client; players never type an address.
@('[lobby]', ('url="' + $LobbyUrl.TrimEnd('/') + '"')) | Set-Content -LiteralPath (Join-Path $clientDestination 'online.cfg') -Encoding utf8
if (-not $localOnly) {
    $relay = Join-Path $destination 'relay'
    New-Item -ItemType Directory -Force -Path $relay | Out-Null
    $tokenFile = Join-Path $destination 'tunnel-token.txt'
    if (Test-Path -LiteralPath $tokenFile) {
        $token = (Get-Content -Raw -LiteralPath $tokenFile).Trim()
    } else {
        $bytes = [byte[]]::new(32)
        [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
        $token = [Convert]::ToHexString($bytes)
        Set-Content -LiteralPath $tokenFile -Value $token -Encoding ascii
    }
    @('bindPort = 7000', 'quicBindPort = 7001', 'auth.method = "token"', ('auth.token = "' + $token + '"'), 'allowPorts = [{single = 18080}, {start = 24900, end = 24903}]') | Set-Content -LiteralPath (Join-Path $relay 'frps.toml') -Encoding utf8
    $lines = @(('serverAddr = "' + $PublicHost + '"'), 'serverPort = 7001', 'auth.method = "token"', ('auth.token = "' + $token + '"'), 'transport.protocol = "quic"', '', '[[proxies]]', 'name = "lobby"', 'type = "tcp"', 'localIP = "127.0.0.1"', 'localPort = 8080', 'remotePort = 18080')
    foreach ($port in 24900..24903) {
        $lines += @('', '[[proxies]]', ('name = "room-' + $port + '"'), 'type = "udp"', 'localIP = "127.0.0.1"', "localPort = $port", "remotePort = $port")
    }
    $lines | Set-Content -LiteralPath (Join-Path $destination 'frpc.toml') -Encoding utf8
    @(($uri.Host + ' {'), '    reverse_proxy 127.0.0.1:18080', '}') | Set-Content -LiteralPath (Join-Path $relay 'Caddyfile') -Encoding utf8
}
Write-Output "Host package: $destination"
Write-Output "Player configuration: $clientDestination"
