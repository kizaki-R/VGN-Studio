import Foundation
import SwiftUI
import AppKit
import Testing
@testable import VGNKit
@testable import VGNStudio

/// Native-window screenshots for the 1.0.0 release.
///
/// Unlike SwiftUI `ImageRenderer`, a real `NSWindow` + `NSHostingView` paints
/// AppKit-backed controls (switches, text fields, colour wells) correctly.
/// We render only the content views owned by this process.
/// The suite is disabled during ordinary `swift test` runs; set
/// `VGN_NATIVE_CAPTURE_DIR` to an absolute directory to generate screenshots.
/// No shipping code path or HID device is touched.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["VGN_NATIVE_CAPTURE_DIR"]?.isEmpty == false))
struct NativeSnapshotTests {
    static let outputDirectory: URL? = {
        guard let path = ProcessInfo.processInfo.environment["VGN_NATIVE_CAPTURE_DIR"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }()

    private static func fixtureFlash() throws -> [UInt8] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Tests/VGNKitTests/fixtures/dragonfly3-master-synthetic-0x100.hex"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var bytes: [UInt8] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            bytes.append(try #require(UInt8(text[index..<next], radix: 16)))
            index = next
        }
        return bytes
    }

    @MainActor
    private static func sampleReading() throws -> VGNDeviceReading {
        let flash = try fixtureFlash()
        let fp = VGNFingerprint(cid: 118, mid: 43, type: 5)
        return VGNDeviceReading(
            fingerprint: fp,
            productID: 0x1A05,
            productString: "Dragonfly 3 Master+",
            batteryPercent: 75,
            charging: false,
            batteryMillivolts: 4022,
            profileIndex: 0,
            deviceVersion: "3.04",
            dongleVersion: "3.00",
            longRangeMode: 0,
            config: DragonflyConfig(flash: flash, fingerprint: fp),
            readAt: Date(timeIntervalSince1970: 1_767_000_000)
        )
    }

    private static func prepareApp() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
    }

    @MainActor
    private static func render<V: View>(_ root: V, width: CGFloat, height: CGFloat, title: String,
                                        style: NSWindow.StyleMask = [.titled, .closable]) throws -> NSWindow {
        let host = NSHostingView(rootView: root.frame(width: width, height: height))
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: host.frame, styleMask: style, backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.setContentSize(NSSize(width: width, height: height))
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        return window
    }

    @MainActor
    private static func capture(window: NSWindow, name: String) throws {
        let dir = try #require(outputDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        let view = try #require(window.contentView)
        view.layoutSubtreeIfNeeded()
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: url, options: .atomic)
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        // HUD captures are compact (~20 KB); all normal windows are far larger.
        #expect((values.fileSize ?? 0) > 8_000, "Unexpectedly small capture: \(name)")
    }

    @MainActor
    private static func close(_ window: NSWindow) {
        window.orderOut(nil)
        window.close()
        RunLoop.current.run(until: Date().addingTimeInterval(0.04))
    }

    @MainActor
    private static func connectedModel(_ language: AppLanguage) throws -> DeviceViewModel {
        let model = DeviceViewModel()
        model.language = language
        model.reading = try sampleReading()
        model.statusNote = L10n.format("statusConnectedAt", lang: language, "02:00:00")
        model.lastBackupPath = "~/Library/Application Support/VGN Studio/Backups/vgn-backup-demo.json"
        return model
    }

    private static let tabs: [(index: Int, name: String)] = [
        (0, "overview"), (1, "performance"), (2, "dpi"), (3, "advanced"), (4, "firmware"),
    ]

    @MainActor
    @Test func captureAllReleaseScreens() throws {
        #if DEBUG
        Self.prepareApp()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let mark = try #require(NSImage(contentsOf: root.appendingPathComponent("Resources/LogoMark.png")))
        let registered = mark.setName("LogoMark")
        defer { if registered { mark.setName(nil) } }
        #expect(NSImage(named: "LogoMark") != nil)
        try FileManager.default.createDirectory(at: try #require(Self.outputDirectory), withIntermediateDirectories: true)

        // Main window: all tabs in Traditional Chinese, plus the two other
        // fully localized interface languages on the overview.
        var counter = 0
        for language in [AppLanguage.zhHant, .en, .zhHans] {
            for tab in [0, 1, 2, 3, 4] {
                counter += 1
                let model = try Self.connectedModel(language)
                model.selectedTab = tab
                let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: true)
                let name = String(format: "%02d-%@-%@.png", counter, Self.tabs[tab].name, language.rawValue)
                let window = try Self.render(view, width: 960, height: 840, title: "VGN Studio")
                try Self.capture(window: window, name: name)
                Self.close(window)
            }
        }

        // DPI edit sheet with real native TextField + ColorPicker.
        for language in AppLanguage.allCases {
            let model = try Self.connectedModel(language)
            let reading = try #require(model.reading)
            let sheet = DPIEditSheet(model: model, stage: 4, initial: reading.config.dpis[4])
            let probe = NSHostingView(rootView: sheet)
            probe.layoutSubtreeIfNeeded()
            let fitting = probe.fittingSize
            print("DPIEditSheet fitting size: \(fitting)")
            let height = fitting.height > 100 ? fitting.height : 520
            let window = try Self.render(sheet, width: 480, height: height, title: "VGN Studio")
            counter += 1
            try Self.capture(window: window, name: String(format: "%02d-dpi-edit-%@.png", counter, language.rawValue))
            Self.close(window)
        }

        // Real menu-bar panel at the same fixed 332×580 size used by MenuBarExtra.
        for language in AppLanguage.allCases {
            let model = try Self.connectedModel(language)
            let panel = MenuBarPanelView(model: model, hud: HUDController(), autoRefresh: false,
                                         useScrollView: true, fixedHeight: 580)
            let window = try Self.render(panel, width: 332, height: 580, title: "VGN Studio Menu Bar",
                                         style: [.borderless])
            counter += 1
            try Self.capture(window: window, name: String(format: "%02d-menubar-%@.png", counter, language.rawValue))
            Self.close(window)
        }

        // Real HUD NSWindow from HUDController (not the SwiftUI twin).
        do {
            let model = try Self.connectedModel(.zhHant)
            let hud = HUDController()
            hud.attach(to: model)
            for language in [AppLanguage.zhHant, .zhHans, .en] {
                model.language = language
                model.statusNote = L10n.format("statusConnectedAt", lang: language, "02:00:00")
                hud.previewNow()
                RunLoop.current.run(until: Date().addingTimeInterval(0.35))
                let number = try #require(hud.debugWindowNumber)
                guard let window = NSApp.windows.first(where: { $0.windowNumber == number }) else {
                    Issue.record("HUD window not found")
                    continue
                }
                counter += 1
                try Self.capture(window: window, name: String(format: "%02d-hud-%@.png", counter, language.rawValue))
            }
        }

        // Synthetic offline, waiting and Bluetooth states, without polling.
        for language in AppLanguage.allCases {
          for state in ["offline", "waiting", "bluetooth", "compact"] {
            let model = try Self.connectedModel(language)
            switch state {
            case "offline": model.handle(HIDProbeError.deviceNotFound)
            case "waiting":
                model.handleReadFailure(VGNDeviceError.mouseOffline, now: 1)
                model.handleReadFailure(VGNDeviceError.mouseOffline, now: 4)
            case "bluetooth": model.handle(HIDProbeError.bluetoothOnly)
            default: model.selectedTab = 2
            }
            let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: true)
            counter += 1
            let window = try Self.render(view, width: 960, height: state == "compact" ? 560 : 840, title: "VGN Studio")
            try Self.capture(window: window, name: "\(state)-\(language.rawValue).png")
            Self.close(window)
          }
        }
        #else
        Issue.record("Native screenshots require a debug test build")
        #endif
    }
}
