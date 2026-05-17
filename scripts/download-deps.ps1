$ErrorActionPreference = 'Stop'

$jobs = @(
    'download-zig.ps1',
    'download-ghostty.ps1',
    'download-lite-xl.ps1'
) | ForEach-Object {
    $script = "$PSScriptRoot\$_"
    Start-Job -ScriptBlock { & $using:script }
}

$jobs | Receive-Job -Wait -AutoRemoveJob
