#!/bin/zsh
# Recompile DOGPAU.app depuis main.swift et la pose sur le Bureau.
# L'app est entièrement construite à part, puis déplacée d'un coup sur le Bureau,
# pour que le Finder voie tout de suite la bonne icône.
set -e
cd "$(dirname "$0")"
DEST="$HOME/Desktop/DOGPAU.app"
TMP=$(mktemp -d)
APP="$TMP/DOGPAU.app"
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 main.swift -o "$TMP/DOGPAU"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$TMP/DOGPAU" "$APP/Contents/MacOS/DOGPAU"
# Icône générée à partir du caniche lui-même
"$TMP/DOGPAU" --icon "$TMP/icon.png"
mkdir "$TMP/DOGPAU.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon.png" --out "$TMP/DOGPAU.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$TMP/DOGPAU.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/DOGPAU.iconset" -o "$APP/Contents/Resources/DOGPAU.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>DOGPAU</string>
  <key>CFBundleDisplayName</key><string>DOGPAU</string>
  <key>CFBundleIdentifier</key><string>com.dogpau.app</string>
  <key>CFBundleExecutable</key><string>DOGPAU</string>
  <key>CFBundleIconFile</key><string>DOGPAU.icns</string>
  <key>CFBundleIconName</key><string>DOGPAU</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.3</string>
  <key>CFBundleVersion</key><string>$(date +%s)</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# Copie du code source + README à l'intérieur de l'app (l'app se suffit à elle-même)
mkdir -p "$APP/Contents/Resources/Source"
cp main.swift build.sh README.md "$APP/Contents/Resources/Source/"
codesign --force --deep -s - "$APP" 2>/dev/null
# Pose sur le Bureau
rm -rf "$DEST"
mv "$APP" "$DEST"
touch "$DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
rm -rf "$TMP"
echo "OK -> $DEST"
