# Rockman Zero High Quality Audio

Lua scripts for **mGBA** and **BizHawk** that replace the GBA music of Rockman Zero 1-4 (Mega Man Zero 1-4,
JP/US/EU) with the **Remastered Tracks Rockman Zero** recordings, using the
[Luacousma](https://github.com/Appendko/luacousma) audio module.

The 2016 version for VBA-rerecording (proteaAudio) is on the [`v1` branch](https://github.com/Appendko/Rockman-Zero-High-Quality-Audio/tree/v1).

The scripts:
- read which song the game is playing,
- silence the GBA music (by mimicking the status the game uses while Zero is dying),
- play the matching Remastered Track, looping it.

**No music is included.** You need your own copy of Remastered Tracks Rockman Zero.

## Requirements

| Emulator | Version | Notes |
|---|---|---|
| mGBA | 0.10.5 or later (Windows) | 0.11 adds on-screen marks and hotkeys |
| BizHawk | 2.11.1 (Windows) | setting `RMZ_DIR` makes it start faster (see below) |

## Install

1. Download the release zip and extract it. This gives a folder such as `C:\Emu\RMZ_HQAudio-v2.1.0`.
   A folder whose path has only English letters and numbers always works; for other folders see
   [Folders with non-English names](#folders-with-non-english-names).
2. Put the audio files of each game into `music/Z1` ... `music/Z4`, named as in that folder's `FileList.txt`
   (`01.ogg`, `02.ogg`, ...). OGG, FLAC, WAV and MP3 work; the extension is found automatically.
3. **Optional, BizHawk:** without `RMZ_DIR` the script asks Windows for its folder when it starts, which can
   freeze BizHawk for a few seconds. To skip that, open `RMZ_HQAudio.lua` in a text editor and set `RMZ_DIR` to
   the folder that contains `RMZ_HQAudio.lua`, for example
   `local RMZ_DIR         = [[C:\Emu\RMZ_HQAudio-v2.1.0]]`.

### Folders with non-English names

The emulators' Lua cannot open a full path with non-English characters (for example a Chinese or Japanese
folder name). The script avoids full paths where it can:

- **BizHawk:** works in such a folder when `RMZ_DIR` is not set, as long as Windows can write the folder name in
  its language setting (a Traditional Chinese Windows cannot write Japanese kana, for example).
- **mGBA:** put the `RMZ_HQAudio` folder inside the mGBA folder and start mGBA from `mGBA.exe` (for example by
  double-clicking it). The folders above the mGBA folder may then have any name; the `RMZ_HQAudio` folder
  itself must have an English name.
- Paths typed into the settings must use English letters and numbers only. A relative path such as `[[music]]`
  avoids the problem.

If the folder cannot be used, the console says so. Moving it to a folder such as `C:\Emu\RMZ_HQAudio` always
works.

## Run

- **mGBA:** load the ROM, then *Tools > Scripting... > File > Load script* and choose `RMZ_HQAudio.lua`.
- **BizHawk:** load the ROM, then *Tools > Lua Console > Script > Open Script* and choose `RMZ_HQAudio.lua`.

The console shows `HQAudio 2.1.0 on ...` and the recognized game. Changing the ROM is detected automatically.

## Settings

At the top of `RMZ_HQAudio.lua`:

| Setting | Default | Meaning |
|---|---|---|
| `RMZ_DIR` | `nil` | folder of the script; usually found automatically. In BizHawk, setting it skips a wait at start. A relative path starts from the folder the emulator was started in |
| `MUSIC_DIR` | `nil` | music folder; default `music` next to the script. A relative path starts from the script's folder |
| `VOLUME` | `50` | 0-100; 50 is the original loudness |
| `NOWPLAYING` | `true` | write the current title to `NowPlaying.txt` (e.g. for an OBS text source) |
| `NOWPLAYING_FILE` | `nil` | path of that file; default `NowPlaying.txt` next to the script. A relative path starts from the script's folder |
| `SHOW_MARK` | `true` | show `HQ` (Remastered Track playing) or `LQ` (GBA music) |
| `TAS_SAFE` | `true` | BizHawk: do not change RAM while a movie is recording or playing back, so movies stay in sync |
| `LOG_FILE` | `nil` | also write messages to this file (attach it to bug reports). A relative path starts from the script's folder |

## Hotkeys and marks

| | mGBA 0.11 | mGBA 0.10.x | BizHawk |
|---|---|---|---|
| PageUp / PageDown: volume | yes | no (use `VOLUME`) | yes |
| Home / End: show / hide the music code | yes | no | yes |
| `HQ` / `LQ` mark | on screen | in the "HQAudio" console buffer | on screen |

The music keeps playing while the emulator is paused, and plays at normal speed during fast-forward.

Muting changes a few bytes of RAM. In BizHawk, `TAS_SAFE` skips that while a movie is recording or playing back (the GBA music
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
| `cannot find the script folder` | set `RMZ_DIR` to the full path of the folder that contains `RMZ_HQAudio.lua` |
| `has non-English characters` or `characters Windows cannot pass to Lua` | see [Folders with non-English names](#folders-with-non-english-names) |
| `found the script folder by asking Windows` | not an error (BizHawk). Set `RMZ_DIR` to skip this wait at start |
| `cannot load rmz/...` | set `RMZ_DIR` to the folder that contains `RMZ_HQAudio.lua`, and keep the `rmz` folder next to it |
| `cannot load Luacousma` | keep `lib/mgba` and `lib/bizhawk` next to the script; use a supported emulator version |
| `track(s) not found` | check the audio file names against `FileList.txt` |
| `is not a supported Rockman Zero game` | only Rockman Zero 1-4 / Mega Man Zero 1-4 are supported |
| `on-screen text disabled: Invalid key` | some mGBA 0.11 development builds cannot draw text from scripts; the `HQ` / `LQ` mark is still drawn, and track titles and the music code appear in the scripting console instead. Nothing to fix |

## License

zlib license, see [LICENSE](LICENSE). Luacousma and its components: see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The Remastered Tracks are copyrighted by Capcom and are not
distributed here.

## Author

Append (https://github.com/Appendko)

## Acknowledgment

Thanks to **Fuunkao Sekai** (https://github.com/fsworld009) for finding the RAM address used to silence the GBA
music, and for advice on simplifying the v1 scripts.
