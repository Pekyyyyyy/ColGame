param(
    [string]$Godot = '',
    [string[]]$Probes = @('physics_probe', 'lives_probe', 'gameplay_probe', 'platform_probe', 'rules_probe', 'action_probe', 'items_probe', 'item_lab_probe', 'map_probe', 'map_library_probe', 'terrain_probe', 'terrain_art_probe', 'ai_probe', 'wander_probe', 'navigation_probe')
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$testData = Join-Path $projectRoot 'build/test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
foreach ($probe in $Probes) {
    $arguments = @('--headless', '--path', ('"' + $projectRoot + '"'), '--log-file', "build/$probe.log")
    if ($probe -eq 'rules_probe') { $arguments += @('--script', "res://tests/$probe.gd") }
    else { $arguments += "res://tests/$probe.tscn" }
    $process = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
    try {
        if (-not $process.WaitForExit(30000)) { throw "Gameplay timeout: $probe" }
        $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/$probe.log")
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($process.ExitCode -ne 0 -or $errors.Count -gt 0) { throw "Gameplay failure: $probe $($errors[0])" }
        if ($log -notmatch 'PASS|"passed":true') { throw "No completion marker: $probe" }
        Write-Output "$probe PASS"
    } finally {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id }
    }
}
