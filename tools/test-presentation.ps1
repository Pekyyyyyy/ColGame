param([string]$Godot = '')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'godot-path.ps1')
$Godot = Resolve-ColGameGodot $Godot
$projectRoot = Split-Path -Parent $PSScriptRoot
$testData = Join-Path $projectRoot 'build/test-userdata'
New-Item -ItemType Directory -Force -Path $testData | Out-Null
foreach ($probe in @('echo_probe', 'visibility_probe', 'presentation_probe', 'props_probe', 'spectator_probe', 'monster_animation_probe', 'scene_audio_probe')) {
    $arguments = @('--path', ('"' + $projectRoot + '"'), '--log-file', "build/$probe.log", "res://tests/$probe.tscn")
    if ($probe -in @('echo_probe', 'scene_audio_probe')) { $arguments = @('--headless') + $arguments }
    $process = Start-Process -FilePath $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden -Environment @{ APPDATA = $testData; LOCALAPPDATA = $testData }
    try {
        if (-not $process.WaitForExit(30000)) { throw "Presentation timeout: $probe" }
        $log = Get-Content -Raw -LiteralPath (Join-Path $projectRoot "build/$probe.log")
        $errors = @($log -split "`n" | Where-Object { $_ -match 'SCRIPT ERROR|^ERROR:' -and $_ -notmatch 'root certificate store' })
        if ($process.ExitCode -ne 0 -or $errors.Count -gt 0) { throw "Presentation failure: $probe $($errors[0])" }
        if ($log -notmatch 'PASS|"passed":true') { throw "No completion marker: $probe" }
        Write-Output "$probe PASS"
    } finally {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id }
    }
}
