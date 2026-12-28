import Foundation
import SwiftUI
import AppKit
import Testing
@testable import VGNKit
@testable import VGNStudio

/// Offscreen SwiftUI rendering checks. These do not touch the real HID device:
/// the view model is filled with deterministic fixture data and ContentView is
/// created with autoStart=false. Generated files go to a temporary directory
/// (never into the tracked docs/screenshots tree); these ImageRenderer renders
/// are kept only as fast regression checks. Release-quality screenshots come
/// from the native NSWindow capture test suite.
@Suite struct VGNStudioSnapshotTests {
    private func rootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func loadFlash() throws -> [UInt8] {
        let url = rootURL().appendingPathComponent("Tests/VGNKitTests/fixtures/dragonfly3-master-synthetic-0x100.hex")
        let text = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        var bytes: [UInt8] = []
        var i = text.startIndex
        while i < text.endIndex {
            let n = text.index(i, offsetBy: 2)
            bytes.append(try #require(UInt8(text[i..<n], radix: 16)))
            i = n
        }
        return bytes
    }

    private func snapshotOutputDirectory() throws -> URL {
        let dir: URL
        if let override = ProcessInfo.processInfo.environment["VGN_SNAPSHOT_OUTPUT_DIR"] {
            dir = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("vgn-studio-offscreen-snapshots", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func sampleReading() throws -> VGNDeviceReading {
        let flash = try loadFlash()
        let fp = VGNFingerprint(cid: 118, mid: 43, type: 5)
        let config = DragonflyConfig(flash: flash, fingerprint: fp)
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
            config: config,
            readAt: Date(timeIntervalSince1970: 1_767_000_000)
        )
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    @MainActor
    @Test func renderMainScreenOffscreen() throws {
        let model = DeviceViewModel()
        model.reading = try sampleReading()
        model.statusNote = "已連線 · 讀取於 04:19:42"
        model.lastBackupPath = "~/Library/Application Support/VGN Studio/Backups/vgn-backup-demo.json"

        let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: false)
            .frame(width: 960, height: 840)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let data = try #require(pngData(from: image))
        let dir = try snapshotOutputDirectory()
        let url = dir.appendingPathComponent("vgn-studio-main.png")
        try data.write(to: url)
        print("snapshot main: \(url.path) \(data.count) bytes, \(image.size)")
        #expect(data.count > 20_000)
    }

    @MainActor
    @Test func renderOfflineStateOffscreen() throws {
        let model = DeviceViewModel()
        model.isOffline = true
        model.statusNote = model.tr("statusReconnecting")
        let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: false)
            .frame(width: 960, height: 780)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let data = try #require(pngData(from: image))
        let dir = try snapshotOutputDirectory()
        let url = dir.appendingPathComponent("vgn-studio-offline.png")
        try data.write(to: url)
        print("snapshot offline: \(url.path) \(data.count) bytes, \(image.size)")
        #expect(data.count > 10_000)
    }

    @MainActor
    @Test func renderDPISheetOffscreen() throws {
        let model = DeviceViewModel()
        let reading = try sampleReading()
        model.reading = reading
        let sheet = DPIEditSheet(model: model, stage: 4, initial: reading.config.dpis[4])
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let data = try #require(pngData(from: image))
        let dir = try snapshotOutputDirectory()
        let url = dir.appendingPathComponent("vgn-studio-dpi-sheet.png")
        try data.write(to: url)
        print("snapshot sheet: \(url.path) \(data.count) bytes, \(image.size)")
        #expect(data.count > 10_000)
    }

    @MainActor
    @Test func renderMenuBarPanelOffscreen() throws {
        let model = DeviceViewModel()
        model.reading = try sampleReading()
        model.statusNote = "已連線 · 即時監控中"
        let panel = MenuBarPanelView(model: model, hud: HUDController(), autoRefresh: false,
                                     useScrollView: false, fixedHeight: nil)
        let renderer = ImageRenderer(content: panel)
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let data = try #require(pngData(from: image))
        let dir = try snapshotOutputDirectory()
        let url = dir.appendingPathComponent("vgn-studio-menubar.png")
        try data.write(to: url)
        print("snapshot menubar: \(url.path) \(data.count) bytes, \(image.size)")
        #expect(data.count > 20_000)
    }

    @Test func nextDPIIndexWrapsAround() {
        #expect(DeviceViewModel.nextDPIIndex(current: 0, direction: -1, count: 6) == 5)
        #expect(DeviceViewModel.nextDPIIndex(current: 5, direction: 1, count: 6) == 0)
        #expect(DeviceViewModel.nextDPIIndex(current: 2, direction: 1, count: 6) == 3)
        #expect(DeviceViewModel.nextDPIIndex(current: 0, direction: -1, count: 0) == 0)
    }

    @MainActor
    @Test func renderAllTabsAndFloatingHUD() throws {
        let dir = try snapshotOutputDirectory()
        let reading = try sampleReading()

        for tab in [1, 2, 3, 4] {
            let model = DeviceViewModel()
            model.reading = reading
            model.selectedTab = tab
            let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: false)
                .frame(width: 960, height: 840)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.nsImage)
            let data = try #require(pngData(from: image))
            let url = dir.appendingPathComponent("vgn-studio-tab-\(tab).png")
            try data.write(to: url)
            #expect(data.count > 20_000)
        }

        let hudModel = DeviceViewModel()
        hudModel.reading = reading
        let hudView = FloatingHUDView(model: hudModel, hud: HUDController())
        let hudRenderer = ImageRenderer(content: hudView)
        hudRenderer.scale = 2
        let hudImage = try #require(hudRenderer.nsImage)
        let hudData = try #require(pngData(from: hudImage))
        let hudURL = dir.appendingPathComponent("vgn-studio-hud.png")
        try hudData.write(to: hudURL)
        print("snapshot hud: \(hudURL.path) \(hudData.count) bytes, \(hudImage.size)")
        #expect(hudData.count > 10_000)

        // Language variants (same device data, interface switched)
        for (lang, name) in [(AppLanguage.en, "en"), (AppLanguage.zhHans, "zhhans")] {
            let model = DeviceViewModel()
            model.reading = reading
            model.language = lang
            let view = ContentView(model: model, hud: HUDController(), autoStart: false, useScrollView: false)
                .frame(width: 960, height: 840)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.nsImage)
            let data = try #require(pngData(from: image))
            let url = dir.appendingPathComponent("vgn-studio-\(name).png")
            try data.write(to: url)
            #expect(data.count > 20_000)
        }
    }
}
