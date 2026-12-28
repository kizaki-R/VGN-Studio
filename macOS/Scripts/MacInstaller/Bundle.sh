#!/bin/bash
# Bundle the exact signed app that also ships inside the standalone PKG.
set -euo pipefail
app=$1
setup=$2
mkdir -p "$setup/Contents/MacOS" "$setup/Contents/Resources"
bin="$setup/Contents/MacOS/VGNInstaller"
res="$setup/Contents/Resources"
swiftc -O -gnone -target arm64-apple-macosx13 Scripts/MacInstaller/*.swift -o "$bin"
xcrun strip -S "$bin"
cp Resources/{AppIcon.icns,Logo1024.png} "$res/"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$res/Payload.zip"
hash=$(shasum -a 256 "$res/Payload.zip" | cut -d' ' -f1)
plist="$setup/Contents/Info.plist"
cp Resources/Info.plist "$plist"
plutil -replace CFBundleIdentifier -string local.vgnstudio.installer "$plist"
plutil -replace CFBundleExecutable -string VGNInstaller "$plist"
plutil -replace CFBundleName -string 'Install VGN Studio' "$plist"
plutil -replace CFBundleDisplayName -string 'Install VGN Studio' "$plist"
plutil -remove NSInputMonitoringUsageDescription "$plist"
plutil -insert PayloadSHA256 -string "$hash" "$plist"
plutil -lint "$plist"
find "$setup" -type d -exec chmod 755 {} +
find "$setup" -type f -exec chmod 644 {} +
chmod 755 "$bin"
codesign --force --sign - "$setup"
codesign --verify --strict --deep "$setup"
