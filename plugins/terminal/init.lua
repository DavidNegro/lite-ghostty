-- mod-version:3
local core = require "core"
local config = require "core.config"
local command = require "core.command"
local style = require "core.style"
local common = require "core.common"
local View = require "core.view"
local keymap = require "core.keymap"
local StatusView = require "core.statusview"

local terminal_native = require "plugins.terminal.libterminal"

-- Find the best available shell: PowerShell 7 → Windows PowerShell → COMSPEC
local function find_powershell()
  local candidates = {
    os.getenv("PROGRAMFILES")  and (os.getenv("PROGRAMFILES")  .. "\\PowerShell\\7\\pwsh.exe"),
    os.getenv("PROGRAMW6432")  and (os.getenv("PROGRAMW6432")  .. "\\PowerShell\\7\\pwsh.exe"),
    "C:\\Program Files\\PowerShell\\7\\pwsh.exe",
    os.getenv("WINDIR") and (os.getenv("WINDIR") .. "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"),
    "C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe",
  }
  for _, p in ipairs(candidates) do
    if p then
      local f = io.open(p, "rb")
      if f then f:close(); return p end
    end
  end
  return nil
end

local powershell_exe  = find_powershell()
local default_shell   = powershell_exe or os.getenv("COMSPEC") or "C:\\Windows\\System32\\cmd.exe"

local default_config = {
  -- Pressing this key and ctrl will pass the shortcut to lite-xl instead of the terminal.
  -- Set to nil to disable.
  inversion_key = "shift",
  -- Lua pattern for shortcuts to pass to lite-xl.  nil = all go to terminal.
  omit_escapes = nil,
  -- Shell to launch.
  shell = default_shell,
  -- The amount of time between autoscroll ticks when dragging selection offscreen.
  scrolling_speed = 0.01,
  -- Scrollback buffer size in lines.
  scrollback_limit = 10000,
  -- Which panel to open terminals in: "top", "bottom", "left", "right".
  -- If the root layout already has a split in that direction the terminal tab
  -- is added there; otherwise a new split is created.
  split = "bottom",
  -- Terminal font (must be monospace).
  font = style.code_font,
  -- Padding (pixels) inside the terminal widget.
  padding = { x = 0, y = 0 },
  -- Default background color (when not overridden by shell).
  background = style.background or { common.color "#000000" },
  -- Default text color (when not overridden by shell).
  text = style.syntax and style.syntax.normal or { common.color "#FFFFFF" },
  -- Show bold text in brighter palette colors.
  bold_text_in_bright_colors = true,
  -- Set to 0 to disable automatic contrast adjustment.
  minimum_contrast_ratio = 3,

  -- 256-color palette.
  colors = {
    [  0] = { common.color "#000000" }, [  1] = { common.color "#aa0000" }, [  2] = { common.color "#44aa44" }, [  3] = { common.color "#aa5500" }, [  4] = { common.color "#0039aa" },
    [  5] = { common.color "#aa22aa" }, [  6] = { common.color "#1a92aa" }, [  7] = { common.color "#aaaaaa" }, [  8] = { common.color "#777777" }, [  9] = { common.color "#ff8787" },
    [ 10] = { common.color "#4ce64c" }, [ 11] = { common.color "#ded82c" }, [ 12] = { common.color "#295fcc" }, [ 13] = { common.color "#cc58cc" }, [ 14] = { common.color "#4ccce6" },
    [ 15] = { common.color "#ffffff" },
    [ 16] = { common.color "#000000" }, [ 17] = { common.color "#00005f" }, [ 18] = { common.color "#000087" }, [ 19] = { common.color "#0000af" },
    [ 20] = { common.color "#0000d7" }, [ 21] = { common.color "#0000ff" }, [ 22] = { common.color "#005f00" }, [ 23] = { common.color "#005f5f" }, [ 24] = { common.color "#005f87" },
    [ 25] = { common.color "#005faf" }, [ 26] = { common.color "#005fd7" }, [ 27] = { common.color "#005fff" }, [ 28] = { common.color "#008700" }, [ 29] = { common.color "#00875f" },
    [ 30] = { common.color "#008787" }, [ 31] = { common.color "#0087af" }, [ 32] = { common.color "#0087d7" }, [ 33] = { common.color "#0087ff" }, [ 34] = { common.color "#00af00" },
    [ 35] = { common.color "#00af5f" }, [ 36] = { common.color "#00af87" }, [ 37] = { common.color "#00afaf" }, [ 38] = { common.color "#00afd7" }, [ 39] = { common.color "#00afff" },
    [ 40] = { common.color "#00d700" }, [ 41] = { common.color "#00d75f" }, [ 42] = { common.color "#00d787" }, [ 43] = { common.color "#00d7af" }, [ 44] = { common.color "#00d7d7" },
    [ 45] = { common.color "#00d7ff" }, [ 46] = { common.color "#00ff00" }, [ 47] = { common.color "#00ff5f" }, [ 48] = { common.color "#00ff87" }, [ 49] = { common.color "#00ffaf" },
    [ 50] = { common.color "#00ffd7" }, [ 51] = { common.color "#00ffff" }, [ 52] = { common.color "#5f0000" }, [ 53] = { common.color "#5f005f" }, [ 54] = { common.color "#5f0087" },
    [ 55] = { common.color "#5f00af" }, [ 56] = { common.color "#5f00d7" }, [ 57] = { common.color "#5f00ff" }, [ 58] = { common.color "#5f5f00" }, [ 59] = { common.color "#5f5f5f" },
    [ 60] = { common.color "#5f5f87" }, [ 61] = { common.color "#5f5faf" }, [ 62] = { common.color "#5f5fd7" }, [ 63] = { common.color "#5f5fff" }, [ 64] = { common.color "#5f8700" },
    [ 65] = { common.color "#5f875f" }, [ 66] = { common.color "#5f8787" }, [ 67] = { common.color "#5f87af" }, [ 68] = { common.color "#5f87d7" }, [ 69] = { common.color "#5f87ff" },
    [ 70] = { common.color "#5faf00" }, [ 71] = { common.color "#5faf5f" }, [ 72] = { common.color "#5faf87" }, [ 73] = { common.color "#5fafaf" }, [ 74] = { common.color "#5fafd7" },
    [ 75] = { common.color "#5fafff" }, [ 76] = { common.color "#5fd700" }, [ 77] = { common.color "#5fd75f" }, [ 78] = { common.color "#5fd787" }, [ 79] = { common.color "#5fd7af" },
    [ 80] = { common.color "#5fd7d7" }, [ 81] = { common.color "#5fd7ff" }, [ 82] = { common.color "#5fff00" }, [ 83] = { common.color "#5fff5f" }, [ 84] = { common.color "#5fff87" },
    [ 85] = { common.color "#5fffaf" }, [ 86] = { common.color "#5fffd7" }, [ 87] = { common.color "#5fffff" }, [ 88] = { common.color "#870000" }, [ 89] = { common.color "#87005f" },
    [ 90] = { common.color "#870087" }, [ 91] = { common.color "#8700af" }, [ 92] = { common.color "#8700d7" }, [ 93] = { common.color "#8700ff" }, [ 94] = { common.color "#875f00" },
    [ 95] = { common.color "#875f5f" }, [ 96] = { common.color "#875f87" }, [ 97] = { common.color "#875faf" }, [ 98] = { common.color "#875fd7" }, [ 99] = { common.color "#875fff" },
    [100] = { common.color "#878700" }, [101] = { common.color "#87875f" }, [102] = { common.color "#878787" }, [103] = { common.color "#8787af" }, [104] = { common.color "#8787d7" },
    [105] = { common.color "#8787ff" }, [106] = { common.color "#87af00" }, [107] = { common.color "#87af5f" }, [108] = { common.color "#87af87" }, [109] = { common.color "#87afaf" },
    [110] = { common.color "#87afd7" }, [111] = { common.color "#87afff" }, [112] = { common.color "#87d700" }, [113] = { common.color "#87d75f" }, [114] = { common.color "#87d787" },
    [115] = { common.color "#87d7af" }, [116] = { common.color "#87d7d7" }, [117] = { common.color "#87d7ff" }, [118] = { common.color "#87ff00" }, [119] = { common.color "#87ff5f" },
    [120] = { common.color "#87ff87" }, [121] = { common.color "#87ffaf" }, [122] = { common.color "#87ffd7" }, [123] = { common.color "#87ffff" }, [124] = { common.color "#af0000" },
    [125] = { common.color "#af005f" }, [126] = { common.color "#af0087" }, [127] = { common.color "#af00af" }, [128] = { common.color "#af00d7" }, [129] = { common.color "#af00ff" },
    [130] = { common.color "#af5f00" }, [131] = { common.color "#af5f5f" }, [132] = { common.color "#af5f87" }, [133] = { common.color "#af5faf" }, [134] = { common.color "#af5fd7" },
    [135] = { common.color "#af5fff" }, [136] = { common.color "#af8700" }, [137] = { common.color "#af875f" }, [138] = { common.color "#af8787" }, [139] = { common.color "#af87af" },
    [140] = { common.color "#af87d7" }, [141] = { common.color "#af87ff" }, [142] = { common.color "#afaf00" }, [143] = { common.color "#afaf5f" }, [144] = { common.color "#afaf87" },
    [145] = { common.color "#afafaf" }, [146] = { common.color "#afafd7" }, [147] = { common.color "#afafff" }, [148] = { common.color "#afd700" }, [149] = { common.color "#afd75f" },
    [150] = { common.color "#afd787" }, [151] = { common.color "#afd7af" }, [152] = { common.color "#afd7d7" }, [153] = { common.color "#afd7ff" }, [154] = { common.color "#afff00" },
    [155] = { common.color "#afff5f" }, [156] = { common.color "#afff87" }, [157] = { common.color "#afffaf" }, [158] = { common.color "#afffd7" }, [159] = { common.color "#afffff" },
    [160] = { common.color "#d70000" }, [161] = { common.color "#d7005f" }, [162] = { common.color "#d70087" }, [163] = { common.color "#d700af" }, [164] = { common.color "#d700d7" },
    [165] = { common.color "#d700ff" }, [166] = { common.color "#d75f00" }, [167] = { common.color "#d75f5f" }, [168] = { common.color "#d75f87" }, [169] = { common.color "#d75faf" },
    [170] = { common.color "#d75fd7" }, [171] = { common.color "#d75fff" }, [172] = { common.color "#d78700" }, [173] = { common.color "#d7875f" }, [174] = { common.color "#d78787" },
    [175] = { common.color "#d787af" }, [176] = { common.color "#d787d7" }, [177] = { common.color "#d787ff" }, [178] = { common.color "#d7af00" }, [179] = { common.color "#d7af5f" },
    [180] = { common.color "#d7af87" }, [181] = { common.color "#d7afaf" }, [182] = { common.color "#d7afd7" }, [183] = { common.color "#d7afff" }, [184] = { common.color "#d7d700" },
    [185] = { common.color "#d7d75f" }, [186] = { common.color "#d7d787" }, [187] = { common.color "#d7d7af" }, [188] = { common.color "#d7d7d7" }, [189] = { common.color "#d7d7ff" },
    [190] = { common.color "#d7ff00" }, [191] = { common.color "#d7ff5f" }, [192] = { common.color "#d7ff87" }, [193] = { common.color "#d7ffaf" }, [194] = { common.color "#d7ffd7" },
    [195] = { common.color "#d7ffff" }, [196] = { common.color "#ff0000" }, [197] = { common.color "#ff005f" }, [198] = { common.color "#ff0087" }, [199] = { common.color "#ff00af" },
    [200] = { common.color "#ff00d7" }, [201] = { common.color "#ff00ff" }, [202] = { common.color "#ff5f00" }, [203] = { common.color "#ff5f5f" }, [204] = { common.color "#ff5f87" },
    [205] = { common.color "#ff5faf" }, [206] = { common.color "#ff5fd7" }, [207] = { common.color "#ff5fff" }, [208] = { common.color "#ff8700" }, [209] = { common.color "#ff875f" },
    [210] = { common.color "#ff8787" }, [211] = { common.color "#ff87af" }, [212] = { common.color "#ff87d7" }, [213] = { common.color "#ff87ff" }, [214] = { common.color "#ffaf00" },
    [215] = { common.color "#ffaf5f" }, [216] = { common.color "#ffaf87" }, [217] = { common.color "#ffafaf" }, [218] = { common.color "#ffafd7" }, [219] = { common.color "#ffafff" },
    [220] = { common.color "#ffd700" }, [221] = { common.color "#ffd75f" }, [222] = { common.color "#ffd787" }, [223] = { common.color "#ffd7af" }, [224] = { common.color "#ffd7d7" },
    [225] = { common.color "#ffd7ff" }, [226] = { common.color "#ffff00" }, [227] = { common.color "#ffff5f" }, [228] = { common.color "#ffff87" }, [229] = { common.color "#ffffaf" },
    [230] = { common.color "#ffffd7" }, [231] = { common.color "#ffffff" }, [232] = { common.color "#080808" }, [233] = { common.color "#121212" }, [234] = { common.color "#1c1c1c" },
    [235] = { common.color "#262626" }, [236] = { common.color "#303030" }, [237] = { common.color "#3a3a3a" }, [238] = { common.color "#444444" }, [239] = { common.color "#4e4e4e" },
    [240] = { common.color "#585858" }, [241] = { common.color "#626262" }, [242] = { common.color "#6c6c6c" }, [243] = { common.color "#767676" }, [244] = { common.color "#808080" },
    [245] = { common.color "#8a8a8a" }, [246] = { common.color "#949494" }, [247] = { common.color "#9e9e9e" }, [248] = { common.color "#a8a8a8" }, [249] = { common.color "#b2b2b2" },
    [250] = { common.color "#bcbcbc" }, [251] = { common.color "#c6c6c6" }, [252] = { common.color "#d0d0d0" }, [253] = { common.color "#dadada" }, [254] = { common.color "#e4e4e4" },
    [255] = { common.color "#eeeeee" }
  },
}

