$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$python = (Get-Command python -ErrorAction Stop).Source
$tunnel = $null
try {
    if (Test-Path -LiteralPath './frpc.toml') {
        if (-not (Test-Path -LiteralPath './frpc.exe')) { throw 'Place the matching Windows x64 frpc.exe in this directory first. See README.md.' }
        $tunnel = Start-Process -FilePath (Join-Path $PSScriptRoot 'frpc.exe') -ArgumentList @('-c', 'frpc.toml') -WorkingDirectory $PSScriptRoot -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $PSScriptRoot 'tunnel.log') -RedirectStandardError (Join-Path $PSScriptRoot 'tunnel-error.log')
        Start-Sleep -Seconds 2
        if ($tunnel.HasExited) { throw 'The public tunnel failed to start. Check tunnel-error.log.' }
    }
    Write-Host 'Starting demo lobby. Keep this window open; use Ctrl+C to stop the lobby and its DS processes.'
    & $python lobby.py --config lobby.json
    if ($LASTEXITCODE -ne 0) { throw 'Lobby exited with an error' }
} finally {
    if ($tunnel -and -not $tunnel.HasExited) { Stop-Process -Id $tunnel.Id }
}
