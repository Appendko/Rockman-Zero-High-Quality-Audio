# Rockman Zero High Quality Audio v2 — Design

Date: 2026-12-13
Status: approved in brainstorming, pending written-spec review

## 1. Goal and scope

Renew the Rockman Zero High Quality Audio scripts (v1, 2016: VBA-rr + proteaAudio, Lua 5.1) so they run on
**mGBA** (0.10.5+ and 0.11) and **BizHawk** (2.11.1), playing the Remastered Tracks through
[Luacousma](https://github.com/Appendko/luacousma) instead of proteaAudio.

In scope:
- Rockman Zero 1-4 / Mega Man Zero 1-4, JP/US/EU (12 ROM codes), same behaviour as v1.
- mGBA and BizHawk adapters.
- FileList loop-point options.

Out of scope (later work):
- **b'**: VBA-rr support through a Lua 5.1 build of Luacousma (built in the Luacousma repo). This design keeps the
  RMZ scripts Lua 5.1-compatible so that b' only adds an adapter (`rmz/host_vbarr.lua`).
- Following the emulator's pause state (music keeps playing when the emulator is paused).
- Loop points given in seconds (would need `sound:sample_rate()` in Luacousma).

Never distributed: the Remastered Tracks audio (Capcom copyright). Only scripts, FileLists and the Luacousma DLLs.

## 2. Repository, license, naming

- Repository: the existing `Appendko/Rockman-Zero-High-Quality-Audio`. Default branch is `master`.
  - The 2016 content is preserved on a `v1` branch and a `v1.0` tag (GPL v2 stays there).
  - The renewed scripts replace the content of `master`, developed on `feat/v2-mgba-bizhawk`.
- License of v2: **zlib**, `Copyright (c) 2026 Append (https://github.com/Appendko)`. The user is the sole author of
  v1 (Fuunkao Sekai found the mute address and wrote no code; they are thanked in the README).
- Entry script: `RMZ_HQAudio.lua`.
- Committed files use placeholders for machine paths (`$RMZ_REPO`, `$MGBA_DIR`, `$BIZHAWK_DIR`, `$TEST_ROM`, ...).
  Real values live in a git-ignored `docs/local-paths.md`.

## 3. Layout

```
RMZ_HQAudio.lua            entry: user settings block + bootstrap (the only file users edit)
rmz/core.lua               per-frame logic: game detection, mute, play/stop, mapping, hotkeys, marks
rmz/games.lua              data: ROM codes, per-game/region addresses, mapping rules
rmz/filelist.lua           FileList parsing + file resolution (pure Lua)
rmz/host_mgba.lua          emulator adapter
rmz/host_bizhawk.lua       emulator adapter
lib/mgba/luacousma.dll     Luacousma mGBA build (embeds Lua 5.4.7)
lib/bizhawk/luacousma.dll  Luacousma BizHawk build (links BizHawk's lua54.dll)
music/Z1..Z4/FileList.txt  track lists; users put their audio files next to them
tests/                     host test suite (fake adapter, fake lcm)
README.md, README_zh-tw.md, LICENSE, THIRD_PARTY_NOTICES.md
```

**Lua 5.1 compatibility rule** for everything under `rmz/` and the entry script: no `//`, no bitwise operators
(`& | ~ << >>`), no `goto`, no `utf8` library, no integer-only assumptions; use `local unpack = table.unpack or unpack`.
Byte and word values are read with the adapter's sized reads, so no bit operations are needed.

## 4. Emulator adapter

Each `rmz/host_<name>.lua` returns a table (called `host`, never `emu`, which is a global in both emulators) with this interface; `core` uses nothing else from the emulator. It also has `log(str)`.

| Field | Meaning | mGBA | BizHawk |
|---|---|---|---|
| `name` | `"mgba"` / `"bizhawk"` | | |
| `read8/read16/read32(addr)` | little-endian reads, system bus | `emu:read8` ... | `memory.read_u8` ... (`"System Bus"`) |
| `write8(addr, v)` | byte write | `emu:write8` | `memory.write_u8` |
| `run(on_frame)` | drive `on_frame` once per frame | `callbacks:add("frame", f)`, returns | `while true do f(); emu.frameadvance() end`, never returns |
| `on_exit(fn)` | game closed / script stopped | `callbacks:add("shutdown", fn)` (script unload already stops the script's sounds in Luacousma; ROM reset is handled by game-load detection) | `event.onexit(fn)` |
| `key_down(name)` | `"pageup"`, `"pagedown"`, `"home"`, `"end"`; `nil` = unsupported | 0.11: `input:isKeyActive`; 0.10.x: `nil` | `input.get()` |
| `text(slot, str, color)` | persistent on-screen mark | 0.11: `canvas` layer; 0.10.x: console text buffer, updated only on change | `gui.text` |
| `message(str)` | transient notice | console text buffer | `gui.addmessage` |
| `movie_playing()` | movie playback active | always `false` (no movie API) | `movie.mode() == "PLAY"` |

Rules:
- Emulator detection and mGBA version differences are found by **probing features** (e.g. presence of the `canvas`
  and `input` globals), never by version strings.
- Emulator API calls happen only at top level or in the frame callback, **never inside coroutines** (mGBA 0.10.x
  rejects them there).
- `run()` is the last statement of the entry script.

## 5. Bootstrap (`RMZ_HQAudio.lua`)

Settings block (locals, so nothing leaks into BizHawk's shared Lua state):

```lua
RMZ_DIR         = nil   -- folder of this script. mGBA: auto-detected. BizHawk: REQUIRED, absolute path.
MUSIC_DIR       = nil   -- default RMZ_DIR .. "/music"
VOLUME          = 50    -- 0-100, 50 = 1.0 (v1 loudness)
NOWPLAYING      = true  -- write the current title to a text file (for OBS)
NOWPLAYING_FILE = nil   -- default RMZ_DIR .. "/NowPlaying.txt"
SHOW_MARK       = true  -- HQ/LQ mark on screen
TAS_SAFE        = true  -- do not write the mute bytes during movie playback
LOG_FILE        = nil   -- also append messages to this file (bug reports, smoke tests)
```

Steps:
1. Resolve `RMZ_DIR`: the setting, else the directory from `debug.getinfo(1, "S").source`. If neither yields an
   absolute folder (BizHawk without the setting), print one message explaining how to set it and stop.
2. Detect the emulator; `dofile(RMZ_DIR .. "/rmz/host_<name>.lua")`. Own modules are always loaded with `dofile`
   (independent of mGBA's custom `require`).
3. Load Luacousma from `RMZ_DIR/lib/<emu>/luacousma.dll`: prepend that absolute folder to `package.cpath`, then
   `require("luacousma")`. **To verify during implementation:** whether mGBA's `require` honours a cpath pointing to
   a sub-folder; if not, fall back to `package.loadlib(path, "luaopen_luacousma")`.
4. `emu.on_exit(function() lcm.stop_all(); clear NowPlaying end)`, then `emu.run(core.frame)`.

## 6. Game data (`rmz/games.lua`)

Copied from v1 `common/Initialization.lua` and `common/Z1.lua`-`Z4.lua`:
- ROM code at `0x080000AC` (u32) → game (`Z1`-`Z4`) and region (`JP 0x4A`, `US 0x45`, `EU 0x50`, from the byte at
  `0x080000AF`). Twelve codes.
- Per game/region: `mute` (base address), `music` (u16 code), `stopcheck` (u8, stop when `0xFF`), `ED` (ending code),
  plus extras (Z2 `Encounter`; Z4 `TITLE1-3`).
- `mapping(code, playing_code) -> code`:
  - Z2: if `code == Encounter` and `playing_code == ED` then `ED` (keep the ending song).
  - Z4: if `code == TITLE3` then `TITLE2`.
  - Z1, Z3: identity.
- `mute()` writes, as v1: `mute+2 = 0x06`, `mute+4 = 0x01`, `mute+6 = 0x00`.

## 7. FileList (`rmz/filelist.lua`)

One file per game, `music/<Zn>/FileList.txt`, shared by all regions (UTF-8, optional BOM, LF or CRLF).

```
--comment line
JP<TAB>US<TAB>EU<TAB>file<TAB>title[<TAB>key=value ...][<TAB>--comment]
0x8CD4	0x8BD0	0x8BD0	08	Crash	--Boss Theme
0x8CD4	0x8BD0	0x8BD0	08	Crash	loopstart=88200	loopend=5292000	--Boss Theme
```

- Lines starting with `--` are comments. The column for the current region gives the music code; a non-numeric code
  means "no track for this region".
- v1 FileLists parse to the same entries as v1's pattern (test requirement).
- **Options** (case-insensitive keys, between title and comment):
  - `loopstart=N`, `loopend=N`, `looplength=N`: sample frames at the file's own rate, `loopend` exclusive;
    `looplength` becomes `loopend = loopstart + looplength`. Passed as `loop_start`/`loop_end` to `lcm.play`, which
    already applies the order FileList → OGG tags → whole file.
  - Loop points refer to the exact file the FileList was written for (documented in the README).
  - A malformed value (not a non-negative integer, or start ≥ end): one warning; the track loops the whole file.
  - Unknown key: one warning; ignored (reserved for later options such as `volume=`).
- **File resolution**, once per game load, result cached:
  - `file` ending in `.ogg`/`.flac`/`.wav`/`.mp3` (case-insensitive): used as given (relative to `music/<Zn>/`). Any other name, including names with other dots such as `Mr. X`, is treated as having no extension.
  - `file` without an extension: try `.ogg`, `.flac`, `.wav`, `.mp3` in that order with `io.open`.
  - Not found: listed in one warning; that code plays the GBA music (no mute).
- Format detection itself is left to Luacousma (miniaudio sniffs content). Note: Luacousma reads LOOP tags only from
  files named `*.ogg`.

## 8. Per-frame logic (`rmz/core.lua`)

All state lives in one `state` table (`game`, `tracks`, `playing_code`, `sound`, `failed`, `volume`, `show_code`,
`last_title`, `last_marks`).

**Game load**, whenever `read32(0x080000AC)` differs from the previous frame (including the first frame):
1. Stop music; clear NowPlaying.
2. Unknown ROM code: one console line; idle until the code changes.
3. Select region data and mapping; parse and resolve the FileList; clear `failed`.

**Every frame** (v1 MainLoop semantics):
```
code = mapping(read16(music), state.playing_code)
if (read8(stopcheck) == 0xFF and code ~= ED) or code == 0 then stop()
elseif tracks[code] and not failed[code] then
    if not (TAS_SAFE and emu.movie_playing()) then mute() end
    if state.playing_code ~= code then stop(); play(code)
    elseif state.sound:state() == "stopped" then play(code) end
else stop() end
```
- `play(code)`: `lcm.play(path, {loop = true, loop_start, loop_end, volume = VOLUME/50})`. On failure: one warning,
  `failed[code] = true`, no mute (GBA music plays) until the next game load.
- Title change → `emu.message(title)` and NowPlaying file write (only on change).
- Hotkeys (where `key_down` is supported): PageUp/PageDown held changes volume by 1 every 5 frames, clamped 0-100,
  applied with `sound:set_volume` (never Luacousma's master volume, which is shared by all scripts in BizHawk), with
  a message `HQAudio Volume: N/100`. Home shows / End hides the current music code.
- Marks (if `SHOW_MARK`): `HQ` when an HD track plays; `LQ` (red) when the game plays music without an HD track
  (stop flag not set and nothing playing).
- Pause: music continues. Savestate load / rewind: no special handling (next frame re-reads the code).
  Fast-forward: HD music stays at normal speed.

## 9. Error handling

- **Fatal** (no usable `RMZ_DIR`, DLL load failure, Luacousma/Lua version mismatch): one readable message, script
  stops; never an error every frame.
- **Per game** (unsupported ROM, missing FileList, missing tracks, bad options): warnings printed once per game load;
  affected tracks use the GBA music.
- **Unexpected Lua error inside the frame function**: caught by `pcall`; report once, stop HD music, stop muting
  (GBA music returns) and stay idle. The game is never left silent.

## 10. Testing

Automated (host, no emulator), run under **Lua 5.4** and **Lua 5.1** (MSYS2 `mingw-w64-x86_64-lua51`, install
needs the user's approval):
- `filelist`: the four v1 FileLists match v1's parse; options, bad values, unknown keys, BOM/CRLF; extension
  probing with temporary files.
- `games`: all 12 ROM codes → game, region, addresses; mapping rules.
- `core` with a fake adapter (scripted RAM per frame) and fake `lcm`: play / stop / switch, stop flag with ED
  exception, Z2 and Z4 mapping, missing track, play failure (no retry, no mute), movie playing (no mute writes),
  volume keys and clamping, ROM swap, `pcall` fallback.

Manual host tests (checklist in the plan) with `$TEST_ROM` (RMZ3 JP) on mGBA 0.11 dev, mGBA 0.10.5 and BizHawk
2.11.1: title → stage → boss → result → ending; pause; savestate load; hotkeys and marks per emulator; stop and
reload the script; the pending BizHawk check "stop the script in the Lua Console → does the music stop?". Other
games and regions as ROMs become available.

## 11. Release

- Zip contents: section 3 layout without `tests/`, `tools/` and `docs/`, plus `lib/LUACOUSMA_NOTICES.md`; no audio.
- The Luacousma DLLs come from a Luacousma binary release, which waits on the pending BizHawk check; the RMZ
  release follows it.
- README (English + Traditional Chinese): obtaining and placing the Remastered Tracks, setting `RMZ_DIR`, FileList
  format including loop options, emulator feature differences (section 4 table), thanks to Fuunkao Sekai.
- Pushing branches and tags to GitHub happens only with the user's go-ahead.
