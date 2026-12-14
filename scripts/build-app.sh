#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Cassetto.app"
APP_BUNDLE="$DIST_DIR/$APP_NAME"
VERSION="${CASSETTO_VERSION:-0.1.0}"

cd "$ROOT_DIR"

echo "Building CassettoApp and cassetto (release)..."
swift build -c release --product CassettoApp
swift build -c release --product cassetto

BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_DIR/CassettoApp" "$APP_BUNDLE/Contents/MacOS/CassettoApp"
cp "$BIN_DIR/cassetto" "$APP_BUNDLE/Contents/MacOS/cassetto"
chmod +x "$APP_BUNDLE/Contents/MacOS/CassettoApp" "$APP_BUNDLE/Contents/MacOS/cassetto"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>CassettoApp</string>
    <key>CFBundleIdentifier</key>
    <string>dev.peretto.cassetto</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Cassetto</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "Built $APP_BUNDLE"
