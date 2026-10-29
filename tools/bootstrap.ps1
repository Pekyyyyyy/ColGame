param([string]$Godot = '')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$version = & $Godot --version
if ($version -notmatch '^4\.7\.2\.') { throw "Expected Godot 4.7.2, got $version" }
$lock = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'dependencies.lock.json') | ConvertFrom-Json
$runtime = Join-Path $projectRoot $lock.rapier.runtime
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $runtime).Hash.ToLowerInvariant() -ne $lock.rapier.runtime_sha256) { throw 'Rapier runtime checksum mismatch' }
New-Item -ItemType Directory -Force -Path (Join-Path $projectRoot 'build') | Out-Null
Set-Content -LiteralPath (Join-Path $projectRoot 'build/.gdignore') -Value ''
# Fresh Godot caches need a second scan to resolve the vendored global classes.
for ($pass = 1; $pass -le 2; $pass++) {
    $logPath = Join-Path $projectRoot "build/import-$pass.log"
    & $Godot --headless --editor --path $projectRoot --import --quit --log-file $logPath *> (Join-Path $projectRoot "build/import-$pass-output.log")
    if ($LASTEXITCODE -ne 0) { throw "Godot import failed (pass $pass)" }
}
$log = Get-Content -Raw -LiteralPath $logPath
if ($log -match 'SCRIPT ERROR|Parse Error|Compile Error') { throw "Import diagnostics in $logPath" }
Write-Output "BOOTSTRAP PASS: $version"
