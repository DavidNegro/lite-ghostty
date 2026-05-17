/*
 * libterminal.c  —  ConPTY + libghostty-vt bridge for lite-xl (Windows)
 *
 * Exposes a Lua API used by plugins/terminal/init.lua:
 *
 *   terminal_native.new(cols, rows, scrollback, shell)  → userdata
 *   t:input(str)              write raw bytes to shell PTY
 *   t:update()                drain PTY, update render state
 *                             → nil (nothing changed) | true (redraw needed)
 *   t:lines(start, end)       render rows [start, end)  (0-based, end exclusive)
 *                             → {run, ...} per row
 *                             run = {text, fr,fg,fb,fv, br,bg,bb,bv,
 *                                    bold,italic,underline,inverse,invisible}
 *   t:cursor()                → x, y, visible, blinking, style  (0-based)
 *                             style: 0=bar 1=block 2=underline 3=hollow
 *   t:resize(cols, rows [, cell_w, cell_h])
 *   t:scrollback()            → current_up, max_up
 *   t:scrollback(delta)       scroll (positive = up into history)
 *   t:encode_key(name, ctrl, alt, shift, utf8_text)  → VT string
 *   t:bracketed_paste()       → bool  (mode 2004 active)
 *   t:focus(focused)          send focus-in/out if mode enabled
 *   t:mouse(col, row, button, mods, action)
 *   t:mouse_tracking()        → bool
 *   t:alt_screen()            → bool
 *   t:url_at(col, row)        → URI string or nil
 *   t:exited()                → false | exit_code
 *   t:close()
 */

/* Zig's MinGW headers set _WIN32_WINNT=0x0a00 (Win10) by default. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wincon.h>             /* CreatePseudoConsole, HPCON (Win10+) */
#include <processthreadsapi.h>



#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <ghostty/vt.h>

#define LITE_XL_PLUGIN_ENTRYPOINT
#include "lite_xl_plugin_api.h"

/* -------------------------------------------------------------------------
 * Key-name → GhosttyKey lookup table (lite-xl key names)
 * ---------------------------------------------------------------------- */
typedef struct { const char* name; GhosttyKey key; } KeyEntry;
static const KeyEntry key_table[] = {
    { "return",   GHOSTTY_KEY_ENTER         },
    { "escape",   GHOSTTY_KEY_ESCAPE        },
    { "backspace",GHOSTTY_KEY_BACKSPACE      },
    { "tab",      GHOSTTY_KEY_TAB           },
    { "space",    GHOSTTY_KEY_SPACE         },
    { "up",       GHOSTTY_KEY_ARROW_UP      },
    { "down",     GHOSTTY_KEY_ARROW_DOWN    },
    { "left",     GHOSTTY_KEY_ARROW_LEFT    },
    { "right",    GHOSTTY_KEY_ARROW_RIGHT   },
    { "home",     GHOSTTY_KEY_HOME          },
    { "end",      GHOSTTY_KEY_END           },
    { "insert",   GHOSTTY_KEY_INSERT        },
    { "delete",   GHOSTTY_KEY_DELETE        },
    { "pageup",   GHOSTTY_KEY_PAGE_UP       },
    { "pagedown", GHOSTTY_KEY_PAGE_DOWN     },
    { "f1",  GHOSTTY_KEY_F1  }, { "f2",  GHOSTTY_KEY_F2  },
    { "f3",  GHOSTTY_KEY_F3  }, { "f4",  GHOSTTY_KEY_F4  },
    { "f5",  GHOSTTY_KEY_F5  }, { "f6",  GHOSTTY_KEY_F6  },
    { "f7",  GHOSTTY_KEY_F7  }, { "f8",  GHOSTTY_KEY_F8  },
    { "f9",  GHOSTTY_KEY_F9  }, { "f10", GHOSTTY_KEY_F10 },
    { "f11", GHOSTTY_KEY_F11 }, { "f12", GHOSTTY_KEY_F12 },
    { "f13", GHOSTTY_KEY_F13 }, { "f14", GHOSTTY_KEY_F14 },
    { "f15", GHOSTTY_KEY_F15 }, { "f16", GHOSTTY_KEY_F16 },
    { "f17", GHOSTTY_KEY_F17 }, { "f18", GHOSTTY_KEY_F18 },
    { "f19", GHOSTTY_KEY_F19 }, { "f20", GHOSTTY_KEY_F20 },
    { "f21", GHOSTTY_KEY_F21 }, { "f22", GHOSTTY_KEY_F22 },
    { "f23", GHOSTTY_KEY_F23 }, { "f24", GHOSTTY_KEY_F24 },
    /* Writing-system keys (physical layout, lowercase) */
    { "a", GHOSTTY_KEY_A }, { "b", GHOSTTY_KEY_B }, { "c", GHOSTTY_KEY_C },
    { "d", GHOSTTY_KEY_D }, { "e", GHOSTTY_KEY_E }, { "f", GHOSTTY_KEY_F },
    { "g", GHOSTTY_KEY_G }, { "h", GHOSTTY_KEY_H }, { "i", GHOSTTY_KEY_I },
    { "j", GHOSTTY_KEY_J }, { "k", GHOSTTY_KEY_K }, { "l", GHOSTTY_KEY_L },
    { "m", GHOSTTY_KEY_M }, { "n", GHOSTTY_KEY_N }, { "o", GHOSTTY_KEY_O },
    { "p", GHOSTTY_KEY_P }, { "q", GHOSTTY_KEY_Q }, { "r", GHOSTTY_KEY_R },
    { "s", GHOSTTY_KEY_S }, { "t", GHOSTTY_KEY_T }, { "u", GHOSTTY_KEY_U },
    { "v", GHOSTTY_KEY_V }, { "w", GHOSTTY_KEY_W }, { "x", GHOSTTY_KEY_X },
    { "y", GHOSTTY_KEY_Y }, { "z", GHOSTTY_KEY_Z },
    { "0", GHOSTTY_KEY_DIGIT_0 }, { "1", GHOSTTY_KEY_DIGIT_1 },
    { "2", GHOSTTY_KEY_DIGIT_2 }, { "3", GHOSTTY_KEY_DIGIT_3 },
    { "4", GHOSTTY_KEY_DIGIT_4 }, { "5", GHOSTTY_KEY_DIGIT_5 },
    { "6", GHOSTTY_KEY_DIGIT_6 }, { "7", GHOSTTY_KEY_DIGIT_7 },
    { "8", GHOSTTY_KEY_DIGIT_8 }, { "9", GHOSTTY_KEY_DIGIT_9 },
    { "`", GHOSTTY_KEY_BACKQUOTE     }, { "-", GHOSTTY_KEY_MINUS        },
    { "=", GHOSTTY_KEY_EQUAL         }, { "[", GHOSTTY_KEY_BRACKET_LEFT  },
    { "]", GHOSTTY_KEY_BRACKET_RIGHT }, { "\\",GHOSTTY_KEY_BACKSLASH     },
    { ";", GHOSTTY_KEY_SEMICOLON     }, { "'", GHOSTTY_KEY_QUOTE         },
    { ",", GHOSTTY_KEY_COMMA         }, { ".", GHOSTTY_KEY_PERIOD        },
    { "/", GHOSTTY_KEY_SLASH         },
    { NULL, GHOSTTY_KEY_UNIDENTIFIED }
};

