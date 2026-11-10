param([string]$Godot = '', [switch]$DownloadTemplates, [switch]$Dedicated)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$lock = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'dependencies.lock.json') | ConvertFrom-Json
$templates = Join-Path $projectRoot 'build/templates'
if ($DownloadTemplates) {
    $archivePath = Join-Path $projectRoot 'build/dependencies/Godot_v4.7.2-stable_export_templates.tpz'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $archivePath),$templates | Out-Null
    if (-not (Test-Path -LiteralPath $archivePath)) {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $lock.export_templates.url -OutFile $archivePath
    }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archivePath).Hash.ToLowerInvariant() -ne $lock.export_templates.sha256) { throw 'Export template checksum mismatch' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        foreach ($member in $lock.export_templates.members) {
            $entry = $archive.GetEntry($member)
            if (-not $entry) { throw "Missing template $member" }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $templates $entry.Name), $true)
        }
    } finally { $archive.Dispose() }
}
if (-not (Test-Path -LiteralPath (Join-Path $templates 'windows_release_x86_64.exe'))) { throw 'Run with -DownloadTemplates first, or place verified templates in build/templates.' }
$destination = Join-Path $projectRoot $(if ($Dedicated) { 'dist/windows-server' } else { 'dist/windows' })
$preset = if ($Dedicated) { 'Windows DS' } else { 'Windows Desktop' }
New-Item -ItemType Directory -Force -Path $destination | Out-Null
& $Godot --headless --path $projectRoot --export-release $preset
if ($LASTEXITCODE -ne 0) { throw 'Windows export failed' }
Copy-Item -LiteralPath (Join-Path $projectRoot 'THIRD_PARTY_NOTICES.md') -Destination $destination
Copy-Item -LiteralPath (Join-Path $projectRoot $(if ($Dedicated) { 'docs/windows-server-readme.txt' } else { 'docs/windows-readme.txt' })) -Destination (Join-Path $destination 'README.txt')
$licenses = Join-Path $destination 'licenses'
New-Item -ItemType Directory -Force -Path $licenses | Out-Null
& $Godot --headless --path $projectRoot --log-file (Join-Path $projectRoot 'build/notices.log') --script res://tools/write_notices.gd
if ($LASTEXITCODE -ne 0) { throw 'Could not generate engine license notices' }
Copy-Item -LiteralPath (Join-Path $projectRoot 'build/GODOT_COPYRIGHT.txt') -Destination $licenses
Copy-Item -LiteralPath (Join-Path $projectRoot 'addons/netfox/LICENSE') -Destination (Join-Path $licenses 'netfox.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'addons/godot-rapier2d/LICENSE') -Destination (Join-Path $licenses 'godot-rapier2d.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'addons/beehave/LICENSE') -Destination (Join-Path $licenses 'beehave.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'addons/godot_state_charts/LICENSE') -Destination (Join-Path $licenses 'godot-state-charts.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/feedback/audio/License.txt') -Destination (Join-Path $licenses 'kenney-impact-sounds.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/feedback/particles/License.txt') -Destination (Join-Path $licenses 'kenney-particle-pack.txt')
Copy-Item -LiteralPath (Join-Path $projectRoot 'assets/audio/Kenney-License.txt') -Destination (Join-Path $licenses 'kenney-interface-sounds.txt')
Write-Output "Export ready: $destination"
