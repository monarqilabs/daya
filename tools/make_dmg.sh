#!/bin/bash
# Build build/Daya.dmg from build/Daya.app (UDZO, with /Applications link).
set -e
cd "$(dirname "$0")/.."
[ -d build/Daya.app ] || { echo "build/Daya.app missing. Run ./build.sh first." >&2; exit 1; }
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R build/Daya.app "$stage/"
ln -s /Applications "$stage/Applications"
rm -f build/Daya.dmg
hdiutil create -volname "Daya" -srcfolder "$stage" -format UDZO -ov build/Daya.dmg >/dev/null
echo "build/Daya.dmg: $(du -h build/Daya.dmg | cut -f1)"