static GhosttyKey lookup_key(const char* name) {
    for (int i = 0; key_table[i].name; i++)
        if (strcmp(key_table[i].name, name) == 0) return key_table[i].key;
    return GHOSTTY_KEY_UNIDENTIFIED;
}

/* -------------------------------------------------------------------------
 * terminal_t — main per-session state
 * ---------------------------------------------------------------------- */
typedef struct {
    /* ConPTY handles */
    HPCON               hpcon;
    PROCESS_INFORMATION proc_info;
    HANDLE              pipe_write;     /* app → shell */
    HANDLE              pipe_read;      /* shell → app  */
    HANDLE              read_thread;
    CRITICAL_SECTION    vt_lock;        /* guards all ghostty terminal/render state */
    volatile LONG       dirty_flag;     /* 0=clean, 1=new render state available */
    volatile int        closing;

    /* libghostty-vt handles */
    GhosttyTerminal             terminal;
    GhosttyRenderState          render_state;
    GhosttyRenderStateRowIterator row_iter;
    GhosttyRenderStateRowCells  row_cells;
    GhosttyKeyEncoder           key_encoder;
    GhosttyKeyEvent             key_event;
    /* per-session dims */
    int  cols, rows;
    int  cell_w, cell_h;    /* pixel cell dimensions (from font) */

    /* title set by OSC sequences */
    char title[512];
    int  title_dirty;   /* set to 1 by effect_title_changed; cleared by l_terminal_title */

    /* exit state */
    bool exited;
    DWORD exit_code;

} terminal_t;

#define METANAME "libterminal"

static terminal_t* check_terminal(lua_State* L) {
    return (terminal_t*)luaL_checkudata(L, 1, METANAME);
}

/* -------------------------------------------------------------------------
 * Effect callbacks (called synchronously inside ghostty_terminal_vt_write)
 * ---------------------------------------------------------------------- */
static void effect_write_pty(GhosttyTerminal gt, void* ud,
                              const uint8_t* data, size_t len) {
    (void)gt;
    terminal_t* t = (terminal_t*)ud;
    if (!t->closing)
        WriteFile(t->pipe_write, data, (DWORD)len, NULL, NULL);
}

static void effect_title_changed(GhosttyTerminal gt, void* ud) {
    terminal_t* t = (terminal_t*)ud;
    GhosttyString title_str = { 0 };
    if (ghostty_terminal_get(gt, GHOSTTY_TERMINAL_DATA_TITLE, &title_str)
            == GHOSTTY_SUCCESS && title_str.len > 0) {
        size_t n = title_str.len < sizeof(t->title) - 1
                   ? title_str.len : sizeof(t->title) - 1;
        memcpy(t->title, title_str.ptr, n);
        t->title[n] = '\0';
        t->title_dirty = 1;
    }
}

static bool effect_size(GhosttyTerminal gt, void* ud, GhosttySizeReportSize* out) {
    (void)gt;
    terminal_t* t = (terminal_t*)ud;
    out->rows        = (uint16_t)t->rows;
    out->columns     = (uint16_t)t->cols;
    out->cell_width  = (uint32_t)t->cell_w;
    out->cell_height = (uint32_t)t->cell_h;
    return true;
}

static GhosttyString effect_xtversion(GhosttyTerminal gt, void* ud) {
    (void)gt; (void)ud;
    static const char ver[] = "lite-ghostty 1.0";
    return (GhosttyString){ .ptr = (const uint8_t*)ver, .len = sizeof(ver) - 1 };
}

static bool effect_device_attributes(GhosttyTerminal gt, void* ud,
                                      GhosttyDeviceAttributes* out) {
    (void)gt; (void)ud;
    out->primary.conformance_level  = GHOSTTY_DA_CONFORMANCE_LEVEL_2;
    out->primary.features[0]        = GHOSTTY_DA_FEATURE_COLUMNS_132;
    out->primary.features[1]        = GHOSTTY_DA_FEATURE_ANSI_COLOR;
    out->primary.num_features       = 2;
    out->secondary.device_type      = GHOSTTY_DA_DEVICE_TYPE_VT220;
    out->secondary.firmware_version = 10;
    out->secondary.rom_cartridge    = 0;
    out->tertiary.unit_id           = 0;
    return true;
}

/* -------------------------------------------------------------------------
 * Background ConPTY reader thread — parses VT and updates render state
 * directly so the UI thread never blocks on VT processing.
 * ---------------------------------------------------------------------- */
static DWORD WINAPI read_thread_proc(void* data) {
    terminal_t* t = (terminal_t*)data;
    char buf[4096];
    DWORD nr;
    while (!t->closing) {
        if (!ReadFile(t->pipe_read, buf, sizeof(buf), &nr, NULL) || nr == 0)
            break;
        EnterCriticalSection(&t->vt_lock);
        ghostty_terminal_vt_write(t->terminal, (const uint8_t*)buf, (size_t)nr);
        ghostty_render_state_update(t->render_state, t->terminal);
        LeaveCriticalSection(&t->vt_lock);
        InterlockedExchange(&t->dirty_flag, 1);
    }
    return 0;
}

/* -------------------------------------------------------------------------
 * ConPTY lifecycle helpers
 * ---------------------------------------------------------------------- */
