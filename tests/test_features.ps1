# lite-ghostty feature tests
# Run inside a terminal tab: pwsh -File tests\test_features.ps1

$e  = [char]0x1B
$ok = 0
$no = 0

function Sep  { Write-Host ("  " + ("-" * 54)) -ForegroundColor DarkGray }
function Pass { param($m); Write-Host "  [PASS] $m" -ForegroundColor Green;  $script:ok++ }
function Fail { param($m); Write-Host "  [FAIL] $m" -ForegroundColor Red;    $script:no++ }
function Info { param($m); Write-Host "  $m"         -ForegroundColor DarkGray }

function Clear-Input {
    while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) }
}

function Read-Raw {
    param([int]$ms = 400, [int]$max = 128)
    $sb = [System.Text.StringBuilder]::new()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms -and $sb.Length -lt $max) {
        if ([Console]::KeyAvailable) {
            $sb.Append([Console]::ReadKey($true).KeyChar) | Out-Null
            $sw.Restart()
        } else {
            [Threading.Thread]::Sleep(10)
        }
    }
    return $sb.ToString()
}

function Vis {
    param([string]$s)
    $s = $s -replace [char]0x1B, '<ESC>'
    $s = $s -replace [char]0x07, '<BEL>'
    $s = $s -replace [char]0x9C, '<ST>'
    $s = $s -replace [char]0x0D, '<CR>'
    $s = $s -replace [char]0x0A, '<LF>'
    return $s
}

Write-Host ""
Write-Host "  lite-ghostty feature tests" -ForegroundColor Cyan
Write-Host "  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Host ""

# --- 1. DA1 ------------------------------------------------------------------
Sep
Write-Host "  1 / DA1  (Primary Device Attributes)" -ForegroundColor Yellow
Clear-Input
[Console]::Write("${e}[c")
$r = Read-Raw -ms 500
if ($r -match '\[\?') {
    Pass (Vis $r)
} else {
    Fail "no CSI ? reply (got: $(Vis $r))"
}

# --- 2. XTVERSION ------------------------------------------------------------
Sep
Write-Host "  2 / XTVERSION  (Terminal identification)" -ForegroundColor Yellow
Clear-Input
[Console]::Write("${e}[>q")
$r = Read-Raw -ms 500 -max 128
if ($r -match 'lite-ghostty') {
    Pass (Vis $r)
} else {
    Fail "no DCS with 'lite-ghostty' (got: $(Vis $r))"
}

# --- 3. Focus events ---------------------------------------------------------
Sep
Write-Host "  3 / Focus events" -ForegroundColor Yellow

# [Console]::ReadKey only surfaces KEY_EVENT records. Focus events arrive as
# FOCUS_EVENT INPUT_RECORD (EventType=0x0010), which ReadKey silently skips.
# Use ReadConsoleInput via P/Invoke so we see all event types.
if (-not ('ConsoleInput' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class ConsoleInput {
    public const ushort KEY_EVENT   = 0x0001;
    public const ushort FOCUS_EVENT = 0x0010;
    [StructLayout(LayoutKind.Explicit, Size=20)]
    public struct INPUT_RECORD {
        [FieldOffset(0)]  public ushort EventType;
        [FieldOffset(4)]  public int    bKeyDown;
        [FieldOffset(8)]  public ushort wRepeatCount;
        [FieldOffset(10)] public ushort wVirtualKeyCode;
        [FieldOffset(4)]  public int    bSetFocus;
    }
    [DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] public static extern bool GetNumberOfConsoleInputEvents(IntPtr h, out uint n);
    [DllImport("kernel32.dll")] public static extern bool ReadConsoleInput(IntPtr h, [Out] INPUT_RECORD[] buf, uint len, out uint read);
    [DllImport("kernel32.dll")] public static extern bool FlushConsoleInputBuffer(IntPtr h);
}
'@
}

$hStdin = [ConsoleInput]::GetStdHandle(-10)
[ConsoleInput]::FlushConsoleInputBuffer($hStdin) | Out-Null
[Console]::Write("${e}[?1004h")
Write-Host ""
Info "Steps:"
Info "  a) Click a DIFFERENT lite-xl tab  (focus-out)"
Info "  b) Click BACK to this tab         (focus-in)"
Info "  c) Press Enter when done."
Write-Host ""

$hasIn   = $false
$hasOut  = $false
$running = $true
$buf_ir  = New-Object 'ConsoleInput+INPUT_RECORD[]' 16

while ($running) {
    $n = [uint32]0
    [ConsoleInput]::GetNumberOfConsoleInputEvents($hStdin, [ref]$n) | Out-Null
    if ($n -gt 0) {
        $read = [uint32]0
        $take = if ($n -gt 16) { [uint32]16 } else { $n }
        [ConsoleInput]::ReadConsoleInput($hStdin, $buf_ir, $take, [ref]$read) | Out-Null
        for ($i = 0; $i -lt [int]$read; $i++) {
            $rec = $buf_ir[$i]
            if ($rec.EventType -eq [ConsoleInput]::FOCUS_EVENT) {
                if ($rec.bSetFocus -ne 0) { $hasIn  = $true }
                else                       { $hasOut = $true }
            } elseif ($rec.EventType -eq [ConsoleInput]::KEY_EVENT -and
                      $rec.bKeyDown  -ne 0 -and
                      $rec.wVirtualKeyCode -eq 0x0D) {
                $running = $false
            }
        }
    } else {
        [Threading.Thread]::Sleep(10)
    }
}

[Console]::Write("${e}[?1004l")

if ($hasOut -and $hasIn) {
    Pass "focus-out + focus-in both received"
} elseif ($hasOut -or $hasIn) {
    Pass "partial: out=$hasOut in=$hasIn (switch tabs and back?)"
} else {
    Fail "no FOCUS_EVENT records received"
}

# --- Summary -----------------------------------------------------------------
Sep
Write-Host ""
$total = $ok + $no
if ($no -eq 0) {
    Write-Host "  $ok / $total automated tests passed." -ForegroundColor Green
} else {
    Write-Host "  $ok / $total passed,  $no failed." -ForegroundColor Yellow
}
Write-Host ""
Write-Host "  Manual checks:" -ForegroundColor DarkGray
Write-Host "    Scrolling    run 'dir /s C:\Windows\System32' then scroll with wheel" -ForegroundColor DarkGray
Write-Host "    Mouse        open helix, click to move cursor" -ForegroundColor DarkGray
Write-Host "    Mouse bypass Shift+click in plain shell should select, not forward" -ForegroundColor DarkGray
Write-Host "    Paste        multi-line Ctrl+Shift+V in helix insert mode" -ForegroundColor DarkGray
Write-Host ""
