param(
    [Parameter(Mandatory)][string]$KeyPath,
    [string]$Remote = 'Peky@74.225.168.233',
    [string]$LobbyUrl = 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com'
)
# Requires the isolated colgame-probe service, never point this at production.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$reportDirectory = 'build/cloud-test'
New-Item -ItemType Directory -Force (Join-Path $root $reportDirectory) | Out-Null
& ssh -i $KeyPath -o BatchMode=yes $Remote 'systemctl is-active colgame-probe'
if ($LASTEXITCODE -ne 0) { throw 'Start colgame-probe before the cloud integration test' }
& ssh -i $KeyPath -o BatchMode=yes $Remote 'sudo rm -f /opt/colgame/probe/build/app--1.json'
if ($LASTEXITCODE -ne 0) { throw 'Could not clear the previous Linux probe report' }
$oldUrl = $env:COLGAME_LOBBY_URL
$env:COLGAME_LOBBY_URL = $LobbyUrl
try {
    Remove-Item (Join-Path $root "$reportDirectory/online-code.txt") -ErrorAction SilentlyContinue
    & (Join-Path $PSScriptRoot 'test-app.ps1') -Online -ExternalServer -Players 4 -StrictNetwork -ReportDirectory $reportDirectory
    & ssh -i $KeyPath -o BatchMode=yes $Remote 'sudo cat /opt/colgame/probe/build/app--1.json' > (Join-Path $root "$reportDirectory/app--1.json")
    if ($LASTEXITCODE -ne 0) { throw 'Could not collect Linux DS report' }
    & ssh -i $KeyPath -o BatchMode=yes $Remote 'sudo sh -c ''cat "$(ls -t /var/lib/colgame-probe/rooms/*/server.log | head -n 1)"''' > (Join-Path $root "$reportDirectory/app--1.log")
    if ($LASTEXITCODE -ne 0) { throw 'Could not collect Linux DS log' }
    & (Join-Path $PSScriptRoot 'test-app.ps1') -Dedicated -Players 4 -ValidateOnly -StrictNetwork -ReportDirectory $reportDirectory
    Write-Output 'CLOUD PASS: Linux DS and four Windows clients, two rounds, direct public UDP'
} finally {
    $env:COLGAME_LOBBY_URL = $oldUrl
}