static bool conpty_create(terminal_t* t,
                           const char* shell_cmd,
                           const char* env_block) {
    HRESULT hr;
    SECURITY_ATTRIBUTES sa = { sizeof(sa), NULL, TRUE };

    /* Pipe pair: shell → pipe_read  (app reads shell output) */
    HANDLE pipe_read_pty_side, pipe_write_pty_side;
    if (!CreatePipe(&t->pipe_read, &pipe_write_pty_side, &sa, 0))
        return false;
    /* Pipe pair: pipe_write → shell  (app writes to shell) */
    HANDLE pipe_read_app_side;
    if (!CreatePipe(&pipe_read_app_side, &t->pipe_write, &sa, 0)) {
        CloseHandle(t->pipe_read); CloseHandle(pipe_write_pty_side);
        return false;
    }

    COORD sz = { (SHORT)t->cols, (SHORT)t->rows };
    hr = CreatePseudoConsole(sz, pipe_read_app_side, pipe_write_pty_side,
                             0, &t->hpcon);
    CloseHandle(pipe_read_app_side);
    CloseHandle(pipe_write_pty_side);
    if (FAILED(hr)) {
        CloseHandle(t->pipe_read); CloseHandle(t->pipe_write);
        return false;
    }

    /* Build extended startup info with ConPTY attribute */
    SIZE_T attr_size = 0;
    InitializeProcThreadAttributeList(NULL, 1, 0, &attr_size);
    LPPROC_THREAD_ATTRIBUTE_LIST attr_list =
        (LPPROC_THREAD_ATTRIBUTE_LIST)malloc(attr_size);
    if (!attr_list) goto fail_pty;

    if (!InitializeProcThreadAttributeList(attr_list, 1, 0, &attr_size)) {
        free(attr_list); goto fail_pty;
    }
    if (!UpdateProcThreadAttribute(attr_list, 0,
            PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
            t->hpcon, sizeof(HPCON), NULL, NULL)) {
        DeleteProcThreadAttributeList(attr_list);
        free(attr_list); goto fail_pty;
    }

    STARTUPINFOEXW si = { 0 };
    si.StartupInfo.cb = sizeof(si);
    si.lpAttributeList = attr_list;

    /* Convert shell_cmd to wide string */
    int wlen = MultiByteToWideChar(CP_UTF8, 0, shell_cmd, -1, NULL, 0);
    wchar_t* wcmd = (wchar_t*)malloc(sizeof(wchar_t) * wlen);
    if (!wcmd) { DeleteProcThreadAttributeList(attr_list); free(attr_list); goto fail_pty; }
    MultiByteToWideChar(CP_UTF8, 0, shell_cmd, -1, wcmd, wlen);

    /* env_block is already a double-null-terminated wide-char block from Lua,
     * or NULL for inherit. lite-xl-terminal passes it pre-formatted. */
    BOOL ok = CreateProcessW(NULL, wcmd, NULL, NULL, FALSE,
                             EXTENDED_STARTUPINFO_PRESENT | CREATE_UNICODE_ENVIRONMENT,
                             (LPVOID)env_block, NULL,
                             &si.StartupInfo, &t->proc_info);
    free(wcmd);
    DeleteProcThreadAttributeList(attr_list);
    free(attr_list);
    if (!ok) goto fail_pty;

    InitializeCriticalSection(&t->vt_lock);
    t->read_thread = CreateThread(NULL, 0, read_thread_proc, t, 0, NULL);
    if (!t->read_thread) {
        TerminateProcess(t->proc_info.hProcess, 1);
        goto fail_pty;
    }
    return true;

fail_pty:
    ClosePseudoConsole(t->hpcon); t->hpcon = NULL;
    if (t->pipe_read)  { CloseHandle(t->pipe_read);  t->pipe_read  = NULL; }
    if (t->pipe_write) { CloseHandle(t->pipe_write); t->pipe_write = NULL; }
    return false;
}

static void conpty_destroy(terminal_t* t) {
    t->closing = 1;
    if (t->hpcon) { ClosePseudoConsole(t->hpcon); t->hpcon = NULL; }
    if (t->read_thread) {
        WaitForSingleObject(t->read_thread, 2000);
        TerminateThread(t->read_thread, 0);
        CloseHandle(t->read_thread); t->read_thread = NULL;
    }
    if (t->proc_info.hProcess) {
        TerminateProcess(t->proc_info.hProcess, 1);
        CloseHandle(t->proc_info.hProcess);
        CloseHandle(t->proc_info.hThread);
        t->proc_info.hProcess = NULL;
    }
    if (t->pipe_write) { CloseHandle(t->pipe_write); t->pipe_write = NULL; }
    if (t->pipe_read)  { CloseHandle(t->pipe_read);  t->pipe_read  = NULL; }
    DeleteCriticalSection(&t->vt_lock);
}

/* -------------------------------------------------------------------------
 * Check the atomic dirty flag set by the read thread.
 * Returns the dirty state enum value; clears flag and render-state dirty.
 * ---------------------------------------------------------------------- */
static GhosttyRenderStateDirty terminal_do_update(terminal_t* t) {
    /* Check shell exit (cheap, lock-free) */
    if (!t->exited && t->proc_info.hProcess) {
        DWORD ec;
        if (GetExitCodeProcess(t->proc_info.hProcess, &ec)
                && ec != STILL_ACTIVE) {
            t->exited    = true;
            t->exit_code = ec;
        }
    }

    /* Nothing new from the read thread? */
    if (InterlockedExchange(&t->dirty_flag, 0) == 0)
        return GHOSTTY_RENDER_STATE_DIRTY_FALSE;

    /* Snapshot the dirty type under lock. */
    EnterCriticalSection(&t->vt_lock);
    GhosttyRenderStateDirty dirty = GHOSTTY_RENDER_STATE_DIRTY_FALSE;
    ghostty_render_state_get(t->render_state,
                             GHOSTTY_RENDER_STATE_DATA_DIRTY, &dirty);
    LeaveCriticalSection(&t->vt_lock);
    return dirty;
}

/* -------------------------------------------------------------------------
 * Lua: terminal_native.new(cols, rows, scrollback, shell)
 * ---------------------------------------------------------------------- */
static int l_terminal_new(lua_State* L) {
    int cols       = (int)luaL_checkinteger(L, 1);
    int rows       = (int)luaL_checkinteger(L, 2);
    int scrollback = (int)luaL_checkinteger(L, 3);
    const char* shell = luaL_checkstring(L, 4);

    terminal_t* t = (terminal_t*)lua_newuserdata(L, sizeof(terminal_t));
    memset(t, 0, sizeof(*t));
    t->cols   = cols;
    t->rows   = rows;
    t->cell_w = 8;   /* placeholder; Lua should call resize with actual metrics */
    t->cell_h = 16;

    /* Create ghostty terminal */
    GhosttyTerminalOptions opts = {
        .cols          = (uint16_t)cols,
        .rows          = (uint16_t)rows,
        .max_scrollback= (size_t)scrollback,
    };
    if (ghostty_terminal_new(NULL, &t->terminal, opts) != GHOSTTY_SUCCESS) {
        lua_pushnil(L);
        lua_pushstring(L, "ghostty_terminal_new failed");
        return 2;
    }

    /* Register effects */
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_USERDATA, t);
    GhosttyTerminalWritePtyFn wp = effect_write_pty;
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_WRITE_PTY, wp);
    GhosttyTerminalTitleChangedFn tc = effect_title_changed;
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_TITLE_CHANGED, tc);
    GhosttyTerminalSizeFn             size_fn = effect_size;
    GhosttyTerminalXtversionFn        xtvfn   = effect_xtversion;
    GhosttyTerminalDeviceAttributesFn da_fn   = effect_device_attributes;
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_SIZE,              size_fn);
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_XTVERSION,         xtvfn);
    ghostty_terminal_set(t->terminal, GHOSTTY_TERMINAL_OPT_DEVICE_ATTRIBUTES, da_fn);

    ghostty_terminal_resize(t->terminal,
                            (uint16_t)cols, (uint16_t)rows,
                            (uint32_t)t->cell_w, (uint32_t)t->cell_h);

    /* Create render state and iterators */
    if (ghostty_render_state_new(NULL, &t->render_state) != GHOSTTY_SUCCESS)
        goto fail;
    if (ghostty_render_state_row_iterator_new(NULL, &t->row_iter) != GHOSTTY_SUCCESS)
        goto fail;
    if (ghostty_render_state_row_cells_new(NULL, &t->row_cells) != GHOSTTY_SUCCESS)
        goto fail;

    /* Create key encoder */
    if (ghostty_key_encoder_new(NULL, &t->key_encoder) != GHOSTTY_SUCCESS)
        goto fail;
    if (ghostty_key_event_new(NULL, &t->key_event) != GHOSTTY_SUCCESS)
        goto fail;

    /* Spawn shell via ConPTY */
    if (!conpty_create(t, shell, NULL))
        goto fail;

    luaL_getmetatable(L, METANAME);
    lua_setmetatable(L, -2);
    return 1;

