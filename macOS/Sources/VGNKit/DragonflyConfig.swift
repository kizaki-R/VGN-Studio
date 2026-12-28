import Foundation

/// Read-only interpretation of the first 256 bytes of VGN's configuration
/// "flash" EEPROM, as implemented by hub.vgnlab.com's `da.updateMouseInfo`.
///
/// Offsets and formulas come from the public web hub bundle. Anything whose
/// validity depends on a checksum is reported as unknown when that checksum
/// does not match.
public struct DragonflyConfig: Sendable {
    public struct DPISlot: Sendable {
        public let index: Int
        public let x: Int?
        public let y: Int?
        public let raw: [UInt8]
        public let color: UInt32
    }

    public struct Key: Sendable {
        public let index: Int
        public let raw: [UInt8]
        public let type: UInt8
        public let value: UInt16
    }

    public let flash: [UInt8]
    public let fingerprint: VGNFingerprint?

    public let reportRateRaw: UInt8
    public let reportRateHz: Int?
    public let maxDPIStages: Int
    public let currentDPIIndex: Int
    public let lodRaw: UInt8
    public let dpis: [DPISlot]
    public let dpiEffectMode: UInt8
    public let dpiEffectBrightnessRaw: UInt8
    public let dpiEffectBrightnessIndex: Int
    public let dpiEffectSpeed: UInt8
    public let dpiEffectOn: Bool
    public let lightMode: UInt8
    public let lightColor: UInt32
    public let lightSpeed: UInt8
    public let lightBrightness: UInt8
    public let lightOn: Bool
    public let movingOffLight: Bool
    public let sleepTimeRaw: UInt8
    public let debounceTimeRaw: UInt8
    public let wheelDebounceTime: UInt8?
    public let motionSync: Bool
    public let angle: Bool
    public let ripple: Bool
    public let performanceRaw: UInt8
    public let performanceState: UInt8
    public let sensorMode: UInt8
    public let angleTune: Int?
    public let angleTuneState: UInt8?
    public let fps20k: UInt8?
    public let keys: [Key]

    public init(flash: [UInt8], fingerprint: VGNFingerprint?) {
        precondition(flash.count >= 256)
        self.flash = flash
        self.fingerprint = fingerprint

        reportRateRaw = flash[0]
        let decodedRate: Int
        if flash[0] >= 16 {
            decodedRate = Int(flash[0]) / 16 * 2_000
        } else if flash[0] > 0 {
            decodedRate = 1_000 / Int(flash[0])
        } else {
            decodedRate = 0
        }
        if decodedRate > 0 {
            reportRateHz = min(decodedRate, fingerprint?.maxReportRate ?? decodedRate)
        } else {
            reportRateHz = nil
        }

        maxDPIStages = Int(flash[2])
        currentDPIIndex = Int(flash[4])
        lodRaw = flash[10]

        var slots: [DPISlot] = []
        for index in 0..<8 {
            let base = 12 + 4 * index
            let raw = Array(flash[base..<(base + 4)])
            let flags = raw[2]
            let xRaw = Int(raw[0]) | (Int((flags & 0x0C) >> 2) << 8)
            let yRaw = Int(raw[1]) | (Int((flags & 0xC0) >> 6) << 8)
            let xFlags = flags & 0x03
            let yFlags = (flags & 0x30) >> 4
            // VGN's simple 50-step DPI encoding. The hub selects this branch
            // for its 3395 / 3950 sensor tables; other sensors use lookups.
            let x = Self.simpleDPIDecode(raw: xRaw, flags: xFlags)
            let y = Self.simpleDPIDecode(raw: yRaw, flags: yFlags)
            let c = 44 + 4 * index
            let color = (UInt32(flash[c]) << 16) | (UInt32(flash[c + 1]) << 8) | UInt32(flash[c + 2])
            slots.append(DPISlot(index: index, x: x, y: y, raw: raw, color: color))
        }
        dpis = slots

        dpiEffectMode = flash[76]
        dpiEffectBrightnessRaw = flash[78]
        dpiEffectBrightnessIndex = Self.dpiBrightnessIndex(flash[78])
        dpiEffectSpeed = flash[80]
        dpiEffectOn = flash[82] == 1

        lightMode = flash[160]
        lightColor = (UInt32(flash[161]) << 16) | (UInt32(flash[162]) << 8) | UInt32(flash[163])
        lightSpeed = min(flash[164], 9)
        lightBrightness = min(flash[165], 9)
        lightOn = flash[167] == 1
        movingOffLight = flash[179] == 1

        sleepTimeRaw = flash[173]
        debounceTimeRaw = flash[169]
        if (UInt16(flash[227]) + UInt16(flash[228])) & 0xFF == 85 {
            wheelDebounceTime = flash[227]
        } else {
            wheelDebounceTime = nil
        }

        motionSync = flash[171] == 1
        angle = flash[175] == 1
        ripple = flash[177] == 1
        performanceRaw = flash[183]
        performanceState = flash[181]
        sensorMode = flash[185]

        if ((UInt16(flash[189]) + UInt16(flash[190])) & 0xFF == 85) &&
            ((UInt16(flash[191]) + UInt16(flash[192])) & 0xFF == 85) {
            let rawTune = flash[189]
            angleTune = rawTune >= 128 ? Int(rawTune) - 256 : Int(rawTune)
            angleTuneState = flash[191]
        } else {
            angleTune = nil
            angleTuneState = nil
        }

        if (UInt16(flash[225]) + UInt16(flash[226])) & 0xFF == 85 {
            fps20k = flash[225]
        } else {
            fps20k = nil
        }

        var parsedKeys: [Key] = []
        for index in 0..<6 {
            let base = 96 + 4 * index
            let raw = Array(flash[base..<(base + 4)])
            let type = raw[0]
            let value = (UInt16(raw[1]) << 8) | UInt16(raw[2])
            parsedKeys.append(Key(index: index, raw: raw, type: type, value: value))
        }
        keys = parsedKeys
    }

