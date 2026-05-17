# lite-ghostty

Ghostty-backed terminal plugin for lite-xl (Windows / MSVC).

## Project layout

```
src/libterminal.c               C bridge: ConPTY + libghostty-vt
plugins/terminal/init.lua       Lua plugin
scripts/build.ps1               build script (requires Zig 0.15)
scripts/install.ps1             build + copy DLL & init.lua to lite-xl user dir
scripts/download-deps.ps1       download all deps in parallel
scripts/download-zig.ps1        download Zig into build/deps/zig/
scripts/download-ghostty.ps1    download ghostty source into build/deps/ghostty-src/
scripts/download-lite-xl.ps1    download lite-xl source into build/deps/lite-xl-src/
tests/                          manual/automated test scripts (run inside a terminal tab)
build/                          all build output and downloaded deps (gitignored)
refs/                           read-only reference repos (gitignored)
```

## Build

1. Download dependencies:

```powershell
.\scripts\download-deps.ps1
```

2. Build the DLL:

```powershell
.\scripts\build.ps1
```

Output: `build\release\libterminal.x86_64-windows.dll`

Add `-Debug` to either script for a debug build (`build\debug\`).

## Install

```powershell
.\scripts\install.ps1
```

Builds (if needed) and copies `libterminal.x86_64-windows.dll` and `init.lua` to
`%USERPROFILE%\.config\lite-xl\plugins\terminal\`.

## Smoke test

Open lite-xl, run `terminal:open-tab`. Type `dir` → colors and scrollback work.

## Key dependencies

- Zig 0.15.2 — downloaded by `scripts\download-zig.ps1` into `build\deps\zig\`
- libghostty-vt — downloaded by `scripts\download-ghostty.ps1` into `build\deps\ghostty-src\`; built by `scripts\build.ps1`
- lua 5.4 headers — from lite-xl source, downloaded into `build\deps\lite-xl-src\`

## Ghostty API headers

`build\deps\ghostty-src\zig-out-release\include\` — read these when looking up
C API types and constants.