fail:
    if (t->terminal)      ghostty_terminal_free(t->terminal);
    if (t->render_state)  ghostty_render_state_free(t->render_state);
    if (t->row_iter)      ghostty_render_state_row_iterator_free(t->row_iter);
    if (t->row_cells)     ghostty_render_state_row_cells_free(t->row_cells);
    if (t->key_encoder)   ghostty_key_encoder_free(t->key_encoder);
    if (t->key_event)     ghostty_key_event_free(t->key_event);
    lua_pushnil(L);
    lua_pushstring(L, "terminal creation failed");
    return 2;
}

/* -------------------------------------------------------------------------
 * Lua: t:input(str)  — write raw bytes to shell
 * ---------------------------------------------------------------------- */
static int l_terminal_input(lua_State* L) {
    terminal_t* t  = check_terminal(L);
    size_t len;
    const char* s  = luaL_checklstring(L, 2, &len);
    if (!t->closing && t->pipe_write && len > 0)
        WriteFile(t->pipe_write, s, (DWORD)len, NULL, NULL);
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:update()
 *   nil  — nothing changed
 *   1    — PARTIAL dirty (some rows changed)
 *   2    — FULL dirty (global state changed, redraw everything)
 *
 * Also returns a second value: number of dirty rows (for PARTIAL),
 * or 0 for FULL (all rows implicitly dirty).
 * ---------------------------------------------------------------------- */
static int l_terminal_update(lua_State* L) {
    terminal_t* t = check_terminal(L);

    GhosttyRenderStateDirty dirty = terminal_do_update(t);
    if (dirty == GHOSTTY_RENDER_STATE_DIRTY_FALSE) {
        lua_pushnil(L);
        return 1;
    }

    int dirty_row_count = 0;

    EnterCriticalSection(&t->vt_lock);
    if (dirty == GHOSTTY_RENDER_STATE_DIRTY_PARTIAL) {
        ghostty_render_state_get(t->render_state,
                                 GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
                                 &t->row_iter);
        while (ghostty_render_state_row_iterator_next(t->row_iter)) {
            bool dirty_row = false;
            ghostty_render_state_row_get(t->row_iter,
                                         GHOSTTY_RENDER_STATE_ROW_DATA_DIRTY,
                                         &dirty_row);
            if (dirty_row) dirty_row_count++;
            bool f = false;
            ghostty_render_state_row_set(t->row_iter,
                                         GHOSTTY_RENDER_STATE_ROW_OPTION_DIRTY, &f);
        }
    }
    GhosttyRenderStateDirty clean = GHOSTTY_RENDER_STATE_DIRTY_FALSE;
    ghostty_render_state_set(t->render_state,
                             GHOSTTY_RENDER_STATE_OPTION_DIRTY, &clean);
    LeaveCriticalSection(&t->vt_lock);

    lua_pushinteger(L, dirty == GHOSTTY_RENDER_STATE_DIRTY_PARTIAL ? 1 : 2);
    lua_pushinteger(L, dirty_row_count);
    return 2;
}

/* -------------------------------------------------------------------------
 * Helper: append UTF-8 bytes for a grapheme cluster into a plain char buf.
 * buf must have room for at least 4*graphemes_len bytes.
 * Returns number of bytes appended.
 * ---------------------------------------------------------------------- */
#define RUN_TEXT_MAX 8192
static int append_grapheme(terminal_t* t, char* out, int out_len) {
    uint32_t len = 0;
    ghostty_render_state_row_cells_get(t->row_cells,
        GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_LEN, &len);
    if (len == 0) {
        if (out_len < RUN_TEXT_MAX) out[out_len++] = ' ';
        return out_len;
    }
    uint32_t cps[16];
    uint32_t* buf = len <= 16 ? cps : (uint32_t*)malloc(sizeof(uint32_t)*len);
    if (!buf) { if (out_len < RUN_TEXT_MAX) out[out_len++] = '?'; return out_len; }
    ghostty_render_state_row_cells_get(t->row_cells,
        GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_BUF, buf);

    for (uint32_t i = 0; i < len && out_len + 4 < RUN_TEXT_MAX; i++) {
        uint32_t cp = buf[i];
        if (cp == 0) { out[out_len++] = ' '; continue; }
        if (cp < 0x80) {
            out[out_len++] = (char)cp;
        } else if (cp < 0x800) {
            out[out_len++] = (char)(0xC0 | (cp >> 6));
            out[out_len++] = (char)(0x80 | (cp & 0x3F));
        } else if (cp < 0x10000) {
            out[out_len++] = (char)(0xE0 | (cp >> 12));
            out[out_len++] = (char)(0x80 | ((cp >> 6) & 0x3F));
            out[out_len++] = (char)(0x80 | (cp & 0x3F));
        } else {
            out[out_len++] = (char)(0xF0 | (cp >> 18));
            out[out_len++] = (char)(0x80 | ((cp >> 12) & 0x3F));
            out[out_len++] = (char)(0x80 | ((cp >> 6) & 0x3F));
            out[out_len++] = (char)(0x80 | (cp & 0x3F));
        }
    }
    if (buf != cps) free(buf);
    return out_len;
}

/* Resolve cell fg/bg: pushes {r,g,b,valid} fields onto the already-open run table. */
static void get_cell_color(lua_State* L, terminal_t* t,
                            GhosttyRenderStateRowCellsData kind,
                            int* out_r, int* out_g, int* out_b, bool* out_valid) {
    GhosttyColorRgb c = { 0 };
    GhosttyResult r = ghostty_render_state_row_cells_get(t->row_cells, kind, &c);
    *out_valid = (r == GHOSTTY_SUCCESS);
    *out_r = c.r; *out_g = c.g; *out_b = c.b;
}

/* Build one row's Lua table from the current iterator position and push it.
 * The row iterator must already be advanced before calling this. */
static void push_row_table(lua_State* L, terminal_t* t) {
    ghostty_render_state_row_get(t->row_iter,
                                 GHOSTTY_RENDER_STATE_ROW_DATA_CELLS,
                                 &t->row_cells);

    char run_text[RUN_TEXT_MAX];
    int  run_text_len = 0;

    lua_newtable(L);
    int row_idx = lua_absindex(L, -1);
    int run_counter = 0;

    bool run_open = false;
    int  run_idx  = 0;
    int run_fr=0, run_fg=0, run_fb=0; bool run_fv=false;
    int run_br=0, run_bg=0, run_bb=0; bool run_bv=false;
    bool run_bold=false, run_italic=false, run_underline=false;
    bool run_inverse=false, run_invisible=false;

    while (ghostty_render_state_row_cells_next(t->row_cells)) {
        int fr, fg_c, fb, br, bg_c, bb;
        bool fv, bv;
        get_cell_color(L, t, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR,
                       &fr, &fg_c, &fb, &fv);
        get_cell_color(L, t, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR,
                       &br, &bg_c, &bb, &bv);

        GhosttyStyle style = GHOSTTY_INIT_SIZED(GhosttyStyle);
        ghostty_render_state_row_cells_get(t->row_cells,
            GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE, &style);
        bool bold      = style.bold;
        bool italic    = style.italic;
        bool underline = (style.underline != 0);
        bool inverse   = style.inverse;
        bool invisible = style.invisible;

        bool same_style = run_open
            && fr == run_fr && fg_c == run_fg && fb == run_fb && fv == run_fv
            && br == run_br && bg_c == run_bg && bb == run_bb && bv == run_bv
            && bold == run_bold && italic == run_italic
            && underline == run_underline
            && inverse == run_inverse && invisible == run_invisible;

        if (!same_style) {
            if (run_open) {
                lua_pushlstring(L, run_text, (size_t)run_text_len);
                lua_rawseti(L, run_idx, 1);
                lua_rawseti(L, row_idx, ++run_counter);
            }
            lua_newtable(L);
            run_idx = lua_absindex(L, -1);
            run_text_len = 0;

            run_fr=fr; run_fg=fg_c; run_fb=fb; run_fv=fv;
            run_br=br; run_bg=bg_c; run_bb=bb; run_bv=bv;
            run_bold=bold; run_italic=italic; run_underline=underline;
            run_inverse=inverse; run_invisible=invisible;
            run_open = true;

            lua_pushinteger(L, fr);         lua_rawseti(L, run_idx, 2);
            lua_pushinteger(L, fg_c);       lua_rawseti(L, run_idx, 3);
            lua_pushinteger(L, fb);         lua_rawseti(L, run_idx, 4);
            lua_pushboolean(L, fv);         lua_rawseti(L, run_idx, 5);
            lua_pushinteger(L, br);         lua_rawseti(L, run_idx, 6);
            lua_pushinteger(L, bg_c);       lua_rawseti(L, run_idx, 7);
            lua_pushinteger(L, bb);         lua_rawseti(L, run_idx, 8);
            lua_pushboolean(L, bv);         lua_rawseti(L, run_idx, 9);
            lua_pushboolean(L, bold);       lua_rawseti(L, run_idx, 10);
            lua_pushboolean(L, italic);     lua_rawseti(L, run_idx, 11);
            lua_pushboolean(L, underline);  lua_rawseti(L, run_idx, 12);
            lua_pushboolean(L, inverse);    lua_rawseti(L, run_idx, 13);
            lua_pushboolean(L, invisible);  lua_rawseti(L, run_idx, 14);
        }

        run_text_len = append_grapheme(t, run_text, run_text_len);
    }

    if (run_open) {
        lua_pushlstring(L, run_text, (size_t)run_text_len);
        lua_rawseti(L, run_idx, 1);
        lua_rawseti(L, row_idx, ++run_counter);
    }
}

/* -------------------------------------------------------------------------
 * Lua: t:lines(start, end)
 *
 * Returns an array of row-tables for the given viewport row range [start, end).
 * Used for full redraws (scroll change, resize, initial draw, FULL dirty).
 * ---------------------------------------------------------------------- */
static int l_terminal_lines(lua_State* L) {
    terminal_t* t   = check_terminal(L);
    int start       = (int)luaL_checkinteger(L, 2);
    int end_row     = (int)luaL_checkinteger(L, 3);

    lua_newtable(L);
    int outer_idx = lua_absindex(L, -1);
    int lua_row_idx = 0;
    int row = 0;

    EnterCriticalSection(&t->vt_lock);
    ghostty_render_state_get(t->render_state,
                             GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR,
                             &t->row_iter);

    while (ghostty_render_state_row_iterator_next(t->row_iter)) {
        if (row < start) { row++; continue; }
        if (row >= end_row) break;

        push_row_table(L, t);
        lua_rawseti(L, outer_idx, ++lua_row_idx);

        bool f = false;
        ghostty_render_state_row_set(t->row_iter,
                                     GHOSTTY_RENDER_STATE_ROW_OPTION_DIRTY, &f);
        row++;
    }
    LeaveCriticalSection(&t->vt_lock);

    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:poll_title()
 *   → string if the title changed since last call (OSC 0/2), nil otherwise.
 *   Clears the dirty flag on each call — call once per update tick.
 * ---------------------------------------------------------------------- */
static int l_terminal_poll_title(lua_State* L) {
    terminal_t* t = check_terminal(L);
    if (!t->title_dirty) { lua_pushnil(L); return 1; }
    t->title_dirty = 0;
    lua_pushstring(L, t->title);
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:cursor()
 *   → x, y, visible, blinking, style  (0-based; or nil if cursor not in viewport)
 *   style: 0=bar, 1=block, 2=underline, 3=block_hollow
 * ---------------------------------------------------------------------- */
static int l_terminal_cursor(lua_State* L) {
    terminal_t* t = check_terminal(L);

    EnterCriticalSection(&t->vt_lock);

    bool in_vp = false;
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_VIEWPORT_HAS_VALUE, &in_vp);
    if (!in_vp) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L); return 1;
    }

    uint16_t cx = 0, cy = 0;
    bool visible = false, blinking = false;
    GhosttyRenderStateCursorVisualStyle style =
        GHOSTTY_RENDER_STATE_CURSOR_VISUAL_STYLE_BLOCK;
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_VIEWPORT_X, &cx);
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_VIEWPORT_Y, &cy);
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_VISIBLE, &visible);
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_BLINKING, &blinking);
    ghostty_render_state_get(t->render_state,
        GHOSTTY_RENDER_STATE_DATA_CURSOR_VISUAL_STYLE, &style);

    LeaveCriticalSection(&t->vt_lock);

    lua_pushinteger(L, cx);
    lua_pushinteger(L, cy);
    lua_pushboolean(L, visible);
    lua_pushboolean(L, blinking);
    lua_pushinteger(L, (int)style);
    return 5;
}