local function set_config_default_values(c)
  for _, v in ipairs(c) do if v.path then v.default = default_config[v.path] end end
  return c
end

default_config.config_spec = set_config_default_values {
  name = "Terminal",
  { label = "Background Color",        description = "Terminal background color.",                               path = "background",              type = "COLOR"        },
  { label = "Text Color",              description = "Default text color.",                                      path = "text",                    type = "COLOR"        },
  { label = "Bold in Bright Colors",   description = "Show bold text with brighter palette colors.",             path = "bold_text_in_bright_colors", type = "TOGGLE"    },
  { label = "Minimum Contrast Ratio",  description = "Auto-adjust fg/bg contrast (0 = disabled).",              path = "minimum_contrast_ratio",  type = "NUMBER"       },
  { label = "Terminal Split",          description = "Panel where terminals open: top / bottom / left / right.",  path = "split",                   type = "STRING"       },
  { label = "Inversion Key",           description = "Hold with Ctrl to pass the shortcut to lite-xl.",         path = "inversion_key",           type = "STRING"       },
  { label = "Omit Shortcuts",          description = "Lua pattern of shortcuts passed to lite-xl.",             path = "omit_escapes",            type = "STRING"       },
  { label = "Scrolling Speed",         description = "Seconds per line during off-screen drag scroll.",         path = "scrolling_speed",         type = "NUMBER"       },
  { label = "Shell",                   description = "Shell executable path.",                                  path = "shell",                   type = "STRING"       },
  { label = "Scrollback Buffer",       description = "Lines to keep in scrollback history.",                    path = "scrollback_limit",        type = "NUMBER"       },
  { label = "Change Other Options",    description = "Edit the color palette and other options in user module.",
    icon = "PLATFORM", type = "BUTTON", on_click = "core:open-user-module", path = "" },
}

config.plugins.terminal = common.merge(default_config, config.plugins.terminal)
if not config.plugins.terminal.bold_font then
  config.plugins.terminal.bold_font = config.plugins.terminal.font:copy(
    style.code_font:get_size(), { smoothing = true })
end
-- italic_font must be set explicitly by the user (e.g. in user module):
--   config.plugins.terminal.italic_font = renderer.font.load("path/to/italic.ttf", size)
-- Falls back to normal font when nil.

-- ---------------------------------------------------------------------------
-- Contrast ratio helpers (from xterm.js)
-- ---------------------------------------------------------------------------
local function contrastRatio(l1, l2)
  if l1 < l2 then return (l2 + 0.05) / (l1 + 0.05) end
  return (l1 + 0.05) / (l2 + 0.05)
end

local function relativeLuminance(color)
  local rs, gs, bs = color[1]/255, color[2]/255, color[3]/255
  local rr = rs <= 0.03928 and rs/12.92 or (((rs+0.055)/1.055)^2.4)
  local rg = gs <= 0.03928 and gs/12.92 or (((gs+0.055)/1.055)^2.4)
  local rb = bs <= 0.03928 and bs/12.92 or (((bs+0.055)/1.055)^2.4)
  return rr*0.2126 + rg*0.7152 + rb*0.0722
end

local function reduceLuminance(bg, fg, ratio)
  local bgL = relativeLuminance(bg)
  local nFg = { table.unpack(fg) }
  local cr = contrastRatio(relativeLuminance(nFg), bgL)
  while cr < ratio and (nFg[1] > 0 or nFg[2] > 0 or nFg[3] > 0) do
    nFg[1] = nFg[1] - math.max(0, math.ceil(nFg[1]*0.1))
    nFg[2] = nFg[2] - math.max(0, math.ceil(nFg[2]*0.1))
    nFg[3] = nFg[3] - math.max(0, math.ceil(nFg[3]*0.1))
    cr = contrastRatio(relativeLuminance(nFg), bgL)
  end
  return nFg
end

local function increaseLuminance(bg, fg, ratio)
  local bgL = relativeLuminance(bg)
  local nFg = { table.unpack(fg) }
  local cr = contrastRatio(relativeLuminance(nFg), bgL)
  while cr < ratio and (nFg[1] < 0xFF or nFg[2] < 0xFF or nFg[3] < 0xFF) do
    nFg[1] = math.min(0xFF, nFg[1] + math.ceil((255-nFg[1])*0.1))
    nFg[2] = math.min(0xFF, nFg[2] + math.ceil((255-nFg[2])*0.1))
    nFg[3] = math.min(0xFF, nFg[3] + math.ceil((255-nFg[3])*0.1))
    cr = contrastRatio(relativeLuminance(nFg), bgL)
  end
  return nFg
end

local function ensureContrastRatio(bg, fg, ratio)
  local bgL = relativeLuminance(bg)
  local fgL = relativeLuminance(fg)
  local cr = contrastRatio(bgL, fgL)
  if cr < ratio then
    if fgL < bgL then
      local resultA = reduceLuminance(bg, fg, ratio)
      local resultARatio = contrastRatio(bgL, relativeLuminance(resultA))
      if resultARatio < ratio then
        local resultB = increaseLuminance(bg, fg, ratio)
        local resultBRatio = contrastRatio(bgL, relativeLuminance(resultB))
        return resultARatio > resultBRatio and resultA or resultB
      end
      return resultA
    end
    local resultA = increaseLuminance(bg, fg, ratio)
    local resultARatio = contrastRatio(bgL, relativeLuminance(resultA))
    if resultARatio < ratio then
      local resultB = reduceLuminance(bg, fg, ratio)
      local resultBRatio = contrastRatio(bgL, relativeLuminance(resultB))
      return resultARatio > resultBRatio and resultA or resultB
    end
    return resultA
  end
  return fg
end

-- ---------------------------------------------------------------------------
-- Mouse forwarding helpers
-- ---------------------------------------------------------------------------
local MOUSE_PRESS   = 0
local MOUSE_RELEASE = 1
local MOUSE_MOTION  = 2
local MOUSE_BTN = { left = 1, right = 2, middle = 3 }

local function ghost_mods()
  local m = 0
  if keymap.modkeys["shift"] then m = m | 1 end  -- GHOSTTY_MODS_SHIFT
  if keymap.modkeys["ctrl"]  then m = m | 2 end  -- GHOSTTY_MODS_CTRL
  if keymap.modkeys["alt"]   then m = m | 4 end  -- GHOSTTY_MODS_ALT
  return m
end

-- ---------------------------------------------------------------------------
-- TerminalView
-- ---------------------------------------------------------------------------
local TerminalView = View:extend()

-- Tracks the most recently focused TerminalView for toggle.
-- Declared here so TerminalView:close() can clear it on close.
local last_terminal_view = nil

function TerminalView:get_name()
  local title = self.terminal_title
  if not title or title == "" then
    title = self.options and self.options.shell:match("[^\\/]+$") or "Terminal"
  end
  return (self.modified_since_last_focus and "* " or "") .. title
end

function TerminalView:supports_text_input() return true end

function TerminalView:new(options)
  TerminalView.super.new(self)
  options = common.merge(common.merge({}, config.plugins.terminal), options)
  self.size.y = options.drawer_height
  self.options = options
  self.cursor = "ibeam"
  self.scrollable = true
  self.last_size = { x = self.size.x, y = self.size.y }
  self.focused = false
  self.modified_since_last_focus = false
  self.terminal_title = ""
end

function TerminalView:spawn()
  -- Pass nil for env: child inherits lite-xl's environment.
  -- TERM should be set in the parent environment; if not, set it here by
  -- pre-pending an assignment to the shell command on Windows.
  local t, err = terminal_native.new(
    self.columns,
    self.lines,
    self.options.scrollback_limit,
    self.options.shell
  )
  if not t then
    core.error("terminal: failed to start — " .. tostring(err))
    return
  end
  self.terminal = t
  local weak = { self = self }
  setmetatable(weak, { __mode = "v" })
  self.routine = self.routine or core.add_thread(function()
    while weak.self and weak.self.terminal do
      local v = weak.self
      if v:shift_selection_update() then
        v._rows_dirty = true
        core.redraw = true
      end
      coroutine.yield(1 / (config.fps or 60))
    end
  end)
