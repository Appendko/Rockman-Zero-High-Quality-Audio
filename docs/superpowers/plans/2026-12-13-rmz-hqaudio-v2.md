# Rockman Zero High Quality Audio v2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port the Rockman Zero High Quality Audio scripts to mGBA and BizHawk, playing the Remastered Tracks through Luacousma.

**Architecture:** One user-edited entry script (`RMZ_HQAudio.lua`) detects the emulator, loads a host adapter (`rmz/host_mgba.lua` or `rmz/host_bizhawk.lua`), Luacousma from `lib/<emulator>/`, and the pure-Lua modules `rmz/games.lua` (data), `rmz/filelist.lua` (FileList parsing and file lookup) and `rmz/core.lua` (per-frame logic). `core` talks to the emulator only through the adapter table (called `host`, never `emu`, because `emu` is a global in both emulators).

**Tech Stack:** Lua (5.4 in the emulators; code kept Lua 5.1-compatible), Luacousma v0.1.0 (`luacousma.dll`), mGBA 0.10.5+/0.11 scripting API, BizHawk 2.11.1 Lua API, Git Bash for scripts, MSYS2 `lua5.4`/`lua5.1` for host tests.

Spec: `docs/superpowers/specs/2026-12-13-rmz-hqaudio-v2-design.md`.

## Global Constraints

