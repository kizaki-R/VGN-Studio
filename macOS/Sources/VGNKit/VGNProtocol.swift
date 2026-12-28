import Foundation

/// Command IDs from the web hub's `ea` enum (hub.vgnlab.com bundle).
public enum VGNOpcode: UInt8, CustomStringConvertible {
    case encryptionData = 1
    case pcDriverStatus = 2
    case deviceOnline = 3
    case batteryLevel = 4
    case dongleEnterPair = 5
    case getPairState = 6
    case writeFlashData = 7
    case readFlashData = 8
    case clearSetting = 9
    case statusChanged = 10
    case getCurrentConfig = 14
    case setCurrentConfig = 15
    case readVersionID = 18
    case setLongRangeMode = 22
    case getLongRangeMode = 23
    case setDongleRGBBarMode = 24
    case getDongleRGBBarMode = 25
    case getDongleVersion = 29

    public var description: String {
        switch self {
        case .encryptionData: return "EncryptionData"
        case .pcDriverStatus: return "PCDriverStatus"
        case .deviceOnline: return "DeviceOnLine"
        case .batteryLevel: return "BatteryLevel"
        case .dongleEnterPair: return "DongleEnterPair"
        case .getPairState: return "GetPairState"
        case .writeFlashData: return "WriteFlashData"
        case .readFlashData: return "ReadFlashData"
        case .clearSetting: return "ClearSetting"
        case .statusChanged: return "StatusChanged"
        case .getCurrentConfig: return "GetCurrentConfig"
        case .setCurrentConfig: return "SetCurrentConfig"
        case .readVersionID: return "ReadVersionID"
        case .setLongRangeMode: return "SetLongRangeMode"
        case .getLongRangeMode: return "GetLongRangeMode"
        case .setDongleRGBBarMode: return "SetDongleRGBBarMode"
        case .getDongleRGBBarMode: return "GetDongleRGBBarMode"
        case .getDongleVersion: return "GetDongleVersion"
        }
    }
}

/// A reply frame. Byte 0 echoes the command, byte 1 is 0 on success / 1 on failure.
public struct VGNResponse {
    public let bytes: [UInt8]
    public var opcode: UInt8 { bytes[0] }
    public var status: UInt8 { bytes[1] }
    public var succeeded: Bool { bytes[1] == 0 }
}

public struct VGNFingerprint: CustomStringConvertible, Sendable {
    public let cid: UInt8
    public let mid: UInt8
    public let type: UInt8

    public var isWired: Bool { type == 2 || type == 3 }

    /// `da.readHidBuffer` in the hub bundle sets maxReportRate from `type`.
    public var maxReportRate: Int {
        switch type {
        case 2: return 1_000
        case 3: return 8_000
        case 0: return 1_000
        case 1: return 4_000
        case 4: return 2_000
        case 5: return 8_000
        default: return 1_000
        }
    }

    public var series: String {
        switch mid {
        case 2, 3, 4, 5: return "飛龍 Y2"
        case 1, 6, 7, 8, 9, 10, 11, 12: return "蜻蜓 F2"
        case 17...27, 55, 56, 75, 76: return "飛龍 Y2 Master 系列"
        case 28...39, 46: return "蜻蜓 F2 Master 系列"
        case 40...45, 47, 48: return "蜻蜓 3"
        case 49...54, 67: return "蜻蜓 F1 V2"
        case 57...61: return "蜻蜓 3 GT / Master GT 系列"
        case 62, 63: return "飛龍 Y2 GT"
        case 64...66: return "蜻蜓 F2 GT"
        case 13...16: return "蜻蜓 F1 SE"
        default: return "未知系列"
        }
    }

    /// Model name the web hub's built-in picture table assigns to this MID
    /// (`rs.dragonfly3[mid]`). Note: the USB product string of the receiver
    /// can differ, so keep the raw string visible in the probe output.
    public var hubModelName: String {
        switch mid {
        case 40, 41, 42, 48: return "Dragonfly 3 Master+"
        case 43, 44, 45, 47: return "Dragonfly 3 Master"
        case 57...61: return "Dragonfly 3 MasterGT"
        default: return series
        }
    }

    /// DPI upper bound implied by `da.readHidBuffer`'s CID/MID table.
    public var hubDPIMax: Int? {
        guard cid == 109 || cid == 118 else { return nil }
        let dpi42k: Set<UInt8> = [1, 2, 3, 6, 7, 8, 21, 22, 23, 24, 32, 33, 34, 35, 38, 39, 40, 41, 42, 46, 48, 56, 75, 76]
        let dpi36k: Set<UInt8> = [4, 5, 9, 10, 11, 12, 17, 18, 19, 20, 25, 26, 27, 28, 29, 30, 31, 36, 37, 43, 44, 45, 47, 55]
        if dpi42k.contains(mid) { return 42_000 }
        if dpi36k.contains(mid) { return 36_000 }
        return nil
    }

    public var description: String {
        "CID=\(cid) MID=\(mid) type=\(type) (\(isWired ? "wired" : "wireless")) maxReportRate=\(maxReportRate) hubModel=\(hubModelName) hubDPIMax=\(hubDPIMax.map(String.init) ?? "?")"
    }
}

public enum VGNProtocolError: Sendable, Error, CustomStringConvertible {
    case statusError(opcode: UInt8, status: UInt8)
    case malformedReply
    case invalidOnlineReply
    case shortFlashBlock(Int)

