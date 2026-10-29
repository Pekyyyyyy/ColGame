function Resolve-ColGameGodot([string]$Requested) {
    if ($Requested) { return (Resolve-Path -LiteralPath $Requested).Path }
    if ($env:GODOT_BIN) { return (Resolve-Path -LiteralPath $env:GODOT_BIN).Path }
    foreach ($commandName in @('godot', 'godot4')) {
        $command = Get-Command $commandName -ErrorAction SilentlyContinue
        if ($command) { return $command.Source }
    }
    $localEngine = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'engines/godot-4.7.2-dotnet/Godot_v4.7.2-stable_mono_win64_console.exe'
    if (Test-Path -LiteralPath $localEngine) { return $localEngine }
    throw 'Provide -Godot <path-to-Godot-4.7.2-console.exe> or set GODOT_BIN.'
}
