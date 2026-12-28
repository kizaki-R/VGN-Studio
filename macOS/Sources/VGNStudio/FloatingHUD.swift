import SwiftUI
import AppKit
import VGNKit

/// Exact re-implementation of HP Professor 1 DPI.app's `HUDWindow` specs
/// (extracted from its compiled binary):
///   - size 340 × 122, borderless nonactivating window (styleMask 0x80)
///   - opaque=false, clear background, hasShadow=true
///   - window level = 1000, ignoresMouseEvents = true (click-through)
///   - collectionBehavior raw = 0x151
///   - content layer: calibratedWhite 0.07 alpha 0.88, cornerRadius 22,
///     borderWidth 1, borderColor white alpha 0.16
///   - title: x=8 y=52 w=324 h=48, centered, 38pt semibold, white
///   - subtitle: x=8 y=20 w=324 h=22, centered, 13pt regular, white alpha 0.72
///   - position: horizontally centered on the screen under the mouse cursor,
///     y = screenTop - height - 150
///   - timing: show instantly (alpha 1.0, orderFrontRegardless), hold 1.5s,
///     then fade alpha → 0 over 0.4s and orderOut (token cancels stale timers).
@MainActor
final class HUDController: ObservableObject {
    @Published private(set) var isShown = false
    @Published var isPinned = false {
        didSet {
            if isPinned {
                if isShown { showCurrentPopup() }
            } else if isShown {
                scheduleAutoHide()
            }
        }
    }
    @Published var autoPopupOnDPIChange = true

    private var window: NSWindow?
    private var titleLabel: NSTextField?
    private var subtitleLabel: NSTextField?
    private var token: UInt = 0
    private weak var model: DeviceViewModel?

    #if DEBUG
    /// Available only to the development test harness for native window capture.
    var debugWindowNumber: Int? { window?.windowNumber }
    #endif

    func attach(to model: DeviceViewModel) {
        self.model = model
        model.onPolledDPIChange = { [weak self] in
            self?.handleDPIChange()
        }
    }

    func togglePinned() {
        isPinned.toggle()
    }

    func handleDPIChange() {
        guard autoPopupOnDPIChange || isPinned else { return }
        showCurrentPopup()
    }

    func previewNow() {
        showCurrentPopup(force: true)
    }

    func setPinned(_ value: Bool) {
        isPinned = value
    }

    private func showCurrentPopup(force: Bool = false) {
        if !force && !autoPopupOnDPIChange && !isPinned { return }
        guard let model else { return }
        if let bluetooth = model.bluetooth {
            present(title: bluetooth.display, subtitle: model.tr("bluetoothOnly") + " · " + model.tr("kpiBattery"))
            return
        }
        let dpi = model.currentDPI.map(String.init) ?? "—"
        let idx = (model.reading?.config.currentDPIIndex ?? 0) + 1
        let total = max(1, model.reading?.config.maxDPIStages ?? 6)
        let subtitle = String(format: L10n.text("hudSubtitleFmt", lang: model.language), idx, total)
        present(title: "\(dpi) DPI", subtitle: subtitle)
    }

    func present(title: String, subtitle: String) {
        ensureWindow()
        guard let window, let titleLabel, let subtitleLabel else { return }

        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle

        // Position on the screen currently under the mouse cursor (HP behavior).
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let w = window.frame.width
        let h = window.frame.height
        let origin = NSPoint(x: frame.origin.x + (frame.width - w) / 2.0, y: frame.origin.y + frame.height - h - 150.0)
        window.setFrameOrigin(origin)

        token &+= 1
        window.alphaValue = 1.0
        window.orderFrontRegardless()
        isShown = true

        if isPinned { return }
        scheduleAutoHide()
    }

    private func scheduleAutoHide() {
        let capturedToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.token == capturedToken, let window = self.window else { return }
            if self.isPinned { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.4
                window.animator().alphaValue = 0.0
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.token == capturedToken else { return }
                    window.orderOut(nil)
                    self.isShown = false
                }
            })
        }
    }

    private func ensureWindow() {
        guard window == nil else { return }
        let size = NSSize(width: 340, height: 122)
        // styleMask 0x80 == NSWindowStyleMask.nonactivatingPanel (borderless = 0)
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: NSWindow.StyleMask(rawValue: 0x80),
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.level = NSWindow.Level(rawValue: 1000)
        win.ignoresMouseEvents = true
        win.collectionBehavior = NSWindow.CollectionBehavior(rawValue: 0x151)
        win.isReleasedWhenClosed = false

        let content = NSView(frame: NSRect(origin: .zero, size: size))
        content.wantsLayer = true
        if let layer = content.layer {
            layer.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 0.88).cgColor
            layer.cornerRadius = 22.0
            layer.borderWidth = 1.0
            layer.borderColor = NSColor(calibratedWhite: 1.0, alpha: 0.16).cgColor
        }

        let title = NSTextField(labelWithString: "")
        title.frame = NSRect(x: 8, y: 52, width: 324, height: 48)
        title.alignment = NSTextAlignment(rawValue: 1) ?? .center // center = 1 on macOS
        title.font = NSFont.systemFont(ofSize: 38, weight: .semibold)
        title.textColor = NSColor.white
        title.isBezeled = false
        title.drawsBackground = false
        title.isEditable = false
        title.isSelectable = false
        content.addSubview(title)

        let subtitle = NSTextField(labelWithString: "")
        subtitle.frame = NSRect(x: 8, y: 20, width: 324, height: 22)
        subtitle.alignment = NSTextAlignment(rawValue: 1) ?? .center
        subtitle.font = NSFont.systemFont(ofSize: 13)
        subtitle.textColor = NSColor(calibratedWhite: 1.0, alpha: 0.72)
        subtitle.isBezeled = false
        subtitle.drawsBackground = false
        subtitle.isEditable = false
        subtitle.isSelectable = false
        content.addSubview(subtitle)

        win.contentView = content
        self.window = win
        self.titleLabel = title
        self.subtitleLabel = subtitle
    }
}

/// SwiftUI twin of the AppKit HUD (used only by offscreen snapshot tests).
struct FloatingHUDView: View {
    let title: String
    let subtitle: String

    init(model: DeviceViewModel? = nil, hud: HUDController? = nil, title: String? = nil, subtitle: String? = nil) {
        if let title, let subtitle {
            self.title = title
            self.subtitle = subtitle
        } else if let model, let bluetooth = model.bluetooth {
            self.title = bluetooth.display
            self.subtitle = model.tr("bluetoothOnly") + " · " + model.tr("kpiBattery")
        } else if let model {
            self.title = "\(model.currentDPI.map(String.init) ?? "6000") DPI"
            let idx = (model.reading?.config.currentDPIIndex ?? 0) + 1
            let total = model.reading?.config.maxDPIStages ?? 6
            self.subtitle = L10n.format("hudSubtitleFmt", lang: model.language, idx, total)
        } else {
            self.title = "6000 DPI"
            self.subtitle = "第 5 / 6 段"
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.07, blue: 0.07).opacity(0.88)
            VStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(height: 48)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .frame(height: 22)
            }
            .padding(.horizontal, 8)
        }
        .frame(width: 340, height: 122)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.35), radius: 16, x: 0, y: 6)
        .padding(20)
    }
}
