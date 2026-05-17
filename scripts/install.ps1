param(
    [string]$LiteXLDir = "",
    [switch]$Debug,
    [switch]$NoPdb
)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path $PSScriptRoot -Parent
$BuildDir = if ($Debug) { "$RepoRoot\build\debug" } else { "$RepoRoot\build\release" }

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
$buildArgs = @()
if ($Debug) { $buildArgs += '-Debug' }
& "$PSScriptRoot\build.ps1" @buildArgs

# ---------------------------------------------------------------------------
# Verify build artifacts
# ---------------------------------------------------------------------------
$DllMain = "$BuildDir\libterminal.x86_64-windows.dll"
$DllPdb  = "$BuildDir\libterminal.x86_64-windows.pdb"
$InitLua = "$RepoRoot\plugins\terminal\init.lua"

foreach ($f in $DllMain, $InitLua) {
    if (-not (Test-Path $f)) {
        Write-Error "Missing build artifact: $f"
        exit 1
    }
}

# ---------------------------------------------------------------------------
# Locate lite-xl
# ---------------------------------------------------------------------------
function Find-LiteXL {
    $cmd = Get-Command lite-xl -ErrorAction SilentlyContinue
    if ($cmd) { return (Split-Path $cmd.Source -Parent) }

    $candidates = @(
        "$env:LOCALAPPDATA\Programs\lite-xl",
        "$env:LOCALAPPDATA\lite-xl",
        "C:\Program Files\lite-xl",
        "C:\Program Files (x86)\lite-xl",
        "$env:USERPROFILE\scoop\apps\lite-xl\current",
        "$env:ProgramData\scoop\apps\lite-xl\current"
    )
    foreach ($dir in $candidates) {
        if (Test-Path "$dir\lite-xl.exe") { return $dir }
    }

    $regPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($regPath in $regPaths) {
        if (-not (Test-Path $regPath)) { continue }
        Get-ChildItem $regPath -ErrorAction SilentlyContinue | ForEach-Object {
            $name = $_.GetValue("DisplayName")
            if ($name -match "lite.xl" -or $name -match "LiteXL") {
                $loc = $_.GetValue("InstallLocation")
                if ($loc -and (Test-Path "$loc\lite-xl.exe")) { return $loc }
            }
        }
    }

    return $null
}

if ($LiteXLDir -ne "") {
    if (-not (Test-Path "$LiteXLDir\lite-xl.exe")) {
        Write-Error "lite-xl.exe not found in: $LiteXLDir"
        exit 1
    }
    $ExeDir = $LiteXLDir
} else {
    $ExeDir = Find-LiteXL
}

# ---------------------------------------------------------------------------
# Decide plugin destination
# ---------------------------------------------------------------------------
$DestPluginDir = "$HOME\.config\lite-xl\plugins\terminal"

Write-Host ""
if ($ExeDir) {
    Write-Host "Found lite-xl:  $ExeDir\lite-xl.exe"
} else {
    Write-Host "lite-xl executable not found - installing anyway."
}
$mode = if ($Debug) { 'debug' } else { 'release' }
Write-Host "Build mode:     $mode"
Write-Host "Plugin target:  $DestPluginDir"
Write-Host ""

# ---------------------------------------------------------------------------
# Copy files
# ---------------------------------------------------------------------------
if (-not (Test-Path $DestPluginDir)) {
    New-Item -ItemType Directory -Path $DestPluginDir -Force | Out-Null
    Write-Host "Created $DestPluginDir"
}

$files = [System.Collections.Generic.List[hashtable]]@(
    @{ Src = $InitLua; Name = "init.lua" },
    @{ Src = $DllMain; Name = "libterminal.x86_64-windows.dll" }
)

if (-not $NoPdb -and (Test-Path $DllPdb)) {
    $files.Add(@{ Src = $DllPdb; Name = "libterminal.x86_64-windows.pdb" })
}

foreach ($f in $files) {
    $dest = "$DestPluginDir\$($f.Name)"
    Copy-Item $f.Src $dest -Force
    $size = (Get-Item $dest).Length
    Write-Host ("  Copied {0,-45} ({1:N0} KB)" -f $f.Name, ($size / 1KB))
}

Write-Host ""
Write-Host "Done."
