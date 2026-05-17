$ErrorActionPreference = 'Stop'

$commit  = '6d089a544db53f3457374c2c406bccee80722cdf'
$zipName = "ghostty-$commit"
$url     = "https://github.com/ghostty-org/ghostty/archive/$commit.tar.gz"
$depsDir = "$PSScriptRoot\..\build\deps"
$destDir = "$depsDir\ghostty-src"
$tarPath = "$env:TEMP\ghostty-$commit.tar.gz"

if (Test-Path $destDir) {
    Write-Host "ghostty source already present at $destDir"
    exit 0
}

New-Item -ItemType Directory -Force $depsDir | Out-Null

Write-Host "Downloading ghostty $($commit.Substring(0,8)) ..."
curl.exe --fail --location --no-progress-meter --output $tarPath $url
if ($LASTEXITCODE -ne 0) { Write-Error "Download failed (exit $LASTEXITCODE)"; exit 1 }

Write-Host "Extracting ..."
tar -xzf $tarPath -C $depsDir
Remove-Item $tarPath

Move-Item "$depsDir\$zipName" $destDir
Write-Host "ghostty source ready at $destDir"