/* -------------------------------------------------------------------------
 * Lua: t:resize(cols, rows [, cell_w, cell_h])
 * ---------------------------------------------------------------------- */
static int l_terminal_resize(lua_State* L) {
    terminal_t* t = check_terminal(L);
    int cols = (int)luaL_checkinteger(L, 2);
    int rows = (int)luaL_checkinteger(L, 3);
    int cw   = lua_isnumber(L, 4) ? (int)lua_tointeger(L, 4) : t->cell_w;
    int ch   = lua_isnumber(L, 5) ? (int)lua_tointeger(L, 5) : t->cell_h;

    if (cols == t->cols && rows == t->rows && cw == t->cell_w && ch == t->cell_h)
        return 0;

    t->cols = cols; t->rows = rows; t->cell_w = cw; t->cell_h = ch;

    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_resize(t->terminal,
                            (uint16_t)cols, (uint16_t)rows,
                            (uint32_t)cw, (uint32_t)ch);
    LeaveCriticalSection(&t->vt_lock);

    if (t->hpcon) {
        COORD sz = { (SHORT)cols, (SHORT)rows };
        ResizePseudoConsole(t->hpcon, sz);
    }
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:scrollback([delta])
 *   no arg → current_up, max_up
 *   delta   → scroll (positive = up, negative = down)
 * ---------------------------------------------------------------------- */
static int l_terminal_scrollback(lua_State* L) {
    terminal_t* t = check_terminal(L);

    if (lua_gettop(L) >= 2) {
        int delta = (int)luaL_checkinteger(L, 2);
        GhosttyTerminalScrollViewport sv = {
            .tag   = GHOSTTY_SCROLL_VIEWPORT_DELTA,
            .value = { .delta = -(intptr_t)delta },  /* negative = up */
        };
        EnterCriticalSection(&t->vt_lock);
        ghostty_terminal_scroll_viewport(t->terminal, sv);
        ghostty_render_state_update(t->render_state, t->terminal);
        LeaveCriticalSection(&t->vt_lock);
        InterlockedExchange(&t->dirty_flag, 1);
        return 0;
    }

    /* Get current scrollbar info */
    GhosttyTerminalScrollbar sb = { 0 };
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_get(t->terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &sb);
    LeaveCriticalSection(&t->vt_lock);
    /* sb.offset = distance from top; bottom = total - len */
    lua_Integer max_up    = (lua_Integer)(sb.total > sb.len ? sb.total - sb.len : 0);
    lua_Integer bottom    = max_up;
    lua_Integer current   = bottom > (lua_Integer)sb.offset
                            ? bottom - (lua_Integer)sb.offset : 0;
    lua_pushinteger(L, current);
    lua_pushinteger(L, max_up);
    return 2;
}

/* -------------------------------------------------------------------------
 * Lua: t:encode_key(key_name, ctrl, alt, shift [, utf8_text])
 *   → VT escape sequence string (may be "")
 * ---------------------------------------------------------------------- */
static int l_terminal_encode_key(lua_State* L) {
    terminal_t* t       = check_terminal(L);
    const char* name    = luaL_checkstring(L, 2);
    bool ctrl           = lua_toboolean(L, 3);
    bool alt            = lua_toboolean(L, 4);
    bool shift          = lua_toboolean(L, 5);
    size_t text_len     = 0;
    const char* text    = lua_isstring(L, 6) ? lua_tolstring(L, 6, &text_len) : NULL;

    GhosttyKey gkey = lookup_key(name);

    GhosttyMods mods = 0;
    if (shift) mods |= GHOSTTY_MODS_SHIFT;
    if (ctrl)  mods |= GHOSTTY_MODS_CTRL;
    if (alt)   mods |= GHOSTTY_MODS_ALT;

    ghostty_key_event_set_action(t->key_event, GHOSTTY_KEY_ACTION_PRESS);
    ghostty_key_event_set_key(t->key_event, gkey);
    ghostty_key_event_set_mods(t->key_event, mods);
    ghostty_key_event_set_consumed_mods(t->key_event, 0);
    if (text && text_len > 0)
        ghostty_key_event_set_utf8(t->key_event, text, text_len);
    else
        ghostty_key_event_set_utf8(t->key_event, NULL, 0);

    /* Sync encoder with terminal's current key-mode state (needs vt_lock) */
    EnterCriticalSection(&t->vt_lock);
    ghostty_key_encoder_setopt_from_terminal(t->key_encoder, t->terminal);
    LeaveCriticalSection(&t->vt_lock);

    char buf[256];
    size_t written = 0;
    GhosttyResult res = ghostty_key_encoder_encode(
        t->key_encoder, t->key_event, buf, sizeof(buf), &written);

    if (res == GHOSTTY_OUT_OF_SPACE) {
        /* Rare: sequence longer than 256 bytes — allocate dynamically */
        char* dyn = (char*)malloc(written);
        if (!dyn) { lua_pushliteral(L, ""); return 1; }
        ghostty_key_encoder_encode(t->key_encoder, t->key_event,
                                   dyn, written, &written);
        lua_pushlstring(L, dyn, written);
        free(dyn);
        return 1;
    }

    lua_pushlstring(L, buf, written);
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:exited()  →  false  or  exit_code (integer)
 * ---------------------------------------------------------------------- */
static int l_terminal_exited(lua_State* L) {
    terminal_t* t = check_terminal(L);
    if (!t->exited) {
        /* Lazy-check process state */
        if (t->proc_info.hProcess) {
            DWORD ec;
            if (GetExitCodeProcess(t->proc_info.hProcess, &ec)
                    && ec != STILL_ACTIVE) {
                t->exited    = true;
                t->exit_code = ec;
            }
        }
    }
    if (t->exited) {
        lua_pushinteger(L, (lua_Integer)t->exit_code);
    } else {
        lua_pushboolean(L, 0);
    }
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:close()
 * ---------------------------------------------------------------------- */
static int l_terminal_close(lua_State* L) {
    terminal_t* t = check_terminal(L);
    conpty_destroy(t);
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:bracketed_paste()  — true if terminal mode 2004 is active
 * ---------------------------------------------------------------------- */
static int l_terminal_bracketed_paste(lua_State* L) {
    terminal_t* t = check_terminal(L);
    bool bracketed = false;
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_mode_get(t->terminal, GHOSTTY_MODE_BRACKETED_PASTE, &bracketed);
    LeaveCriticalSection(&t->vt_lock);
    lua_pushboolean(L, bracketed);
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:focus(focused)  — send focus-in/out escape if mode enabled
 * ---------------------------------------------------------------------- */
static int l_terminal_focus(lua_State* L) {
    terminal_t* t = check_terminal(L);
    bool focused = (bool)lua_toboolean(L, 2);
    if (t->closing || !t->pipe_write) return 0;
    bool enabled = false;
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_mode_get(t->terminal, GHOSTTY_MODE_FOCUS_EVENT, &enabled);
    LeaveCriticalSection(&t->vt_lock);
    if (!enabled) return 0;
    WriteFile(t->pipe_write, focused ? "\x1b[I" : "\x1b[O", 3, NULL, NULL);
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:mouse(col, row, button, mods, action)
 *   button: 0=none 1=left 2=right 3=middle
 *   mods:   bitmask shift=1 ctrl=2 alt=4
 *   action: 0=press 1=release 2=motion
 * ---------------------------------------------------------------------- */
static int l_terminal_mouse(lua_State* L) {
    terminal_t* t  = check_terminal(L);
    int col    = (int)luaL_checkinteger(L, 2);  /* 0-based */
    int row    = (int)luaL_checkinteger(L, 3);  /* 0-based */
    int button = (int)luaL_checkinteger(L, 4);  /* 1=left 2=right 3=middle 4=wup 5=wdown 6=wleft 7=wright */
    int mods   = (int)luaL_checkinteger(L, 5);  /* GHOSTTY_MODS_* bitmask */
    int action = (int)luaL_checkinteger(L, 6);  /* 0=press 1=release 2=motion */
    if (t->closing || !t->pipe_write) return 0;

    /* Map button to VT button code (SGR/X10 standard) */
    int vt_btn;
    switch (button) {
        case 1:  vt_btn = 0;  break;  /* left */
        case 2:  vt_btn = 2;  break;  /* right */
        case 3:  vt_btn = 1;  break;  /* middle */
        case 4:  vt_btn = 64; break;  /* wheel up */
        case 5:  vt_btn = 65; break;  /* wheel down */
        case 6:  vt_btn = 66; break;  /* wheel left */
        case 7:  vt_btn = 67; break;  /* wheel right */
        default: vt_btn = 3;  break;  /* none */
    }
    /* Standard VT modifier bits: shift=4, meta/alt=8, ctrl=16 */
    if (mods & GHOSTTY_MODS_SHIFT) vt_btn |= 4;
    if (mods & GHOSTTY_MODS_ALT)   vt_btn |= 8;
    if (mods & GHOSTTY_MODS_CTRL)  vt_btn |= 16;
    /* Drag motion: add 32 */
    if (action == 2 /* MOTION */ && button > 0 && button <= 3) vt_btn |= 32;

    char buf[32];
    int len = 0;

    bool sgr = false;
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_mode_get(t->terminal, GHOSTTY_MODE_SGR_MOUSE, &sgr);
    LeaveCriticalSection(&t->vt_lock);

    if (sgr) {
        /* SGR extended: ESC [ < Cb ; Cx ; Cy M  (press/motion)
         *               ESC [ < Cb ; Cx ; Cy m  (release) */
        char final = (action == 1 /* RELEASE */) ? 'm' : 'M';
        len = snprintf(buf, sizeof(buf), "\x1b[<%d;%d;%d%c",
                       vt_btn, col + 1, row + 1, final);
    } else {
        /* Legacy X10: ESC [ M Cb Cx Cy  (1-byte per value, offset +32) */
        if (action == 1 /* RELEASE */) vt_btn = 3;  /* X10 uses 3 for all releases */
        int cx = col + 1, cy = row + 1;
        if (cx > 222) cx = 222;
        if (cy > 222) cy = 222;
        buf[0] = '\x1b'; buf[1] = '['; buf[2] = 'M';
        buf[3] = (char)(32 + vt_btn);
        buf[4] = (char)(32 + cx);
        buf[5] = (char)(32 + cy);
        len = 6;
    }

    if (len > 0) WriteFile(t->pipe_write, buf, (DWORD)len, NULL, NULL);
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:mouse_tracking()  →  bool
 * ---------------------------------------------------------------------- */
static int l_terminal_mouse_tracking(lua_State* L) {
    terminal_t* t = check_terminal(L);
    bool tracking = false;
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_get(t->terminal, GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &tracking);
    LeaveCriticalSection(&t->vt_lock);
    lua_pushboolean(L, tracking);
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:alt_screen()  →  bool
 * ---------------------------------------------------------------------- */
static int l_terminal_alt_screen(lua_State* L) {
    terminal_t* t = check_terminal(L);
    GhosttyTerminalScreen screen = GHOSTTY_TERMINAL_SCREEN_PRIMARY;
    EnterCriticalSection(&t->vt_lock);
    ghostty_terminal_get(t->terminal, GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN, &screen);
    LeaveCriticalSection(&t->vt_lock);
    lua_pushboolean(L, screen == GHOSTTY_TERMINAL_SCREEN_ALTERNATE);
    return 1;
}

/* -------------------------------------------------------------------------
 * __gc metamethod
 * ---------------------------------------------------------------------- */
static int l_terminal_gc(lua_State* L) {
    terminal_t* t = (terminal_t*)luaL_checkudata(L, 1, METANAME);
    if (!t->closing) conpty_destroy(t);
    if (t->terminal)      { ghostty_terminal_free(t->terminal);                         t->terminal      = NULL; }
    if (t->render_state)  { ghostty_render_state_free(t->render_state);                 t->render_state  = NULL; }
    if (t->row_iter)      { ghostty_render_state_row_iterator_free(t->row_iter);        t->row_iter      = NULL; }
    if (t->row_cells)     { ghostty_render_state_row_cells_free(t->row_cells);          t->row_cells     = NULL; }
    if (t->key_encoder)   { ghostty_key_encoder_free(t->key_encoder);                  t->key_encoder   = NULL; }
    if (t->key_event)     { ghostty_key_event_free(t->key_event);                      t->key_event     = NULL; }
    return 0;
}

/* -------------------------------------------------------------------------
 * Lua: t:url_at(col, row)
 *
 * Returns the OSC 8 hyperlink URI at the given viewport cell, or nil if
 * the cell has no hyperlink or is out of bounds.
 * ---------------------------------------------------------------------- */
static int l_terminal_url_at(lua_State* L) {
    terminal_t* t = check_terminal(L);
    int col = (int)luaL_checkinteger(L, 2);
    int row = (int)luaL_checkinteger(L, 3);

    GhosttyPoint point;
    point.tag = GHOSTTY_POINT_TAG_VIEWPORT;
    memset(&point.value, 0, sizeof(point.value));
    point.value.coordinate.x = (uint16_t)col;
    point.value.coordinate.y = (uint32_t)row;

    EnterCriticalSection(&t->vt_lock);

    GhosttyGridRef ref = GHOSTTY_INIT_SIZED(GhosttyGridRef);
    if (ghostty_terminal_grid_ref(t->terminal, point, &ref) != GHOSTTY_SUCCESS) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L);
        return 1;
    }

    /* Probe length with NULL buffer; GHOSTTY_OUT_OF_SPACE means URL exists. */
    size_t url_len = 0;
    GhosttyResult r = ghostty_grid_ref_hyperlink_uri(&ref, NULL, 0, &url_len);
    if (r != GHOSTTY_OUT_OF_SPACE || url_len == 0) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L);
        return 1;
    }

    char* urlbuf = (char*)malloc(url_len + 1);
    if (!urlbuf) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L); return 1;
    }
    ghostty_grid_ref_hyperlink_uri(&ref, (uint8_t*)urlbuf, url_len, &url_len);
    LeaveCriticalSection(&t->vt_lock);

    urlbuf[url_len] = '\0';
    lua_pushlstring(L, urlbuf, url_len);
    free(urlbuf);
    return 1;
}

/* -------------------------------------------------------------------------
 * Lua: t:url_span_at(col, row)
 *
 * Returns c1, c2, url for the OSC 8 span containing (col, row), scanning
 * left/right entirely in C to avoid per-cell Lua/C boundary crossings.
 * c1 is inclusive, c2 is exclusive.  Returns nil when no hyperlink present.
 * ---------------------------------------------------------------------- */
static bool cell_url_matches(terminal_t* t, int c, int row,
                              const char* url, size_t url_len)
{
    GhosttyPoint p;
    p.tag = GHOSTTY_POINT_TAG_VIEWPORT;
    memset(&p.value, 0, sizeof(p.value));
    p.value.coordinate.x = (uint16_t)c;
    p.value.coordinate.y = (uint32_t)row;

    GhosttyGridRef ref = GHOSTTY_INIT_SIZED(GhosttyGridRef);
    if (ghostty_terminal_grid_ref(t->terminal, p, &ref) != GHOSTTY_SUCCESS)
        return false;

    size_t len2 = 0;
    if (ghostty_grid_ref_hyperlink_uri(&ref, NULL, 0, &len2) != GHOSTTY_OUT_OF_SPACE
            || len2 != url_len)
        return false;

    char cmp[2048];
    char* buf = (len2 < sizeof(cmp)) ? cmp : (char*)malloc(len2 + 1);
    if (!buf) return false;
    ghostty_grid_ref_hyperlink_uri(&ref, (uint8_t*)buf, len2, &len2);
    bool same = (memcmp(buf, url, url_len) == 0);
    if (buf != cmp) free(buf);
    return same;
}

static int l_terminal_url_span_at(lua_State* L) {
    terminal_t* t = check_terminal(L);
    int col = (int)luaL_checkinteger(L, 2);
    int row = (int)luaL_checkinteger(L, 3);

    GhosttyPoint point;
    point.tag = GHOSTTY_POINT_TAG_VIEWPORT;
    memset(&point.value, 0, sizeof(point.value));
    point.value.coordinate.x = (uint16_t)col;
    point.value.coordinate.y = (uint32_t)row;

    EnterCriticalSection(&t->vt_lock);

    GhosttyGridRef ref = GHOSTTY_INIT_SIZED(GhosttyGridRef);
    if (ghostty_terminal_grid_ref(t->terminal, point, &ref) != GHOSTTY_SUCCESS) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L); return 1;
    }

    size_t url_len = 0;
    GhosttyResult r = ghostty_grid_ref_hyperlink_uri(&ref, NULL, 0, &url_len);
    if (r != GHOSTTY_OUT_OF_SPACE || url_len == 0) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L); return 1;
    }

    char* urlbuf = (char*)malloc(url_len + 1);
    if (!urlbuf) {
        LeaveCriticalSection(&t->vt_lock);
        lua_pushnil(L); return 1;
    }
    ghostty_grid_ref_hyperlink_uri(&ref, (uint8_t*)urlbuf, url_len, &url_len);
    urlbuf[url_len] = '\0';

    int c1 = col, c2 = col + 1;
    while (c1 > 0        && cell_url_matches(t, c1 - 1, row, urlbuf, url_len)) c1--;
    while (c2 < t->cols  && cell_url_matches(t, c2,     row, urlbuf, url_len)) c2++;

    LeaveCriticalSection(&t->vt_lock);

    lua_pushinteger(L, c1);
    lua_pushinteger(L, c2);
    lua_pushlstring(L, urlbuf, url_len);
    free(urlbuf);
    return 3;
}

