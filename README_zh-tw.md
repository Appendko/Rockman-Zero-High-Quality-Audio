# Rockman Zero High Quality Audio（洛克人 Zero 高音質音樂）

適用於 **mGBA** 與 **BizHawk** 的 Lua 腳本：把洛克人 Zero 1-4（Mega Man Zero 1-4，日／美／歐版）的 GBA 音樂，
換成 **Remastered Tracks Rockman Zero** 的音軌播放。音訊模組使用
[Luacousma](https://github.com/Appendko/luacousma)。

2016 年的 VBA-rerecording 版（proteaAudio）保留在 [`v1` 分支](https://github.com/Appendko/Rockman-Zero-High-Quality-Audio/tree/v1)。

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

1. 下載 release 壓縮檔，解壓縮，會得到類似 `C:\Emu\RMZ_HQAudio-v2.0.0` 的資料夾。
   資料夾路徑請只用 ASCII 字元（英文字母、數字、`_`、`-`）：含非 ASCII 字元的路徑在模擬器的 Lua 中可能無法讀取。
2. 把各遊戲的音訊檔放進 `music/Z1` ... `music/Z4`，檔名依照該資料夾的 `FileList.txt`
   （`01.ogg`、`02.ogg`……）。支援 OGG、FLAC、WAV、MP3，副檔名會自動判斷。
3. **僅 BizHawk：** 用文字編輯器打開 `RMZ_HQAudio.lua`，把 `RMZ_DIR` 設為包含 `RMZ_HQAudio.lua` 的資料夾，例如
   `local RMZ_DIR         = [[C:\Emu\RMZ_HQAudio-v2.0.0]]`。

## 執行

- **mGBA：** 載入 ROM，然後 *Tools > Scripting... > File > Load script*，選擇 `RMZ_HQAudio.lua`。
- **BizHawk：** 載入 ROM，然後 *Tools > Lua Console > Script > Open Script*，選擇 `RMZ_HQAudio.lua`。

主控台會顯示 `HQAudio 2.0.0 on ...` 與辨識到的遊戲。更換 ROM 時會自動重新辨識。

## 設定

位於 `RMZ_HQAudio.lua` 開頭：

| 設定 | 預設值 | 說明 |
|---|---|---|
| `RMZ_DIR` | `nil` | 腳本所在資料夾；mGBA 會自動找到，BizHawk 必須設定 |
| `MUSIC_DIR` | `nil` | 音樂資料夾（設定時必須是絕對路徑）；預設 `RMZ_DIR/music` |
| `VOLUME` | `50` | 0-100；50 為原本的音量 |
| `NOWPLAYING` | `true` | 把目前曲名寫入 `NowPlaying.txt`（例如給 OBS 文字來源使用） |
| `NOWPLAYING_FILE` | `nil` | 該檔案的路徑（設定時必須是絕對路徑）；預設 `RMZ_DIR/NowPlaying.txt` |
| `SHOW_MARK` | `true` | 顯示 `HQ`（播放 Remastered Track）或 `LQ`（GBA 音樂） |
| `TAS_SAFE` | `true` | BizHawk：錄製或播放錄影（movie）時不修改記憶體，避免錄影不同步 |
| `LOG_FILE` | `nil` | 同時把訊息寫入這個檔案（回報問題時請附上） |

## 快捷鍵與標示

| | mGBA 0.11 | mGBA 0.10.x | BizHawk |
|---|---|---|---|
| PageUp / PageDown：音量 | 有 | 無（請用 `VOLUME`） | 有 |
| Home / End：顯示／隱藏音樂代碼 | 有 | 無 | 有 |
| `HQ` / `LQ` 標示 | 畫面上 | 主控台的 "HQAudio" 緩衝區 | 畫面上 |

模擬器暫停時音樂會繼續播放；快轉時音樂維持正常速度。

靜音會修改幾個位元組的記憶體。BizHawk 在錄製或播放錄影時，`TAS_SAFE` 會略過這個動作（此時 GBA 音樂會與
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
| `cannot load rmz/...` | 把 `RMZ_DIR` 設為包含 `RMZ_HQAudio.lua` 的資料夾，並讓 `rmz` 資料夾放在它旁邊 |
| `cannot load Luacousma` | `lib/mgba` 與 `lib/bizhawk` 要放在腳本旁邊；使用支援的模擬器版本 |
| `track(s) not found` | 對照 `FileList.txt` 檢查音訊檔名 |
| `is not a supported Rockman Zero game` | 只支援洛克人 Zero 1-4／Mega Man Zero 1-4 |
| `on-screen text disabled: Invalid key` | 部分 mGBA 0.11 開發版的腳本無法在畫面上寫字；`HQ` / `LQ` 標示照常顯示，曲名與音樂代碼改顯示在腳本主控台。不需處理 |

## 授權

zlib 授權，見 [LICENSE](LICENSE)。Luacousma 及其元件見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
Remastered Tracks 的著作權屬於 Capcom，本專案不散布這些音樂。

## 作者

Append (https://github.com/Appendko)

## 致謝

感謝 **Fuunkao Sekai**（https://github.com/fsworld009）找到讓 GBA 音樂靜音的記憶體位址，並在 v1 時提供
簡化腳本的建議。