    public var description: String {
        switch self {
        case .statusError(let op, let status):
            return String(format: "Device rejected command 0x%02X with status 0x%02X", op, status)
        case .malformedReply: return "Malformed or mismatched HID reply"
        case .invalidOnlineReply: return "Invalid receiver online response"
        case .shortFlashBlock(let n):
            return "Flash reply carried only \(n) bytes"
        }
    }
}

/// The request/reply layer used by the hub's `da` class.
public final class VGNMouseSession {
    public let transport: VGNTransport

    public init(link: VGNDeviceLink) {
        self.transport = link
    }

    public init(transport: VGNTransport) {
        self.transport = transport
    }

    /// CRC used by `da.getCrc`: sum of bytes 0..14, 8-bit, then 85 - sum - reportID.
    public static func checksum(_ frame: [UInt8]) -> UInt8 {
        let sum = frame[0..<15].reduce(0) { ($0 + Int($1)) & 0xFF }
        return UInt8((85 - sum - Int(vgnProtocolReportID)) & 0xFF)
    }

    public static func makeFrame(opcode: VGNOpcode, payload: [UInt8] = []) -> [UInt8] {
        precondition(payload.count <= 10)
        var frame = [UInt8](repeating: 0, count: vgnFrameLength)
        frame[0] = opcode.rawValue
        frame[4] = UInt8(payload.count)
        for (i, byte) in payload.enumerated() {
            frame[5 + i] = byte
        }
        frame[15] = checksum(frame)
        return frame
    }

    /// Mirrors `da.readFlashData` requests.
    public static func makeReadFlashFrame(address: UInt16, length: UInt8) -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: vgnFrameLength)
        frame[0] = VGNOpcode.readFlashData.rawValue
        frame[2] = UInt8(address >> 8)
        frame[3] = UInt8(address & 0xFF)
        frame[4] = length
        frame[15] = checksum(frame)
        return frame
    }

    /// `da.sendCommand` + response wait.
    public func request(_ opcode: VGNOpcode, payload: [UInt8] = [], timeout: TimeInterval = 1.0) throws -> VGNResponse {
        let frame = Self.makeFrame(opcode: opcode, payload: payload)
        let reply = try transport.transfer(frame, timeout: timeout) { bytes in
            bytes.count == vgnFrameLength && bytes[0] == opcode.rawValue
        }
        guard reply.count == vgnFrameLength, reply[0] == opcode.rawValue, reply[4] <= 10 else {
            throw VGNProtocolError.malformedReply
        }
        return VGNResponse(bytes: reply)
    }

    /// `da.getDeviceInfo`: 4 random bytes + 4 zero bytes are sent inside an
    /// EncryptionData query; the reply identifies CID / MID / link type.
    public func readFingerprint() throws -> (fingerprint: VGNFingerprint, response: VGNResponse) {
        var rng = SystemRandomNumberGenerator()
        let payload = (0..<4).map { _ in UInt8.random(in: 0...255, using: &rng) } + [0, 0, 0, 0]
        let response = try request(.encryptionData, payload: payload, timeout: 1.5)
        guard response.succeeded else { throw VGNProtocolError.statusError(opcode: response.opcode, status: response.status) }
        let bytes = response.bytes
        let fingerprint = VGNFingerprint(cid: bytes[9], mid: bytes[10], type: bytes[11])
        return (fingerprint, response)
    }

    // Retry only the affected read. A timeout must never replay a write.
    func readBlock(address: UInt16, length: UInt8, timeout: TimeInterval) throws -> [UInt8] {
        let frame = Self.makeReadFlashFrame(address: address, length: length)
        func fetch() throws -> [UInt8] {
            func matches(_ bytes: [UInt8]) -> Bool {
                bytes.count == vgnFrameLength && bytes[0] == frame[0] &&
                bytes[2] == frame[2] && bytes[3] == frame[3]
            }
            let reply = try transport.transfer(frame, timeout: timeout, match: matches)
            guard matches(reply) else { throw VGNProtocolError.malformedReply }
            return reply
        }
        do { return try fetch() }
        catch HIDProbeError.timeout where transport.productID == 0x1A05 {
            Thread.sleep(forTimeInterval: 0.025)
            return try fetch()
        }
    }

    /// Mirrors `da._readMouseFlash`: 10-byte chunks from EEPROM address 0..255.
    /// Returns (flash, failures). Failed blocks are left as 0xFF.
    public func readFlash(blockTimeout: TimeInterval = 0.8, stopOnError: Bool = false) -> (flash: [UInt8], failedAddresses: [Int]) {
        var flash = [UInt8](repeating: 0xFF, count: 4096)
        var failures: [Int] = []
        var address = 0
        while address < 256 && (!stopOnError || failures.isEmpty) {
            do {
                let reply = try readBlock(address: UInt16(address), length: 10, timeout: blockTimeout)
                guard reply[1] == 0 else {
                    failures.append(address)
                    address += 10
                    continue
                }
                let count = Int(reply[4])
                // The final response is either a full ten-byte read or the
                // exact six bytes remaining in this page, never a partial tail.
                guard count == 10 || count == 256 - address else {
                    failures.append(address)
                    address += 10
                    continue
                }
                for i in 0..<count where address + i < flash.count {
                    flash[address + i] = reply[5 + i]
                }
            } catch {
                failures.append(address)
            }
            address += 10
        }
        return (flash, failures)
    }
}
