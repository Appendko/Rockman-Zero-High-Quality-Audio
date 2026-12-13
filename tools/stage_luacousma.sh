#!/bin/sh
# Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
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
