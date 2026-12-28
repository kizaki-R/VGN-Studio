import Foundation

/// EEPROM addresses used by the `da` mouse protocol (hub's `ta` enum plus the
/// fixed offsets we observed for `ta.Light`/state fields).
public enum VGNAddress {
    public static let reportRate: UInt16 = 0
    public static let maxDPIStages: UInt16 = 2
    public static let currentDPIIndex: UInt16 = 4

    public static let lod: UInt16 = 10
    public static let dpiValuesBase: UInt16 = 12        // 8 × 4 bytes
    public static let dpiColorsBase: UInt16 = 44        // 8 × 4 bytes

    public static let dpiEffectMode: UInt16 = 76
    public static let dpiEffectBrightness: UInt16 = 78
    public static let dpiEffectSpeed: UInt16 = 80
    public static let dpiEffectState: UInt16 = 82

    public static let keyFunctionBase: UInt16 = 96      // 6 × 4 bytes
    public static let light: UInt16 = 160               // 7 bytes (mode, rgb, speed, brightness, crc)
    public static let lightState: UInt16 = 167
    public static let debounceTime: UInt16 = 169
    public static let motionSync: UInt16 = 171
    public static let sleepTime: UInt16 = 173
    public static let angle: UInt16 = 175
    public static let ripple: UInt16 = 177
    public static let movingOffLight: UInt16 = 179
    public static let performanceState: UInt16 = 181
    public static let performance: UInt16 = 183
    public static let sensorMode: UInt16 = 185
    public static let angleTune: UInt16 = 189
    public static let angleTuneState: UInt16 = 191
    public static let fps20K: UInt16 = 225
    public static let wheelDebounceTime: UInt16 = 227

    public static let shortcutKeyBase: UInt16 = 256       // 6 × 32 bytes
    public static let macroBase: UInt16 = 768             // 6 × 384 bytes
    public static let sensor3955DPIBase: UInt16 = 6912

    public static func dpiRecord(_ stage: Int) -> UInt16? {
        guard (0..<8).contains(stage) else { return nil }
        return dpiValuesBase + UInt16(stage) * 4
    }

    public static func dpiColor(_ stage: Int) -> UInt16? {
        guard (0..<8).contains(stage) else { return nil }
        return dpiColorsBase + UInt16(stage) * 4
    }
}
