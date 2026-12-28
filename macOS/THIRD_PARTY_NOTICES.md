# Third-Party Notices — VGN Studio for macOS 1.0.0 (Build 13)

VGN Studio's own Swift sources, installer scripts, synthetic fixtures and original artwork in this source tree are
released under the MIT License in `LICENSE`, Copyright (c) 2026 Kizaki Works.
That license does not replace the terms of the platform or third-party
materials listed below.

## No bundled third-party packages

`Package.swift` has no external package dependencies. The app uses only
Apple's system frameworks supplied with macOS and the Command Line Tools:
SwiftUI, AppKit, Foundation, IOKit, CryptoKit, UniformTypeIdentifiers and Swift Testing.
Their use is governed by Apple's SDK and tool agreements. No Apple binaries,
SDK headers or Swift toolchain files are redistributed here.

## Apple system symbols and fonts

Interface icons are SF Symbols referenced by name, and text uses system
fonts. They are not redistributed as separate assets.

## Branding and artwork

`Resources/AppIcon.icns`, `Resources/LogoMark.png` and `Resources/Logo1024.png`
are original project artwork created for VGN Studio. The staged PNG copies
have had non-pixel metadata removed. They may be reused under the same MIT
license as the source.

## Hardware compatibility and trademarks

VGN, VGN Dragonfly, VGN HUB and any other product names or trademarks are the
property of their respective owners. VGN Studio is an independent,
unofficial interoperability project and is not affiliated with or endorsed
by VGN.

The protocol encoders in `Sources/VGNKit/` were written from observed
behaviour and publicly delivered web-hub/client codec logic. No VGN HUB
JavaScript bundles, website assets, firmware images, installation packages or
other upstream files are included in this tree. Firmware update support in
this source tree has not been validated by flashing real hardware; use the
official vendor tool where available.

The floating DPI display and other Mac features are an independent
implementation. "HP Professor" is named only to document design inspiration
and observed timing. No HP binaries, artwork, fonts or source code are
included.

## Test fixture

`Tests/VGNKitTests/fixtures/dragonfly3-master-synthetic-0x100.hex` is a
deterministic synthetic configuration image produced from the documented
record encoders. It is not a dump from a physical mouse and contains no
device identifiers or personal data.
