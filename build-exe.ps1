# Builds bridge\AgyAssistBridge.exe using the built-in .NET Framework 4.x C# compiler (no VS/SDK required)
$ErrorActionPreference = "Stop"

$Csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $Csc)) {
    $Csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
if (-not (Test-Path $Csc)) {
    throw "Could not find csc.exe (.NET Framework 4.x)."
}

$BridgeDir = $PSScriptRoot
$Source = Join-Path $BridgeDir "tray\AgyAssistBridge.cs"
$IconPath = Join-Path $BridgeDir "tray\app.ico"
$Output = Join-Path $BridgeDir "AgyAssistBridge.exe"

$iconArgs = @()
if (Test-Path $IconPath) {
    $iconArgs = @("/win32icon:`"$IconPath`"")
}

& $Csc /nologo /target:winexe /optimize+ `
    @iconArgs `
    /r:System.Windows.Forms.dll `
    /r:System.Drawing.dll `
    /r:System.Web.Extensions.dll `
    /out:"$Output" `
    "$Source"

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host "Built $Output" -ForegroundColor Green
