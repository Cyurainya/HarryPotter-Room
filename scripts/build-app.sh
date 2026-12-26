#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --scratch-path .build --cache-path .build/cache -Xswiftc -module-cache-path -Xswiftc .build/module-cache
APP="$PWD/output/magic-room.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MagicStudy "$APP/Contents/MacOS/MagicStudy"
ditto .build/release/MagicStudy_MagicStudy.bundle "$APP/Contents/Resources/MagicStudy_MagicStudy.bundle"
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
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
printf '\n已生成 %s\n' "$APP"
