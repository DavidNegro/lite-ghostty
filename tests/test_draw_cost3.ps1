# test_draw_cost3.ps1
# Hypothesis: complex colorful screen + continuous updates causes FPS drop
#
# Phase 1 - complex colors, STATIC          (draw cost baseline)
# Phase 2 - simple screen, continuous 60Hz  (update frequency alone)
# Phase 3 - complex colors, continuous 60Hz (combination -- reproduces helix?)
#
# Watch FPS in another lite-xl view. Press Enter to advance each phase.

$e    = [char]27
$COLS = [Console]::WindowWidth
$ROWS = [Console]::WindowHeight

$FG        = @(214, 149, 180, 117, 203, 73, 143, 167)
$BG_MAIN   = 235
$BG_STATUS = 238

# Helpers using -f to avoid $e[...] being parsed as array indexing
function esc-move($r, $c)     { "{0}[{1};{2}H"                -f $e, $r, $c   }
function esc-color($fg, $bg)  { "{0}[38;5;{1}m{0}[48;5;{2}m"  -f $e, $fg, $bg }
function esc-fg($fg)          { "{0}[38;5;{1}m"                -f $e, $fg      }

function Draw-ComplexScreen {
    for ($r = 1; $r -le ($ROWS - 1); $r++) {
        [Console]::Write((esc-move $r 1))
        $buf = ""
        $c   = 0
        while ($c -lt $COLS) {
            $fg  = $FG[($r + [int]($c / 3)) % $FG.Length]
            $len = [Math]::Min(3, $COLS - $c)
            $buf += (esc-color $fg $BG_MAIN) + ("x" * $len)
            $c  += $len
        }
        [Console]::Write($buf)
    }
}

function Draw-SimpleScreen {
    for ($r = 1; $r -le ($ROWS - 1); $r++) {
        [Console]::Write((esc-move $r 1) + (esc-color 15 $BG_MAIN) + ("x" * $COLS))
    }
}

function Update-Status($msg) {
    $pad = $msg.PadRight($COLS)
    [Console]::Write((esc-move $ROWS 1) + (esc-color 15 $BG_STATUS) + $pad)
}

function Wait-Enter($label) {
    Update-Status ("[$label]  Press Enter for next phase...")
    $null = [Console]::ReadLine()
}

# Enter alt screen, hide cursor, clear
[Console]::Write(("{0}[?1049h{0}[?25l{0}[2J" -f $e))

try {
    # Phase 1: complex screen, no updates
    Draw-ComplexScreen
    Wait-Enter "Phase 1: complex screen / STATIC"

    # Phase 2: simple screen, continuous updates
    Draw-SimpleScreen
    Update-Status "[Phase 2: simple screen / continuous 60Hz -- watch FPS]"
    $i  = 0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 10) {
        [Console]::Write((esc-move 1 1) + (esc-color 15 $BG_MAIN) + "$i  ")
        $i++
        Start-Sleep -Milliseconds 16
    }

    # Phase 3: complex screen, continuous updates
    Draw-ComplexScreen
    Update-Status "[Phase 3: complex screen / continuous 60Hz -- watch FPS]"
    $i  = 0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 10) {
        $col = ($i % ($COLS - 1)) + 1
        $fg  = $FG[$i % $FG.Length]
        [Console]::Write((esc-move 10 $col) + (esc-color $fg $BG_MAIN) + "X")
        [Console]::Write((esc-move $ROWS 1) + (esc-color 15 $BG_STATUS) + "tick:$i  ")
        $i++
        Start-Sleep -Milliseconds 16
    }

    Update-Status "Done. Press Enter to exit."
    $null = [Console]::ReadLine()

} finally {
    [Console]::Write(("{0}[?25h{0}[?1049l{0}[0m" -f $e))
}
