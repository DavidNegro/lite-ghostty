$ErrorActionPreference = 'Stop'

$tag     = 'v2.1.8'
$zipName = 'lite-xl-2.1.8'
$url     = "https://github.com/lite-xl/lite-xl/archive/refs/tags/$tag.tar.gz"
$depsDir = "$PSScriptRoot\..\build\deps"
$destDir = "$depsDir\lite-xl-src"
$tarPath = "$env:TEMP\lite-xl-$tag.tar.gz"

if (Test-Path $destDir) {
    Write-Host "lite-xl source already present at $destDir"
    exit 0
}

New-Item -ItemType Directory -Force $depsDir | Out-Null

Write-Host "Downloading lite-xl $tag ..."
curl.exe --fail --location --no-progress-meter --output $tarPath $url
if ($LASTEXITCODE -ne 0) { Write-Error "Download failed (exit $LASTEXITCODE)"; exit 1 }

Write-Host "Extracting ..."
tar -xzf $tarPath -C $depsDir
Remove-Item $tarPath

Move-Item "$depsDir\$zipName" $destDir
Write-Host "lite-xl source ready at $destDir"
