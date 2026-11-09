param([string]$Godot = '', [switch]$Probe)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$root = Split-Path -Parent $PSScriptRoot
$lock = Get-Content (Join-Path $root 'dependencies.lock.json') -Raw | ConvertFrom-Json
$runtime = Join-Path $root $lock.rapier.linux_runtime
if ((Get-FileHash $runtime).Hash.ToLowerInvariant() -ne $lock.rapier.linux_runtime_sha256) { throw 'Linux Rapier checksum mismatch' }
if (-not (Test-Path (Join-Path $root 'build/templates/linux_release.x86_64'))) { throw 'Extract the verified Linux release export template first' }
$destination = Join-Path $root $(if ($Probe) {'dist/linux-probe'} else {'dist/linux-server'})
New-Item -ItemType Directory -Force $destination | Out-Null
& $Godot --headless --path $root --export-release $(if ($Probe) {'Linux DS Probe'} else {'Linux DS'})
if ($LASTEXITCODE -ne 0) { throw 'Linux DS export failed' }
Copy-Item (Join-Path $root 'THIRD_PARTY_NOTICES.md') $destination
$licenses = Join-Path $destination 'licenses'
New-Item -ItemType Directory -Force $licenses | Out-Null
& $Godot --headless --path $root --script res://tools/write_notices.gd
if ($LASTEXITCODE -ne 0) { throw 'License generation failed' }
Copy-Item (Join-Path $root 'build/GODOT_COPYRIGHT.txt') $licenses
foreach ($addon in @('netfox','godot-rapier2d','beehave','godot-state-charts')) {
    $directory = if ($addon -eq 'godot-state-charts') {'godot_state_charts'} else {$addon}
    Copy-Item (Join-Path $root "addons/$directory/LICENSE") (Join-Path $licenses "$addon.txt")
}
Write-Output "Linux DS export ready: $destination"
