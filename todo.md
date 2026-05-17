# lite-ghostty — known gaps and future work

## Rendering attributes

### Underline variants
- Any non-zero `style.underline` value (single, double, curly, dotted, dashed)
  is collapsed to a plain boolean in the C bridge (`style.underline != 0`).
- All underline styles look identical: a thin rect at the bottom of the line.
- **Fix required**: expose `style.underline` as an integer in `run[12]` and
  draw the appropriate decoration per variant.

### Underline color
- SGR 58 sets a dedicated underline color independent of the foreground color.
- Not read from `GhosttyStyle` in the C bridge; not passed to Lua.
- Underlines always use the run's foreground color.

### Faint / dim (SGR 2)
- `GhosttyStyle` has a `faint` field but it is not read in the C bridge.
- Not passed to Lua; not rendered.

### Blink (SGR 5 / 6)
- `GhosttyStyle` has a `blink` field but it is not read in the C bridge.
- Implementing blink would also require animation support (time-based toggling
  of visibility, similar to cursor blink).

### Strikethrough (SGR 9)
- `GhosttyStyle` has a `strikethrough` field but it is not read in the C bridge.
- Would be drawn as a horizontal rect at mid-line height.

### Overline (SGR 53)
- `GhosttyStyle` has an `overline` field but it is not read in the C bridge.
- Would be drawn as a horizontal rect at the top of the line.

---

## C bridge gaps

The attributes above require changes to `src/libterminal.c` in `l_terminal_lines`:

1. Read the missing fields from `GhosttyStyle` (faint, blink, strikethrough,
   overline, underline style enum, underline color).
2. Push them as additional fields on each run table (currently indices 1–14).
3. Update `same_style` to include the new fields so runs split correctly.

---

## Terminal features

### File drag-and-drop
- lite-xl's `RootView:on_file_dropped` first calls `active_view:on_file_dropped(filename, x, y)`.
  If that returns a truthy value the drop is consumed; otherwise it falls through to
  `core.open_doc(filename)`, which fails silently on binary files (images, etc.).
- `TerminalView` does not override `on_file_dropped`, so drops always fall through.
- **Fix**: implement `TerminalView:on_file_dropped` returning `true`. Send the
  shell-quoted path as text input to the PTY (e.g. `'"/path/to/file" '`) so it
  appears at the shell prompt ready to use — enough for workflows like
  `claude image.png` or `less file.txt`.
- **Limitation**: this pastes the file *path*, not the file contents. Embedding
  binary data (e.g. inline image protocol) would require additional terminal and
  shell-side support beyond what this hook provides.

### Bell (BEL / `\x07`)
- ghostty-vt exposes no bell callback or query — not implementable without
  changes to the upstream library.

---

## Architecture / performance

### Per-view redraw cost
- lite-xl has no per-view damage tracking. Any `core.redraw = true` redraws
  all visible views, including the terminal, even when terminal content is
  unchanged.
- Full-screen TUI apps (Helix, lazygit, …) paint every cell with explicit
  colors, so each terminal redraw emits many `draw_rect` + `draw_text` C calls.
- **No fix possible inside the plugin.** Would require dirty-rectangle support
  at the lite-xl renderer or root-view level.

### Invisible-run tx_x stale state
- When a run with `invisible=true` is encountered in the fast path, the
  previous text group is flushed (`flush_tx()`) but `tx_x`, `tx_w`, `tx_fnt`
  are not reset.
- If the run immediately after the invisible one has the same font/color/underline
  as the old group it incorrectly merges, drawing text at the old group's x
  position instead of past the invisible run.
- Invisible text is extremely rare in practice so this does not manifest, but a
  proper fix would reset `tx_x = x` and `tx_w = 0` after flushing for
  invisible runs.