/* -------------------------------------------------------------------------
 * Module entry point
 * ---------------------------------------------------------------------- */
__declspec(dllexport)
int luaopen_lite_xl_libterminal(lua_State* L, void* XL) {
    lite_xl_plugin_init(XL);
    /* Create metatable for terminal userdata */
    luaL_newmetatable(L, METANAME);

    lua_pushcfunction(L, l_terminal_gc);
    lua_setfield(L, -2, "__gc");

    lua_newtable(L);  /* __index table */
    static const luaL_Reg methods[] = {
        { "input",      l_terminal_input      },
        { "update",     l_terminal_update     },
        { "lines",      l_terminal_lines      },
        { "poll_title", l_terminal_poll_title },
        { "cursor",     l_terminal_cursor     },
        { "resize",     l_terminal_resize     },
        { "scrollback", l_terminal_scrollback },
        { "encode_key", l_terminal_encode_key },
        { "url_at",             l_terminal_url_at             },
        { "url_span_at",        l_terminal_url_span_at        },
        { "bracketed_paste",    l_terminal_bracketed_paste    },
        { "focus",              l_terminal_focus              },
        { "mouse",          l_terminal_mouse          },
        { "mouse_tracking", l_terminal_mouse_tracking },
        { "alt_screen",     l_terminal_alt_screen     },
        { "exited",         l_terminal_exited         },
        { "close",          l_terminal_close          },
        { NULL, NULL }
    };
    luaL_setfuncs(L, methods, 0);
    lua_setfield(L, -2, "__index");

    lua_pop(L, 1);  /* pop metatable */

    /* Module table */
    lua_newtable(L);
    lua_pushcfunction(L, l_terminal_new);
    lua_setfield(L, -2, "new");

    return 1;
}
