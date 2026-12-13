#!/bin/sh
# Rockman Zero High Quality Audio v2. Copyright (c) 2026 Append (https://github.com/Appendko). zlib license.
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
# Windows bsdtar (not GNU tar from Git Bash) writes zip entries with forward slashes.
BSDTAR="$(cygpath -u "$SYSTEMROOT")/System32/tar.exe"
"$BSDTAR" -a -cf "$(cygpath -w "$OUT.zip")" -C "$(cygpath -w "$ROOT/build/release")" "$NAME"
echo "built $OUT.zip"
LISTING="$("$BSDTAR" -tf "$(cygpath -w "$OUT.zip")")"
[ -n "$LISTING" ] || { echo "zip listing is empty"; exit 1; }
echo "$LISTING"
