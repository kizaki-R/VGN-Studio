import SwiftUI
import AppKit
import VGNKit

enum Theme {
    static let backgroundTop = Color(red: 0.055, green: 0.065, blue: 0.115)
    static let backgroundBottom = Color(red: 0.022, green: 0.027, blue: 0.050)
    static let card = Color(red: 0.11, green: 0.13, blue: 0.20).opacity(0.72)
    static let cardInner = Color.white.opacity(0.045)
    static let stroke = Color.white.opacity(0.085)
    static let strokeStrong = Color.white.opacity(0.16)
    static let accent = Color(red: 0.48, green: 0.63, blue: 1.0)
    static let violet = Color(red: 0.69, green: 0.46, blue: 1.0)
    static let cyan = Color(red: 0.30, green: 0.84, blue: 0.95)
    static let mint = Color(red: 0.36, green: 0.88, blue: 0.72)
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.36)
    static let danger = Color(red: 1.0, green: 0.45, blue: 0.48)
    static let textPrimary = Color.white.opacity(0.95)
    static let textSecondary = Color.white.opacity(0.60)
    static let textFaint = Color.white.opacity(0.38)

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, violet],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var background: some View {
        ZStack {
            LinearGradient(
                colors: [backgroundTop, backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [accent.opacity(0.20), Color.clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )
            RadialGradient(
                colors: [violet.opacity(0.13), Color.clear],
                center: UnitPoint(x: 0.95, y: 0.08),
                startRadius: 20,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }
}

/// Marketing / bundle versions shown in the app footer. Reads the packaged
/// Info.plist so the display cannot drift from `Resources/Info.plist`.
enum AppInfo {
    static var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    static var build: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "13"
    }
}

extension Color {
    /// `0xRRGGBB` → SwiftUI Color.
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255.0,
            green: Double((rgb >> 8) & 0xFF) / 255.0,
            blue: Double(rgb & 0xFF) / 255.0,
            opacity: 1.0
        )
    }

    /// Convert back to `0xRRGGBB` through NSColor's calibrated sRGB values.
    var rgbHex: UInt32? {
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = UInt32(max(0, min(255, Int((ns.redComponent * 255).rounded()))))
        let g = UInt32(max(0, min(255, Int((ns.greenComponent * 255).rounded()))))
        let b = UInt32(max(0, min(255, Int((ns.blueComponent * 255).rounded()))))
        return (r << 16) | (g << 8) | b
    }
}

extension VGNDeviceReading {
    var modelDisplayName: String { fingerprint.hubModelName }
    func connectionText(_ lang: AppLanguage) -> String {
        switch (fingerprint.isWired, lang) {
        case (true, .en): return "Wired"
        case (true, .zhHans): return "有线"
        case (true, _): return "有線"
        case (false, .en): return "2.4G Wireless"
        case (false, .zhHans): return "2.4G 无线"
        case (false, _): return "2.4G 無線"
        }
    }

    func rateShortLabel(_ hz: Int) -> String {
        hz >= 1_000 ? "\(hz / 1_000)K" : "\(hz)"
    }
}
