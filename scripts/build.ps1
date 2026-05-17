param([switch]$Debug)

$ErrorActionPreference = 'Stop'

$root       = "$PSScriptRoot\.."
$depsDir    = "$root\build\deps"
$zigExe     = "$depsDir\zig\zig.exe"
$ghosttyDir = "$depsDir\ghostty-src"
$litexlDir  = "$depsDir\lite-xl-src"

$zigOptimize = if ($Debug) { 'Debug' }       else { 'ReleaseFast' }
$ccOptimize  = if ($Debug) { '-O0' }         else { '-O2' }
$zigOutDir   = if ($Debug) { 'zig-out-debug'} else { 'zig-out-release' }
$buildDir    = if ($Debug) { "$root\build\debug" } else { "$root\build\release" }

if (-not (Test-Path $zigExe)) {
    Write-Error "Zig not found at $zigExe. Run scripts\download-zig.ps1 first."
    exit 1
}

Write-Host "Using Zig $(& $zigExe version) [$zigOptimize]"

if (-not (Test-Path $ghosttyDir)) {
    Write-Error "ghostty source not found. Run scripts\download-deps.ps1 first."
    exit 1
}
if (-not (Test-Path $litexlDir)) {
    Write-Error "lite-xl source not found. Run scripts\download-deps.ps1 first."
    exit 1
}

# Build ghostty-vt-static.lib into a mode-specific prefix so debug and release coexist.
$staticLib = "$ghosttyDir\$zigOutDir\lib\ghostty-vt-static.lib"
if (Test-Path $staticLib) {
    Write-Host "ghostty-vt-static.lib [$zigOptimize] already built, skipping."
} else {
    Write-Host "Building ghostty-vt-static.lib [$zigOptimize] ..."
    Push-Location $ghosttyDir
    try {
        & $zigExe build "-Demit-lib-vt=true" "-Dsimd=false" "-Doptimize=$zigOptimize" "--prefix" $zigOutDir
        if ($LASTEXITCODE -ne 0) { Write-Error "zig build -Demit-lib-vt failed"; exit 1 }
    } finally {
        Pop-Location
    }
}

$ghosttyIncludes = "$ghosttyDir\$zigOutDir\include"
$luaIncludes     = "$litexlDir\resources\include"

New-Item -ItemType Directory -Force $buildDir | Out-Null
$outDll = "$buildDir\libterminal.x86_64-windows.dll"

Write-Host "Building libterminal.x86_64-windows.dll [$zigOptimize] ..."
& $zigExe cc `
    -target x86_64-windows-gnu `
    -shared `
    -std=c11 `
    $ccOptimize `
    -g `
    -DGHOSTTY_STATIC `
    -DWIN32 `
    -D_WINDOWS `
    "-I$luaIncludes" `
    "-I$ghosttyIncludes" `
    -o $outDll `
    "$root\src\libterminal.c" `
    $staticLib `
    -lkernel32 `
    -luser32 `
    -lntdll

if ($LASTEXITCODE -ne 0) { Write-Error "zig cc failed"; exit 1 }
Write-Host "Done: $outDll"
