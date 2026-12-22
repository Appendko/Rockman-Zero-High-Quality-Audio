#!/bin/sh
# Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
# Smoke run in mGBA 0.11+ (needs --script): stages the scripts, one game's FileList and its audio,
# starts mGBA from its own folder (as a double-click does), waits until the log shows a track playing,
# then stops ONLY that mGBA process. STAGE=<folder> stages somewhere else (e.g. inside a copy of mGBA
# in a folder with a non-English name).
# Usage: [STAGE=<folder>] tests/hosts/run_mgba.sh <mGBA.exe> <rom.gba> <Z1|Z2|Z3|Z4> <audio dir>
set -e
EMU="$1"; ROM="$2"; GAME="$3"; AUDIO="$4"
[ -x "$EMU" ] && [ -f "$ROM" ] && [ -d "$AUDIO" ] && [ -n "$GAME" ] || { echo "usage: $0 <mGBA.exe> <rom> <Z1..Z4> <audio dir>"; exit 2; }
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
STAGE="${STAGE:-$ROOT/build/hosttest/mgba}"
rm -rf "$STAGE"; mkdir -p "$STAGE/music/$GAME"
cp -r "$ROOT/RMZ_HQAudio.lua" "$ROOT/rmz" "$ROOT/lib" "$STAGE/"
cp "$ROOT/music/$GAME/FileList.txt" "$STAGE/music/$GAME/"
cp "$AUDIO"/*.ogg "$STAGE/music/$GAME/"   # read-only source: copy only
sed -i -e "s|^local LOG_FILE        = nil|local LOG_FILE        = [[smoke_log.txt]]|" "$STAGE/RMZ_HQAudio.lua"
cd "$(dirname "$EMU")"
"$EMU" --script "$(cygpath -w "$STAGE/RMZ_HQAudio.lua")" "$(cygpath -w "$ROM")" >/dev/null 2>&1 &
PID=$!
for i in $(seq 1 90); do
  if [ -f "$STAGE/smoke_log.txt" ] && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt"; then break; fi
  sleep 1
done
sleep 5   # let it play a little
kill "$PID" 2>/dev/null || true
cat "$STAGE/smoke_log.txt" 2>/dev/null || echo "(no log file)"
grep -q "HQAudio 2.1.0 on mgba" "$STAGE/smoke_log.txt" && grep -q "HQAudio: play 0x" "$STAGE/smoke_log.txt" \
  && echo "SMOKE: PASS" || { echo "SMOKE: FAIL"; exit 1; }
