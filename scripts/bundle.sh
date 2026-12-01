#!/bin/sh
# Builds Flock.app (and Flock.zip) into ./dist.
#   scripts/bundle.sh                    release build, signed with your Developer ID or Apple Development identity, or ad hoc
#   SIGN_IDENTITY="Developer ID Application: …" scripts/bundle.sh   pick the identity yourself
#   NOTARIZE=1 NOTARY_PROFILE=<profile> scripts/bundle.sh             signed with Developer ID, notarized and stapled
#   NOTARIZE=1 ASC_KEY_PATH=… ASC_KEY_ID=… ASC_ISSUER_ID=… scripts/bundle.sh   same, with an App Store Connect API key
set -eu
cd "$(dirname "$0")/.."

CONFIG=${CONFIG:-release}
VERSION=${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-0.1.0}
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)

# The interface: a Vite build of ui/, served to the window from inside the app.
(cd ui && { [ -d node_modules ] || npm ci --no-audit --no-fund; } && npm run build --silent)

swift build -c "$CONFIG" --package-path mac --product Flock
BIN=$(swift build -c "$CONFIG" --package-path mac --show-bin-path)

APP=dist/Flock.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Flock" "$APP/Contents/MacOS/Flock"
cp -R ui/dist "$APP/Contents/Resources/ui"

# Icon: drawn by scripts/icon.swift, cut into an iconset, packed as icns.
ICONSET=dist/Flock.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
swift scripts/icon.swift dist/icon-1024.png 1024
for s in 16 32 128 256 512; do
  sips -z $s $s dist/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d dist/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Flock.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Flock</string>
  <key>CFBundleIdentifier</key><string>dev.brandonlai.flock</string>
  <key>CFBundleName</key><string>Flock</string>
  <key>CFBundleDisplayName</key><string>Flock</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>Flock</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>NSAppleEventsUsageDescription</key><string>Flock types your messages into the Terminal or iTerm2 window an agent is running in.</string>
</dict>
</plist>
PLIST

# Typing into Terminal and iTerm2 is an Apple Event, which the hardened runtime blocks without this.
ENTITLEMENTS=dist/Flock.entitlements
cat > "$ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.automation.apple-events</key><true/>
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
codesign --force --options runtime $TS --entitlements "$ENTITLEMENTS" --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"

if [ "${NOTARIZE:-0}" = 1 ]; then
  if [ -n "${NOTARY_PROFILE:-}" ]; then
    set -- --keychain-profile "$NOTARY_PROFILE"
  elif [ -n "${ASC_KEY_PATH:-}" ] && [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ]; then
    set -- --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID"
  else
    echo "NOTARIZE=1 needs NOTARY_PROFILE, or ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID" >&2
    exit 1
  fi

  # Notarization needs a Developer ID signature. Without a local Developer ID certificate, Xcode
  # re-signs the app with the team's cloud-managed one, which needs Xcode signed in to the team
  # as Account Holder or Admin. Only xcodebuild's export can use a cloud certificate, hence the archive.
  case "$SIGN_IDENTITY" in
    "Developer ID"*) ;;
    *)
      TEAM=$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')
      if [ -z "$TEAM" ] || [ "$TEAM" = "not set" ]; then
        echo "NOTARIZE=1 needs an Apple Development or Developer ID identity for your team" >&2
        exit 1
      fi
      WORK=dist/export
      ARCHIVE=$WORK/Flock.xcarchive
      rm -rf "$WORK" && mkdir -p "$ARCHIVE/Products/Applications"
      ditto "$APP" "$ARCHIVE/Products/Applications/Flock.app"
      cat > "$ARCHIVE/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>ApplicationProperties</key>
  <dict>
    <key>ApplicationPath</key><string>Applications/Flock.app</string>
    <key>Architectures</key><array><string>arm64</string></array>
    <key>CFBundleIdentifier</key><string>dev.brandonlai.flock</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>SigningIdentity</key><string>$SIGN_IDENTITY</string>
    <key>Team</key><string>$TEAM</string>
  </dict>
  <key>ArchiveVersion</key><integer>2</integer>
  <key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
  <key>Name</key><string>Flock</string>
  <key>SchemeName</key><string>Flock</string>
</dict>
</plist>
PLIST
      cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM</string>
  <key>destination</key><string>export</string>
</dict>
</plist>
PLIST
      if ! xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$WORK/export.plist" \
          -exportPath "$WORK/out" -allowProvisioningUpdates > "$WORK/export.log" 2>&1; then
        tail -20 "$WORK/export.log" >&2
        exit 1
      fi
      rm -rf "$APP" && ditto "$WORK/out/Flock.app" "$APP"
      rm -rf "$WORK"
      ;;
  esac

  rm -f dist/Flock.zip
  ditto -c -k --keepParent "$APP" dist/Flock.zip
  OUT=$(xcrun notarytool submit dist/Flock.zip "$@" --wait --output-format json)
  STATUS=$(printf '%s' "$OUT" | plutil -extract status raw -o - -)
  if [ "$STATUS" != Accepted ]; then
    echo "Notarization: $STATUS" >&2
    xcrun notarytool log "$(printf '%s' "$OUT" | plutil -extract id raw -o - -)" "$@" >&2 || true
    exit 1
  fi
  xcrun stapler staple "$APP"
  spctl --assess --type execute "$APP"
fi

rm -f dist/Flock.zip
ditto -c -k --keepParent "$APP" dist/Flock.zip
SIGNER=$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=//p' | head -1)
NOTE=""
if [ "${NOTARIZE:-0}" = 1 ]; then NOTE=", notarized"; fi
echo "Built $APP ($VERSION, build $BUILD), signed with: ${SIGNER:-ad hoc}$NOTE"
