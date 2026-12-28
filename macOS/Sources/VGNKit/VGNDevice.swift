import Foundation

/// High-level errors surfaced by read/write helpers.
public enum VGNDeviceError: Error, CustomStringConvertible, Sendable {
    case mouseOffline
    case fingerprintFailed(String)
    case flashReadFailed([Int])
    case invalidValue(String)
    case deviceRejected(command: UInt8, status: UInt8)
    case verificationFailed(field: String, expected: [UInt8], actual: [UInt8])
    case emptyWrite

    public var description: String {
        switch self {
        case .mouseOffline:
            return "Mouse is offline (asleep or not paired). Wake it and retry."
        case .fingerprintFailed(let reason):
            return "Could not read device fingerprint: \(reason)"
        case .flashReadFailed(let addresses):
            return "EEPROM read failed at addresses \(addresses.map(String.init).joined(separator: ", "))"
        case .invalidValue(let reason):
            return "Invalid value: \(reason)"
        case .deviceRejected(let command, let status):
            return String(format: "Device rejected command 0x%02X (status 0x%02X)", command, status)
        case .verificationFailed(let field, let expected, let actual):
            return "Read-back verification failed for \(field): expected \(hex(expected)), got \(hex(actual))"
        case .emptyWrite:
            return "Refusing to write zero bytes"
        }
    }
}

/// A complete read-only snapshot. Created only while the mouse is online.
public struct VGNDeviceReading: Sendable {
    public let fingerprint: VGNFingerprint
    public let productID: Int
    public let productString: String
    public let batteryPercent: Int?
    public let charging: Bool?
    public let batteryMillivolts: Int?
    public let profileIndex: Int?
    public let deviceVersion: String?
    public let dongleVersion: String?
    public let longRangeMode: UInt8?
    public let config: DragonflyConfig
    public let readAt: Date

    public var flash: [UInt8] { config.flash }
    public var online: Bool { true }

    /// The sensor type the web hub's `readHidBuffer` leaves in deviceInfo for
    /// this CID/MID. For Dragonfly 3 Master (MID 43) this is "3395".
    public var sensorType: String {
        let pid = productID
        let dpi50000: Set<Int> = [4125, 6682, 4148, 6703, 4146, 4141, 4150, 6705]
        if dpi50000.contains(pid) { return "3955" }
        if fingerprint.hubDPIMax == 42_000 { return "3950" }
        if fingerprint.cid == 109 || fingerprint.cid == 118 { return "3395" }
        return "unknown"
    }

    /// Upper DPI clamp from the hub's CID/MID table.
    public var dpiMax: Int {
        if sensorType == "3955" { return 50_000 }
        return fingerprint.hubDPIMax ?? 0
    }

    /// Write support is intentionally narrow in this build: only the exact
    /// Dragonfly 3 Master hardware we could inspect on this machine is enabled.
    public var supportsVerifiedWrites: Bool {
        fingerprint.cid == 118
            && fingerprint.mid == 43
            && ((productID == 0x1005 && fingerprint.isWired)
                || (productID == 0x1A05 && [0, 1, 4, 5].contains(fingerprint.type)))
            && sensorType == "3395"
            && dpiMax == 36_000
    }

    public var allowsFirmwareUpdate: Bool {
        supportsVerifiedWrites && productID == 0x1005 && fingerprint.isWired
    }

    public var reportRateChoices: [Int] {
        VGNCodec.reportRateChoices(maxRate: fingerprint.maxReportRate)
    }

    public var lodChoices: [(value: UInt8, label: String)] {
        switch sensorType {
        case "3311", "3395":
            return [(1, "1 mm"), (2, "2 mm")]
        case "3950":
            return [(3, "0.7 mm"), (1, "1 mm"), (2, "2 mm")]
        default:
            return []
        }
    }

    public var sleepTimeChoices: [(value: UInt8, label: String)] {
        [(1, "10 秒"), (3, "30 秒"), (6, "1 分鐘"), (12, "2 分鐘"),
         (30, "5 分鐘"), (60, "10 分鐘"), (90, "15 分鐘")]
    }

    public var validDPIValues: [Int] {
        VGNCodec.validDPIs(sensorType: sensorType, dpiMax: dpiMax)
    }

    public func with(config: DragonflyConfig) -> VGNDeviceReading {
        VGNDeviceReading(
            fingerprint: fingerprint,
            productID: productID,
            productString: productString,
            batteryPercent: batteryPercent,
            charging: charging,
            batteryMillivolts: batteryMillivolts,
            profileIndex: profileIndex,
            deviceVersion: deviceVersion,
            dongleVersion: dongleVersion,
            longRangeMode: longRangeMode,
            config: config,
            readAt: readAt
        )
    }

