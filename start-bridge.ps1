# Helper script to start the Antigravity Assist Bridge on Windows
param(
    [switch]$Tray
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if ($Tray) {
    $exe = Join-Path $PSScriptRoot "AgyAssistBridge.exe"
    if (-not (Test-Path $exe)) {
        & (Join-Path $PSScriptRoot "build-exe.ps1")
    }
    Start-Process -FilePath $exe
    Write-Host "Started AgyAssistBridge.exe in the Windows System Tray." -ForegroundColor Green
    exit 0
}

node server.mjs
