#!/bin/zsh
# Builds Daya with the Command Line Tools only (no Xcode project).
#   ./build.sh   -> runs the self-test with the debug binary, then build/Daya.app (release)
# Frames: run tools/pack_frames.py first if the master frames changed.
set -e
cd "${0:A:h}"
mkdir -p build/dev
SWIFTC=(swiftc -Osize -wmo -swift-version 5 -parse-as-library
        -sdk "$(xcrun --show-sdk-path)" -target arm64-apple-macos14)

$SWIFTC -DDEBUG Sources/Daya/*.swift -o build/dev/Daya
./build/dev/Daya --selftest > build/selftest.log || { cat build/selftest.log; exit 1; }

$SWIFTC -Xlinker -dead_strip Sources/Daya/*.swift -o build/Daya
strip -x build/Daya

APP=build/Daya.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp build/Daya $APP/Contents/MacOS/
cp -R Assets/frames $APP/Contents/Resources/
cp Assets/clips.json $APP/Contents/Resources/
cp Assets/glyph.png Assets/glyph@2x.png $APP/Contents/Resources/
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Daya</string>
  <key>CFBundleIdentifier</key><string>com.monarqilabs.daya</string>
  <key>CFBundleExecutable</key><string>Daya</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Daya shows a card 5 minutes before your events. Turned on only when you enable the calendar courier.</string>
  <key>NSAppleEventsUsageDescription</key><string>Daya reads what Spotify or Music is playing to show it in the island.</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --options runtime -s - $APP
echo "Built $APP ($(du -sh $APP | cut -f1))"