end

-- Drain PTY output into ghostty and flag redraw if state changed.
-- Runs from the background coroutine so it fires even when the tab is inactive.
-- Returns dirty type: nil=clean, 1=partial, 2=full.
function TerminalView:shift_selection_update()
  if not self.terminal then return nil end
  local now_focused = core.active_view == self
  local focus_changed = now_focused ~= self.focused
  if focus_changed then
    self.focused = now_focused
    self.modified_since_last_focus = false
    self.terminal:focus(now_focused)
    if now_focused then last_terminal_view = self end
  end
  local dirty = self.terminal:update()
  -- Ignore dirty on the same tick as a focus change: terminal:focus() sends
  -- an escape sequence that causes the shell to redraw (e.g. cursor style),
  -- which would otherwise immediately set the unread-activity marker.
  if dirty and not self.focused and not focus_changed then
    self.modified_since_last_focus = true
  end
  local new_title = self.terminal:poll_title()
  if new_title then
    self.terminal_title = new_title
    core.redraw = true
  end
  return dirty
end

function TerminalView:update()
  -- Always follow style.code_font. settings.lua may replace it with a new object
  -- after module load, so we re-read it every frame rather than caching at startup.
  self.options.font = style.code_font

  local cw  = self.options.font:get_width("W")
  local ch  = self.options.font:get_height()
  local fsz = self.options.font:get_size()
  local cell_changed = cw  ~= (self.last_cw        or 0)
                    or ch  ~= (self.last_ch        or 0)
                    or fsz ~= (self.last_font_size or 0)
  if cell_changed then
    self.options.bold_font:set_size(fsz)
    if self.options.italic_font then
      self.options.italic_font:set_size(fsz)
    end
  end

  local needs_spawn  = self.size.x > 0 and self.size.y > 0 and not self.terminal
  local size_changed = self.last_size.x ~= self.size.x or self.last_size.y ~= self.size.y
  -- Guard: skip resize/spawn entirely when the view hasn't been laid out yet (size=0).
  if (cell_changed or needs_spawn or size_changed) and self.size.x > 0 and self.size.y > 0 then
    self.columns = math.max(math.floor((self.size.x - self.options.padding.x*2) / cw), 1)
    self.lines   = math.max(math.floor((self.size.y - self.options.padding.y*2) / ch), 1)
    if self.lines > 0 and self.columns > 0 then
      if not self.terminal then
        self:spawn()
      else
        self.terminal:resize(self.columns, self.lines, cw, ch)
        self._rows_dirty = true
        self.last_size = { x = self.size.x, y = self.size.y }
      end
    end
  end

  if self.terminal then
    if self.deferred_input then
      self:input(self.deferred_input)
      self.deferred_input = nil
    end

    local exited = self.terminal:exited()
    if exited == false then
      self.cursor = "ibeam"

      -- Auto-scroll selection when dragging off-screen
      if self.scrolling_offscreen and
         (not self.last_scroll_time or
          system.get_time() - self.last_scroll_time > self.options.scrolling_speed) then
        self.last_scroll_time = system.get_time()
        -- scrolling_offscreen is +1 (up) or -1 (down)
        self.terminal:scrollback(self.scrolling_offscreen)
        core.redraw = true
      end

      -- Cache cursor and scrollback for draw() so it makes no C calls of its own.
      local cx, cy, cur_visible, cur_blink, cur_style = self.terminal:cursor()
      local cur_sb, max_sb = self.terminal:scrollback()
      self._cur = { cx=cx, cy=cy, visible=cur_visible, blink=cur_blink, style=cur_style }
      self._sb  = { cur=cur_sb, max=max_sb }

      -- Keep selection anchored to content when the terminal scrolls at the bottom.
      -- screen_row = viewport_row - cur_sb; when cur_sb=0 and new lines arrive,
      -- max_sb grows but cur_sb stays 0, so the same content is now one row higher.
      if self.selection and #self.selection == 4 and cur_sb == 0
         and self._prev_max_sb and max_sb > self._prev_max_sb then
        local delta = max_sb - self._prev_max_sb
        self.selection[2] = self.selection[2] - delta
        self.selection[4] = self.selection[4] - delta
        if self.word_selecting then
          self.word_selecting[2] = self.word_selecting[2] - delta
          self.word_selecting[4] = self.word_selecting[4] - delta
        end
        if self.row_selecting then
          self.row_selecting[2] = self.row_selecting[2] - delta
          self.row_selecting[4] = self.row_selecting[4] - delta
        end
      end
      self._prev_max_sb = max_sb

      -- Trigger blink redraws
      if cx ~= nil and cur_visible and cur_blink then
        local T, t0 = config.blink_period, core.blink_start
        local ta, tb = core.blink_timer, system.get_time()
        if ((tb - t0) % T < T/2) ~= ((ta - t0) % T < T/2) then
          core.redraw = true
        end
        core.blink_timer = tb
      end

      -- Update scrollbar using already-fetched values (no extra C calls)
      local lh = self.options.font:get_height()
      self.v_scrollbar:set_size(
        self.position.x, self.position.y,
        self.size.x, self.size.y,
        max_sb * lh + self.size.y)
      self.v_scrollbar:set_percent(1.0 - (max_sb > 0 and cur_sb / max_sb or 0))
      self.v_scrollbar:update()
    else
      core.add_thread(function() self:close() end)
    end
  end

  self.last_cw        = cw
  self.last_ch        = ch
  self.last_font_size = fsz
end

function TerminalView:set_target_size(axis, value)
  if axis == "y" then
    self.size.y = value
    return true
  end
end

-- ---------------------------------------------------------------------------
-- URL / hyperlink / file-reference support
-- ---------------------------------------------------------------------------

-- Open a file in the editor at an optional line and column (1-based).
local function open_file_at(path, line, col)
  core.try(function()
    local doc  = core.open_doc(path)
    local view = core.root_view:open_doc(doc)
    if view and line then
      view:scroll_to_line(line - 1, false, true)
      view.doc:set_selection(line, col or 1, line, col or 1)
    end
  end)
end

-- Open whatever the hover target is.
local function open_hover(hover)
  if hover.file then
    open_file_at(hover.file, hover.line, hover.col)
  else
    -- http / https — delegate to explorer.exe (avoids SxS error from start).
    os.execute('explorer.exe "' .. hover.url:gsub('"', '') .. '"')
  end
end

-- ---------------------------------------------------------------------------
-- Plain-text scanning helpers
-- ---------------------------------------------------------------------------

-- Token characters: everything that can appear in a path or URL (no whitespace
-- or shell metacharacters that would never be part of a bare reference).
local TOKEN_PAT = "[^%s\"'<>%(%)%[%]{}|;,`]"

-- Extract the contiguous token that straddles 0-based column col.
-- Returns (s_0based, e_0based_excl, token_string) or nil.
local function token_at(row_text, col)
  local len = #row_text
  local p = col + 1               -- 1-based cursor
  if p < 1 or p > len then return nil end
  if not row_text:sub(p, p):match(TOKEN_PAT) then return nil end
  local s, e = p, p
  while s > 1    and row_text:sub(s - 1, s - 1):match(TOKEN_PAT) do s = s - 1 end
  while e < len  and row_text:sub(e + 1, e + 1):match(TOKEN_PAT) do e = e + 1 end
  return s - 1, e, row_text:sub(s, e)    -- 0-based start, exclusive end
end

-- Given a token, try to parse it as path[:line[:col]].
-- Returns (path, line, col) where line/col may be nil.
local function parse_file_token(token)
  -- Strip trailing punctuation that is syntactically outside the reference
  -- (closing paren/bracket added by some formatters).
  token = token:match("^(.-)([%)%]%.,:;]*)$") or token

  -- Helper: strip :N or :N:M suffix from a path string.
  local function strip_coords(s)
    local p, l, c = s:match("^(.+):(%d+):(%d+)$")
    if p then return p, tonumber(l), tonumber(c) end
    p, l = s:match("^(.+):(%d+)$")
    if p then return p, tonumber(l), nil end
    return s, nil, nil
  end

  -- Windows absolute: C:\... or C:/...
  if token:match("^[A-Za-z]:[/\\]") then
    return strip_coords(token)
  end

  -- Unix/POSIX absolute: /...
  if token:match("^/") then
    return strip_coords(token)
  end

  -- Explicit relative: ./ or ../
  if token:match("^%.%.?[/\\]") then
    return strip_coords(token)
  end

  -- Path containing a directory separator (e.g. src/main.c:4)
  if token:match("[/\\]") then
    return strip_coords(token)
  end

  -- Bare filename with recognised extension and at least :N suffix.
  -- This avoids treating bare words as files.
  local base, rest = token:match("^([^:]+%.[%a][%a%d]*)(:.*)")
  if base and rest then
    local _, l, c = strip_coords(base .. rest)
    if l then return base, l, c end
  end

  return nil
end

-- Resolve a path to an absolute path that actually exists on disk.
-- Tries: as-is, relative to project root(s), relative to active doc dir.
local function path_exists(p)
  local f = io.open(p, "r")
  if f then f:close(); return true end
end
local function norm_sep(p) return p:gsub("\\", "/") end
local resolve_path_cache = {}

