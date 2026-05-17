# test_draw_cost2.ps1
# Fills the terminal with dense colored content (like test_draw_cost.ps1),
# then periodically redraws a small number of rows — simulating what a TUI
# like helix does when LSP/background tasks produce small screen updates.
#
# Adjust $dirty_rows_per_tick and $tick_ms to find the threshold that
# reproduces the helix FPS drop.
#
# Run inside a terminal tab:  pwsh -File tests\test_draw_cost2.ps1

param(
    [int]$dirty_rows_per_tick = 2,    # rows updated each tick (try 1, 2, 5, all)
    [int]$tick_ms             = 16    # update interval ms  (~60 fps of output)
)

$e = [char]0x1B

function Reset  { "${e}[0m" }
function Fg     { param($n) "${e}[38;5;${n}m" }
function Bg     { param($n) "${e}[48;5;${n}m" }
function Bold   { "${e}[1m" }
function Italic { "${e}[3m" }
function Under  { "${e}[4m" }

$cols = $Host.UI.RawUI.WindowSize.Width
$rows = $Host.UI.RawUI.WindowSize.Height - 2

$pairs = @(
    @(15,0),@(0,15),@(196,22),@(46,52),@(226,18),@(51,53),@(201,17),
    @(231,88),@(82,236),@(208,235),@(39,237),@(220,238),@(105,16),
    @(154,240),@(255,9),@(9,255),@(214,234),@(48,239),@(199,19),@(87,241)
)
$np = $pairs.Count
$words = @(
    "fn","let","mut","if","else","match","use","mod","pub","impl",
    "for","in","while","return","self","true","false","str","i32","u64",
    "Vec","Some","None","Ok","Err","()","->","{}","[]","::","=>","..",
    '"\x1b"',"0x1B","128u8","|x|","path","core","std","fmt"
)
$nw = $words.Count

function Build-Row {
    param([int]$row_index, [int]$seed)
    $sb = [System.Text.StringBuilder]::new(512)
    [void]$sb.Append("${e}[$($row_index+1);1H")
    $col = 0; $ti = $seed
    while ($col -lt $cols) {
        $p = $pairs[$ti % $np]; $w = $words[$ti % $nw]
        [void]$sb.Append("$(Fg $p[0])$(Bg $p[1])$w$(Reset)")
        $col += $w.Length; $ti++
    }
    return $sb.ToString()
}

# --- initial full draw ---
[Console]::Write("${e}[2J${e}[H${e}[?25l")
$full = [System.Text.StringBuilder]::new(131072)
for ($r = 0; $r -lt $rows; $r++) {
    [void]$full.Append((Build-Row $r $r))
}
[Console]::Write($full.ToString())

# --- status bar ---
function Write-Status {
    param([string]$msg)
    [Console]::Write("${e}[$($rows+2);1H$(Bg 238)$(Fg 255)$(Bold)" +
                     $msg.PadRight($cols) + "$(Reset)")
}
Write-Status "  dirty=$dirty_rows_per_tick rows/tick  interval=${tick_ms}ms  press any key to stop"

# --- animation loop ---
$tick   = 0
$sw     = [Diagnostics.Stopwatch]::StartNew()

while (-not [Console]::KeyAvailable) {
    # Pick which rows to dirty this tick
    for ($d = 0; $d -lt $dirty_rows_per_tick; $d++) {
        $target_row = ($tick + $d) % $rows
        # Redraw that row with a shifted seed so content visibly changes
        [Console]::Write((Build-Row $target_row ($tick + $target_row)))
    }
    $tick++
    [Threading.Thread]::Sleep($tick_ms)
}

[void][Console]::ReadKey($true)
[Console]::Write("${e}[2J${e}[H${e}[?25h$(Reset)")