    /// Rebuild the snapshot from an updated prefix of the EEPROM (e.g. bytes
    /// 0..12 containing report rate, DPI stage count/index, and LOD), keeping
    /// all other cached fields. Used by fast background polling.
    public func updating(lightPrefix prefix: [UInt8], batteryPercent: Int? = nil, charging: Bool? = nil, batteryMillivolts: Int? = nil) -> VGNDeviceReading {
        var flash = self.flash
        if flash.count < 256 { flash += [UInt8](repeating: 0xFF, count: 256 - flash.count) }
        for (index, byte) in prefix.enumerated() where index < flash.count {
            flash[index] = byte
        }
        let newConfig = DragonflyConfig(flash: flash, fingerprint: fingerprint)
        return VGNDeviceReading(
            fingerprint: fingerprint,
            productID: productID,
            productString: productString,
            batteryPercent: batteryPercent ?? self.batteryPercent,
            charging: charging ?? self.charging,
            batteryMillivolts: batteryMillivolts ?? self.batteryMillivolts,
            profileIndex: profileIndex,
            deviceVersion: deviceVersion,
            dongleVersion: dongleVersion,
            longRangeMode: longRangeMode,
            config: newConfig,
            readAt: Date()
        )
    }
}

// Dragonfly 3 Master receiver reports can echo a successful read with a
// zero-filled payload. The 10-byte records are transport chunks, not fields.
// Validate the known header even on the 12-byte live polling path.
enum MasterPage {
    static func validPrefix(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 12, (1...8).contains(bytes[2]), bytes[4] < bytes[2] else { return false }
        return [0, 2, 4, 10].allSatisfy { bytes[$0] &+ bytes[$0 + 1] == 0x55 }
    }

    static func suspectBlocks(_ bytes: [UInt8]) -> [Int] {
        guard bytes.count >= 256 else { return [0] }
        return stride(from: 0, to: 256, by: 10).filter { start in
            // A partial loss at 180 left the first byte intact but
            // invalidated the paired performance and sensor records.
            if start == 180 && [0xB5, 0xB7, 0xB9].contains(where: { bytes[$0] &+ bytes[$0+1] != 0x55 }) {
                return true
            }
            return bytes[start..<min(start + 10, 256)].allSatisfy { $0 == 0 }
        }
    }

    static func valid(_ bytes: [UInt8]) -> Bool {
        validPrefix(bytes) && suspectBlocks(bytes).isEmpty
    }
}

public extension VGNMouseSession {
    /// Check the link's online flag without reading EEPROM.
    func isMouseOnline(timeout: TimeInterval = 1.0) throws -> Bool {
        let response = try request(.deviceOnline, timeout: timeout)
        guard response.succeeded else {
            throw VGNProtocolError.statusError(opcode: response.opcode, status: response.status)
        }
        // An echoed request has length zero and payload zero. It cannot
        // establish that the paired mouse has gone to sleep.
        if transport.productID == 0x1A05 {
            guard response.bytes.count == vgnFrameLength, response.bytes[4] == 1,
                  response.bytes[5] <= 1 else { throw VGNProtocolError.invalidOnlineReply }
        }
        return response.bytes[5] == 1
    }

