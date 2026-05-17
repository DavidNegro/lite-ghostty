# Download Zig into build/deps/zig/
# Run from the repo root:  .\scripts\download-zig.ps1

$ErrorActionPreference = 'Stop'

$ZigVersion = "0.15.2"
$ZigUrl     = "https://ziglang.org/download/$ZigVersion/zig-x86_64-windows-$ZigVersion.zip"
$ZipPath    = "$env:TEMP\zig-$ZigVersion.zip"
$DepsDir    = "$PSScriptRoot\..\build\deps"
$ExtractDir = "$DepsDir\zig-x86_64-windows-$ZigVersion"
$DestDir    = "$DepsDir\zig"

if (Test-Path $DestDir) {
    Write-Host "Zig already present at $DestDir"
    exit 0
}

New-Item -ItemType Directory -Force $DepsDir | Out-Null

Write-Host "Downloading Zig $ZigVersion ..."
curl.exe --fail --location --no-progress-meter --output $ZipPath $ZigUrl
if ($LASTEXITCODE -ne 0) {
    Write-Error "curl.exe failed (exit $LASTEXITCODE). The URL may not exist for version $ZigVersion."
    Write-Host "Check available versions at: https://ziglang.org/download/"
    exit 1
}

Write-Host "Extracting ..."
if (Test-Path $ExtractDir) { Remove-Item $ExtractDir -Recurse -Force }
tar -xf $ZipPath -C $DepsDir
Remove-Item $ZipPath

if (-not (Test-Path $ExtractDir)) {
    Write-Error "Expected extract directory not found: $ExtractDir"
    Write-Host "Contents of build/deps/:"
    Get-ChildItem $DepsDir -Directory | Select-Object Name
    exit 1
}

Move-Item $ExtractDir $DestDir

$ZigExe = "$DestDir\zig.exe"
if (Test-Path $ZigExe) {
    Write-Host "Done. Zig version: $(& $ZigExe version)"
    Write-Host "Executable: $ZigExe"
} else {
    Write-Error "zig.exe not found at: $ZigExe"
    exit 1
}
