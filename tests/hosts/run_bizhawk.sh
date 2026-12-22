#!/bin/sh
# Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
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
grep -q "HQAudio 2.1.0 on bizhawk" "$STAGE/smoke_log.txt" && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt" \
  && echo "SMOKE: PASS" || { echo "SMOKE: FAIL"; exit 1; }