    public static func simpleDPIDecode(raw: Int, flags: UInt8) -> Int {
        var value = (raw + 1) * 50
        if flags & 1 != 0 { value *= 2 }
        if flags & 2 != 0 { value *= 2 }
        return value
    }

    public static func dpiBrightnessIndex(_ raw: UInt8) -> Int {
        if raw % 30 == 0 { return Int(raw / 30) + 1 }
        switch raw {
        case 16: return 1
        case 128: return 5
        case 230: return 9
        case 255: return 10
        default: return 5
        }
    }

    public static func colorHex(_ rgb: UInt32) -> String {
        String(format: "#%06X", rgb)
    }

    public static func keyTypeName(_ type: UInt8) -> String {
        switch type {
        case 0: return "Disable"
        case 1: return "MouseKey"
        case 2: return "DPISwitch"
        case 3: return "LeftRightRoll"
        case 4: return "FireKey"
        case 5: return "ShortcutKey"
        case 6: return "Macro"
        case 7: return "ReportRateSwitch"
        case 8: return "LightSwitch"
        case 9: return "ProfileSwitch"
        case 10: return "DPILock"
        case 11: return "UpDownRoll"
        default: return "Unknown"
        }
    }

    public var summaryLines: [String] {
        var out: [String] = []
        if let fingerprint {
            out.append("Fingerprint     : \(fingerprint)")
        }
        out.append("Report rate     : raw 0x\(String(format: "%02X", reportRateRaw)) -> \(reportRateHz.map { "\($0) Hz" } ?? "unknown")")
        out.append("DPI stage count : \(maxDPIStages)   current stage index: \(currentDPIIndex)")
        out.append("LOD             : raw \(lodRaw)")
        for slot in dpis {
            let x = slot.x.map(String.init) ?? "?"
            let y = slot.y.map(String.init) ?? "?"
            out.append("  DPI[\(slot.index)] x=\(x) y=\(y) color=\(Self.colorHex(slot.color)) raw=\(hex(slot.raw))")
        }
        out.append("DPI lighting    : mode=\(dpiEffectMode) on=\(dpiEffectOn) brightnessRaw=\(dpiEffectBrightnessRaw) brightnessIndex=\(dpiEffectBrightnessIndex) speedRaw=\(dpiEffectSpeed)")
        out.append("Mouse lighting  : mode=\(lightMode) on=\(lightOn) color=\(Self.colorHex(lightColor)) speed=\(lightSpeed) brightness=\(lightBrightness) movingOff=\(movingOffLight)")
        out.append("Sleep time      : raw \(sleepTimeRaw)")
        out.append("Debounce        : \(debounceTimeRaw)   wheelDebounce=\(wheelDebounceTime.map(String.init) ?? "unknown")")
        out.append("Sensor options  : motionSync=\(motionSync) angle=\(angle) ripple=\(ripple) performanceRaw=\(performanceRaw) performanceState=\(performanceState) sensorMode=\(sensorMode)")
        if let angleTune {
            out.append("Angle tune      : value=\(angleTune) state=\(angleTuneState.map(String.init) ?? "?")")
        } else {
            out.append("Angle tune      : unknown (checksum bytes not valid)")
        }
        out.append("FPS 20K         : \(fps20k.map(String.init) ?? "unknown")")
        for key in keys {
            out.append("  Key[\(key.index)] type=0x\(String(format: "%02X", key.type))(\(Self.keyTypeName(key.type))) value=0x\(String(format: "%04X", key.value)) raw=\(hex(key.raw))")
        }
        out.append("Note: DPI values above use VGN's simple 50-step decode; verify against the model's sensor table.")
        return out
    }
}

public func flashDump(_ flash: [UInt8], range: Range<Int> = 0..<256) -> String {
    var lines: [String] = []
    var base = range.lowerBound
    while base < range.upperBound {
        let end = min(base + 16, range.upperBound)
        let bytes = flash[base..<end].map { String(format: "%02X", $0) }.joined(separator: " ")
        lines.append(String(format: "%04X  ", base) + bytes)
        base += 16
    }
    return lines.joined(separator: "\n")
}
