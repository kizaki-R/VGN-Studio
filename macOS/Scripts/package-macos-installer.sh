#!/bin/bash
# Custom SwiftUI installer DMG and branded system PKG. Based on package-macos-release.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname)" == Darwin ]] || { echo "macOS required" >&2; exit 1; }
plutil -lint Resources/Info.plist >/dev/null
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Resources/Info.plist)
echo "Packaging VGN Studio $version (build $build)"
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/.pack-XXXXXX")
tmp="$stage/work.noindex"
mkdir "$tmp"
cleanup() {
    if [[ -n "${mount:-}" && -d "${mount:-}" ]]; then
        if mount | grep -Fq " on $mount ("; then
            hdiutil detach "$mount" >/dev/null 2>&1 || return 1
        fi
    fi
    rm -rf "$stage"
}
mount=""
trap cleanup EXIT
out="$tmp/out"
volume="$tmp/disk"
app="$tmp/VGN Studio.app"
mkdir -p "$volume"
setup="Install VGN Studio.app"
exe="$app/Contents/MacOS/VGNStudio"
mkdir -p "$out" "$app/Contents/MacOS" "$app/Contents/Resources"
swift build -c release --product VGNStudio -Xswiftc -gnone
cp .build/release/VGNStudio "$exe"
cp Resources/Info.plist "$app/Contents/"
cp Resources/{AppIcon.icns,LogoMark.png} "$app/Contents/Resources/"
# Release builds keep OSO debug maps unless stripped; they contain host paths.
xcrun strip -S "$exe"
xattr -cr "$app" 2>/dev/null || true
find "$app" -type d -exec chmod 755 {} +
find "$app" -type f -exec chmod 644 {} +
chmod 755 "$exe"
printf 'designated => identifier "local.vgnstudio.app"\n' > "$tmp/req"
codesign --force --sign - --identifier local.vgnstudio.app --requirements "$tmp/req" "$app"

check_app() {
    codesign --verify --deep --strict "$1"
    cmp "$exe" "$1/Contents/MacOS/VGNStudio"
    if nm -a "$exe" 2>/dev/null | grep -q ' - 01 .*[[:space:]]SO[[:space:]]'; then
        echo "Mach-O OSO debug records remain. Stop." >&2
        exit 1
    fi
    if LC_ALL=C grep -aERq '/Users/|/private/var/folders/|/home/|[A-Za-z]:\\Users\\' "$1"; then
        echo "Private build path found. Stop." >&2
        exit 1
    else
        [[ $? == 1 ]] || exit 1
    fi
}
check_app "$app"
bash Scripts/MacInstaller/Bundle.sh "$app" "$volume/$setup"
if LC_ALL=C grep -aERq '/Users/|/private/var/folders/|/home/' "$volume/$setup"; then
    echo "Private build path in installer" >&2
    exit 1
else
    [[ $? == 1 ]] || exit 1
fi
cp Resources/AppIcon.icns "$volume/.VolumeIcon.icns"
if command -v SetFile >/dev/null; then SetFile -a C "$volume" || true; fi
name="VGN-Studio-$version-macOS-arm64"
# hdiutil is deprecated in favour of diskutil image on macOS 27 but remains
# the shipping-tested UDZO creator here. Keep its informational stderr out
# of the release log while still failing on any nonzero status.
hdiutil create -volname "VGN Studio $version" -srcfolder "$volume" -format UDZO -imagekey zlib-level=9 "$out/$name.dmg" >/dev/null 2>"$tmp/hdiutil.log" || {
    cat "$tmp/hdiutil.log" >&2
    exit 1
}
hdiutil verify "$out/$name.dmg" >/dev/null 2>"$tmp/hdiutil.log" || {
    cat "$tmp/hdiutil.log" >&2
    exit 1
}
mount="$tmp/mount"
mkdir "$mount"
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$out/$name.dmg" >/dev/null 2>"$tmp/hdiutil.log" || {
    cat "$tmp/hdiutil.log" >&2
    exit 1
}
codesign --verify --deep --strict "$mount/$setup"
ditto -x -k "$mount/$setup/Contents/Resources/Payload.zip" "$tmp/unpacked"
check_app "$tmp/unpacked/VGN Studio.app"
swiftc -target arm64-apple-macosx13 Scripts/MacInstaller/{Install,Checks/Smoke}.swift -o "$tmp/smoke"
"$tmp/smoke" "$mount/$setup"
hdiutil detach "$mount" >/dev/null 2>"$tmp/hdiutil.log" || {
    cat "$tmp/hdiutil.log" >&2
    exit 1
}
rmdir "$mount"
mount=""

# pkgbuild on macOS 26/27 prints one "write: Permission denied" per protected
# provenance xattr attempt. It returns 0 and the payload is valid; the generic
# xattr is carried as AppleDouble metadata, never as user/account information.
pkgbuild --component "$app" --install-location /Applications --identifier local.vgnstudio.pkg --version "$version" "$tmp/raw.pkg" 2>"$tmp/pkgbuild.stderr" || {
    cat "$tmp/pkgbuild.stderr" >&2
    exit 1
}
benign_notices=$(grep -c '^write: Permission denied$' "$tmp/pkgbuild.stderr" || true)
grep -v '^write: Permission denied$' "$tmp/pkgbuild.stderr" >&2 || true
[[ -s "$tmp/raw.pkg" ]] || { echo "pkgbuild did not produce a package" >&2; exit 1; }
if [[ "$benign_notices" -gt 0 ]]; then
    echo "pkgbuild: handled $benign_notices benign macOS protected-xattr notice(s); exit status 0"
fi
mkdir "$tmp/components" "$tmp/art"
cp Resources/LogoMark.png "$tmp/art/"
python3 Scripts/clean-pkg.py "$tmp/raw.pkg" "$tmp/components/Studio.pkg"
productbuild --synthesize --package "$tmp/components/Studio.pkg" "$tmp/Distribution"
python3 Scripts/MacInstaller/Distribution.py "$tmp/Distribution" "$tmp/art" "$version"
productbuild --distribution "$tmp/Distribution" --package-path "$tmp/components" --resources "$tmp/art" "$out/$name.pkg"
pkgutil --expand-full "$out/$name.pkg" "$tmp/expanded"
check_app "$tmp/expanded/Studio.pkg/Payload/VGN Studio.app"
diff -qr "$tmp/unpacked/VGN Studio.app" "$tmp/expanded/Studio.pkg/Payload/VGN Studio.app"
for lang in en zh-Hant zh-Hans; do
    for page in Welcome Conclusion; do
        rel="$lang.lproj/$page.html"
        cmp "$tmp/art/$rel" "$tmp/expanded/Resources/$rel"
    done
done
xar -f "$out/$name.pkg" --dump-toc="$tmp/toc.xml"
if grep -E '<user>[^<]+</user>|<group>[^<]+</group>' "$tmp/toc.xml" | grep -vE '<user>root</user>|<group>wheel</group>'; then
    echo "Unexpected PKG owner" >&2
    exit 1
fi
/usr/sbin/installer -showChoicesXML -pkg "$out/$name.pkg" -target / > "$tmp/choices.plist"
grep -q '<string>local.vgnstudio.pkg</string>' "$tmp/choices.plist"
(cd "$out"; shasum -a 256 "$name.dmg" "$name.pkg" > "$name-SHA256.txt"; shasum -a 256 -c "$name-SHA256.txt")
target=$(mktemp -d "$PWD/dist/checked-$version-XXXXXX")
chmod 755 "$target"
mv "$out"/* "$target/"
echo "Local artifacts: $target"
