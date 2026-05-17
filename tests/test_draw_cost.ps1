# test_draw_cost.ps1
# Fills the terminal with a static screen of densely colored text — many
# different fg/bg color changes per row, bold, italic, underline — similar
# to what a syntax-highlighted TUI (helix, lazygit, etc.) produces.
# Leave it on screen, then interact with other lite-xl elements and watch
# the FPS counter to test whether draw() cost increases with run density.

$e = [char]0x1B

function Reset  { "${e}[0m" }
function Fg     { param($n) "${e}[38;5;${n}m" }
function Bg     { param($n) "${e}[48;5;${n}m" }
function Bold   { "${e}[1m" }
function Italic { "${e}[3m" }
function Under  { "${e}[4m" }

# Clear screen and hide cursor
[Console]::Write("${e}[2J${e}[H${e}[?25l")

$cols  = $Host.UI.RawUI.WindowSize.Width
$rows  = $Host.UI.RawUI.WindowSize.Height - 1

# Palette of (fg, bg) pairs meant to produce a new run on every cell
$pairs = @(
    @(15,  0), @(0,  15), @(196, 22), @(46,  52), @(226, 18),
    @(51,  53), @(201, 17), @(231, 88), @(82,  236), @(208, 235),
    @(39,  237), @(220, 238), @(105, 16), @(154, 240), @(255, 9),
    @(9,  255), @(214, 234), @(48,  239), @(199, 19), @(87,  241)
)
$np = $pairs.Count

# Token types to cycle through — each gets a different attribute combo
$attrs = @(
    { Bold },                    # keyword
    { Italic },                  # string
    { Under },                   # function name
    { Bold; Italic },            # type
    { Reset }                    # plain
)
$na = $attrs.Count

# Build each row as a sequence of short tokens (2-4 chars) with distinct style
$words = @(
    "fn",  "let", "mut", "if",  "else", "match", "use",  "mod",
    "pub", "impl","for", "in",  "while","return","self", "true",
    "false","str","i32", "u64", "Vec",  "Some",  "None", "Ok",
    "Err",  "()",  "->",  "{}",  "[]",  "::",    "=>",  "..",
    '"\x1b"', "0x1B","128u8","|x|","path","core","std","fmt"
)
$nw = $words.Count

$sb = [System.Text.StringBuilder]::new(65536)

for ($row = 0; $row -lt $rows; $row++) {
    # Move cursor to start of row
    [void]$sb.Append("${e}[$($row+1);1H")
    $col = 0
    $ti  = $row   # token index offset per row for visual variety

    while ($col -lt $cols) {
        $p    = $pairs[$ti % $np]
        $word = $words[$ti % $nw]
        $attr = & $attrs[$ti % $na]

        $chunk = "$(Fg $p[0])$(Bg $p[1])$attr$word$(Reset)"
        [void]$sb.Append($chunk)
        $col += $word.Length
        $ti++
    }
}

# Status bar at the bottom
[void]$sb.Append("${e}[$($rows+1);1H")
[void]$sb.Append("$(Bg 238)$(Fg 255)$(Bold)")
[void]$sb.Append("  test_draw_cost  |  $($cols)x$($rows) terminal  |  press any key to exit  ".PadRight($cols))
[void]$sb.Append("$(Reset)")

[Console]::Write($sb.ToString())

# Wait for a keypress, then restore
[void][Console]::ReadKey($true)
[Console]::Write("${e}[2J${e}[H${e}[?25h$(Reset)")