- Branch: all work on `feat/v2-mgba-bizhawk` in the repo `$RMZ_REPO`. Never push or merge without the user's explicit go-ahead.
- License: zlib, `Copyright (c) 2026 Append (https://github.com/Appendko)` in `LICENSE` and in each Lua file header.
- **Lua 5.1 compatibility** for `RMZ_HQAudio.lua` and everything under `rmz/` and `tests/`: no `//`, no bitwise operators (`& | ~ << >>`), no `goto`, no `utf8` library, no integer-division assumptions; use `math.floor(x / n)`.
- Never name a local or field `emu` for our own adapter; the adapter table is `host`.
- mGBA: call the mGBA API only at top level or inside the frame/shutdown callbacks, never inside a coroutine.
- BizHawk: `package.cpath` must contain an **absolute** folder; BizHawk gives no script folder through `debug.getinfo`, so `RMZ_DIR` is required there.
- No machine paths in committed files: use `$RMZ_REPO`, `$LCM_REPO`, `$LCM_DIST`, `$MGBA_DEV_EXE`, `$MGBA_0105_DIR`, `$BIZHAWK_DIR`, `$TEST_ROM`, `$RMZ_AUDIO_DIR`. Real values live in the git-ignored `docs/local-paths.md`.
- Never modify anything inside `$RMZ_AUDIO_DIR` (the user's original package, READ-ONLY); only read/copy from it.
- Never commit or distribute audio files. Never commit `lib/` (DLLs).
- Do not launch emulators or other GUI programs without asking the user first (Task 5).
- Messages printed by the scripts start with `HQAudio: `.
- Version string: `2.0.0`.
- Test command (from `$RMZ_REPO` in Git Bash), must pass under both interpreters:
  `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua` and `RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua`

---

## File Structure

| File | Responsibility |
|---|---|
| `RMZ_HQAudio.lua` | settings block, emulator detection, script folder, module + Luacousma loading, start |
| `rmz/games.lua` | ROM codes → game/region, RAM addresses, mapping rules, `mute()` |
| `rmz/filelist.lua` | parse `FileList.txt` (+ loop options), resolve audio paths, `load()` |
| `rmz/core.lua` | `core.new(o)` → player with `frame()`/`shutdown()`; all per-frame decisions |
| `rmz/host_mgba.lua` | mGBA adapter |
| `rmz/host_bizhawk.lua` | BizHawk adapter |
| `music/Z1..Z4/FileList.txt` | v1 FileLists (moved with `git mv`) |
| `tests/run.lua` | tiny test runner (`T.eq`, `T.ok`, `T.contains`) |
| `tests/test_games.lua`, `tests/test_filelist.lua`, `tests/test_core.lua`, `tests/test_bootstrap.lua` | host tests |
| `tests/fixtures/music/Z9/...` | FileList + empty audio files for resolution tests |
| `tests/hosts/run_mgba.sh`, `tests/hosts/run_bizhawk.sh` | emulator smoke runs (user-approved) |
| `tools/stage_luacousma.sh`, `tools/make_release.sh` | copy DLLs into `lib/`, build the release zip |
| `docs/manual-test-checklist.md` | manual emulator checklist |
| `README.md`, `README_zh-tw.md`, `LICENSE`, `THIRD_PARTY_NOTICES.md` | docs |

## Host adapter interface (used by Tasks 3, 4)

```
host.name                      "mgba" | "bizhawk"
host.read8(addr) / read16(addr) / read32(addr) -> integer   (little-endian, system bus)
host.write8(addr, value)
host.log(str)                  console line
host.message(str)              transient notice (BizHawk gui.addmessage; mGBA 0.11 on-screen ~2 s; mGBA 0.10 console)
host.text(slot, str|nil, color) persistent text in slot "mark" or "code"; nil clears; color "yellow"|"red"|"white"
host.key_down(name) -> bool|nil "pageup" | "pagedown" | "home" | "end"; nil = unsupported
host.movie_playing() -> bool
host.on_exit(fn)
host.run(on_frame)             mGBA: registers a frame callback and returns; BizHawk: loops forever
```

---

### Task 1: Repo restructure, test runner, `rmz/games.lua`

**Files:**
- Delete (git rm): `CreateWav_Z1.bat` `CreateWav_Z2.bat` `CreateWav_Z3.bat` `CreateWav_Z4.bat` `RMZ_HQAudio_ogg.lua` `RMZ_HQAudio_wav.lua` `RMZ_HQAudio_wav_direct.lua` `common/` `README.md` `README_zh-tw.md` `LICENSE`
- Move (git mv): `Z1_ogg/FileList.txt` → `music/Z1/FileList.txt` (same for Z2-Z4)
- Modify: `.gitignore`
- Create: `LICENSE`, `tests/run.lua`, `tests/test_games.lua`, `rmz/games.lua`, `docs/local-paths.md` (git-ignored)

**Interfaces:**
- Produces: `games.ROM_CODE_ADDR` (`0x080000AC`), `games.STOP_FLAG` (`0xFF`), `games.identify(rom_code) -> g|nil` with `g.game` (`"Z1".."Z4"`), `g.region` (`"JP"|"US"|"EU"`), `g.mute`, `g.music`, `g.stopcheck`, `g.ED`, extras (`Encounter`, `TITLE1..3`), `g.mapping(code, playing_code) -> code`; `games.mute(host, g)`.
- Produces: test runner API `T.root` (absolute repo root, forward slashes), `T.eq(got, want, msg)`, `T.ok(cond, msg)`, `T.contains(list, needle, msg)`. Each test file returns `function(T) return { ["name"] = function() ... end } end`.

- [ ] **Step 1: Install Lua 5.1 (ask the user first)**

Ask the user: "May I install MSYS2's `mingw-w64-x86_64-lua51` package (for Lua 5.1 compatibility tests)?" Only after a yes, run in Git Bash:

```bash
/c/msys64/usr/bin/pacman -S --noconfirm mingw-w64-x86_64-lua51
lua5.1 -v
lua5.4 -v
```
Expected: `Lua 5.1.5 ...` and `Lua 5.4.x ...`. If the user declines, run every test step with `lua5.4` only and note it in the final report.

- [ ] **Step 2: Restructure the repo**

```bash
cd "$RMZ_REPO"
git switch feat/v2-mgba-bizhawk
for z in 1 2 3 4; do mkdir -p music/Z$z; git mv Z${z}_ogg/FileList.txt music/Z$z/FileList.txt; done
git rm -q -r common CreateWav_Z1.bat CreateWav_Z2.bat CreateWav_Z3.bat CreateWav_Z4.bat \
  RMZ_HQAudio_ogg.lua RMZ_HQAudio_wav.lua RMZ_HQAudio_wav_direct.lua README.md README_zh-tw.md LICENSE
ls
```
Expected `ls`: `docs  music` (plus `.gitignore`).

Write `.gitignore`:
```
docs/local-paths.md
lib/
build/
NowPlaying.txt
tests/tmp_*
```

Write `LICENSE`:
```
Copyright (c) 2026 Append (https://github.com/Appendko)

This software is provided 'as-is', without any express or implied
warranty. In no event will the authors be held liable for any damages
arising from the use of this software.

Permission is granted to anyone to use this software for any purpose,
including commercial applications, and to alter it and redistribute it
freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you must not
   claim that you wrote the original software. If you use this software
   in a product, an acknowledgment in the product documentation would be
   appreciated but is not required.
2. Altered source versions must be plainly marked as such, and must not be
   misrepresented as being the original software.
3. This notice may not be removed or altered from any source distribution.
```

Write `docs/local-paths.md` (git-ignored; copy the values from `$LCM_REPO/docs/local-paths.md` and add the new ones). Template:
```markdown
# Local paths (private, git-ignored)

| Placeholder | Value |
|---|---|
| `$RMZ_REPO` | (this repo, Windows and Git Bash forms) |
| `$LCM_REPO` | (Luacousma repo) |
| `$LCM_DIST` | `$LCM_REPO/build/dist` |
| `$MGBA_DEV_EXE` | (mGBA 0.11 dev build exe) |
| `$MGBA_0105_DIR` | (mGBA 0.10.5 folder) |
| `$BIZHAWK_DIR` | (BizHawk 2.11.1 folder) |
| `$TEST_ROM` | (Rockman Zero 3 JP ROM) |
| `$RMZ_AUDIO_DIR` | (original RMZ HQ Audio package `lua` folder, READ-ONLY; audio in `Z1_ogg` .. `Z4_ogg`) |
```
Fill in the real values (they are in the controller's context / `$LCM_REPO/docs/local-paths.md`). Then confirm it is ignored:
```bash
git status --short docs/
```
Expected: no `docs/local-paths.md` line.

- [ ] **Step 3: Write the test runner**

Create `tests/run.lua`:
```lua
-- Host test runner for Rockman Zero High Quality Audio v2.
-- From the repo root (Git Bash):
--   RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua
--   RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua
-- Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.

local root = os.getenv("RMZ_TEST_ROOT")
if not root or root == "" then
  io.stderr:write("set RMZ_TEST_ROOT to the absolute repo root, e.g. RMZ_TEST_ROOT=\"$(pwd -W)\"\n")
  os.exit(2)
end
root = root:gsub("\\", "/")

local T = { root = root }

local function fmt(v)
  if type(v) == "number" and v == math.floor(v) and v >= 0 and v < 2 ^ 53 then
    return string.format("%d (0x%X)", v, v)
  end
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

function T.eq(got, want, msg)
  if got ~= want then
    error((msg and (msg .. ": ") or "") .. "expected " .. fmt(want) .. ", got " .. fmt(got), 2)
  end
end

function T.ok(cond, msg)
  if not cond then error(msg or "expected a true value", 2) end
  return cond
end

-- passes when some string in list contains needle (plain search)
function T.contains(list, needle, msg)
  for _, s in ipairs(list) do
    if tostring(s):find(needle, 1, true) then return end
  end
  error((msg and (msg .. ": ") or "") .. "no entry contains '" .. needle .. "' in: "
    .. table.concat(list, " | "), 2)
end

local FILES = { "test_games.lua", "test_filelist.lua", "test_core.lua", "test_bootstrap.lua" }
local passed, failed = 0, 0
print(_VERSION)
for _, f in ipairs(FILES) do
  local path = root .. "/tests/" .. f
  local fh = io.open(path, "r")
  if not fh then
    print("skip " .. f .. " (not written yet)")
  else
    fh:close()
    local cases = dofile(path)(T)
    local names = {}
    for name in pairs(cases) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local ok, err = pcall(cases[name])
      if ok then
        passed = passed + 1
      else
        failed = failed + 1
        print("FAIL " .. f .. " :: " .. name .. "\n     " .. tostring(err))
      end
    end
  end
end
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
```

- [ ] **Step 4: Write the failing games tests**

Create `tests/test_games.lua`:
```lua
-- Tests for rmz/games.lua
return function(T)
  local games = dofile(T.root .. "/rmz/games.lua")
  local t = {}

  t["identifies all 12 ROM codes"] = function()
    local want = {
      [0x4A5A5241] = { "Z1", "JP" }, [0x45435A41] = { "Z1", "US" }, [0x50435A41] = { "Z1", "EU" },
      [0x4A323641] = { "Z2", "JP" }, [0x45323641] = { "Z2", "US" }, [0x50323641] = { "Z2", "EU" },
      [0x4A335A42] = { "Z3", "JP" }, [0x45335A42] = { "Z3", "US" }, [0x50335A42] = { "Z3", "EU" },
      [0x4A5A3442] = { "Z4", "JP" }, [0x455A3442] = { "Z4", "US" }, [0x505A3442] = { "Z4", "EU" },
    }
    local n = 0
    for code, w in pairs(want) do
      local g = games.identify(code)
      T.ok(g, string.format("code 0x%08X", code))
      T.eq(g.game, w[1], string.format("game of 0x%08X", code))
      T.eq(g.region, w[2], string.format("region of 0x%08X", code))
      T.ok(g.mute and g.music and g.stopcheck and g.ED, "addresses present")
      n = n + 1
    end
    T.eq(n, 12)
  end

  t["unknown codes give nil"] = function()
    T.eq(games.identify(0x12345678), nil)
    T.eq(games.identify(0), nil)
  end

  t["constants"] = function()
    T.eq(games.ROM_CODE_ADDR, 0x080000AC)
    T.eq(games.STOP_FLAG, 0xFF)
  end

  t["Z1 Z2 Z4 shared addresses"] = function()
    local z1 = games.identify(0x45435A41)
    T.eq(z1.mute, 0x0202F9D2); T.eq(z1.music, 0x0202F9B0); T.eq(z1.stopcheck, 0x02022CC4); T.eq(z1.ED, 0xE32C)
    local z2 = games.identify(0x4A323641)
    T.eq(z2.mute, 0x0203E972); T.eq(z2.music, 0x0203E950); T.eq(z2.stopcheck, 0x0202ED98)
    T.eq(z2.ED, 0xFEF8); T.eq(z2.Encounter, 0x759C)
    local z4 = games.identify(0x505A3442)
    T.eq(z4.mute, 0x0203D542); T.eq(z4.music, 0x0203D520); T.eq(z4.stopcheck, 0x0202EA78)
    T.eq(z4.ED, 0x32B0); T.eq(z4.TITLE2, 0x0430); T.eq(z4.TITLE3, 0x7808)
  end

  t["Z3 region-specific addresses"] = function()
    local j = games.identify(0x4A335A42)
    T.eq(j.mute, 0x0203E892); T.eq(j.music, 0x0203E870); T.eq(j.stopcheck, 0x0202FFC8); T.eq(j.ED, 0x6A90)
    local u = games.identify(0x45335A42)
    T.eq(u.mute, 0x0203EBD2); T.eq(u.music, 0x0203EBB0); T.eq(u.stopcheck, 0x02030308); T.eq(u.ED, 0x3268)
    local e = games.identify(0x50335A42)
    T.eq(e.music, 0x0203EBB0); T.eq(e.ED, 0x3214)
  end

  t["identify returns a fresh table each time"] = function()
    local a = games.identify(0x4A335A42)
    a.music = 1
    T.eq(games.identify(0x4A335A42).music, 0x0203E870)
  end

  t["Z2 mapping keeps the ending over Guarder Room"] = function()
    local g = games.identify(0x4A323641)
    T.eq(g.mapping(0x759C, 0xFEF8), 0xFEF8)
    T.eq(g.mapping(0x759C, nil), 0x759C)
    T.eq(g.mapping(0x1234, 0xFEF8), 0x1234)
  end

  t["Z4 mapping sends TITLE3 to TITLE2"] = function()
    local g = games.identify(0x455A3442)
    T.eq(g.mapping(0x7858, nil), 0x0480)
    T.eq(g.mapping(0x5984, nil), 0x5984)
  end

  t["Z1 and Z3 mapping is identity"] = function()
    T.eq(games.identify(0x4A5A5241).mapping(0xE430, nil), 0xE430)
    T.eq(games.identify(0x4A335A42).mapping(0x2B88, 0x6A90), 0x2B88)
  end

  t["mute writes the v1 bytes"] = function()
    local w = {}
    local host = { write8 = function(a, v) w[#w + 1] = { a, v } end }
    games.mute(host, games.identify(0x4A335A42))
    T.eq(#w, 3)
    T.eq(w[1][1], 0x0203E894); T.eq(w[1][2], 0x06)
    T.eq(w[2][1], 0x0203E896); T.eq(w[2][2], 0x01)
    T.eq(w[3][1], 0x0203E898); T.eq(w[3][2], 0x00)
  end

  return t
end
```

- [ ] **Step 5: Run the tests to see them fail**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua`
Expected: an error that `rmz/games.lua` cannot be opened (dofile fails), exit code non-zero.

- [ ] **Step 6: Write `rmz/games.lua`**

```lua
-- rmz/games.lua: ROM codes, per-game/region RAM addresses and music-code mapping rules.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible.

local M = {}

M.ROM_CODE_ADDR = 0x080000AC -- u32 game code in the ROM header
M.STOP_FLAG = 0xFF           -- value at g.stopcheck when the game has no music

-- u32 ROM code (little-endian) -> game
local CODES = {
  [0x4A5A5241] = "Z1", [0x45435A41] = "Z1", [0x50435A41] = "Z1",
  [0x4A323641] = "Z2", [0x45323641] = "Z2", [0x50323641] = "Z2",
  [0x4A335A42] = "Z3", [0x45335A42] = "Z3", [0x50335A42] = "Z3",
  [0x4A5A3442] = "Z4", [0x455A3442] = "Z4", [0x505A3442] = "Z4",
}

-- the highest byte of the ROM code is the region letter
local REGIONS = { [0x4A] = "JP", [0x45] = "US", [0x50] = "EU" }

-- Addresses from v1 (common/Z1.lua - Z4.lua). `all` applies to every region; a region adds to it.
local DATA = {
  Z1 = { all = { mute = 0x0202F9D2, music = 0x0202F9B0, stopcheck = 0x02022CC4 },
         JP = { ED = 0xE430 }, US = { ED = 0xE32C },
         EU = { ED = 0xE32C } }, -- EU ending code was never confirmed in v1
  Z2 = { all = { mute = 0x0203E972, music = 0x0203E950, stopcheck = 0x0202ED98 },
         JP = { ED = 0xFEF8, Encounter = 0x759C },
         US = { ED = 0x0CB0, Encounter = 0x8354 },
         EU = { ED = 0x0CB0, Encounter = 0x8354 } },
  Z3 = { all = {},
         JP = { mute = 0x0203E892, music = 0x0203E870, stopcheck = 0x0202FFC8, ED = 0x6A90 },
         US = { mute = 0x0203EBD2, music = 0x0203EBB0, stopcheck = 0x02030308, ED = 0x3268 },
         EU = { mute = 0x0203EBD2, music = 0x0203EBB0, stopcheck = 0x02030308, ED = 0x3214 } },
  Z4 = { all = { mute = 0x0203D542, music = 0x0203D520, stopcheck = 0x0202EA78 },
         JP = { ED = 0x6844, TITLE1 = 0x8EC8, TITLE2 = 0x3804, TITLE3 = 0xAD9C },
         US = { ED = 0x3300, TITLE1 = 0x5984, TITLE2 = 0x0480, TITLE3 = 0x7858 },
         EU = { ED = 0x32B0, TITLE1 = 0x5934, TITLE2 = 0x0430, TITLE3 = 0x7808 } },
}

local function identity(code) return code end

local MAPPINGS = {
  -- Z2: after the ending song the game switches to the Guarder Room code; keep the ending playing.
  Z2 = function(g)
    return function(code, playing_code)
      if code == g.Encounter and playing_code == g.ED then return g.ED end
      return code
    end
  end,
  -- Z4: Title IV is split into several codes; TITLE3 continues TITLE2.
  Z4 = function(g)
    return function(code)
      if code == g.TITLE3 then return g.TITLE2 end
      return code
    end
  end,
}

-- identify(rom_code) -> g or nil
function M.identify(rom_code)
  local game = CODES[rom_code]
  if not game then return nil end
  local region = REGIONS[math.floor(rom_code / 0x1000000)]
  local g = { game = game, region = region }
  for k, v in pairs(DATA[game].all) do g[k] = v end
  for k, v in pairs(DATA[game][region]) do g[k] = v end
  if MAPPINGS[game] then g.mapping = MAPPINGS[game](g) else g.mapping = identity end
  return g
end

-- mute(host, g): silence the GBA music by mimicking the "dying" state (v1 technique; the
-- address was found by Fuunkao Sekai). Changes RAM, so TAS movies can desync (see TAS_SAFE).
function M.mute(host, g)
  host.write8(g.mute + 2, 0x06) -- 0x06 while dying
  host.write8(g.mute + 4, 0x01)
  host.write8(g.mute + 6, 0x00)
end

return M
```

- [ ] **Step 7: Run the tests under both interpreters**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua` then `RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua`
Expected (both): `skip test_filelist.lua ...`, `skip test_core.lua ...`, `skip test_bootstrap.lua ...`, `10 passed, 0 failed`.

- [ ] **Step 8: Commit**

```bash
git add -A
git status --short   # check: no docs/local-paths.md, no audio
git commit -m "v2: restructure repo, zlib license, test runner, games data

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: `rmz/filelist.lua`

**Files:**
- Create: `rmz/filelist.lua`, `tests/test_filelist.lua`
- Create fixtures: `tests/fixtures/music/Z9/FileList.txt`, empty files `tests/fixtures/music/Z9/01.ogg`, `02.flac`, `03.wav`, `03.mp3`, `05.mp3`

**Interfaces:**
- Produces: `filelist.NAME` (`"FileList.txt"`), `filelist.EXTENSIONS` (`{".ogg", ".flac", ".wav", ".mp3"}`), `filelist.has_extension(name) -> bool`,
  `filelist.parse(text, region) -> entries, warnings` where `entries[code] = { code, file, title, loop_start|nil, loop_end|nil, line }`,
  `filelist.resolve(entries, dir, exists) -> missing` (list of entries, sorted by code; sets `entry.path`, removes missing ones),
  `filelist.load(dir, region, exists) -> entries|nil, warnings` (`exists` optional, default uses `io.open`).

- [ ] **Step 1: Create fixtures**

```bash
mkdir -p tests/fixtures/music/Z9
for f in 01.ogg 02.flac 03.wav 03.mp3 05.mp3; do : > tests/fixtures/music/Z9/$f; done
printf -- '--Fixture FileList\n0x0001\t0x0101\t0x0201\t01\tOne\t--01.ogg exists\n0x0002\t0x0102\t0x0202\t02\tTwo\t--only 02.flac exists\n0x0003\t0x0103\t0x0203\t03\tThree\t--03.wav and 03.mp3 exist: .wav comes first\n0x0004\t0x0104\t0x0204\t04\tFour\t--missing\n0x0005\t0x0105\t0x0205\t05.mp3\tFive\t--explicit extension\n' > tests/fixtures/music/Z9/FileList.txt
cat -A tests/fixtures/music/Z9/FileList.txt | head -3
```
Expected: tabs shown as `^I`, lines end with `$`.

- [ ] **Step 2: Write the failing tests**

Create `tests/test_filelist.lua`:
```lua
-- Tests for rmz/filelist.lua
return function(T)
  local fl = dofile(T.root .. "/rmz/filelist.lua")
  local t = {}

  local function read(path)
    local fh = assert(io.open(path, "rb"))
    local s = fh:read("*a")
    fh:close()
    return s
  end
  local function count(tbl) local n = 0 for _ in pairs(tbl) do n = n + 1 end return n end

  t["v1 FileLists parse completely for every region"] = function()
    local want = { Z1 = 26, Z2 = 38, Z3 = 40, Z4 = 33 }
    for game, n in pairs(want) do
      local text = read(T.root .. "/music/" .. game .. "/FileList.txt")
      for _, region in ipairs({ "JP", "US", "EU" }) do
        local e, w = fl.parse(text, region)
        T.eq(count(e), n, game .. " " .. region .. " entries")
        T.eq(#w, 0, game .. " " .. region .. " warnings: " .. table.concat(w, " | "))
      end
    end
  end

  t["v1 FileList spot checks"] = function()
    local z1 = read(T.root .. "/music/Z1/FileList.txt")
    local e = fl.parse(z1, "JP")
    T.eq(e[0xF198].file, "01"); T.eq(e[0xF198].title, "Title"); T.eq(e[0xF198].code, 0xF198)
    T.eq(fl.parse(z1, "US")[0x0B88].file, "02")
    local z3 = fl.parse(read(T.root .. "/music/Z3/FileList.txt"), "JP")
    T.eq(z3[0x2B88].title, "Title III")
    T.eq(z3[0x2B88].loop_start, nil); T.eq(z3[0x2B88].loop_end, nil)
    T.eq(fl.parse(read(T.root .. "/music/Z2/FileList.txt"), "JP")[0xFEF8].title, "Clover")
    T.eq(fl.parse(read(T.root .. "/music/Z4/FileList.txt"), "EU")[0x32B0].file, "32")
  end

  t["BOM, CRLF, blanks and comments"] = function()
    local text = "\239\187\191--comment\r\n\r\n0x0010\t0x0011\t0x0012\t07\tSeven\t--c\r\n"
    local e, w = fl.parse(text, "US")
    T.eq(#w, 0)
    T.eq(e[0x0011].file, "07"); T.eq(e[0x0011].title, "Seven")
  end

  t["non-numeric code means no track for that region"] = function()
    local e, w = fl.parse("0x0010\t----\t0x0012\t07\tSeven\n", "US")
    T.eq(count(e), 0); T.eq(#w, 0)
  end

  t["missing title and no comment"] = function()
    local e = fl.parse("0x0010\t0x0011\t0x0012\t07\n", "JP")
    T.eq(e[0x0010].title, "")
    e = fl.parse("0x0010\t0x0011\t0x0012\t07\t--only a comment\n", "JP")
    T.eq(e[0x0010].title, "")
  end

  t["too few columns warns"] = function()
    local e, w = fl.parse("0x0010\t0x0011\n", "JP")
    T.eq(count(e), 0)
    T.contains(w, "line 1")
  end

  t["empty file name warns"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t \tTitle\n", "JP")
    T.eq(count(e), 0)
    T.contains(w, "missing file name")
  end

  t["loopstart and loopend"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t08\tCrash\tloopstart=88200\tloopend=5292000\t--Boss\n", "JP")
    T.eq(#w, 0)
    T.eq(e[0x0010].loop_start, 88200); T.eq(e[0x0010].loop_end, 5292000)
    T.eq(e[0x0010].title, "Crash")
  end

  t["looplength and case-insensitive keys"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tResistance\tLoopStart=441000\tLOOPLENGTH=4410000\n", "JP")
    T.eq(#w, 0)
    T.eq(e[0x0010].loop_start, 441000); T.eq(e[0x0010].loop_end, 4851000)
  end

  t["only loopstart is passed alone"] = function()
    local e = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\tloopstart=5\n", "JP")
    T.eq(e[0x0010].loop_start, 5); T.eq(e[0x0010].loop_end, nil)
  end

  t["bad loop values are ignored with warnings"] = function()
    local cases = {
      { "loopstart=abc", "bad value for loopstart" },
      { "loopstart=-5", "bad value for loopstart" },
      { "loopstart=1234567890123456", "bad value for loopstart" },
      { "loopstart=10\tloopend=10", "loopstart must be smaller" },
      { "loopstart=10\tloopend=20\tlooplength=5", "not both" },
      { "looplength=5", "needs loopstart" },
    }
    for _, c in ipairs(cases) do
      local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\t" .. c[1] .. "\n", "JP")
      T.ok(e[0x0010], c[1] .. ": entry kept")
      T.eq(e[0x0010].loop_start, nil, c[1]); T.eq(e[0x0010].loop_end, nil, c[1])
      T.contains(w, c[2], c[1])
      T.contains(w, "whole file loops", c[1])
    end
  end

  t["unknown option and malformed option warn but keep loop points"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\tvolume=0.8\tjunk\tloopstart=1\n", "JP")
    T.contains(w, "unknown option 'volume'")
    T.contains(w, "cannot read option 'junk'")
    T.eq(e[0x0010].loop_start, 1)
  end

  t["options after the comment are ignored"] = function()
    local e, w = fl.parse("0x0010\t0x0011\t0x0012\t11\tR\t--c\tloopstart=1\n", "JP")
    T.eq(#w, 0); T.eq(e[0x0010].loop_start, nil)
  end

  t["duplicate code warns and the later line wins"] = function()
    local e, w = fl.parse("0x0010\t0\t0\t01\tA\n0x0010\t0\t0\t02\tB\n", "JP")
    T.eq(e[0x0010].file, "02")
    T.contains(w, "already listed on line 1")
  end

  t["has_extension"] = function()
    T.eq(fl.has_extension("01.ogg"), true); T.eq(fl.has_extension("A.FLAC"), true)
    T.eq(fl.has_extension("01"), false); T.eq(fl.has_extension("Mr. X"), false)
    T.eq(fl.has_extension("01. Title"), false); T.eq(fl.has_extension("track.txt"), false)
  end

  t["resolve probes extensions in order with an injected exists"] = function()
    local present = { ["D/01.flac"] = true, ["D/01.wav"] = true, ["D/02.ogg"] = true, ["D/x.mp3"] = true }
    local exists = function(p) return present[p] == true end
    local e = fl.parse("1\t1\t1\t01\tA\n2\t2\t2\t02\tB\n3\t3\t3\t03\tC\n4\t4\t4\tx.mp3\tD\n5\t5\t5\ty.ogg\tE\n", "JP")
    local missing = fl.resolve(e, "D", exists)
    T.eq(e[1].path, "D/01.flac"); T.eq(e[2].path, "D/02.ogg"); T.eq(e[4].path, "D/x.mp3")
    T.eq(e[3], nil); T.eq(e[5], nil)
    T.eq(#missing, 2); T.eq(missing[1].code, 3); T.eq(missing[2].code, 5)
  end

  t["load reads fixtures from disk"] = function()
    local dir = T.root .. "/tests/fixtures/music/Z9"
    local e, w = fl.load(dir, "US")
    T.ok(e, "entries")
    T.eq(e[0x0101].path, dir .. "/01.ogg")
    T.eq(e[0x0102].path, dir .. "/02.flac")
    T.eq(e[0x0103].path, dir .. "/03.wav")
    T.eq(e[0x0104], nil)
    T.eq(e[0x0105].path, dir .. "/05.mp3")
    T.contains(w, "1 track(s) not found")
    T.contains(w, "0x0104 (04)")
  end

  t["load without a FileList"] = function()
    local e, w = fl.load(T.root .. "/tests/fixtures/music/none", "JP")
    T.eq(e, nil)
    T.contains(w, "cannot open")
  end

  return t
end
```

- [ ] **Step 3: Run to see failure**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua`
Expected: error opening `rmz/filelist.lua`; non-zero exit.

- [ ] **Step 4: Write `rmz/filelist.lua`**

```lua
-- rmz/filelist.lua: parse music/<Zn>/FileList.txt and find the audio files.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible.
--
-- Format (one track per line, tab-separated; lines starting with -- are comments):
--   JP <TAB> US <TAB> EU <TAB> file <TAB> title [<TAB> key=value ...] [<TAB> --comment]
-- Options: loopstart=N, loopend=N, looplength=N (sample frames of that exact file; loopend exclusive).

local M = {}

M.NAME = "FileList.txt"
M.EXTENSIONS = { ".ogg", ".flac", ".wav", ".mp3" } -- probe order for names without an extension

local KNOWN_EXT = { ogg = true, flac = true, wav = true, mp3 = true }
local COLUMN = { JP = 1, US = 2, EU = 3 }
local LOOP_KEYS = { loopstart = true, loopend = true, looplength = true }
local MAX_DIGITS = 15 -- keeps values exact integers in every Lua version

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split_tabs(line)
  local fields = {}
  for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = field end
  return fields
end

-- true when name ends in a supported audio extension (case-insensitive)
function M.has_extension(name)
  local ext = name:match("%.(%w+)$")
  return ext ~= nil and KNOWN_EXT[ext:lower()] == true
end

-- reads the key=value options in fields[first..]; returns loop_start, loop_end (nil when unset or bad)
local function read_options(fields, first, warn)
  local opts, bad = {}, false
  for i = first, #fields do
    local item = trim(fields[i])
    if item:match("^%-%-") then break end
    if item ~= "" then
      local key, value = item:match("^([%w_]+)%s*=%s*(.-)$")
      key = key and key:lower()
      if not key then
        warn("cannot read option '" .. item .. "' (expected key=value)")
      elseif not LOOP_KEYS[key] then
        warn("unknown option '" .. key .. "' ignored")
      elseif not value:match("^%d+$") or #value > MAX_DIGITS then
        warn("bad value for " .. key .. ": '" .. value .. "' (expected a whole number of sample frames)")
        bad = true
      else
        opts[key] = tonumber(value)
      end
    end
  end
  local s, e, len = opts.loopstart, opts.loopend, opts.looplength
  if not bad and len then
    if e then warn("use loopend or looplength, not both"); bad = true
    elseif not s then warn("looplength needs loopstart"); bad = true
    else e = s + len end
  end
  if not bad and s and e and s >= e then
    warn("loopstart must be smaller than loopend"); bad = true
  end
  if bad then
    warn("loop points ignored; the whole file loops")
    return nil, nil
  end
  return s, e
end

-- parse(text, region) -> entries, warnings
-- entries[code] = { code = n, file = "08", title = "Crash", loop_start = n|nil, loop_end = n|nil, line = n }
function M.parse(text, region)
  local col = COLUMN[region]
  local entries, warnings = {}, {}
  text = text:gsub("^\239\187\191", "")
  local lineno = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    lineno = lineno + 1
    local function warn(msg)
      warnings[#warnings + 1] = string.format("%s line %d: %s", M.NAME, lineno, msg)
    end
    line = line:gsub("\r$", "")
    if not (line:match("^%s*$") or line:match("^%s*%-%-")) then
      local f = split_tabs(line)
      if #f < 4 then
        warn("expected JP, US, EU codes, file and title separated by tabs")
      else
        local code = tonumber(trim(f[col]))
        local file = trim(f[4])
        if code and file == "" then
          warn("missing file name")
        elseif code then
          local e = { code = code, file = file, title = "", line = lineno }
          local first_option = 5
          if f[5] and not trim(f[5]):match("^%-%-") then
            e.title = trim(f[5])
            first_option = 6
          end
          e.loop_start, e.loop_end = read_options(f, first_option, warn)
          if entries[code] then
            warn(string.format("code 0x%04X already listed on line %d; using this line", code, entries[code].line))
          end
          entries[code] = e
        end
      end
    end
  end
  return entries, warnings
end

local function file_exists(path)
  local fh = io.open(path, "rb")
  if fh then fh:close(); return true end
  return false
end

-- resolve(entries, dir, exists) -> missing
-- Sets entry.path; removes entries whose file is not found and returns them sorted by code.
function M.resolve(entries, dir, exists)
  exists = exists or file_exists
  local missing = {}
  for _, e in pairs(entries) do
    local base = dir .. "/" .. e.file
    if M.has_extension(e.file) then
      if exists(base) then e.path = base end
    else
      for _, ext in ipairs(M.EXTENSIONS) do
        if exists(base .. ext) then e.path = base .. ext; break end
      end
    end
    if not e.path then missing[#missing + 1] = e end
  end
  table.sort(missing, function(a, b) return a.code < b.code end)
  for _, e in ipairs(missing) do entries[e.code] = nil end
  return missing
end

-- load(dir, region, exists) -> entries|nil, warnings
function M.load(dir, region, exists)
  local path = dir .. "/" .. M.NAME
  local fh = io.open(path, "rb")
  if not fh then return nil, { "cannot open " .. path } end
  local text = fh:read("*a")
  fh:close()
  local entries, warnings = M.parse(text, region)
  local missing = M.resolve(entries, dir, exists)
  if #missing > 0 then
    local names = {}
    for i, e in ipairs(missing) do names[i] = string.format("0x%04X (%s)", e.code, e.file) end
    warnings[#warnings + 1] = string.format("%d track(s) not found in %s, the GBA music plays for them: %s",
      #missing, dir, table.concat(names, ", "))
  end
  return entries, warnings
end

return M
```

- [ ] **Step 5: Run tests under both interpreters**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua` and `RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua`
Expected (both): `28 passed, 0 failed` (10 games + 18 filelist), two `skip` lines.

- [ ] **Step 6: Commit**

```bash
git add rmz/filelist.lua tests/test_filelist.lua tests/fixtures
git commit -m "v2: FileList parser with loop options and extension probing

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3: `rmz/core.lua`

**Files:**
- Create: `rmz/core.lua`, `tests/test_core.lua`

**Interfaces:**
- Consumes: `games.identify`, `games.mute`, `games.ROM_CODE_ADDR`, `games.STOP_FLAG` (Task 1); `filelist.load(dir, region) -> entries|nil, warnings` with `entries[code] = { code, file, title, path, loop_start, loop_end }` (Task 2); the host adapter interface (top of this plan); Luacousma `lcm.play(path, {loop, loop_start, loop_end, volume}) -> sound | nil, msg` and `sound:stop()`, `sound:state()`, `sound:set_volume(v)`.
- Produces: `core.new(o) -> player` with `player.frame()`, `player.shutdown()`, `player.state` (table). Options `o`: `host, lcm, games, filelist, music_dir, volume (0-100), nowplaying_file (string|nil), show_mark (bool), tas_safe (bool), log (function(str))`.

- [ ] **Step 1: Write the failing tests**

Create `tests/test_core.lua`:
```lua
-- Tests for rmz/core.lua with a fake host, fake Luacousma and fake FileList loader.
return function(T)
  local core = dofile(T.root .. "/rmz/core.lua")
  local games = dofile(T.root .. "/rmz/games.lua")
  local t = {}

  local ROM = 0x080000AC
  local Z3J, Z2J, Z4J = 0x4A335A42, 0x4A323641, 0x4A5A3442
  local Z3_MUSIC, Z3_STOP, Z3_MUTE = 0x0203E870, 0x0202FFC8, 0x0203E892
  local Z2_MUSIC = 0x0203E950

  local function env(opts)
    opts = opts or {}
    local ram = {}
    local host = { writes = {}, messages = {}, texts = {}, keys = {}, movie = false }
    function host.read8(a) return ram[a] or 0 end
    function host.read16(a)
      if host.explode then error("boom") end
      return ram[a] or 0
    end
    function host.read32(a) return ram[a] or 0 end
    function host.write8(a, v) host.writes[#host.writes + 1] = a end
    function host.key_down(k) return host.keys[k] end
    function host.text(slot, s) host.texts[slot] = s end
    function host.message(s) host.messages[#host.messages + 1] = s end
    function host.movie_playing() return host.movie end

    local lcm = { plays = {}, attempts = 0, fail = {} }
    function lcm.play(path, args)
      lcm.attempts = lcm.attempts + 1
      if lcm.fail[path] then return nil, "cannot open file" end
      local snd = { path = path, args = args, st = "playing", vol = args.volume }
      function snd:stop() self.st = "stopped" end
      function snd:state() return self.st end
      function snd:set_volume(v) self.vol = v end
      lcm.plays[#lcm.plays + 1] = snd
      return snd
    end

    local loaded = {}
    local filelist = {}
    function filelist.load(dir, region)
      loaded[#loaded + 1] = dir .. "|" .. region
      if opts.no_filelist then return nil, { "cannot open " .. dir .. "/FileList.txt" } end
      local function e(code, file, title, ls, le)
        return { code = code, file = file, title = title, path = dir .. "/" .. file .. ".ogg", loop_start = ls, loop_end = le }
      end
      return {
        [0x2B88] = e(0x2B88, "01", "Title III"),
        [0x56BC] = e(0x56BC, "02", "Neo Arcadia March", 10, 20),
        [0x6A90] = e(0x6A90, "40", "Ending"),
        [0xFEF8] = e(0xFEF8, "37", "Clover"),
        [0x759C] = e(0x759C, "04", "Guarder Room"),
      }, { "a warning" }
    end

    local logs = {}
    local player = core.new({
      host = host, lcm = lcm, games = games, filelist = filelist, music_dir = "M",
      volume = opts.volume or 50, nowplaying_file = opts.nowplaying_file,
      show_mark = true, tas_safe = opts.tas_safe ~= false,
      log = function(s) logs[#logs + 1] = s end,
    })
    return { ram = ram, host = host, lcm = lcm, player = player, logs = logs, loaded = loaded }
  end

  local function z3(e, code)
    e.ram[ROM] = Z3J
    e.ram[Z3_MUSIC] = code
    e.ram[Z3_STOP] = 0
  end

  local function frames(e, n) for _ = 1, n do e.player.frame() end end

  t["plays the listed track and mutes"] = function()
    local e = env()
    z3(e, 0x2B88)
    frames(e, 1)
    T.eq(e.loaded[1], "M/Z3|JP")
    T.eq(#e.lcm.plays, 1)
    local s = e.lcm.plays[1]
    T.eq(s.path, "M/Z3/01.ogg"); T.eq(s.args.loop, true); T.eq(s.args.volume, 1)
    T.eq(#e.host.writes, 3); T.eq(e.host.writes[1], Z3_MUTE + 2)
    T.contains(e.host.messages, "Title III")
    T.eq(e.host.texts.mark, "HQ")
    T.contains(e.logs, "a warning")
    T.contains(e.logs, "Z3 (JP), 5 tracks")
    T.contains(e.logs, "play 0x2B88 01")
  end

  t["keeps playing without restarting and mutes every frame"] = function()
    local e = env()
    z3(e, 0x2B88)
    frames(e, 3)
    T.eq(#e.lcm.plays, 1)
    T.eq(#e.host.writes, 9)
  end

  t["switches tracks and passes loop points"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_MUSIC] = 0x56BC; frames(e, 1)
    T.eq(#e.lcm.plays, 2)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(e.lcm.plays[2].args.loop_start, 10); T.eq(e.lcm.plays[2].args.loop_end, 20)
  end

  t["stop flag stops music but not the ending"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_STOP] = 0xFF; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(#e.host.writes, 3)
    T.eq(e.host.texts.mark, nil)
    e.ram[Z3_MUSIC] = 0x6A90; frames(e, 1)
    T.eq(#e.lcm.plays, 2); T.eq(e.lcm.plays[2].path, "M/Z3/40.ogg")
  end

  t["code 0 stops"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[Z3_MUSIC] = 0; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
  end

  t["unlisted code: GBA music, LQ mark, no mute"] = function()
    local e = env()
    z3(e, 0x1111); frames(e, 2)
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0)
    T.eq(e.host.texts.mark, "LQ")
  end

  t["play failure: warn once, no retry, no mute"] = function()
    local e = env()
    e.lcm.fail["M/Z3/01.ogg"] = true
    z3(e, 0x2B88); frames(e, 3)
    T.eq(e.lcm.attempts, 1); T.eq(#e.host.writes, 0)
    T.contains(e.logs, "cannot play M/Z3/01.ogg")
    T.eq(e.host.texts.mark, "LQ")
  end

  t["movie playback: no mute writes when TAS_SAFE"] = function()
    local e = env()
    e.host.movie = true
    z3(e, 0x2B88); frames(e, 2)
    T.eq(#e.lcm.plays, 1); T.eq(#e.host.writes, 0)
    local e2 = env({ tas_safe = false })
    e2.host.movie = true
    z3(e2, 0x2B88); frames(e2, 1)
    T.eq(#e2.host.writes, 3)
  end

  t["volume keys change the sound volume every 5 frames"] = function()
    local e = env()
    z3(e, 0x2B88)
    e.host.keys.pageup = true
    frames(e, 10)
    T.eq(e.player.state.volume, 52)
    T.eq(e.lcm.plays[1].vol, 52 / 50)
    T.contains(e.host.messages, "HQAudio Volume: 52/100")
    e.host.keys.pageup = nil; e.host.keys.pagedown = true
    frames(e, 5)
    T.eq(e.player.state.volume, 51)
  end

  t["volume clamps at 0 and 100"] = function()
    local e = env({ volume = 100 })
    z3(e, 0x2B88)
    e.host.keys.pageup = true
    frames(e, 10)
    T.eq(e.player.state.volume, 100)
    local e2 = env({ volume = -7 })
    T.eq(e2.player.state.volume, 0)
    z3(e2, 0x2B88); e2.host.keys.pagedown = true; frames(e2, 5)
    T.eq(e2.player.state.volume, 0)
    T.eq(env({ volume = 250 }).player.state.volume, 100)
  end

  t["home and end toggle the music code display"] = function()
    local e = env()
    z3(e, 0x2B88)
    e.host.keys.home = true; frames(e, 1)
    T.eq(e.host.texts.code, "0x2B88")
    e.host.keys.home = nil; e.host.keys["end"] = true; frames(e, 1)
    T.eq(e.host.texts.code, nil)
  end

  t["ROM change reloads"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.ram[ROM] = Z4J; frames(e, 1)
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(e.loaded[2], "M/Z4|JP")
  end

  t["unsupported ROM is reported once"] = function()
    local e = env()
    e.ram[ROM] = 0x11111111
    frames(e, 3)
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0); T.eq(e.host.texts.mark, nil)
    local n = 0
    for _, s in ipairs(e.logs) do if s:find("not a supported", 1, true) then n = n + 1 end end
    T.eq(n, 1)
  end

  t["missing FileList: warning, GBA music"] = function()
    local e = env({ no_filelist = true })
    z3(e, 0x2B88); frames(e, 2)
    T.contains(e.logs, "cannot open M/Z3/FileList.txt")
    T.eq(#e.lcm.plays, 0); T.eq(#e.host.writes, 0)
  end

  t["Z2 ending survives the Guarder Room code"] = function()
    local e = env()
    e.ram[ROM] = Z2J
    e.ram[Z2_MUSIC] = 0xFEF8; frames(e, 1)
    e.ram[Z2_MUSIC] = 0x759C; frames(e, 2)
    T.eq(#e.lcm.plays, 1); T.eq(e.lcm.plays[1].st, "playing")
    local e2 = env()
    e2.ram[ROM] = Z2J; e2.ram[Z2_MUSIC] = 0x759C; frames(e2, 1)
    T.eq(e2.lcm.plays[1].path, "M/Z2/04.ogg")
  end

  t["replays when the sound was stopped from outside"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.lcm.plays[1].st = "stopped"
    frames(e, 1)
    T.eq(#e.lcm.plays, 2)
  end

  t["internal error: report once, stop music, stop muting"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.host.explode = true
    frames(e, 3)
    T.contains(e.logs, "internal error")
    T.eq(e.lcm.plays[1].st, "stopped")
    T.eq(#e.host.writes, 3)
    local n = 0
    for _, s in ipairs(e.logs) do if s:find("internal error", 1, true) then n = n + 1 end end
    T.eq(n, 1)
  end

  t["NowPlaying file follows the title"] = function()
    local path = T.root .. "/tests/tmp_nowplaying.txt"
    local function read()
      local fh = io.open(path, "rb"); local s = fh:read("*a"); fh:close(); return s
    end
    local e = env({ nowplaying_file = path })
    z3(e, 0x2B88); frames(e, 1)
    T.eq(read(), "Title III")
    e.ram[Z3_MUSIC] = 0; frames(e, 1)
    T.eq(read(), "")
    os.remove(path)
  end

  t["shutdown stops the music"] = function()
    local e = env()
    z3(e, 0x2B88); frames(e, 1)
    e.player.shutdown()
    T.eq(e.lcm.plays[1].st, "stopped")
  end

  return t
end
```

- [ ] **Step 2: Run to see failure**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua`
Expected: error opening `rmz/core.lua`; non-zero exit.

- [ ] **Step 3: Write `rmz/core.lua`**

```lua
-- rmz/core.lua: per-frame logic of Rockman Zero High Quality Audio.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- Lua 5.1-compatible. Talks to the emulator only through the host adapter.

local M = {}

local function clamp_volume(v)
  v = math.floor(tonumber(v) or 50)
  if v < 0 then v = 0 elseif v > 100 then v = 100 end
  return v
end

-- new(o) -> player { frame = function(), shutdown = function(), state = table }
-- o: host, lcm, games, filelist, music_dir, volume, nowplaying_file, show_mark, tas_safe, log
function M.new(o)
  local host, lcm, games, filelist = o.host, o.lcm, o.games, o.filelist
  local log = o.log or print
  local st = {
    rom = nil, g = nil, tracks = nil, failed = {},
    playing = nil, sound = nil, title = nil,
    volume = clamp_volume(o.volume), frame = 0, show_code = false, dead = false,
  }

  local function set_title(title)
    if title == st.title then return end
    st.title = title
    if o.nowplaying_file then
      local fh = io.open(o.nowplaying_file, "w")
      if fh then
        fh:write(title)
        fh:close()
      elseif not st.nowplaying_warned then
        st.nowplaying_warned = true
        log("HQAudio: cannot write " .. o.nowplaying_file)
      end
    end
  end

  local function stop()
    if st.sound then st.sound:stop() end
    st.sound, st.playing = nil, nil
    set_title("")
  end

  local function play(code)
    local t = st.tracks[code]
    local sound, msg = lcm.play(t.path, {
      loop = true, loop_start = t.loop_start, loop_end = t.loop_end, volume = st.volume / 50,
    })
    if not sound then
      st.failed[code] = true
      log(string.format("HQAudio: cannot play %s, the GBA music plays instead: %s", t.path, tostring(msg)))
      return
    end
    if msg then log("HQAudio: " .. t.path .. ": " .. tostring(msg)) end
    st.sound, st.playing = sound, code
    log(string.format("HQAudio: play 0x%04X %s", code, t.file))
    if t.title ~= "" then host.message(t.title) end
    set_title(t.title)
  end

  local function load_game(rom)
    stop()
    st.g, st.tracks, st.failed = nil, nil, {}
    local g = games.identify(rom)
    if not g then
      log(string.format("HQAudio: ROM code 0x%08X is not a supported Rockman Zero game", rom))
      return
    end
    local dir = o.music_dir .. "/" .. g.game
    local tracks, warnings = filelist.load(dir, g.region)
    for _, w in ipairs(warnings) do log("HQAudio: " .. w) end
    if not tracks then return end
    local n = 0
    for _ in pairs(tracks) do n = n + 1 end
    log(string.format("HQAudio: %s (%s), %d tracks from %s", g.game, g.region, n, dir))
    st.g, st.tracks = g, tracks
  end

  local function handle_keys()
    if st.frame % 5 == 0 then
      local v = st.volume
      if host.key_down("pageup") and v < 100 then v = v + 1
      elseif host.key_down("pagedown") and v > 0 then v = v - 1 end
      if v ~= st.volume then
        st.volume = v
        if st.sound then st.sound:set_volume(v / 50) end
        host.message(string.format("HQAudio Volume: %d/100", v))
      end
    end
    if host.key_down("home") then st.show_code = true end
    if host.key_down("end") then st.show_code = false end
  end

  local function draw(code, stopflag)
    if o.show_mark then
      if st.playing then host.text("mark", "HQ", "yellow")
      elseif st.g and not stopflag then host.text("mark", "LQ", "red")
      else host.text("mark", nil) end
    end
    if st.show_code and code then host.text("code", string.format("0x%04X", code), "yellow")
    else host.text("code", nil) end
  end

  local function step()
    st.frame = st.frame + 1
    local rom = host.read32(games.ROM_CODE_ADDR)
    if rom ~= st.rom then
      st.rom = rom
      load_game(rom)
    end
    handle_keys()
    local g = st.g
    if not g then
      draw(nil, true)
      return
    end
    local raw = host.read16(g.music)
    local code = g.mapping(raw, st.playing)
    local stopflag = host.read8(g.stopcheck) == games.STOP_FLAG
    if (stopflag and code ~= g.ED) or code == 0 then
      stop()
    elseif st.tracks[code] and not st.failed[code] then
      if st.playing ~= code then
        stop()
        play(code)
      elseif st.sound:state() == "stopped" then
        st.sound, st.playing = nil, nil
        play(code)
      end
      if st.playing == code and not (o.tas_safe and host.movie_playing()) then games.mute(host, g) end
    else
      stop()
    end
    draw(raw, stopflag)
  end

  local player = { state = st }

  function player.frame()
    if st.dead then return end
    local ok, err = pcall(step)
    if not ok then
      st.dead = true
      log("HQAudio: internal error, HD audio is off until the script is restarted: " .. tostring(err))
      pcall(stop)
      pcall(host.text, "mark", nil)
      pcall(host.text, "code", nil)
    end
  end

  function player.shutdown()
    pcall(stop)
  end

  return player
end

return M
```

- [ ] **Step 4: Run tests under both interpreters**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua` and `RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua`
Expected (both): `47 passed, 0 failed` (10 + 18 + 19), one `skip` line. `git status --short` shows no `tests/tmp_nowplaying.txt`.

- [ ] **Step 5: Commit**

```bash
git add rmz/core.lua tests/test_core.lua
git commit -m "v2: core per-frame logic (play/stop/mute, mapping, hotkeys, marks, NowPlaying)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4: Host adapters and entry script

**Files:**
- Create: `rmz/host_bizhawk.lua`, `rmz/host_mgba.lua`, `RMZ_HQAudio.lua`, `tests/test_bootstrap.lua`

**Interfaces:**
- Consumes: `core.new(o)` (Task 3), `games` (Task 1), `filelist` (Task 2), Luacousma `require("luacousma")` with `lcm.version()`, `lcm.stop_all()`, `lcm.play`.
- Produces: the host adapter interface (top of this plan); `RMZ_HQAudio.lua` with local settings `RMZ_DIR, MUSIC_DIR, VOLUME, NOWPLAYING, NOWPLAYING_FILE, SHOW_MARK, TAS_SAFE, LOG_FILE` on lines starting `local <NAME>` padded to the same column (Task 5's runners edit `RMZ_DIR` and `LOG_FILE` with `sed`); startup log line `HQAudio 2.0.0 on <host> | <lcm.version()>`.

- [ ] **Step 1: Write the failing bootstrap tests**

Create `tests/test_bootstrap.lua`:
```lua
-- Runs RMZ_HQAudio.lua on the host with fake BizHawk / mGBA globals and a fake Luacousma.
return function(T)
  local t = {}
  local GLOBALS = { "callbacks", "console", "client", "event", "emu", "memory", "gui", "input", "movie",
                    "canvas", "image", "C", "script" }
  local real_print = print

  local function reset()
    for _, k in ipairs(GLOBALS) do _G[k] = nil end
    _G.print = real_print
    package.loaded["luacousma"] = nil
    package.preload["luacousma"] = nil
  end

  local function fake_lcm(env)
    package.preload["luacousma"] = function()
      return {
        version = function() return "luacousma fake" end,
        stop_all = function() env.stopped = true end,
        play = function(path) env.played[#env.played + 1] = path; return nil, "fake" end,
      }
    end
  end

  local function z3_ram()
    return { [0x080000AC] = 0x4A335A42, [0x0203E870] = 0x2B88, [0x0202FFC8] = 0 }
  end

  local function new_env()
    return { prints = {}, texts = {}, exits = {}, writes = {}, frames = 0, played = {}, buffer = {}, cb = {} }
  end

  local function fake_bizhawk(env, ram, max_frames)
    local function rd(a, d) assert(d == "System Bus", "domain"); return ram[a] or 0 end
    _G.client = {}
    _G.event = { onexit = function(fn) env.exits[#env.exits + 1] = fn end }
    _G.emu = { frameadvance = function()
      env.frames = env.frames + 1
      if env.frames >= max_frames then error("STOP_TEST", 0) end
    end }
    _G.memory = { read_u8 = rd, read_u16_le = rd, read_u32_le = rd,
                  write_u8 = function(a, v, d) env.writes[#env.writes + 1] = a end }
    _G.gui = { text = function(x, y, s) env.texts[#env.texts + 1] = s end,
               addmessage = function(s) env.prints[#env.prints + 1] = "msg:" .. s end }
    _G.input = { get = function() return {} end }
    _G.movie = { mode = function() return "INACTIVE" end }
    _G.print = function(s) env.prints[#env.prints + 1] = tostring(s) end
  end

  local function fake_mgba(env, ram)
    _G.callbacks = { add = function(self, name, fn) env.cb[name] = fn; return 1 end }
    _G.console = {
      log = function(self, s) env.prints[#env.prints + 1] = s end,
      createBuffer = function(self, name)
        return { clear = function(b) env.buffer = {} end,
                 print = function(b, s) env.buffer[#env.buffer + 1] = s end }
      end,
    }
    local function rd(self, a) return ram[a] or 0 end
    _G.emu = { read8 = rd, read16 = rd, read32 = rd,
               write8 = function(self, a, v) env.writes[#env.writes + 1] = a end }
  end

  t["BizHawk: loads modules and Luacousma, recognizes Z3 JP, draws LQ, registers exit"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_bizhawk(env, z3_ram(), 3)
    local cpath_before = package.cpath
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    local cpath_after = package.cpath
    package.cpath = cpath_before
    reset()
    T.eq(ok, false); T.eq(err, "STOP_TEST")
    T.contains(env.prints, "HQAudio 2.0.0 on bizhawk | luacousma fake")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.prints, "track(s) not found") -- repo has FileLists but no audio
    T.contains(env.texts, "LQ")
    T.eq(#env.writes, 0)
    T.ok(cpath_after:find("\\lib\\bizhawk\\?.dll;", 1, true), "cpath has lib\\bizhawk: " .. cpath_after)
    T.eq(#env.exits, 1)
    env.exits[1]()
    T.eq(env.stopped, true)
  end

  t["mGBA 0.10 style: frame callback, console buffer marks"] = function()
    reset()
    local env = new_env()
    fake_lcm(env)
    fake_mgba(env, z3_ram())
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    T.ok(ok, tostring(err))
    T.ok(env.cb.frame, "frame callback registered")
    T.ok(env.cb.shutdown, "shutdown callback registered")
    env.cb.frame(); env.cb.frame()
    reset()
    T.contains(env.prints, "HQAudio 2.0.0 on mgba")
    T.contains(env.prints, "Z3 (JP)")
    T.contains(env.buffer, "LQ")
  end

  t["Luacousma missing: one clear message, no loop"] = function()
    reset()
    local env = new_env()
    fake_mgba(env, z3_ram())
    local saved = package.cpath
    package.cpath = ""
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    package.cpath = saved
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "cannot load Luacousma")
    T.eq(env.cb.frame, nil)
  end

  t["unknown emulator: message and return"] = function()
    reset()
    local env = new_env()
    _G.print = function(s) env.prints[#env.prints + 1] = tostring(s) end
    local ok, err = pcall(dofile, T.root .. "/RMZ_HQAudio.lua")
    reset()
    T.ok(ok, tostring(err))
    T.contains(env.prints, "unsupported emulator")
  end

  return t
end
```

Note for the "Luacousma missing" test: with `package.cpath = ""` the entry script prepends only `lib\mgba\?.dll`, where no DLL exists in a fresh checkout (`lib/` is git-ignored and staged only in Task 5). If `lib/mgba/luacousma.dll` was staged, that test would try to load the real DLL into the host Lua and fail differently; run Task 4 tests before staging, and Task 5 Step 1 adds a guard.

- [ ] **Step 2: Run to see failure**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua`
Expected: 4 FAIL lines in `test_bootstrap.lua` (cannot open `RMZ_HQAudio.lua`), `47 passed, 4 failed`.

- [ ] **Step 3: Write `rmz/host_bizhawk.lua`**

```lua
-- rmz/host_bizhawk.lua: BizHawk (EmuHawk 2.11.x) adapter.
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.

local H = { name = "bizhawk" }

local DOMAIN = "System Bus"
local KEYS = { pageup = { "PageUp", "Prior" }, pagedown = { "PageDown", "Next" }, home = { "Home" }, ["end"] = { "End" } }
local POS = { mark = { 2, 2 }, code = { 30, 2 } }
local slots = {} -- slot -> { text, color }; gui.text lasts one frame, so run() redraws every frame

function H.read8(a) return memory.read_u8(a, DOMAIN) end
function H.read16(a) return memory.read_u16_le(a, DOMAIN) end
function H.read32(a) return memory.read_u32_le(a, DOMAIN) end
function H.write8(a, v) memory.write_u8(a, v, DOMAIN) end

function H.log(s) print(s) end
function H.message(s) gui.addmessage(s) end

function H.text(slot, s, color)
  if s then slots[slot] = { s, color or "white" } else slots[slot] = nil end
end

function H.key_down(name)
  local pressed = input.get()
  for _, k in ipairs(KEYS[name] or {}) do
    if pressed[k] then return true end
  end
  return false
end

function H.movie_playing() return movie.mode() == "PLAY" end

function H.on_exit(fn) event.onexit(fn) end

function H.run(on_frame)
  while true do
    on_frame()
    for slot, t in pairs(slots) do
      local p = POS[slot] or { 2, 20 }
      gui.text(p[1], p[2], t[1], t[2])
    end
    emu.frameadvance()
  end
end

return H
```

- [ ] **Step 4: Write `rmz/host_mgba.lua`**

```lua
-- rmz/host_mgba.lua: mGBA adapter (0.10.5+ and 0.11).
-- Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
-- mGBA 0.10.x rejects its API inside coroutines: everything here runs at top level or in callbacks.
-- 0.11 adds `canvas` (on-screen text) and `input` (keyboard); 0.10.x falls back to the console.

local H = { name = "mgba" }

local KEYS = { pageup = "PAGE_UP", pagedown = "PAGE_DOWN", home = "HOME", ["end"] = "END" }
local COLORS = { yellow = 0xFFFFFF00, red = 0xFFFF0000, white = 0xFFFFFFFF }
local POS = { mark = { 2, 0 }, code = { 24, 0 }, msg = { 2, 146 } }
local MESSAGE_FRAMES = 120

local has_canvas = canvas ~= nil and image ~= nil
local has_keys = input ~= nil and C ~= nil and C.KEY ~= nil

local slots, dirty, msg_left = {}, false, 0
local layer, painter, buffer

-- `emu` is looked up when called: mGBA sets it only while a game is loaded.
function H.read8(a) return emu:read8(a) end
function H.read16(a) return emu:read16(a) end
function H.read32(a) return emu:read32(a) end
function H.write8(a, v) emu:write8(a, v) end

function H.log(s) console:log(s) end

local function set_slot(slot, s, color)
  local old = slots[slot]
  if s == nil then
    if old then slots[slot] = nil; dirty = true end
    return
  end
  if old and old[1] == s and old[2] == color then return end
  slots[slot] = { s, color }
  dirty = true
end

function H.text(slot, s, color) set_slot(slot, s, color or "white") end

function H.message(s)
  if has_canvas then
    set_slot("msg", s, "white")
    msg_left = MESSAGE_FRAMES
  else
    console:log(s)
  end
end

local function redraw()
  if has_canvas then
    local w, h = canvas:screenWidth(), canvas:screenHeight()
    if not layer then
      layer = canvas:newLayer(w, h)
      painter = image.newPainter(layer.image)
      painter:setFontSize(9)
    end
    painter:setBlend(false)
    painter:setFill(true)
    painter:setStrokeWidth(0)
    painter:setFillColor(0x00000000)
    painter:drawRectangle(0, 0, w, h)
    painter:setBlend(true)
    painter:setStrokeWidth(1)
    painter:setStrokeColor(0xFF000000)
    for slot, t in pairs(slots) do
      local p = POS[slot] or { 2, 20 }
      painter:setFillColor(COLORS[t[2]] or COLORS.white)
      painter:drawText(t[1], p[1], p[2])
    end
    layer:update()
  else
    if not buffer then buffer = console:createBuffer("HQAudio") end
    buffer:clear()
    for _, slot in ipairs({ "mark", "code" }) do
      if slots[slot] then buffer:print(slots[slot][1] .. "\n") end
    end
  end
end

function H.key_down(name)
  if not has_keys then return nil end
  return input:isKeyActive(C.KEY[KEYS[name]])
end

function H.movie_playing() return false end -- mGBA has no movie API for scripts

function H.on_exit(fn) callbacks:add("shutdown", fn) end

function H.run(on_frame)
  callbacks:add("frame", function()
    on_frame()
    if msg_left > 0 then
      msg_left = msg_left - 1
      if msg_left == 0 then set_slot("msg", nil) end
    end
    if dirty then
      dirty = false
      redraw()
    end
  end)
end

return H
```

Note: the bootstrap test's mGBA fake expects `buffer:print` to receive `"LQ\n"`; `T.contains` does a substring search, so `"LQ"` matches.

- [ ] **Step 5: Write `RMZ_HQAudio.lua`**

```lua
-- Rockman Zero High Quality Audio v2 for mGBA and BizHawk
-- Plays the Remastered Tracks in place of the GBA music of Rockman Zero 1-4 / Mega Man Zero 1-4.
-- https://github.com/Appendko/Rockman-Zero-High-Quality-Audio
-- Copyright (c) 2026 Append (https://github.com/Appendko). zlib license, see LICENSE.

-------------------------------- Settings --------------------------------
-- Folder of this script. mGBA finds it by itself. BizHawk: REQUIRED, an absolute path such as
--   local RMZ_DIR         = [[C:\path\to\RMZ_HQAudio]]
local RMZ_DIR         = nil
local MUSIC_DIR       = nil    -- default: RMZ_DIR .. "/music"
local VOLUME          = 50     -- 0-100; 50 = original loudness. PageUp/PageDown change it while playing.
local NOWPLAYING      = true   -- write the current title to a text file (e.g. for an OBS text source)
local NOWPLAYING_FILE = nil    -- default: RMZ_DIR .. "/NowPlaying.txt"
local SHOW_MARK       = true   -- show HQ (HD track playing) / LQ (GBA music) on screen
local TAS_SAFE        = true   -- BizHawk: do not write the mute bytes while a movie plays back
local LOG_FILE        = nil    -- also append messages to this file (useful for bug reports)
--------------------------------------------------------------------------

local VERSION = "2.0.0"

local host_name
if callbacks ~= nil and console ~= nil then
  host_name = "mgba"
elseif client ~= nil and event ~= nil and emu ~= nil and emu.frameadvance ~= nil then
  host_name = "bizhawk"
end

local logfile = LOG_FILE and io.open(LOG_FILE, "a")
local function log(s)
  if host_name == "mgba" then console:log(s) else print(s) end
  if logfile then logfile:write(s, "\n"); logfile:flush() end
end

if not host_name then
  log("HQAudio: unsupported emulator. Run this script in mGBA (0.10.5 or later) or BizHawk (2.11 or later).")
  return
end

local function dirname(p) return p and p:match("^(.*)[/\\][^/\\]*$") end

local function is_absolute(p)
  return p ~= nil and (p:match("^%a:[/\\]") ~= nil or p:match("^[/\\]") ~= nil)
end

local function find_dir()
  if RMZ_DIR then return (RMZ_DIR:gsub("[/\\]+$", "")) end
  local ok, d = pcall(function() return script.dir end) -- mGBA 0.11
  if ok and type(d) == "string" and d ~= "" then return d end
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then return dirname(src:sub(2)) end
  return nil
end

local dir = find_dir()
if not is_absolute(dir) then
  log("HQAudio: cannot find the script folder. Open RMZ_HQAudio.lua in a text editor and set RMZ_DIR "
    .. "to the absolute folder of the script, e.g. local RMZ_DIR = [[C:\\path\\to\\RMZ_HQAudio]]")
  return
end
dir = dir:gsub("\\", "/")

local function load_module(name)
  local ok, m = pcall(dofile, dir .. "/rmz/" .. name .. ".lua")
  if not ok then
    log("HQAudio: cannot load rmz/" .. name .. ".lua: " .. tostring(m))
    return nil
  end
  return m
end

local host = load_module("host_" .. host_name)
local games = host and load_module("games")
local filelist = games and load_module("filelist")
local core = filelist and load_module("core")
if not core then return end

-- BizHawk needs an absolute folder here (it changes the DLL search path).
package.cpath = (dir .. "/lib/" .. host_name):gsub("/", "\\") .. "\\?.dll;" .. package.cpath
local ok, lcm = pcall(require, "luacousma")
if not ok then
  log("HQAudio: cannot load Luacousma (lib/" .. host_name .. "/luacousma.dll): " .. tostring(lcm))
  return
end

local player = core.new({
  host = host, lcm = lcm, games = games, filelist = filelist,
  music_dir = MUSIC_DIR and MUSIC_DIR:gsub("\\", "/") or (dir .. "/music"),
  volume = VOLUME,
  nowplaying_file = NOWPLAYING and (NOWPLAYING_FILE or (dir .. "/NowPlaying.txt")) or nil,
  show_mark = SHOW_MARK,
  tas_safe = TAS_SAFE,
  log = log,
})

host.on_exit(function()
  player.shutdown()
  lcm.stop_all()
end)

log("HQAudio " .. VERSION .. " on " .. host_name .. " | " .. lcm.version())
host.run(player.frame)
```

- [ ] **Step 6: Run tests under both interpreters**

Run: `RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua` and `RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua`
Expected (both): `51 passed, 0 failed`, no `skip` lines. Afterwards `git status --short` must not list `NowPlaying.txt` (ignored).

- [ ] **Step 7: Check Lua 5.1 syntax of the adapters**

The adapters are not executed by the 5.1 suite, so compile them:
```bash
for f in rmz/*.lua RMZ_HQAudio.lua; do luac5.1 -p "$f" 2>/dev/null || lua5.1 -e "assert(loadfile('$f'))" || echo "5.1 FAIL $f"; done
grep -nE '//|<<|>>|[^~]~[^=]|goto |utf8\.' rmz/*.lua RMZ_HQAudio.lua || echo "no 5.4-only syntax"
```
Expected: no `5.1 FAIL` lines; `no 5.4-only syntax` (or only matches inside comments/strings such as `--` URLs: check each hit by eye; `https://` contains `//` inside a comment and is fine).

- [ ] **Step 8: Commit**

```bash
git add RMZ_HQAudio.lua rmz/host_bizhawk.lua rmz/host_mgba.lua tests/test_bootstrap.lua
git commit -m "v2: entry script, mGBA and BizHawk adapters

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5: Luacousma staging, emulator smoke runs, manual checklist

**Files:**
- Create: `tools/stage_luacousma.sh`, `tests/hosts/run_mgba.sh`, `tests/hosts/run_bizhawk.sh`, `docs/manual-test-checklist.md`
- Modify: `tests/test_bootstrap.lua` (guard for a staged DLL)

**Interfaces:**
- Consumes: `RMZ_HQAudio.lua` settings lines `local RMZ_DIR         = nil` and `local LOG_FILE        = nil` (Task 4); log lines `HQAudio 2.0.0 on <host>`, `HQAudio: Z3 (JP), N tracks`, `HQAudio: play 0x....` (Tasks 3-4); Luacousma dist layout `$LCM_DIST/{mgba,bizhawk}/luacousma.dll` + `THIRD_PARTY_NOTICES.md`.
- Produces: `lib/mgba/luacousma.dll`, `lib/bizhawk/luacousma.dll`, `lib/LUACOUSMA_NOTICES.md` (git-ignored, used by Task 6's release script).

- [ ] **Step 1: Write `tools/stage_luacousma.sh` and guard the bootstrap test**

```sh
#!/bin/sh
# Copies the Luacousma builds into lib/ (git-ignored).
# Usage: tools/stage_luacousma.sh <luacousma dist folder containing mgba/ and bizhawk/>
set -e
DIST="$1"
if [ ! -f "$DIST/mgba/luacousma.dll" ] || [ ! -f "$DIST/bizhawk/luacousma.dll" ]; then
  echo "usage: $0 <luacousma dist folder containing mgba/luacousma.dll and bizhawk/luacousma.dll>"
  exit 2
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/lib/mgba" "$ROOT/lib/bizhawk"
cp "$DIST/mgba/luacousma.dll" "$ROOT/lib/mgba/luacousma.dll"
cp "$DIST/bizhawk/luacousma.dll" "$ROOT/lib/bizhawk/luacousma.dll"
cp "$DIST/bizhawk/THIRD_PARTY_NOTICES.md" "$ROOT/lib/LUACOUSMA_NOTICES.md"
echo "staged Luacousma into $ROOT/lib"
```

In `tests/test_bootstrap.lua`, replace the first lines of the `"Luacousma missing: one clear message, no loop"` test:
```lua
  t["Luacousma missing: one clear message, no loop"] = function()
    reset()
    local env = new_env()
    fake_mgba(env, z3_ram())
```
with:
```lua
  t["Luacousma missing: one clear message, no loop"] = function()
    local staged = io.open(T.root .. "/lib/mgba/luacousma.dll", "rb")
    if staged then staged:close(); return end -- a real DLL is staged; this case needs an empty lib/
    reset()
    local env = new_env()
    fake_mgba(env, z3_ram())
```

Run:
```bash
chmod +x tools/stage_luacousma.sh
tools/stage_luacousma.sh "$LCM_DIST"
ls lib lib/mgba lib/bizhawk
RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua
RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua
git status --short
```
Expected: `LUACOUSMA_NOTICES.md  bizhawk  mgba`, a `luacousma.dll` in each; tests `51 passed, 0 failed`; `git status` shows only the two changed/new files, no `lib/`.

- [ ] **Step 2: Write the smoke runners**

`tests/hosts/run_mgba.sh`:
```sh
#!/bin/sh
# Smoke run in mGBA 0.11+ (needs --script): stages the scripts, one game's FileList and its audio,
# starts mGBA, waits until the log shows a track playing, then stops ONLY that mGBA process.
# Usage: tests/hosts/run_mgba.sh <mGBA.exe> <rom.gba> <Z1|Z2|Z3|Z4> <folder with that game's audio files>
set -e
EMU="$1"; ROM="$2"; GAME="$3"; AUDIO="$4"
[ -x "$EMU" ] && [ -f "$ROM" ] && [ -d "$AUDIO" ] && [ -n "$GAME" ] || { echo "usage: $0 <mGBA.exe> <rom> <Z1..Z4> <audio dir>"; exit 2; }
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
STAGE="$ROOT/build/hosttest/mgba"
rm -rf "$STAGE"; mkdir -p "$STAGE/music/$GAME"
cp -r "$ROOT/RMZ_HQAudio.lua" "$ROOT/rmz" "$ROOT/lib" "$STAGE/"
cp "$ROOT/music/$GAME/FileList.txt" "$STAGE/music/$GAME/"
cp "$AUDIO"/*.ogg "$STAGE/music/$GAME/"   # read-only source: copy only
M="$(cygpath -m "$STAGE")"
sed -i -e "s|^local LOG_FILE        = nil|local LOG_FILE        = [[$M/smoke_log.txt]]|" "$STAGE/RMZ_HQAudio.lua"
"$EMU" --script "$(cygpath -w "$STAGE/RMZ_HQAudio.lua")" "$(cygpath -w "$ROM")" >/dev/null 2>&1 &
PID=$!
for i in $(seq 1 90); do
  if [ -f "$STAGE/smoke_log.txt" ] && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt"; then break; fi
  sleep 1
done
sleep 5   # let it play a little
kill "$PID" 2>/dev/null || true
cat "$STAGE/smoke_log.txt" 2>/dev/null || echo "(no log file)"
grep -q "HQAudio 2.0.0 on mgba" "$STAGE/smoke_log.txt" && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt" \
  && echo "SMOKE: PASS" || { echo "SMOKE: FAIL"; exit 1; }
```

`tests/hosts/run_bizhawk.sh`:
```sh
#!/bin/sh
# Smoke run in BizHawk: same as run_mgba.sh, but RMZ_DIR is set to the absolute stage folder
# (BizHawk gives no script folder). Stops ONLY the EmuHawk process it started.
# Usage: tests/hosts/run_bizhawk.sh <EmuHawk.exe> <rom.gba> <Z1|Z2|Z3|Z4> <folder with that game's audio files>
set -e
EMU="$1"; ROM="$2"; GAME="$3"; AUDIO="$4"
[ -x "$EMU" ] && [ -f "$ROM" ] && [ -d "$AUDIO" ] && [ -n "$GAME" ] || { echo "usage: $0 <EmuHawk.exe> <rom> <Z1..Z4> <audio dir>"; exit 2; }
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
STAGE="$ROOT/build/hosttest/bizhawk"
rm -rf "$STAGE"; mkdir -p "$STAGE/music/$GAME"
cp -r "$ROOT/RMZ_HQAudio.lua" "$ROOT/rmz" "$ROOT/lib" "$STAGE/"
cp "$ROOT/music/$GAME/FileList.txt" "$STAGE/music/$GAME/"
cp "$AUDIO"/*.ogg "$STAGE/music/$GAME/"   # read-only source: copy only
M="$(cygpath -m "$STAGE")"
sed -i -e "s|^local RMZ_DIR         = nil|local RMZ_DIR         = [[$M]]|" \
       -e "s|^local LOG_FILE        = nil|local LOG_FILE        = [[$M/smoke_log.txt]]|" "$STAGE/RMZ_HQAudio.lua"
"$EMU" "--lua=$(cygpath -w "$STAGE/RMZ_HQAudio.lua")" "$(cygpath -w "$ROM")" >/dev/null 2>&1 &
PID=$!
for i in $(seq 1 120); do
  if [ -f "$STAGE/smoke_log.txt" ] && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt"; then break; fi
  sleep 1
done
sleep 5
kill "$PID" 2>/dev/null || true
cat "$STAGE/smoke_log.txt" 2>/dev/null || echo "(no log file)"
grep -q "HQAudio 2.0.0 on bizhawk" "$STAGE/smoke_log.txt" && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt" \
  && echo "SMOKE: PASS" || { echo "SMOKE: FAIL"; exit 1; }
```

Run `chmod +x tests/hosts/*.sh`.

- [ ] **Step 3: Ask the user, then run the smoke tests**

Ask the user: "May I start mGBA (dev build) and then BizHawk with the RMZ3 (JP) ROM for an automated smoke run? Each run copies the Z3 audio into `build/hosttest/` (reading only from your original package) and stops the emulator it started after about 10-90 seconds." Only after a yes:

```bash
tests/hosts/run_mgba.sh "$MGBA_DEV_EXE" "$TEST_ROM" Z3 "$RMZ_AUDIO_DIR/Z3_ogg"
tests/hosts/run_bizhawk.sh "$BIZHAWK_DIR/EmuHawk.exe" "$TEST_ROM" Z3 "$RMZ_AUDIO_DIR/Z3_ogg"
```
Expected for each: log lines `HQAudio 2.0.0 on <host> | luacousma 0.1.0 (...)`, `HQAudio: Z3 (JP), 40 tracks from ...`, at least one `HQAudio: play 0x....`, then `SMOKE: PASS`.

If the mGBA run fails at "cannot load Luacousma", mGBA's `require` did not search the absolute `lib\mgba` cpath entry. Fix in `RMZ_HQAudio.lua` by replacing the line
```lua
local ok, lcm = pcall(require, "luacousma")
```
with
```lua
local ok, lcm = pcall(require, "luacousma")
if not ok and host_name == "mgba" then
  local loader = package.loadlib(dir:gsub("/", "\\") .. "\\lib\\mgba\\luacousma.dll", "luaopen_luacousma")
  if loader then ok, lcm = pcall(loader, "luacousma") end
end
```
re-run the unit tests and the smoke run. Report the outcome to the user either way.

- [ ] **Step 4: Write `docs/manual-test-checklist.md`**

```markdown
# Manual test checklist (v2)

Setup: run `tools/stage_luacousma.sh $LCM_DIST`, copy the repo's `RMZ_HQAudio.lua`, `rmz/`, `lib/`, `music/`
to a test folder, and put the game's audio files next to `music/<Zn>/FileList.txt`. Use `$TEST_ROM`.

Run each block on: mGBA 0.11 dev (`$MGBA_DEV_EXE`), mGBA 0.10.5 (`$MGBA_0105_DIR`, load the script by hand
via Tools > Scripting), BizHawk 2.11.1 (`$BIZHAWK_DIR`, set `RMZ_DIR` first).

| # | Check | mGBA 0.11 | mGBA 0.10.5 | BizHawk |
|---|---|---|---|---|
| 1 | Script loads; console shows `HQAudio 2.0.0 on ...` and `Z3 (JP), 40 tracks` | | | |
| 2 | Title screen: HD title music, GBA music silent, `HQ` mark (0.10.5: console buffer "HQAudio") | | | |
| 3 | Start a stage: music switches; track title shown as a message | | | |
| 4 | Boss encounter and boss theme switch correctly | | | |
| 5 | Mission result screen | | | |
| 6 | Pause the emulator: HD music keeps playing (expected default) | | | |
| 7 | Load a savestate from another area: correct track within a frame | | | |
| 8 | PageUp/PageDown change volume with a message (0.10.5: not available, expected) | | | |
| 9 | Home shows the music code, End hides it (0.10.5: not available) | | | |
| 10 | `NowPlaying.txt` follows the title; empty when music stops | | | |
| 11 | Ending: the credits song is not cut off | | | |
| 12 | Stop the script: music stops; GBA music returns after a reset | | | |
| 13 | Reload the script while playing: no double music | | | |
| 14 | BizHawk only: stop the script in the Lua Console: does the music stop? (pending Luacousma check) | n/a | n/a | |
| 15 | BizHawk only: play back a movie with `TAS_SAFE = true`: movie stays in sync | n/a | n/a | |
| 16 | Close the ROM / load a non-RMZ ROM: music stops; one "not a supported" line | | | |
```

- [ ] **Step 5: Commit**

```bash
chmod +x tools/stage_luacousma.sh tests/hosts/run_mgba.sh tests/hosts/run_bizhawk.sh
git add tools/stage_luacousma.sh tests/hosts docs/manual-test-checklist.md tests/test_bootstrap.lua RMZ_HQAudio.lua
git status --short   # no lib/, build/, audio
git commit -m "v2: Luacousma staging, emulator smoke runners, manual checklist

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6: README (English + Traditional Chinese), notices, release script

**Files:**
- Create: `README.md`, `README_zh-tw.md`, `THIRD_PARTY_NOTICES.md`, `tools/make_release.sh`

**Interfaces:**
- Consumes: staged `lib/` (Task 5), settings names (Task 4), FileList options (Task 2), `VERSION` line `local VERSION = "2.0.0"` (Task 4).
- Produces: `build/release/RMZ_HQAudio-v2.0.0.zip`.

- [ ] **Step 1: Write `README.md`**

````markdown
# Rockman Zero High Quality Audio

Lua scripts for **mGBA** and **BizHawk** that replace the GBA music of Rockman Zero 1-4 (Mega Man Zero 1-4,
JP/US/EU) with the **Remastered Tracks Rockman Zero** recordings, using the
[Luacousma](https://github.com/Appendko/luacousma) audio module.

The 2016 version for VBA-rerecording (proteaAudio) is on the [`v1` branch](../../tree/v1).

The scripts:
- read which song the game is playing,
- silence the GBA music (by mimicking the status the game uses while Zero is dying),
- play the matching Remastered Track, looping it.

**No music is included.** You need your own copy of Remastered Tracks Rockman Zero.

## Requirements

| Emulator | Version | Notes |
|---|---|---|
| mGBA | 0.10.5 or later (Windows) | 0.11 adds on-screen marks and hotkeys |
| BizHawk | 2.11.1 (Windows) | `RMZ_DIR` must be set (see below) |

## Install

1. Download the release zip and extract it anywhere, e.g. `C:\Emu\RMZ_HQAudio`.
2. Put the audio files of each game into `music/Z1` ... `music/Z4`, named as in that folder's `FileList.txt`
   (`01.ogg`, `02.ogg`, ...). OGG, FLAC, WAV and MP3 work; the extension is found automatically.
3. **BizHawk only:** open `RMZ_HQAudio.lua` in a text editor and set the folder, for example
   `local RMZ_DIR         = [[C:\Emu\RMZ_HQAudio]]`.

## Run

- **mGBA:** load the ROM, then *Tools > Scripting... > File > Load script* and choose `RMZ_HQAudio.lua`.
- **BizHawk:** load the ROM, then *Tools > Lua Console > Script > Open Script* and choose `RMZ_HQAudio.lua`.

The console shows `HQAudio 2.0.0 on ...` and the recognized game. Changing the ROM is detected automatically.

## Settings

At the top of `RMZ_HQAudio.lua`:

| Setting | Default | Meaning |
|---|---|---|
| `RMZ_DIR` | `nil` | folder of the script; found automatically in mGBA, required in BizHawk |
| `MUSIC_DIR` | `nil` | music folder; default `RMZ_DIR/music` |
| `VOLUME` | `50` | 0-100; 50 is the original loudness |
| `NOWPLAYING` | `true` | write the current title to `NowPlaying.txt` (e.g. for an OBS text source) |
| `NOWPLAYING_FILE` | `nil` | path of that file; default `RMZ_DIR/NowPlaying.txt` |
| `SHOW_MARK` | `true` | show `HQ` (Remastered Track playing) or `LQ` (GBA music) |
| `TAS_SAFE` | `true` | BizHawk: do not change RAM while a movie plays back, so movies stay in sync |
| `LOG_FILE` | `nil` | also write messages to this file (attach it to bug reports) |

## Hotkeys and marks

| | mGBA 0.11 | mGBA 0.10.x | BizHawk |
|---|---|---|---|
| PageUp / PageDown: volume | yes | no (use `VOLUME`) | yes |
| Home / End: show / hide the music code | yes | no | yes |
| `HQ` / `LQ` mark | on screen | in the "HQAudio" console buffer | on screen |

The music keeps playing while the emulator is paused, and plays at normal speed during fast-forward.

Muting changes a few bytes of RAM. In BizHawk, `TAS_SAFE` skips that while a movie plays back (the GBA music
then plays together with the Remastered Track). mGBA has no movie support for scripts.

## FileList.txt

One line per song, columns separated by tabs:

```
JP-code  US-code  EU-code  file  title  [options]  [--comment]
0x8CD4	0x8BD0	0x8BD0	08	Crash	--Boss Theme
0x8CD4	0x8BD0	0x8BD0	08	Crash	loopstart=88200	loopend=5292000	--Boss Theme
```

- Lines starting with `--` are comments. A code that is not a number means "no track in that region".
- `file` without an extension: `.ogg`, `.flac`, `.wav`, `.mp3` are tried in that order. With an extension it is
  used as written.
- Missing files are listed once in the console; the GBA music plays for them.
- **Loop options:** `loopstart=N`, `loopend=N` (exclusive) or `looplength=N`, in sample frames of that exact
  file. Without them, OGG files use their `LOOPSTART`/`LOOPEND`/`LOOPLENGTH` tags, and otherwise the whole file
  loops. Loop points written for one file do not fit a file with a different sample rate.

## Troubleshooting

| Message | Fix |
|---|---|
| `cannot find the script folder` | set `RMZ_DIR` (BizHawk always needs it) |
| `cannot load Luacousma` | keep `lib/mgba` and `lib/bizhawk` next to the script; use a supported emulator version |
| `track(s) not found` | check the audio file names against `FileList.txt` |
| `is not a supported Rockman Zero game` | only Rockman Zero 1-4 / Mega Man Zero 1-4 are supported |

## License

zlib license, see [LICENSE](LICENSE). Luacousma and its components: see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The Remastered Tracks are copyrighted by Capcom and are not
distributed here.

## Author

Append (https://github.com/Appendko)

## Acknowledgment

Thanks to **Fuunkao Sekai** (https://github.com/fsworld009) for finding the RAM address used to silence the GBA
music, and for advice on simplifying the v1 scripts.
````

- [ ] **Step 2: Write `README_zh-tw.md`**

````markdown
# Rockman Zero High Quality Audio（洛克人 Zero 高音質音樂）

適用於 **mGBA** 與 **BizHawk** 的 Lua 腳本：把洛克人 Zero 1-4（Mega Man Zero 1-4，日／美／歐版）的 GBA 音樂，
換成 **Remastered Tracks Rockman Zero** 的音軌播放。音訊模組使用
[Luacousma](https://github.com/Appendko/luacousma)。

2016 年的 VBA-rerecording 版（proteaAudio）保留在 [`v1` 分支](../../tree/v1)。

腳本會：
- 讀取遊戲目前播放的曲目，
- 讓 GBA 音樂靜音（模擬 Zero 死亡時遊戲使用的狀態），
- 循環播放對應的 Remastered Track。

**本專案不附任何音樂。** 請使用你自己擁有的 Remastered Tracks Rockman Zero。

## 需求

| 模擬器 | 版本 | 說明 |
|---|---|---|
| mGBA | 0.10.5 以上（Windows） | 0.11 起支援畫面標示與快捷鍵 |
| BizHawk | 2.11.1（Windows） | 必須設定 `RMZ_DIR`（見下方） |

## 安裝

1. 下載 release 壓縮檔，解壓縮到任意位置，例如 `C:\Emu\RMZ_HQAudio`。
2. 把各遊戲的音訊檔放進 `music/Z1` ... `music/Z4`，檔名依照該資料夾的 `FileList.txt`
   （`01.ogg`、`02.ogg`……）。支援 OGG、FLAC、WAV、MP3，副檔名會自動判斷。
3. **僅 BizHawk：** 用文字編輯器打開 `RMZ_HQAudio.lua`，設定資料夾，例如
   `local RMZ_DIR         = [[C:\Emu\RMZ_HQAudio]]`。

## 執行

- **mGBA：** 載入 ROM，然後 *Tools > Scripting... > File > Load script*，選擇 `RMZ_HQAudio.lua`。
- **BizHawk：** 載入 ROM，然後 *Tools > Lua Console > Script > Open Script*，選擇 `RMZ_HQAudio.lua`。

主控台會顯示 `HQAudio 2.0.0 on ...` 與辨識到的遊戲。更換 ROM 時會自動重新辨識。

## 設定

位於 `RMZ_HQAudio.lua` 開頭：

| 設定 | 預設值 | 說明 |
|---|---|---|
| `RMZ_DIR` | `nil` | 腳本所在資料夾；mGBA 會自動找到，BizHawk 必須設定 |
| `MUSIC_DIR` | `nil` | 音樂資料夾；預設 `RMZ_DIR/music` |
| `VOLUME` | `50` | 0-100；50 為原本的音量 |
| `NOWPLAYING` | `true` | 把目前曲名寫入 `NowPlaying.txt`（例如給 OBS 文字來源使用） |
| `NOWPLAYING_FILE` | `nil` | 該檔案的路徑；預設 `RMZ_DIR/NowPlaying.txt` |
| `SHOW_MARK` | `true` | 顯示 `HQ`（播放 Remastered Track）或 `LQ`（GBA 音樂） |
| `TAS_SAFE` | `true` | BizHawk：播放錄影（movie）時不修改記憶體，避免錄影不同步 |
| `LOG_FILE` | `nil` | 同時把訊息寫入這個檔案（回報問題時請附上） |

## 快捷鍵與標示

| | mGBA 0.11 | mGBA 0.10.x | BizHawk |
|---|---|---|---|
| PageUp / PageDown：音量 | 有 | 無（請用 `VOLUME`） | 有 |
| Home / End：顯示／隱藏音樂代碼 | 有 | 無 | 有 |
| `HQ` / `LQ` 標示 | 畫面上 | 主控台的 "HQAudio" 緩衝區 | 畫面上 |

模擬器暫停時音樂會繼續播放；快轉時音樂維持正常速度。

靜音會修改幾個位元組的記憶體。BizHawk 在播放錄影時，`TAS_SAFE` 會略過這個動作（此時 GBA 音樂會與
Remastered Track 一起播放）。mGBA 沒有提供腳本使用的錄影功能。

## FileList.txt

每首歌一行，欄位以 Tab 分隔：

```
日版代碼  美版代碼  歐版代碼  檔名  曲名  [選項]  [--註解]
0x8CD4	0x8BD0	0x8BD0	08	Crash	--Boss Theme
0x8CD4	0x8BD0	0x8BD0	08	Crash	loopstart=88200	loopend=5292000	--Boss Theme
```

- `--` 開頭的行是註解。代碼欄不是數字，表示該版本沒有這首歌。
- `檔名` 沒有副檔名時，依序嘗試 `.ogg`、`.flac`、`.wav`、`.mp3`；有副檔名時照寫的使用。
- 找不到的檔案會在主控台列出一次，這些曲目改播 GBA 音樂。
- **循環選項：** `loopstart=N`、`loopend=N`（不含該點）或 `looplength=N`，單位是「該檔案」的取樣點（sample
  frame）。沒有寫的話，OGG 檔會使用 `LOOPSTART`／`LOOPEND`／`LOOPLENGTH` 標籤，否則整首循環。
  為某個檔案寫的循環點，不適用於取樣率不同的另一個檔案。

## 疑難排解

| 訊息 | 解決方式 |
|---|---|
| `cannot find the script folder` | 設定 `RMZ_DIR`（BizHawk 一定要設定） |
| `cannot load Luacousma` | `lib/mgba` 與 `lib/bizhawk` 要放在腳本旁邊；使用支援的模擬器版本 |
| `track(s) not found` | 對照 `FileList.txt` 檢查音訊檔名 |
| `is not a supported Rockman Zero game` | 只支援洛克人 Zero 1-4／Mega Man Zero 1-4 |

## 授權

zlib 授權，見 [LICENSE](LICENSE)。Luacousma 及其元件見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
Remastered Tracks 的著作權屬於 Capcom，本專案不散布這些音樂。

## 作者

Append (https://github.com/Appendko)

## 致謝

感謝 **Fuunkao Sekai**（https://github.com/fsworld009）找到讓 GBA 音樂靜音的記憶體位址，並在 v1 時提供
簡化腳本的建議。
````

- [ ] **Step 3: Write `THIRD_PARTY_NOTICES.md`**

```markdown
# Third-party notices

The release zip contains two builds of **Luacousma** (https://github.com/Appendko/luacousma),
Copyright (c) 2026 Append, zlib license:

- `lib/mgba/luacousma.dll`: includes Lua 5.4.7 (MIT license), miniaudio and stb_vorbis (public domain).
- `lib/bizhawk/luacousma.dll`: includes miniaudio and stb_vorbis (public domain); uses BizHawk's own Lua.

The full notices for these components are in `lib/LUACOUSMA_NOTICES.md` in the release zip.

The Remastered Tracks Rockman Zero audio is copyrighted by Capcom. It is not part of this project.
```

- [ ] **Step 4: Write `tools/make_release.sh`**

```sh
#!/bin/sh
# Builds build/release/RMZ_HQAudio-v<version>.zip from tracked files and the staged lib/.
# Usage: tools/stage_luacousma.sh <dist> first, then tools/make_release.sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="$(sed -n 's/^local VERSION = "\(.*\)"$/\1/p' RMZ_HQAudio.lua)"
[ -n "$VERSION" ] || { echo "cannot read VERSION from RMZ_HQAudio.lua"; exit 1; }
for f in lib/mgba/luacousma.dll lib/bizhawk/luacousma.dll lib/LUACOUSMA_NOTICES.md; do
  [ -f "$f" ] || { echo "missing $f: run tools/stage_luacousma.sh first"; exit 1; }
done
NAME="RMZ_HQAudio-v$VERSION"
OUT="$ROOT/build/release/$NAME"
rm -rf "$OUT" "$OUT.zip"
mkdir -p "$OUT"
git ls-files RMZ_HQAudio.lua rmz music README.md README_zh-tw.md LICENSE THIRD_PARTY_NOTICES.md |
while read -r f; do
  mkdir -p "$OUT/$(dirname "$f")"
  cp "$f" "$OUT/$f"
done
cp -r lib "$OUT/lib"
powershell -NoProfile -Command "Compress-Archive -Path '$(cygpath -w "$OUT")' -DestinationPath '$(cygpath -w "$OUT.zip")'"
echo "built $OUT.zip"
powershell -NoProfile -Command "Add-Type -A System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::OpenRead('$(cygpath -w "$OUT.zip")').Entries | ForEach-Object { \$_.FullName }"
```

Run:
```bash
chmod +x tools/make_release.sh
tools/make_release.sh
```
Expected: `built .../build/release/RMZ_HQAudio-v2.0.0.zip` and a listing that contains
`RMZ_HQAudio-v2.0.0/RMZ_HQAudio.lua`, `.../rmz/core.lua`, `.../rmz/host_mgba.lua`, `.../music/Z1/FileList.txt` ...
`.../music/Z4/FileList.txt`, `.../lib/mgba/luacousma.dll`, `.../lib/bizhawk/luacousma.dll`,
`.../lib/LUACOUSMA_NOTICES.md`, `.../README.md`, `.../README_zh-tw.md`, `.../LICENSE`, `.../THIRD_PARTY_NOTICES.md`,
and **no** `.ogg`/`.wav`/`.flac`/`.mp3` and no `tests/` or `docs/` entries.

- [ ] **Step 5: Final checks**

```bash
RMZ_TEST_ROOT="$(pwd -W)" lua5.4 tests/run.lua
RMZ_TEST_ROOT="$(pwd -W)" lua5.1 tests/run.lua
git grep -nE '[A-Za-z]:\\\\(Games|Users)|[A-Za-z]:/(Games|Users)|/[a-z]/Games/|Zero3Boost|\(J\)\.gba' -- . ':!docs/local-paths.md' || echo "no machine paths"
```
Expected: `51 passed, 0 failed` twice; `no machine paths` (any hit must be checked against `docs/local-paths.md` and removed).

- [ ] **Step 6: Commit**

```bash
git add README.md README_zh-tw.md THIRD_PARTY_NOTICES.md tools/make_release.sh
git commit -m "v2: README (en, zh-tw), third-party notices, release script

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

## After the tasks (not part of execution; needs the user)

- Manual checklist (`docs/manual-test-checklist.md`) with the user, including the pending BizHawk stop-script check.
- Merge `feat/v2-mgba-bizhawk` into `master`; push `v1` branch, `v1.0` tag and `master`: only after the user says so.
- GitHub release: after the Luacousma binary release exists.
