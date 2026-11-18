#!/usr/bin/env bash
# make-app.sh: build StayClean.app from the Swift package.
#
# Uses only the Swift toolchain and tools that ship with macOS. The result is signed
# for this Mac only ("ad hoc"); distributing it needs a Developer ID signature and
# notarisation, which are not part of this script.
#
# Usage: scripts/make-app.sh [output-folder]   (default: build)
#        CONFIG=debug scripts/make-app.sh     (debug build, for development)

set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build}"
CONFIG="${CONFIG:-release}"
APP="$OUT/StayClean.app"
VERSION="$(sed -n 's/.*static let version = "\(.*\)"/\1/p' Sources/StayCleanCore/Model.swift)"
[ -n "$VERSION" ] || { echo "could not read the version from Model.swift" >&2; exit 1; }

swift build -c "$CONFIG" --product StayCleanApp
swift build -c "$CONFIG" --product stayclean
BIN="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/StayCleanApp" "$APP/Contents/MacOS/StayClean"
# The command-line tool travels inside the app: StayClean.app/Contents/Resources/stayclean
cp "$BIN/stayclean" "$APP/Contents/Resources/stayclean"

ICONSET="$(mktemp -d)/AppIcon.iconset"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>StayClean</string>
  <key>CFBundleDisplayName</key><string>StayClean</string>
  <key>CFBundleIdentifier</key><string>com.github.soroushosivand.stayclean.app</string>
  <key>CFBundleExecutable</key><string>StayClean</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$APP/Contents/Resources/stayclean"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built $APP ($VERSION)"
