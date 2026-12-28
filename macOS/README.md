# VGN Studio for macOS 1.0.0 · Build 13

A native Apple Silicon control center for the VGN Dragonfly 3 Master. This independent project is unaffiliated with VGN.

## Build from source

Use macOS 13 or later on Apple Silicon. For development, use a Swift 6 toolchain with Swift Testing (tested with Swift 6.4), macOS Command Line Tools and Python 3. The package has no external dependencies. Run these commands from this directory.

```sh
shasum -a 256 -c SOURCE_MANIFEST.sha256
python3 Scripts/generate-fixture.py --check
swift build -c release
swift test
bash Scripts/package-macos-installer.sh
```

The manifest covers all distributed source files except itself. The packager reads both version fields from `Resources/Info.plist`. It creates a fresh `dist/checked-1.0.0-*` directory with the following files.

| File | Purpose |
| --- | --- |
| VGN-Studio-1.0.0-macOS-arm64.dmg | Open **Install VGN Studio** for the custom installer. It checks the installed build, verifies the archive and preserves preferences when updating. |
| VGN-Studio-1.0.0-macOS-arm64.pkg | Alternative system installer with localized welcome and completion pages. |
| VGN-Studio-1.0.0-macOS-arm64-SHA256.txt | Verify these two local packages with `shasum -a 256 -c` in the output directory. |

Install one package. The app and custom installer are ad-hoc signed. The PKG has no Developer ID signature. These builds are not notarized. macOS may block installation or first launch.

## Connections and safety

- USB and 2.4 GHz support DPI, polling rate and sensor controls. The menu bar and floating display follow the active DPI. Allow Input Monitoring when prompted for HID access.
- On receiver standby the last values remain visible with edits disabled. Pointer activity triggers a fresh read. A missed block may be read again. Writes are never automatically replayed.
- Bluetooth is read-only. Battery status depends on macOS reporting a unique matching accessory. The optional activity check counts report categories for up to 60 seconds. It cannot infer a DPI stage from pointer movement.
- Settings changes require a verified Dragonfly 3 Master, two matching 256-byte reads and a saved backup. The app checks writes by reading them back. The backup format remains VGNBackup v1.
- `vgn-probe list` and `vgn-probe probe` are diagnostic queries. Other CLI commands can change device settings. Do not share raw device output or backups.
- Firmware support is experimental, restricted to a verified wired connection and tested only with synthetic images. No firmware is distributed.

## Tests and previews

Ordinary `swift test` uses a virtual transport and synthetic records. See [fixture generation](Tests/VGNKitTests/fixtures/README.md). To capture native test windows in a logged-in Mac desktop session, run the following command.

```sh
VGN_NATIVE_CAPTURE_DIR="$PWD/dist/previews" swift test --filter NativeSnapshotTests
```

These are simulated states. The test renders only its own views. See [installer checks](Scripts/MacInstaller/README.md) for installation, recovery and multilingual preview tests.

## License

MIT © 2026 Kizaki Works. See [LICENSE](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md). Earlier v0.3.2 binaries retain their original Freeware terms.