local function resolve_path(path)
  local cached = resolve_path_cache[path]
  if cached then
    if path_exists(cached) then return cached end
    resolve_path_cache[path] = nil
  end

  local result
  if path_exists(path) then
    result = path
  else
    local bases = {}
    if core.project then
      local pp = core.project.path
      if type(pp) == "string" then
        bases[#bases+1] = pp
      elseif type(pp) == "table" then
        for _, entry in ipairs(pp) do
          bases[#bases+1] = type(entry) == "string" and entry
                         or (entry.filename or entry.path or "")
        end
      end
    end
    local av = core.active_view
    if av and av.doc and av.doc.abs_filename then
      local dir = av.doc.abs_filename:match("^(.*)[/\\]")
      if dir then bases[#bases+1] = dir end
    end
    for _, base in ipairs(bases) do
      local candidate = base .. "/" .. norm_sep(path)
      if path_exists(candidate) then result = candidate; break end
    end
  end

  if result then resolve_path_cache[path] = result end
  return result
end

-- Find a plain-text http/https URL at 0-based column col in row_text.
-- Returns (c1, c2_excl, url) or nil.
local function find_web_url_at(row_text, col)
  local pat = "https?://[^%s<>\"'%[%]()]+"
  local pos = 1
  while true do
    local s, e = row_text:find(pat, pos)
    if not s then break end
    local c1, c2 = s - 1, e
    if col >= c1 and col < c2 then return c1, c2, row_text:sub(s, e) end
    pos = e + 1
  end
end

-- Find a file reference at 0-based column col in row_text.
-- Returns (c1, c2_excl, resolved_path, line, col_num) or nil.
local function find_file_ref_at(row_text, col)
  local c1, c2, tok = token_at(row_text, col)
  if not tok then return nil end
  local path, line, col_num = parse_file_token(tok)
  if not path then return nil end
  local resolved = resolve_path(path)
  if not resolved then return nil end
  return c1, c2, resolved, line, col_num
end

-- Recompute hover target for (col, viewport_row).
-- Stores into self._hover: { row, c1, c2, url? | file?, line?, col? }  or nil.
function TerminalView:_update_hover(col, viewport_row)
  if not self.terminal then self._hover = nil; return end

  -- 1. OSC 8 explicit hyperlink (authoritative).
  -- url_span_at scans the full span in C, avoiding per-cell Lua/C crossings.
  local c1, c2, url = self.terminal:url_span_at(col, viewport_row)
  if url and url ~= "" then
    -- OSC 8 file:// links → open in editor.
    if url:find("^file://") then
      local path = url:gsub("^file:///", ""):gsub("^file://", "")
      path = path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
      self._hover = { file = path, row = viewport_row, c1 = c1, c2 = c2 }
    else
      self._hover = { url = url, row = viewport_row, c1 = c1, c2 = c2 }
    end
    return
  end

  -- Need row text for the remaining checks.
  local row_runs = self._cached_rows and self._cached_rows[viewport_row + 1]
  if not row_runs then self._hover = nil; return end
  local _rp = {}; for i, run in ipairs(row_runs) do _rp[i] = run[1] end
  local row_text = table.concat(_rp)

  -- 2. Plain-text http/https URL.
  local c1, c2, found_url = find_web_url_at(row_text, col)
  if found_url then
    self._hover = { url = found_url, row = viewport_row, c1 = c1, c2 = c2 }
    return
  end

  -- 3. File path / file:line:col reference.
  local fc1, fc2, fpath, fline, fcol = find_file_ref_at(row_text, col)
  if fpath then
    self._hover = { file = fpath, line = fline, col = fcol,
                    row = viewport_row, c1 = fc1, c2 = fc2 }
    return
  end

  self._hover = nil
end

-- ---------------------------------------------------------------------------
-- draw() — run-batched rendering with selection and cursor highlighting
-- ---------------------------------------------------------------------------

-- Contrast cache keyed by packed fg+bg.
local contrast_cache = {}

-- Pre-allocated scratch tables mutated just before each renderer.draw_* call.
-- The C renderer reads r,g,b immediately by value — it never retains the reference.
local scratch_fg = {0, 0, 0, 255}
local scratch_bg = {0, 0, 0, 255}

-- Pre-allocated parallel segment arrays for the selection slow-path.
-- Reused every frame; no per-frame allocation after the first row with selection.
local ss_x, ss_w = {}, {}
local ss_fgr, ss_fgg, ss_fgb, ss_fgv = {}, {}, {}, {}
local ss_bgr, ss_bgg, ss_bgb, ss_bgv = {}, {}, {}, {}
local ss_fnt, ss_ul, ss_txt = {}, {}, {}



function TerminalView:sorted_selection()
  if not self.selection then return nil end
  local s = { table.unpack(self.selection) }
  if s[2] > s[4] or (s[2] == s[4] and s[1] > s[3]) then
    s = { s[3], s[4], s[1], s[2] }
  end
  return s
end

function TerminalView:draw()
  TerminalView.super.draw_background(self, self.options.background)
  if not self.terminal then
    TerminalView.super.draw_scrollbar(self)
    return
  end

  local space_w = self.options.font:get_width(" ")
  local lh      = self.options.font:get_height()

  local px      = self.options.padding.x
  local py      = self.options.padding.y

  -- Use values cached by update() — no C calls in the draw hot path.
  local cur   = self._cur or {}
  local sb    = self._sb  or {}
  local cx, cy, cur_visible, cur_blink, cur_style =
    cur.cx, cur.cy, cur.visible, cur.blink, cur.style
  local cur_sb = sb.cur or 0

  -- Viewport scrolled → rows point to different lines, must refresh cache
  if cur_sb ~= self._last_draw_sb then
    self._rows_dirty = true
    self._last_draw_sb = cur_sb
  end

  local is_focused  = core.active_view == self
  local show_cursor = false
  if cx ~= nil and cur_visible and cur_sb == 0 then
    if cur_blink then
      local T = config.blink_period
      show_cursor = (core.blink_timer - core.blink_start) % T < T/2
    else
      show_cursor = true
    end
  end

  local draw_style = cur_style or 1
  if show_cursor and not is_focused then draw_style = 3 end

  local selection = self:sorted_selection()
  local rows = self.lines or 0
  if rows <= 0 then
    TerminalView.super.draw_scrollbar(self)
    return
  end

  if self._rows_dirty or not self._cached_rows or self._cached_rows_count ~= rows then
    self._cached_rows = self.terminal:lines(0, rows)
    self._cached_rows_count = rows
    self._rows_dirty = false
  end
  local all_rows   = self._cached_rows
  local mcr        = config.plugins.terminal.minimum_contrast_ratio
  local default_fg = self.options.text
  local default_bg = self.options.background
  local normal_fnt  = self.options.font
  local bold_fnt    = self.options.bold_font   or normal_fnt
  local italic_fnt  = self.options.italic_font or normal_fnt
  local pos_x      = self.position.x + px
  local pos_y      = self.position.y + py

  -- Text-merge state hoisted outside the row loop so the flush closure is
  -- created once per draw() call instead of once per row.
  local tx_parts = {}
  local tx_n, tx_x, tx_w, tx_fnt, tx_ul, tx_y = 0, 0, 0, nil, false, 0
  local tx_r, tx_g, tx_b, tx_isdef = 0, 0, 0, true
  local function flush_tx()
    if tx_n == 0 then return end
    local merged = tx_n == 1 and tx_parts[1] or table.concat(tx_parts, "", 1, tx_n)
    -- Space glyphs are invisible in any color — skip draw_text for whitespace-only
    -- runs (background is already covered by pass 1 draw_rect calls).
    if merged:find("%S") then
      local col
      if tx_isdef then
        col = default_fg
      else
        scratch_fg[1] = tx_r; scratch_fg[2] = tx_g; scratch_fg[3] = tx_b
        col = scratch_fg
      end
      renderer.draw_text(tx_fnt, merged, tx_x, tx_y, col)
      if tx_ul then
        local ul_h = math.max(1, math.floor(lh * 0.08 + 0.5))
        renderer.draw_rect(tx_x, tx_y + lh - ul_h - 1, tx_w, ul_h, col)
      end
    elseif tx_ul then
      -- Underline is visible even on space-only runs.
      local col = tx_isdef and default_fg or scratch_fg
      if not tx_isdef then
        scratch_fg[1] = tx_r; scratch_fg[2] = tx_g; scratch_fg[3] = tx_b
      end
      local ul_h = math.max(1, math.floor(lh * 0.08 + 0.5))
      renderer.draw_rect(tx_x, tx_y + lh - ul_h - 1, tx_w, ul_h, col)
    end
    tx_n = 0
  end

  for row_1 = 1, rows do
    local row_runs = all_rows[row_1]
    if not row_runs then break end

    local row        = row_1 - 1
    local screen_row = row - cur_sb
    local y          = pos_y + row * lh
    local col_offset = 0

    -- Quick per-row selection check so we can choose the rendering path once.
    local row_in_sel = selection and
        screen_row >= selection[2] and screen_row <= selection[4]

    if not row_in_sel then
      -- ── Fast path: no selection on this row ─────────────────────────────
      -- Pass 1: background rects — merge adjacent runs with the same bg color
      -- into a single draw_rect call.  This is the main win for full-screen
      -- apps (helix, jj diff) that paint every cell with a theme background.
      local bx_x, bx_w = pos_x, 0
      local bx_r, bx_g, bx_b, bx_isdef = 0, 0, 0, true
      local bx_off = 0
      for _, run in ipairs(row_runs) do
        local text = run[1]
        local fr, fg_c, fb, fv = run[2], run[3], run[4], run[5]
        local br, bg_c, bb, bv = run[6], run[7], run[8], run[9]
        local inverse           = run[13]
        local run_len = text:ulen() or #text
        local sw = run_len * space_w
        local x  = pos_x + bx_off * space_w

        -- Resolve visual bg: for inverse cells the original fg becomes the bg.
        -- Always mark as explicit (rbv=true) for inverse so the rect is always
        -- emitted — even when the original fg was the default color, which would
        -- otherwise be silently skipped as "already painted by draw_background".
        local rbr, rbg, rbb, rbv
        if not inverse then
          rbr, rbg, rbb, rbv = br, bg_c, bb, bv
        else
          rbr = fv and fr  or default_fg[1]
          rbg = fv and fg_c or default_fg[2]
          rbb = fv and fb  or default_fg[3]
          rbv = true
        end
        local this_isdef = not rbv

        if this_isdef == bx_isdef and (this_isdef or (rbr==bx_r and rbg==bx_g and rbb==bx_b)) then
          bx_w = bx_w + sw
        else
          if bx_w > 0 and not bx_isdef then
            scratch_bg[1] = bx_r; scratch_bg[2] = bx_g; scratch_bg[3] = bx_b
            renderer.draw_rect(bx_x, y, bx_w, lh, scratch_bg)
          end
          bx_x, bx_w = x, sw
          bx_r, bx_g, bx_b, bx_isdef = rbr, rbg, rbb, this_isdef
        end
        bx_off = bx_off + run_len
      end
      if bx_w > 0 and not bx_isdef then
        scratch_bg[1] = bx_r; scratch_bg[2] = bx_g; scratch_bg[3] = bx_b
        renderer.draw_rect(bx_x, y, bx_w, lh, scratch_bg)
      end

      -- Pass 2: text — merge adjacent runs with the same fg+font+underline.
      tx_n = 0; tx_x = 0; tx_w = 0; tx_fnt = nil; tx_ul = false
      tx_r, tx_g, tx_b, tx_isdef = 0, 0, 0, true
      tx_y = y

      for _, run in ipairs(row_runs) do
        local text = run[1]
        local fr, fg_c, fb, fv = run[2], run[3], run[4], run[5]
        local br, bg_c, bb, bv = run[6], run[7], run[8], run[9]
        local bold, italic, underline = run[10], run[11], run[12]
        local inverse, invisible = run[13], run[14]
        local run_len = text:ulen() or #text
        local sw = run_len * space_w
        local x  = pos_x + col_offset * space_w

        -- Resolve visual fg/bg after inverse/invisible.
        -- For inverse cells, resolve unset defaults to actual colors so text is
        -- drawn in the correct inverted color rather than falling back to default_fg.
        local rfr, rfg, rfb, rfv, rbr, rbg, rbb, rbv
        if not inverse then
          rfr, rfg, rfb, rfv = fr, fg_c, fb, fv
          rbr, rbg, rbb, rbv = br, bg_c, bb, bv
        else
          rfr = bv and br  or default_bg[1]
          rfg = bv and bg_c or default_bg[2]
          rfb = bv and bb  or default_bg[3]
          rfv = true
          rbr, rbg, rbb, rbv = fr, fg_c, fb, fv
        end
        if invisible then rfr, rfg, rfb, rfv = rbr, rbg, rbb, rbv end

        if mcr > 0 and not inverse and not invisible then
          local key = (fv and fr*65536 + fg_c*256 + fb or -1) * 16777216
                    + (bv and br*65536 + bg_c*256 + bb or -2)
          if not contrast_cache[key] then
            -- Use fresh tables: ensureContrastRatio may return fg unchanged,
            -- which would alias scratch_fg in the cache and corrupt it on the
            -- next run that mutates scratch_fg.
            local tmp_bg = rbv and {rbr, rbg, rbb} or default_bg
            local tmp_fg = rfv and {rfr, rfg, rfb} or default_fg
            contrast_cache[key] = ensureContrastRatio(tmp_bg, tmp_fg, mcr)
          end
          local ct = contrast_cache[key]
          rfr, rfg, rfb, rfv = ct[1], ct[2], ct[3], true
        end

        local font  = bold and bold_fnt or italic and italic_fnt or normal_fnt
        local is_ul = underline and true or false
        local this_isdef = not rfv

        if invisible then
          flush_tx()
        elseif font == tx_fnt and is_ul == tx_ul
               and this_isdef == tx_isdef
               and (this_isdef or (rfr==tx_r and rfg==tx_g and rfb==tx_b)) then
          tx_n = tx_n + 1
          tx_parts[tx_n] = text
          tx_w = tx_w + sw
        else
          flush_tx()
          tx_x, tx_w = x, sw
          tx_r, tx_g, tx_b, tx_isdef = rfr, rfg, rfb, this_isdef
          tx_fnt = font
          tx_ul  = is_ul
          tx_n   = 1
          tx_parts[1] = text
        end

        col_offset = col_offset + run_len
      end
      flush_tx()

    else
      -- ── Slow path: selection overlaps this row ────────────────────────────
      -- Phase 1: resolve all runs into flat segment arrays, splitting at
      -- selection boundaries so every segment has a uniform fg and bg.
      local usub = string.usub or string.sub
      local seg_n = 0
      local r1, r2 = selection[2], selection[4]
      local c1, c2 = selection[1], selection[3]

      -- Determine this row's selection column range once.
      local sc1, sc2
      if screen_row == r1 and screen_row == r2 then
        sc1, sc2 = c1, c2
      elseif screen_row == r1 then
        sc1, sc2 = c1, math.huge
      elseif screen_row == r2 then
        sc1, sc2 = 0, c2
      elseif screen_row > r1 and screen_row < r2 then
        sc1, sc2 = 0, math.huge
      end

      for _, run in ipairs(row_runs) do
        local text                    = run[1]
        local fr, fg_c, fb, fv        = run[2], run[3], run[4], run[5]
        local br, bg_c, bb, bv        = run[6], run[7], run[8], run[9]
        local bold, italic, underline = run[10], run[11], run[12]
        local inverse, invisible      = run[13], run[14]
        local run_len = text:ulen() or #text

        local rfr, rfg, rfb, rfv, rbr, rbg, rbb, rbv
        if not inverse then
          rfr, rfg, rfb, rfv = fr, fg_c, fb, fv
          rbr, rbg, rbb, rbv = br, bg_c, bb, bv
        else
          rfr = bv and br  or default_bg[1]
          rfg = bv and bg_c or default_bg[2]
          rfb = bv and bb  or default_bg[3]
          rfv = true
          rbr = fv and fr  or default_fg[1]
          rbg = fv and fg_c or default_fg[2]
          rbb = fv and fb  or default_fg[3]
          rbv = true
        end
        if invisible then rfr, rfg, rfb, rfv = rbr, rbg, rbb, rbv end

        if mcr > 0 and not inverse and not invisible then
          local key = (fv and fr*65536 + fg_c*256 + fb or -1) * 16777216
                    + (bv and br*65536 + bg_c*256 + bb or -2)
          if not contrast_cache[key] then
            local tmp_bg = rbv and {rbr, rbg, rbb} or default_bg
            local tmp_fg = rfv and {rfr, rfg, rfb} or default_fg
            contrast_cache[key] = ensureContrastRatio(tmp_bg, tmp_fg, mcr)
          end
          local ct = contrast_cache[key]
          rfr, rfg, rfb, rfv = ct[1], ct[2], ct[3], true
        end

        local font = bold and bold_fnt or italic and italic_fnt or normal_fnt
        local x0   = pos_x + col_offset * space_w

        local is_sel, ie_sel
        if sc1 then
          is_sel = math.max(sc1, col_offset)
          ie_sel = math.min(sc2, col_offset + run_len)
        end

        if not sc1 or is_sel >= ie_sel then
          -- No selection overlap: emit one segment.
          seg_n = seg_n + 1
          ss_x[seg_n]=x0;  ss_w[seg_n]=run_len * space_w
          ss_fgr[seg_n]=rfr; ss_fgg[seg_n]=rfg; ss_fgb[seg_n]=rfb; ss_fgv[seg_n]=rfv
          ss_bgr[seg_n]=rbr; ss_bgg[seg_n]=rbg; ss_bgb[seg_n]=rbb; ss_bgv[seg_n]=rbv
          ss_fnt[seg_n]=font; ss_ul[seg_n]=underline; ss_txt[seg_n]=text
        else
          local sel_s = is_sel - col_offset
          local sel_e = ie_sel - col_offset
          local cx = x0

          if sel_s > 0 then
            local pre_w = sel_s * space_w
            seg_n = seg_n + 1
            ss_x[seg_n]=cx; ss_w[seg_n]=pre_w
            ss_fgr[seg_n]=rfr; ss_fgg[seg_n]=rfg; ss_fgb[seg_n]=rfb; ss_fgv[seg_n]=rfv
            ss_bgr[seg_n]=rbr; ss_bgg[seg_n]=rbg; ss_bgb[seg_n]=rbb; ss_bgv[seg_n]=rbv
            ss_fnt[seg_n]=font; ss_ul[seg_n]=underline; ss_txt[seg_n]=usub(text,1,sel_s)
            cx = cx + pre_w
          end

          -- Selected section: invert fg ↔ bg.
          -- Always resolve defaults to actual color values (ss_fgv/ss_bgv=true)
          -- so pass 1 always emits the selection highlight rect and pass 2
          -- always draws text in the inverted color rather than skipping it.
          local sel_w = (sel_e - sel_s) * space_w
          seg_n = seg_n + 1
          ss_x[seg_n]=cx; ss_w[seg_n]=sel_w
          -- selected fg = original bg; fall back to default_bg when not explicit
          ss_fgr[seg_n] = rbv and rbr or default_bg[1]
          ss_fgg[seg_n] = rbv and rbg or default_bg[2]
          ss_fgb[seg_n] = rbv and rbb or default_bg[3]
          ss_fgv[seg_n] = true
          -- selected bg = original fg; fall back to default_fg when not explicit
          ss_bgr[seg_n] = rfv and rfr or default_fg[1]
          ss_bgg[seg_n] = rfv and rfg or default_fg[2]
          ss_bgb[seg_n] = rfv and rfb or default_fg[3]
          ss_bgv[seg_n] = true
          ss_fnt[seg_n]=font; ss_ul[seg_n]=underline
          ss_txt[seg_n]=usub(text, sel_s+1, sel_e)
          cx = cx + sel_w

          if sel_e < run_len then
            local post_w = (run_len - sel_e) * space_w
            seg_n = seg_n + 1
            ss_x[seg_n]=cx; ss_w[seg_n]=post_w
            ss_fgr[seg_n]=rfr; ss_fgg[seg_n]=rfg; ss_fgb[seg_n]=rfb; ss_fgv[seg_n]=rfv
            ss_bgr[seg_n]=rbr; ss_bgg[seg_n]=rbg; ss_bgb[seg_n]=rbb; ss_bgv[seg_n]=rbv
            ss_fnt[seg_n]=font; ss_ul[seg_n]=underline
            ss_txt[seg_n]=usub(text, sel_e+1, run_len)
          end
        end

        col_offset = col_offset + run_len
      end

      -- Pass 1: background rects — merge adjacent same-bg segments.
      local bx_x, bx_w = pos_x, 0
      local bx_r, bx_g, bx_b, bx_isdef = 0, 0, 0, true
      for i = 1, seg_n do
        local sx, sw = ss_x[i], ss_w[i]
        local sbr, sbg, sbb, sbv = ss_bgr[i], ss_bgg[i], ss_bgb[i], ss_bgv[i]
        local this_isdef = not sbv
        if this_isdef == bx_isdef and (this_isdef or (sbr==bx_r and sbg==bx_g and sbb==bx_b)) then
          bx_w = bx_w + sw
        else
          if bx_w > 0 and not bx_isdef then
            scratch_bg[1]=bx_r; scratch_bg[2]=bx_g; scratch_bg[3]=bx_b
            renderer.draw_rect(bx_x, y, bx_w, lh, scratch_bg)
          end
          bx_x, bx_w = sx, sw
          bx_r, bx_g, bx_b, bx_isdef = sbr, sbg, sbb, this_isdef
        end
      end
      if bx_w > 0 and not bx_isdef then
        scratch_bg[1]=bx_r; scratch_bg[2]=bx_g; scratch_bg[3]=bx_b
        renderer.draw_rect(bx_x, y, bx_w, lh, scratch_bg)
      end

      -- Pass 2: text — merge adjacent same-fg+font+ul segments.
      tx_n = 0; tx_x = 0; tx_w = 0; tx_fnt = nil; tx_ul = false
      tx_r, tx_g, tx_b, tx_isdef = 0, 0, 0, true
      tx_y = y
      for i = 1, seg_n do
        local sx, sw = ss_x[i], ss_w[i]
        local sfr, sfg, sfb, sfv = ss_fgr[i], ss_fgg[i], ss_fgb[i], ss_fgv[i]
        local sfnt, sul, stxt = ss_fnt[i], ss_ul[i], ss_txt[i]
        local is_ul = sul and true or false
        local this_isdef = not sfv
        if sfnt == tx_fnt and is_ul == tx_ul
           and this_isdef == tx_isdef
           and (this_isdef or (sfr==tx_r and sfg==tx_g and sfb==tx_b)) then
          tx_n = tx_n + 1
          tx_parts[tx_n] = stxt
          tx_w = tx_w + sw
        else
          flush_tx()
          tx_x, tx_w = sx, sw
          tx_r, tx_g, tx_b, tx_isdef = sfr, sfg, sfb, this_isdef
          tx_fnt = sfnt
          tx_ul  = is_ul
          tx_n   = 1
          tx_parts[1] = stxt
        end
      end
      flush_tx()
    end
  end

  -- Cursor overlay (drawn after text so it appears on top).
  if show_cursor then
    local caret_col = style.caret
    local cx_px = pos_x + cx * space_w
    local cy_py = pos_y + cy * lh
    if draw_style == 1 then
      -- Filled block: covers entire cell.
      renderer.draw_rect(cx_px, cy_py, space_w, lh, caret_col)
    elseif draw_style == 0 then
      -- Bar: thin vertical line at left of cell.
      renderer.draw_rect(cx_px, cy_py, math.max(1, math.floor(space_w * 0.12 + 0.5)), lh, caret_col)
    elseif draw_style == 2 then
      -- Underline: thin horizontal bar at bottom of cell.
      renderer.draw_rect(cx_px, cy_py + lh - math.max(1, math.floor(lh * 0.1 + 0.5)), space_w, math.max(1, math.floor(lh * 0.1 + 0.5)), caret_col)
    elseif draw_style == 3 then
      -- Hollow block: four border rects.
      local bw = math.max(1, math.floor(space_w * 0.1 + 0.5))
      renderer.draw_rect(cx_px,                cy_py,           space_w, bw,  caret_col)
      renderer.draw_rect(cx_px,                cy_py + lh - bw, space_w, bw,  caret_col)
      renderer.draw_rect(cx_px,                cy_py,           bw,      lh,  caret_col)
      renderer.draw_rect(cx_px + space_w - bw, cy_py,           bw,      lh,  caret_col)
    end
  end

  -- Hover URL underline (drawn when Ctrl is held and a URL is under the cursor).
  if self._hover and keymap.modkeys["ctrl"] then
    local h = self._hover
    local uh = math.max(1, math.floor(lh * 0.08 + 0.5))
    local hx = pos_x + h.c1 * space_w
    local hy = pos_y + h.row * lh + lh - uh - 1
    local hw = (h.c2 - h.c1) * space_w
    renderer.draw_rect(hx, hy, hw, uh, style.caret)
  end

  TerminalView.super.draw_scrollbar(self)
end

-- ---------------------------------------------------------------------------
-- Coordinate conversion and word-boundary helpers
-- ---------------------------------------------------------------------------
function TerminalView:convert_coordinates(x, y)
  local w  = self.options.font:get_width(" ")
  local col_exact  = math.floor((x - self.position.x - self.options.padding.x) / w)
  local col_approx = common.round((x - self.position.x - self.options.padding.x) / w)
  local row = math.floor((y - self.position.y - self.options.padding.y) / self.options.font:get_height())
  return math.max(0, col_exact), math.max(0, row), math.max(0, col_approx)
end

function TerminalView:get_word_boundaries(col, viewport_row)
  local cur_sb = self.terminal:scrollback()
  local vrow = viewport_row  -- already viewport-relative from convert_coordinates
  if vrow < 0 or vrow >= (self.lines or 0) then return nil end

  local row_data = self.terminal:lines(vrow, vrow + 1)
  if not row_data or not row_data[1] then return nil end

  -- Reconstruct full row text from runs.
  local _rp = {}; for i, run in ipairs(row_data[1]) do _rp[i] = run[1] end
  local text = table.concat(_rp)

  local screen_row = viewport_row - cur_sb

  if text:sub(col + 1, col + 1):match("%s") then
    return col, screen_row, col + 1, screen_row
  end
  local next_space = text:find("%s", col + 1) or #text
  local last_space = 0
  local idx = text:reverse():find("%s", #text - col)
  if idx then last_space = (#text - idx) + 1 end
  return last_space, screen_row, next_space - 1, screen_row
end

-- ---------------------------------------------------------------------------
-- Mouse handlers
-- ---------------------------------------------------------------------------
function TerminalView:on_mouse_pressed(button, x, y, clicks)
  local result = self.v_scrollbar:on_mouse_pressed(button, x, y, clicks)
  if result then
    if result ~= true then
      local cur_sb, max_sb = self.terminal:scrollback()
      local target = math.floor((1.0 - result) * max_sb)
      self.terminal:scrollback(target - cur_sb)
    end
    return true
  end

  local sb_offset = self._sb and self._sb.cur or 0
  if self.terminal:mouse_tracking()
     and not keymap.modkeys["shift"] and sb_offset == 0 then
    local col, row = self:convert_coordinates(x, y)
    self.terminal:mouse(col, row, MOUSE_BTN[button] or 0, ghost_mods(), MOUSE_PRESS)
    self._mouse_forwarding = button
    return true
  end

  if button == "left" and keymap.modkeys["ctrl"] then
    local col, row = self:convert_coordinates(x, y)
    self:_update_hover(col, row)
    if self._hover then
      open_hover(self._hover)
      return true
    end
  end

  if button == "left" then
    local col, row, col_approx = self:convert_coordinates(x, y)
    if clicks % 4 == 1 then
      if keymap.modkeys["shift"] and self.selection and #self.selection == 4 then
        local cur_sb = self.terminal:scrollback()
        self.selection[3] = col_approx
        self.selection[4] = row - cur_sb
        self.word_selecting = nil
        self.row_selecting  = nil
        self.pressing       = true
      else
        self.selection  = nil
        self.pressing   = true
      end
    elseif clicks % 4 == 2 then
      self.word_selecting = { self:get_word_boundaries(col, row) }
      self.selection      = { table.unpack(self.word_selecting) }
    elseif clicks % 4 == 3 then
      local cur_sb = self.terminal:scrollback()
      local srow = row - cur_sb
      self.row_selecting = { 0, srow, 0, srow + 1 }
      self.selection     = { 0, srow, 0, srow + 1 }
    end
  end
end

function TerminalView:on_mouse_moved(x, y, dx, dy)
  local result = self.v_scrollbar:on_mouse_moved(x, y, dx, dy)
  if result then
    if result ~= true then
      local cur_sb, max_sb = self.terminal:scrollback()
      local target = math.floor((1.0 - result) * max_sb)
      self.terminal:scrollback(target - cur_sb)
    end
    return true
  end

  self.mouse_x = x
  self.mouse_y = y

  if self._mouse_forwarding then
    local col, row = self:convert_coordinates(x, y)
    self.terminal:mouse(col, row, MOUSE_BTN[self._mouse_forwarding] or 0,
                        ghost_mods(), MOUSE_MOTION)
    return true
  end

  if self.pressing or self.word_selecting or self.row_selecting then
    if y < self.position.y then
      self.scrolling_offscreen = 1
    elseif y > self.position.y + self.size.y then
      self.scrolling_offscreen = -1
    else
      self.scrolling_offscreen = nil
    end

    local col, viewport_row, col_approx = self:convert_coordinates(x, y)
    local cur_sb = self.terminal:scrollback()
    local screen_row = viewport_row - cur_sb

    if not self.selection then
      self.selection = { col_approx, screen_row }
    end

    if not self.word_selecting and not self.row_selecting then
      self.selection[3] = col_approx
      self.selection[4] = screen_row
    elseif self.word_selecting then
      local c1, r1, c2, r2 = self:get_word_boundaries(col, viewport_row)
      if not c1 then
        self.selection[3] = col
        self.selection[4] = screen_row
      elseif self.word_selecting[2] > r1 or
             (self.word_selecting[2] == r1 and self.word_selecting[1] >= c1) then
        self.selection[1] = c1
        self.selection[2] = r1
        self.selection[3] = self.word_selecting[3]
        self.selection[4] = self.word_selecting[4]
      else
        self.selection[1] = self.word_selecting[1]
        self.selection[2] = self.word_selecting[2]
        self.selection[3] = c2
        self.selection[4] = r2
      end
    else
      self.selection[1] = 0
      self.selection[2] = math.min(self.row_selecting[2], screen_row)
      self.selection[3] = 0
      self.selection[4] = math.max(self.row_selecting[4], screen_row + 1)
    end
  end

  -- URL hover: update when Ctrl is held and we're not dragging a selection.
  if keymap.modkeys["ctrl"] and not self.pressing
     and not self.word_selecting and not self.row_selecting then
    local col, viewport_row = self:convert_coordinates(x, y)
    self:_update_hover(col, viewport_row)
    core.redraw = true
  elseif self._hover then
    self._hover = nil
    core.redraw = true
  end
end

function TerminalView:on_mouse_released(button, x, y)
  if self._mouse_forwarding then
    local col, row = self:convert_coordinates(x, y)
    self.terminal:mouse(col, row, MOUSE_BTN[self._mouse_forwarding] or 0,
                        ghost_mods(), MOUSE_RELEASE)
    self._mouse_forwarding = nil
    return
  end
  self.v_scrollbar:on_mouse_released(button, x, y)
  if button == "left" then
    self.pressing          = false
    self.word_selecting    = nil
    self.row_selecting     = nil
    self.scrolling_offscreen = nil
  end
end

function TerminalView:on_mouse_wheel(delta_y, delta_x)
  if self.terminal:mouse_tracking()
     and not keymap.modkeys["shift"] then
    local mx = self.mouse_x or (self.position.x + self.size.x / 2)
    local my = self.mouse_y or (self.position.y + self.size.y / 2)
    local col, row = self:convert_coordinates(mx, my)
    local mods = ghost_mods()
    -- VT wheel: 4=up, 5=down, 6=left, 7=right
    if delta_y ~= 0 then
      self.terminal:mouse(col, row, delta_y > 0 and 4 or 5, mods, MOUSE_PRESS)
    end
    if delta_x and delta_x ~= 0 then
      self.terminal:mouse(col, row, delta_x > 0 and 6 or 7, mods, MOUSE_PRESS)
    end
    return true
  end
end

function TerminalView:get_scrollable_size()
  if not self.terminal then return self.size.y end
  local _, max_sb = self.terminal:scrollback()
  return max_sb * self.options.font:get_height() + self.size.y
end

-- ---------------------------------------------------------------------------
-- Input / close
-- ---------------------------------------------------------------------------
function TerminalView:input(text)
  if self.terminal then
    self.terminal:input(text)
    -- Scroll to bottom whenever the user sends input.
    local cur_sb = self.terminal:scrollback()
    if cur_sb ~= 0 then self.terminal:scrollback(-cur_sb) end
    self:shift_selection_update()
    core.redraw = true
    return true
  else
    self.deferred_input = (self.deferred_input or "") .. text
  end
  return false
end

-- Encode a special key and send it; fall back to raw_fallback if encode fails.
function TerminalView:send_key(name, ctrl, alt, shift, utf8_text, raw_fallback)
  if not self.terminal then return end
  local s = self.terminal:encode_key(name, ctrl or false, alt or false, shift or false,
                                     utf8_text or "")
  if s and s ~= "" then
    self:input(s)
  elseif raw_fallback then
    self:input(raw_fallback)
  end
end

function TerminalView:on_text_input(text)
  return self:input(text)
end

function TerminalView:close()
  if last_terminal_view == self then last_terminal_view = nil end
  if self.terminal then self.terminal:close() end
  local node = core.root_view.root_node:get_node_for_view(self)
  node:close_view(core.root_view.root_node, self)
  self.terminal = nil
  self.routine  = nil
end

-- ---------------------------------------------------------------------------
-- get_text: extract plain text from a selected range (for copy)
-- ---------------------------------------------------------------------------
function TerminalView:get_text(line1, col1, line2, col2)
  if not self.terminal then return "" end
  local cur_sb  = self.terminal:scrollback()
  -- Convert screen rows to viewport rows.
  local vrow1 = math.max(0,            line1 + cur_sb)
  local vrow2 = math.min((self.lines or 1) - 1, line2 + cur_sb)
  if vrow1 > vrow2 then return "" end

  local all_rows = self.terminal:lines(vrow1, vrow2 + 1)
  local buf = {}
  local usub = string.usub or string.sub

  for row_1, row_runs in ipairs(all_rows) do
    local idx = row_1 - 1 + line1  -- screen row
    -- Rebuild full row text from runs.
    local _rp = {}; for i, run in ipairs(row_runs) do _rp[i] = run[1] end
    local row_text = table.concat(_rp)
    local length  = row_text:ulen() or #row_text

    if idx == line1 and idx == line2 then
      local s = math.max(col1, 0) + 1
      local e = math.min(col2, length)
      buf[#buf+1] = usub(row_text, s, e)
    elseif idx == line1 then
      local s = math.max(col1, 0) + 1
      buf[#buf+1] = usub(row_text, s, length)
      buf[#buf+1] = "\n"
    elseif idx > line1 and idx < line2 then
      buf[#buf+1] = row_text
      buf[#buf+1] = "\n"
    elseif idx == line2 then
      local e = math.min(col2, length)
      buf[#buf+1] = usub(row_text, 1, e)
    end
  end
  return table.concat(buf)
end

-- ---------------------------------------------------------------------------
-- Commands
-- ---------------------------------------------------------------------------
command.add(function(amount)
  local view = core.root_view.overlapping_view
              or (core.root_view.overlapping_node and core.root_view.overlapping_node.active_view)
              or core.active_view
  return (view and view:is(TerminalView)), view, amount
end, {
  ["terminal:scroll"] = function(view, amount)
    view.accumulated_scroll = (view.accumulated_scroll or 0) + (amount or 1)
    if math.abs(view.accumulated_scroll) >= 1 then
      local delta = math.floor(view.accumulated_scroll + 0.5)
      view.terminal:scrollback(delta)   -- positive = scroll up into history
      view.accumulated_scroll = view.accumulated_scroll - delta
    end
  end
})

local active_terminal_predicate = function(...)
  return (core.active_view:is(TerminalView) and core.active_view.terminal),
         core.active_view, ...
end

command.add(active_terminal_predicate, {
  ["terminal:backspace"]   = function(v) v:input("\x7F") end,
  ["terminal:ctrl-backspace"] = function(v) v:input("\b") end,
  ["terminal:alt-backspace"]  = function(v) v:input("\x1B\x7F") end,
  ["terminal:insert"]      = function(v) v:send_key("insert",   false,false,false, "", "\x1B[2~") end,
  ["terminal:delete"]      = function(v) v:send_key("delete",   false,false,false, "", "\x1B[3~") end,
  ["terminal:return"]      = function(v) v:input("\r") end,
  ["terminal:enter"]       = function(v) v:send_key("return",   false,false,false, "\r", "\r") end,
  ["terminal:break"]       = function(v) v:input("\x03") end,
  ["terminal:eof"]         = function(v) v:input("\x04") end,
  ["terminal:suspend"]     = function(v) v:input("\x1A") end,
  ["terminal:tab"]         = function(v) v:input("\t") end,
  ["terminal:shift-tab"]   = function(v) v:input("\x1B[Z") end,
  ["terminal:paste"]       = function(v)
    local txt = system.get_clipboard()
    if txt and #txt > 0 then
      -- Normalize all line endings to \r (CR): ConPTY converts \r→VK_RETURN
      -- but drops \n (LF) because it has no keyboard equivalent.
      txt = txt:gsub("\r\n", "\r"):gsub("\n", "\r")
      if v.terminal:bracketed_paste() then
        v.terminal:input("\x1b[200~" .. txt .. "\x1b[201~")
      else
        v.terminal:input(txt)
      end
    end
  end,
  ["terminal:page-up"]     = function(v) v:send_key("pageup",   false,false,false, "", "\x1B[5~") end,
  ["terminal:page-down"]   = function(v) v:send_key("pagedown", false,false,false, "", "\x1B[6~") end,
  ["terminal:scroll-up"]   = function(v) v.terminal:scrollback( v.lines or 3) end,
  ["terminal:scroll-down"] = function(v) v.terminal:scrollback(-(v.lines or 3)) end,
  ["terminal:scroll-to-end"] = function(v)
    local cur = v.terminal:scrollback()
    v.terminal:scrollback(-cur)
  end,
  ["terminal:scroll-to-top"] = function(v)
    local cur, max = v.terminal:scrollback()
    v.terminal:scrollback(max - cur)
  end,
  ["terminal:up"]    = function(v) v:send_key("up",    false,false,false, "", "\x1B[A") end,
  ["terminal:down"]  = function(v) v:send_key("down",  false,false,false, "", "\x1B[B") end,
  ["terminal:left"]  = function(v) v:send_key("left",  false,false,false, "", "\x1B[D") end,
  ["terminal:right"] = function(v) v:send_key("right", false,false,false, "", "\x1B[C") end,
  ["terminal:jump-up"]    = function(v) v:send_key("up",    false,false,false, "", "\x1B[1;5A") end,
  ["terminal:jump-down"]  = function(v) v:send_key("down",  false,false,false, "", "\x1B[1;5B") end,
  ["terminal:jump-right"] = function(v) v:send_key("right", false,false,false, "", "\x1B[1;5C") end,
  ["terminal:jump-left"]  = function(v) v:send_key("left",  false,false,false, "", "\x1B[1;5D") end,
  ["terminal:home"]  = function(v) v:send_key("home",  false,false,false, "", "\x1B[H") end,
  ["terminal:end"]   = function(v) v:send_key("end",   false,false,false, "", "\x1B[F") end,
  ["terminal:escape"] = function(v) v:input("\x1B") end,
  ["terminal:f1"]  = function(v) v:send_key("f1",  false,false,false, "", "\x1BOP") end,
  ["terminal:f2"]  = function(v) v:send_key("f2",  false,false,false, "", "\x1BOQ") end,
  ["terminal:f3"]  = function(v) v:send_key("f3",  false,false,false, "", "\x1BOR") end,
  ["terminal:f4"]  = function(v) v:send_key("f4",  false,false,false, "", "\x1BOS") end,
  ["terminal:f5"]  = function(v) v:send_key("f5",  false,false,false, "", "\x1B[15~") end,
  ["terminal:f6"]  = function(v) v:send_key("f6",  false,false,false, "", "\x1B[17~") end,
  ["terminal:f7"]  = function(v) v:send_key("f7",  false,false,false, "", "\x1B[18~") end,
  ["terminal:f8"]  = function(v) v:send_key("f8",  false,false,false, "", "\x1B[19~") end,
  ["terminal:f9"]  = function(v) v:send_key("f9",  false,false,false, "", "\x1B[20~") end,
  ["terminal:f10"] = function(v) v:send_key("f10", false,false,false, "", "\x1B[21~") end,
  ["terminal:f11"] = function(v) v:send_key("f11", false,false,false, "", "\x1B[23~") end,
  ["terminal:f12"] = function(v) v:send_key("f12", false,false,false, "", "\x1B[24~") end,
  ["terminal:start"]                 = function(v) v:input("\x13") end,
  ["terminal:stop"]                  = function(v) v:input("\x11") end,
  ["terminal:cancel"]                = function(v) v:input("\x18") end,
  ["terminal:start-of-heading"]      = function(v) v:input("\x01") end,
  ["terminal:start-of-text"]         = function(v) v:input("\x02") end,
  ["terminal:enquiry"]               = function(v) v:input("\x05") end,
  ["terminal:acknowledge"]           = function(v) v:input("\x06") end,
  ["terminal:bell"]                  = function(v) v:input("\x07") end,
  ["terminal:vertical-tab"]          = function(v) v:input("\x0B") end,
  ["terminal:redraw"]                = function(v) v:input("\x0C") end,
  ["terminal:carriage-feed"]         = function(v) v:input("\x0D") end,
  ["terminal:shift-out"]             = function(v) v:input("\x0E") end,
  ["terminal:shift-in"]              = function(v) v:input("\x0F") end,
  ["terminal:data-line-escape"]      = function(v) v:input("\x10") end,
  ["terminal:history"]               = function(v) v:input("\x12") end,
  ["terminal:transpose"]             = function(v) v:input("\x14") end,
  ["terminal:negative-acknowledge"]  = function(v) v:input("\x15") end,
  ["terminal:synchronous-idle"]      = function(v) v:input("\x16") end,
  ["terminal:end-of-transmission-block"] = function(v) v:input("\x17") end,
  ["terminal:end-of-medium"]         = function(v) v:input("\x19") end,
  ["terminal:file-separator"]        = function(v) v:input("\x1C") end,
  ["terminal:group-separator"]       = function(v) v:input("\x1D") end,
  ["terminal:clear"]                 = function(v) v:input("\x0C") end,
  ["terminal:close-tab"]             = function(v) v:close() end,
})

command.add(function()
  return core.active_view and core.active_view:is(TerminalView)
         and core.active_view.selection and #core.active_view.selection == 4
end, {
  ["terminal:copy"] = function()
    local sel = core.active_view:sorted_selection()
    system.set_clipboard(
      core.active_view:get_text(sel[2], sel[1], sel[4], sel[3]))
  end,
})

-- ---------------------------------------------------------------------------
-- Terminal placement helpers
-- ---------------------------------------------------------------------------

-- Return the first open TerminalView in the node tree, or nil.
local function find_terminal_view()
  local function walk(node)
    if node.type == "leaf" then
      for _, v in ipairs(node.views) do
        if v:is(TerminalView) then return v end
      end
    else
      return walk(node.a) or walk(node.b)
    end
  end
  return walk(core.root_view.root_node)
end

-- Return the topmost/leftmost leaf of a subtree.
local function first_leaf(node)
  if node.type == "leaf" then return node end
  return first_leaf(node.a)
end

local split_to_dir = { top = "up", bottom = "down", left = "left", right = "right" }

-- Find the editor content node: the deepest subtree bounded by locked system
-- panels (status/command bars) on the configured side. Uses unlocked-leaf
-- detection so it does not depend on is_primary_node.
local function find_content_node(dir)
  local want_vsplit = (dir == "up" or dir == "down")

  local function all_locked(node)
    if node.type == "leaf" then return node.locked ~= nil end
    return all_locked(node.a) and all_locked(node.b)
  end

  local function has_content(node)
    if node.type == "leaf" then return not node.locked end
    return has_content(node.a) or has_content(node.b)
  end

  local result = nil

  local function walk(node)
    if node.type == "leaf" then return end
    local matching = (want_vsplit  and node.type == "vsplit")
                  or (not want_vsplit and node.type == "hsplit")
    if matching then
      if all_locked(node.b) and has_content(node.a) then
        result = node.a; walk(node.a); return
      end
      if all_locked(node.a) and has_content(node.b) then
        result = node.b; walk(node.b); return
      end
    else
      -- Cross-axis split (e.g. hsplit while searching for vsplit target).
      -- If one side is a locked panel (e.g. treeview), drill into the content
      -- side so we split only the editor area, not the whole block.
      if all_locked(node.a) and has_content(node.b) then
        result = node.b; walk(node.b); return
      end
      if all_locked(node.b) and has_content(node.a) then
        result = node.a; walk(node.a); return
      end
    end
    if has_content(node.a) then walk(node.a)
    elseif has_content(node.b) then walk(node.b) end
  end

  walk(core.root_view.root_node)

  if not result then
    local function find_unlocked(node)
      if node.type == "leaf" then return not node.locked and node or nil end
      return find_unlocked(node.a) or find_unlocked(node.b)
    end
    result = find_unlocked(core.root_view.root_node)
  end

  return result
end

-- Return the leaf at the configured position within the content area, or nil.
-- Purely position-based — no caching, recalculated on every call.
-- Returns nil when the content area is not yet split in the configured direction,
-- so the caller knows to create a new split.
local function find_terminal_panel(dir)
  local content = find_content_node(dir)
  if not content then return nil end

  local want_vsplit = (dir == "up" or dir == "down")
  local matching = (want_vsplit  and content.type == "vsplit")
               or (not want_vsplit and content.type == "hsplit")
  if not matching then return nil end

  local ax, ay = content.a.position.x, content.a.position.y
  local bx, by = content.b.position.x, content.b.position.y
  if dir == "down"  and by > ay then return first_leaf(content.b) end
  if dir == "up"    and by > ay then return first_leaf(content.a) end
  if dir == "right" and bx > ax then return first_leaf(content.b) end
  if dir == "left"  and bx > ax then return first_leaf(content.a) end

  return nil
end

-- Add a new terminal panel on the configured side of the content area.
-- Uses consume() to restructure in-place so the parent's reference stays valid.
local function split_content(dir)
  local Node = require "core.node"
  local target = find_content_node(dir)
  local node_type = (dir == "up" or dir == "down") and "vsplit" or "hsplit"
  local child = Node()
  child:consume(target)           -- child absorbs the whole content subtree
  target:consume(Node(node_type)) -- target becomes a fresh split node in-place
  target.a = child                -- old content on the primary side
  target.b = Node()               -- new empty leaf on the other side
  if dir == "up" or dir == "left" then
    target.a, target.b = target.b, target.a
    return target.a
  end
  return target.b
end

-- Open a new TerminalView as a tab in the appropriate panel.
local function open_terminal(opts)
  opts = common.merge(common.merge({}, config.plugins.terminal), opts or {})
  local view = TerminalView(opts)
  local prev = core.active_view

  local dir = split_to_dir[config.plugins.terminal.split] or "down"
  local panel = find_terminal_panel(dir)
  if panel then
    panel:add_view(view)
  else
    local new_panel = split_content(dir)
    new_panel:add_view(view)
  end

  -- Restore last_active_view so terminal:toggle can return to the editor.
  core.last_active_view = prev
  return view
end

command.add(nil, {
  ["terminal:open"] = function()
    open_terminal(config.plugins.terminal)
  end,
  ["terminal:open-powershell"] = function()
    if not powershell_exe then
      core.error("terminal: PowerShell not found")
      return
    end
    open_terminal({ shell = powershell_exe })
  end,
  ["terminal:open-cmd"] = function()
    local cmd = os.getenv("COMSPEC") or "C:\\Windows\\System32\\cmd.exe"
    open_terminal({ shell = cmd })
  end,
  -- Toggle between the terminal and the last editor view.
  -- Opens a new terminal (in the configured split) if none exists.
  ["terminal:toggle"] = function()
    -- Use the most recently focused terminal; fall back to any open terminal.
    if last_terminal_view and not last_terminal_view.terminal then
      last_terminal_view = nil
    end
    local term = last_terminal_view or find_terminal_view()
    if not term then
      open_terminal(config.plugins.terminal)
    elseif core.active_view:is(TerminalView) then
      local view = core.last_active_view
      if view then
        local node = core.root_view.root_node:get_node_for_view(view)
        if node then node:set_active_view(view) else core.set_active_view(view) end
      end
    else
      local node = core.root_view.root_node:get_node_for_view(term)
      if node then node:set_active_view(term) else core.set_active_view(term) end
    end
  end,
})

command.add(function()
  local term = find_terminal_view()
  return term and core.active_view ~= term
end, {
  ["terminal:focus"] = function()
    core.set_active_view(find_terminal_view())
  end,
})

-- ---------------------------------------------------------------------------
-- Status bar item
-- ---------------------------------------------------------------------------
core.status_view:add_item({
  predicate = function()
    return core.active_view:is(TerminalView) and core.active_view.terminal
  end,
  name = "terminal:info",
  alignment = StatusView.Item.RIGHT,
  get_item = function()
    local dv = core.active_view
    local cols = dv.columns or 0
    local lines = dv.lines or 0
    local shell_name = dv.options.shell:match("[^\\/]+$") or dv.options.shell
    return {
      style.text, style.font, shell_name,
      style.dim,  style.font, core.status_view.separator2,
      style.text, style.font, cols .. "x" .. lines,
    }
  end,
})

-- ---------------------------------------------------------------------------
-- Key bindings
-- ---------------------------------------------------------------------------
keymap.add({
  ["ctrl+shift+`"] = "terminal:open",
  ["alt+t"]        = "terminal:toggle",
})

local keys = {
  ["return"]              = "terminal:return",
  ["ctrl+return"]         = "terminal:return",
  ["shift+return"]        = "terminal:return",
  ["keypad enter"]        = "terminal:return",
  ["ctrl+keypad enter"]   = "terminal:return",
  ["shift+keypad enter"]  = "terminal:return",
  ["enter"]               = "terminal:enter",
  ["backspace"]           = "terminal:backspace",
  ["shift+backspace"]     = "terminal:backspace",
  ["delete"]              = "terminal:delete",
  ["ctrl+backspace"]      = "terminal:ctrl-backspace",
  ["alt+backspace"]       = "terminal:alt-backspace",
  ["ctrl+shift+c"]        = "terminal:copy",
  ["ctrl+shift+v"]        = "terminal:paste",
  ["wheel"]               = "terminal:scroll",
  ["tab"]                 = "terminal:tab",
  ["shift+tab"]           = "terminal:shift-tab",
  ["pageup"]              = "terminal:page-up",
  ["pagedown"]            = "terminal:page-down",
  ["shift+pageup"]        = "terminal:scroll-up",
  ["shift+pagedown"]      = "terminal:scroll-down",
  ["shift+end"]           = "terminal:scroll-to-end",
  ["shift+home"]          = "terminal:scroll-to-top",
  ["up"]                  = "terminal:up",
  ["down"]                = "terminal:down",
  ["left"]                = "terminal:left",
  ["right"]               = "terminal:right",
  ["ctrl+up"]             = "terminal:jump-up",
  ["ctrl+down"]           = "terminal:jump-down",
  ["ctrl+left"]           = "terminal:jump-left",
  ["ctrl+right"]          = "terminal:jump-right",
  ["alt+left"]            = "terminal:jump-left",
  ["alt+right"]           = "terminal:jump-right",
  ["home"]                = "terminal:home",
  ["end"]                 = "terminal:end",
  ["f1"]                  = "terminal:f1",
  ["f2"]                  = "terminal:f2",
  ["f3"]                  = "terminal:f3",
  ["f4"]                  = "terminal:f4",
  ["f5"]                  = "terminal:f5",
  ["f6"]                  = "terminal:f6",
  ["f7"]                  = "terminal:f7",
  ["f8"]                  = "terminal:f8",
  ["f9"]                  = "terminal:f9",
  ["f10"]                 = "terminal:f10",
  ["f11"]                 = "terminal:f11",
  ["f12"]                 = "terminal:f12",
  ["escape"]              = "terminal:escape",
  ["ctrl+a"]              = "terminal:start-of-heading",
  ["ctrl+b"]              = "terminal:start-of-text",
  ["ctrl+c"]              = "terminal:break",
  ["ctrl+d"]              = "terminal:eof",
  ["ctrl+e"]              = "terminal:enquiry",
  ["ctrl+f"]              = "terminal:acknowledge",
  ["ctrl+g"]              = "terminal:bell",
  ["ctrl+h"]              = "terminal:backspace",
  ["ctrl+i"]              = "terminal:tab",
  ["ctrl+j"]              = "terminal:return",
  ["ctrl+k"]              = "terminal:vertical-tab",
  ["ctrl+l"]              = "terminal:redraw",
  ["ctrl+m"]              = "terminal:carriage-feed",
  ["ctrl+n"]              = "terminal:shift-out",
  ["ctrl+o"]              = "terminal:shift-in",
  ["ctrl+p"]              = "terminal:data-line-escape",
  ["ctrl+q"]              = "terminal:stop",
  ["ctrl+r"]              = "terminal:history",
  ["ctrl+s"]              = "terminal:start",
  ["ctrl+t"]              = "terminal:transpose",
  ["ctrl+u"]              = "terminal:negative-acknowledge",
  ["ctrl+v"]              = "terminal:synchronous-idle",
  ["ctrl+w"]              = "terminal:end-of-transmission-block",
  ["ctrl+x"]              = "terminal:cancel",
  ["ctrl+y"]              = "terminal:end-of-medium",
  ["ctrl+z"]              = "terminal:suspend",
  ["ctrl+["]              = "terminal:escape",
  ["ctrl+\\"]             = "terminal:file-separator",
  ["ctrl+]"]              = "terminal:group-separator",
}

local non_omitted = {}
for k, v in pairs(keys) do
  local pat = config.plugins.terminal.omit_escapes
  if not pat or not k:find(pat) then non_omitted[k] = v end
end
keymap.add(non_omitted)

-- Inversion key: forward Ctrl+<letter> shortcuts to lite-xl while in terminal.
if config.plugins.terminal.inversion_key then
  local inv_cmds = {}
  local inv_keys = {}
  for i = string.byte("a"), string.byte("z") do
    local kmap = keymap.map["ctrl+" .. string.char(i)] or {}
    local forwarded = {}
    for _, v in ipairs(kmap) do
      if not v:find("terminal") then
        forwarded[#forwarded+1] = "terminal:" .. v
        inv_cmds["terminal:" .. v] = function(...) command.perform(v, ...) end
      end
    end
    if #forwarded > 0 then
      local combo = "ctrl+" .. config.plugins.terminal.inversion_key .. "+" .. string.char(i)
      if not keymap.map[combo] then
        inv_keys[combo] = forwarded
      end
    end
  end
  command.add(active_terminal_predicate, inv_cmds)
  keymap.add(inv_keys)
end

return { class = TerminalView }
