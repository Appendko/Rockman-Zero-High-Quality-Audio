# Manual test checklist (v2)

Setup: run `tools/stage_luacousma.sh $LCM_DIST`, copy the repo's `RMZ_HQAudio.lua`, `rmz/`, `lib/`, `music/`
to a test folder, and put the game's audio files next to `music/<Zn>/FileList.txt`. Use `$TEST_ROM`.

Run each block on: mGBA 0.11 dev (`$MGBA_DEV_EXE`), mGBA 0.10.5 (`$MGBA_0105_DIR`, load the script by hand
via Tools > Scripting), BizHawk 2.11.1 (`$BIZHAWK_DIR`; leave `RMZ_DIR` unset except where a row says otherwise).

| # | Check | mGBA 0.11 | mGBA 0.10.5 | BizHawk |
|---|---|---|---|---|
| 1 | Script loads; console shows `HQAudio 2.1.0 on ...` and `Z3 (JP), 40 tracks` | | | |
| 2 | Title screen: HD title music, GBA music silent, `HQ` mark (0.10.5: console buffer "HQAudio") | | | |
| 3 | Start a stage: music switches; track title shown as a message (0.11 builds with the painter bug: in the console) | | | |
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
| 16 | BizHawk only: `RMZ_DIR` unset: console shows `found the script folder by asking Windows`; with `RMZ_DIR` set it does not | n/a | n/a | |
| 17 | BizHawk only: `RMZ_DIR` unset, script folder with a Chinese name: music plays | n/a | n/a | |
| 18 | mGBA only: `RMZ_HQAudio` inside an mGBA folder whose parent folder has a Chinese name, mGBA started by double-click: music plays | | | n/a |
| 19 | Relative `MUSIC_DIR = [[music]]` and `LOG_FILE = [[log.txt]]`: music plays, `log.txt` appears next to the script | | | |