    /// Read the full snapshot the editor/UI needs. Throws `.mouseOffline`
    /// before attempting EEPROM reads when the mouse is asleep.
    func readDevice(blockTimeout: TimeInterval = 0.8) throws -> VGNDeviceReading {
        let (fingerprint, _) = try readFingerprint()

        guard try isMouseOnline() else { throw VGNDeviceError.mouseOffline }

        func optional(_ op: VGNOpcode, timeout: TimeInterval = 0.8) -> VGNResponse? {
            guard let response = try? request(op, timeout: timeout), response.succeeded else { return nil }
            return response
        }

        var batteryPercent: Int?
        var charging: Bool?
        var batteryMillivolts: Int?
        if let battery = optional(.batteryLevel), battery.bytes[4] >= 2, battery.bytes[5] <= 100, battery.bytes[6] <= 1 {
            batteryPercent = Int(battery.bytes[5])
            charging = battery.bytes[6] == 1
            batteryMillivolts = (Int(battery.bytes[7]) << 8) | Int(battery.bytes[8])
        }

        let profileIndex = optional(.getCurrentConfig).flatMap { $0.bytes[4] >= 1 ? Int($0.bytes[5]) : nil }
        let deviceVersion = optional(.readVersionID).map {
            String(format: "%d.%02X", $0.bytes[5], $0.bytes[6])
        }
        let dongleVersion = optional(.getDongleVersion).map {
            String(format: "%d.%02X", $0.bytes[5], $0.bytes[6])
        }
        let longRangeMode = optional(.getLongRangeMode)?.bytes[5]

        let (rawFlash, failures) = readFlash(blockTimeout: blockTimeout, stopOnError: true)
        guard failures.isEmpty else { throw VGNDeviceError.flashReadFailed(failures) }
        var flash = rawFlash
        if transport.productID == 0x1A05, fingerprint.cid == 118, fingerprint.mid == 43 {
            let suspect = MasterPage.suspectBlocks(flash)
            // Recover individual dropped blocks once, never replay a write.
            // Many missing blocks indicate link loss. Fail before saving.
            guard suspect.count <= 5 else { throw VGNDeviceError.flashReadFailed(suspect) }
            for offset in suspect {
                let count = min(10, 256 - offset)
                let next = try readEEPROM(address: UInt16(offset), length: count, timeout: blockTimeout)
                guard next.contains(where: { $0 != 0 }) else { throw VGNDeviceError.flashReadFailed([offset]) }
                flash.replaceSubrange(offset..<(offset + count), with: next)
            }
            guard MasterPage.valid(flash) else {
                throw VGNDeviceError.flashReadFailed(MasterPage.validPrefix(flash) ? MasterPage.suspectBlocks(flash) : [0])
            }
        }
        guard !flash.prefix(256).allSatisfy({ $0 == 0xff }), flash.prefix(256).contains(where: { $0 != 0 }) else {
            throw VGNDeviceError.flashReadFailed([0])
        }
        let config = DragonflyConfig(flash: flash, fingerprint: fingerprint)

        return VGNDeviceReading(
            fingerprint: fingerprint,
            productID: transport.productID,
            productString: transport.productString,
            batteryPercent: batteryPercent,
            charging: charging,
            batteryMillivolts: batteryMillivolts,
            profileIndex: profileIndex,
            deviceVersion: deviceVersion,
            dongleVersion: dongleVersion,
            longRangeMode: longRangeMode,
            config: config,
            readAt: Date()
        )
    }

    /// A stored snapshot must survive two independent device reads,
    /// including identity and profile. Never combine pages across reads.
    func readForBackup() throws -> VGNDeviceReading {
        let first = try readDevice()
        guard first.supportsVerifiedWrites, first.profileIndex != nil, MasterPage.valid(first.flash) else {
            throw VGNDeviceError.fingerprintFailed("Backup requires a supported device and a confirmed profile.")
        }
        let second = try readDevice()
        guard second.supportsVerifiedWrites, second.productID == first.productID,
              second.fingerprint.type == first.fingerprint.type, second.profileIndex == first.profileIndex,
              first.flash.prefix(256) == second.flash.prefix(256) else {
            throw VGNDeviceError.fingerprintFailed("Device snapshots disagree. No settings saved or changed.")
        }
        return second
    }

    /// Fast lightweight poll for menu-bar / live display: only 12 EEPROM bytes
    /// plus battery. Does not read the whole 256-byte config.
    func pollLightState(basedOn current: VGNDeviceReading, timeout: TimeInterval = 0.5) throws -> VGNDeviceReading {
        // A transport timeout is not an explicit "offline" response.
        guard transport.productID == current.productID else { return try readDevice() }
        guard try isMouseOnline(timeout: timeout) else { throw VGNDeviceError.mouseOffline }

        let prefix = try readEEPROM(address: 0, length: 12, timeout: timeout)
        if current.productID == 0x1A05, current.supportsVerifiedWrites, !MasterPage.validPrefix(prefix) {
            throw VGNDeviceError.flashReadFailed([0])
        }
        var batteryPercent: Int?
        var charging: Bool?
        var batteryMillivolts: Int?
        if let battery = try? request(.batteryLevel, timeout: timeout), battery.succeeded,
           battery.bytes[4] >= 2, battery.bytes[5] <= 100, battery.bytes[6] <= 1 {
            batteryPercent = Int(battery.bytes[5])
            charging = battery.bytes[6] == 1
            batteryMillivolts = (Int(battery.bytes[7]) << 8) | Int(battery.bytes[8])
        }
        return current.updating(
            lightPrefix: prefix,
            batteryPercent: batteryPercent,
            charging: charging,
            batteryMillivolts: batteryMillivolts
        )
    }
}
