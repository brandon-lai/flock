#!/bin/sh
# Builds Bullpen.app (and Bullpen.zip) into ./dist.
#   scripts/bundle.sh                    release build, signed with your Developer ID or Apple Development identity, or ad hoc
#   SIGN_IDENTITY="Developer ID Application: …" scripts/bundle.sh   for a build you can notarize
set -eu
cd "$(dirname "$0")/.."

CONFIG=${CONFIG:-release}
VERSION=${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-0.1.0}
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)

swift build -c "$CONFIG" --package-path mac --product Bullpen
BIN=$(swift build -c "$CONFIG" --package-path mac --show-bin-path)

APP=dist/Bullpen.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Bullpen" "$APP/Contents/MacOS/Bullpen"
cp -R mac/Sources/Bullpen/Resources/Fonts "$APP/Contents/Resources/Fonts"

# Icon: drawn by scripts/icon.swift, cut into an iconset, packed as icns.
ICONSET=dist/Bullpen.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
swift scripts/icon.swift dist/icon-1024.png 1024
for s in 16 32 128 256 512; do
  sips -z $s $s dist/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d dist/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Bullpen.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Bullpen</string>
  <key>CFBundleIdentifier</key><string>dev.brandonlai.bullpen</string>
  <key>CFBundleName</key><string>Bullpen</string>
  <key>CFBundleDisplayName</key><string>Bullpen</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>Bullpen</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

# A stable identity keeps notification permission across rebuilds; ad hoc ("-") works but may ask again.
if [ -z "${SIGN_IDENTITY:-}" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)
  [ -n "$SIGN_IDENTITY" ] || SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -1)
  [ -n "$SIGN_IDENTITY" ] || SIGN_IDENTITY=-
fi
TS=--timestamp=none
case "$SIGN_IDENTITY" in "Developer ID"*) TS=--timestamp ;; esac
codesign --force --options runtime $TS --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"

rm -f dist/Bullpen.zip
ditto -c -k --keepParent "$APP" dist/Bullpen.zip
echo "Built $APP ($VERSION, build $BUILD), signed with: $SIGN_IDENTITY"
