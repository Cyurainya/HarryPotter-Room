#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

DEVELOPER_PATH="${DEVELOPER_DIR:-$(xcode-select -p)}"
FALLBACK_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk"
if [[ "$DEVELOPER_PATH" == "/Library/Developer/CommandLineTools" && -d "$FALLBACK_SDK" ]]; then
    export SDKROOT="$FALLBACK_SDK"
fi
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"

swift build -c release --scratch-path .build --cache-path .build/cache -Xswiftc -module-cache-path -Xswiftc .build/module-cache
APP="$PWD/output/magic-room.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MagicStudy "$APP/Contents/MacOS/MagicStudy"
# Stage only runtime assets. SwiftPM's incremental bundle may contain stale
# copies from older resource layouts. Keep the source masters untouched.
STAGE="$(mktemp -d "$PWD/.build/room-assets.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
ASSETS="$STAGE/Resources"
mkdir -p "$ASSETS/BookCovers"
SOURCE="$PWD/Sources/MagicStudy/Resources"
for asset in room-final.png grimoire.png grimoire-cover.png todo-board.png wand-cursor.png thunder.wav armor-clink.wav hearth-crackle.wav parchment-unroll.wav hedwigs-theme.mp3; do
    cp "$SOURCE/$asset" "$ASSETS/"
done
for cover in "$SOURCE"/BookCovers/*.png; do
    sips -Z 512 "$cover" --out "$ASSETS/BookCovers/$(basename "$cover")" >/dev/null
done
BUNDLE="$APP/Contents/Resources/MagicStudy_MagicStudy.bundle"
mkdir -p "$BUNDLE"
rsync -a --delete "$STAGE/" "$BUNDLE/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MagicStudy</string>
<key>CFBundleIdentifier</key><string>com.yannis.magicstudy</string>
<key>CFBundleName</key><string>magic-room</string>
<key>CFBundleDisplayName</key><string>magic-room</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><false/>
<key>NSDesktopFolderUsageDescription</key><string>显示桌面文件图标，供你直接拖入书架。</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
printf '\n已生成 %s\n' "$APP"
