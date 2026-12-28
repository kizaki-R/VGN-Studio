import Foundation

/// Writes verified against the web hub's `da.setMs*` methods. Every setter
/// writes, reads the record back, and throws if the read-back differs.
///
/// These are real device writes. The UI only calls them after explicit user
/// action and after storing a full EEPROM backup.
public extension VGNMouseSession {
    // MARK: Low-level EEPROM access

    @discardableResult
    func writeEEPROM(address: UInt16, data: [UInt8], timeout: TimeInterval = 0.8) throws -> VGNResponse {
        guard !data.isEmpty else { throw VGNDeviceError.emptyWrite }
        guard Int(address) + data.count <= 0x10000 else {
            throw VGNDeviceError.invalidValue("write exceeds 16-bit EEPROM address space")
        }

        var offset = 0
        var lastReply: VGNResponse?
        while offset < data.count {
            let count = min(10, data.count - offset)
            let pieceAddress = UInt32(address) + UInt32(offset)
            var frame = [UInt8](repeating: 0, count: vgnFrameLength)
            frame[0] = VGNOpcode.writeFlashData.rawValue
            frame[2] = UInt8((pieceAddress >> 8) & 0xFF)
            frame[3] = UInt8(pieceAddress & 0xFF)
            frame[4] = UInt8(count)
            for i in 0..<count { frame[5 + i] = data[offset + i] }
            frame[15] = Self.checksum(frame)

            let reply = try transport.transfer(frame, timeout: timeout) { bytes in
                bytes.count == vgnFrameLength && bytes[0] == VGNOpcode.writeFlashData.rawValue
            }
            guard reply.count == vgnFrameLength, reply[0] == frame[0] else {
                throw VGNProtocolError.malformedReply
            }
            guard reply[1] == 0 else {
                throw VGNProtocolError.statusError(opcode: reply[0], status: reply[1])
            }
            lastReply = VGNResponse(bytes: reply)
            offset += count
        }
        guard let lastReply else { throw VGNDeviceError.emptyWrite }
        return lastReply
    }

    /// Read an arbitrary EEPROM range (chunked into 10-byte ReadFlashData requests).
    func readEEPROM(address: UInt16, length: Int, timeout: TimeInterval = 0.8) throws -> [UInt8] {
        guard length > 0 else { throw VGNDeviceError.invalidValue("read length must be positive") }
        guard Int(address) + length <= 0x10000 else {
            throw VGNDeviceError.invalidValue("read exceeds 16-bit EEPROM address space")
        }
        var result: [UInt8] = []
        var offset = 0
        while offset < length {
            let count = min(10, length - offset)
            let pieceAddress = UInt32(address) + UInt32(offset)
            let reply = try readBlock(address: UInt16(pieceAddress), length: UInt8(count), timeout: timeout)
            guard reply[1] == 0 else {
                throw VGNProtocolError.statusError(opcode: reply[0], status: reply[1])
            }
            let received = Int(reply[4])
            guard received == count, reply.count >= 5 + count else {
                throw VGNProtocolError.shortFlashBlock(received)
            }
            result.append(contentsOf: reply[5..<(5 + count)])
            offset += count
        }
        return result
    }

    /// The hub calls `getDeviceOnline` before every setter. Do the same.
    func requireOnline(timeout: TimeInterval = 1.0) throws {
        let online = try isMouseOnline(timeout: timeout)
        guard online else { throw VGNDeviceError.mouseOffline }
    }

    // MARK: Verified single-byte fields

    /// Write the 2-byte `[value, 85 - value]` record and read both bytes back.
    private func verifiedByteWrite(address: UInt16, value: UInt8, label: String) throws {
        try requireOnline()
        let expected: [UInt8] = [value, UInt8((85 - Int(value)) & 0xFF)]
        try writeEEPROM(address: address, data: expected)
        let actual = try readEEPROM(address: address, length: 2)
        guard actual == expected else {
            throw VGNDeviceError.verificationFailed(field: label, expected: expected, actual: actual)
        }
    }

    private func verifiedRecordWrite(address: UInt16, record: [UInt8], label: String) throws {
        try requireOnline()
        try writeEEPROM(address: address, data: record)
        let actual = try readEEPROM(address: address, length: record.count)
        guard actual == record else {
            throw VGNDeviceError.verificationFailed(field: label, expected: record, actual: actual)
        }
    }

    // MARK: Settings

    func setReportRate(_ hz: Int, maxRate: Int = 8_000) throws {
        guard VGNCodec.reportRateChoices(maxRate: maxRate).contains(hz),
              let raw = VGNCodec.encodeReportRate(hz) else {
            throw VGNDeviceError.invalidValue("report rate \(hz) Hz is not supported (max \(maxRate) Hz)")
        }
        try verifiedByteWrite(address: VGNAddress.reportRate, value: raw, label: "report rate")
    }

    func setMaxDPIStages(_ count: Int) throws {
        guard (1...8).contains(count) else {
            throw VGNDeviceError.invalidValue("DPI stage count must be 1...8")
        }
        try verifiedByteWrite(address: VGNAddress.maxDPIStages, value: UInt8(count), label: "DPI stage count")
    }

    func setCurrentDPIIndex(_ index: Int) throws {
        guard (0..<8).contains(index) else {
            throw VGNDeviceError.invalidValue("DPI stage index must be 0...7")
        }
        try verifiedByteWrite(address: VGNAddress.currentDPIIndex, value: UInt8(index), label: "current DPI index")
    }

    /// `da.setDpiXYValue` (and `setMsDPIValue` when x == y).
    func setDPIRecord(stage: Int, x: Int, y: Int, sensorType: String, dpiMax: Int) throws {
        guard let address = VGNAddress.dpiRecord(stage) else {
            throw VGNDeviceError.invalidValue("DPI stage index must be 0...7")
        }
        guard let record = VGNCodec.encodeDPIRecord(x: x, y: y, sensorType: sensorType, dpiMax: dpiMax) else {
            throw VGNDeviceError.invalidValue("DPI \(x)/\(y) is not exactly representable for sensor \(sensorType) (max \(dpiMax))")
        }
        try verifiedRecordWrite(address: address, record: record, label: "DPI stage \(stage)")
    }

    func setDPIColor(stage: Int, rgb: UInt32) throws {
        guard let address = VGNAddress.dpiColor(stage) else {
            throw VGNDeviceError.invalidValue("DPI stage index must be 0...7")
        }
        let record = VGNCodec.encodeDPIColor(rgb)
        try verifiedRecordWrite(address: address, record: record, label: "DPI stage \(stage) colour")
    }

    func setLOD(_ raw: UInt8, sensorType: String) throws {
        let valid: [UInt8]
        switch sensorType {
        case "3311", "3395": valid = [1, 2]
        case "3950": valid = [1, 2, 3]
        default:
            throw VGNDeviceError.invalidValue("LOD writes for sensor \(sensorType) are not implemented")
        }
        guard valid.contains(raw) else {
            throw VGNDeviceError.invalidValue("LOD raw \(raw) is not one of \(valid)")
        }
        try verifiedByteWrite(address: VGNAddress.lod, value: raw, label: "LOD")
    }

    func setSleepTime(_ raw: UInt8) throws {
        let choices: [UInt8] = [1, 3, 6, 12, 30, 60, 90]
        guard choices.contains(raw) else {
            throw VGNDeviceError.invalidValue("sleep time raw \(raw) is not one of \(choices)")
        }
        try verifiedByteWrite(address: VGNAddress.sleepTime, value: raw, label: "sleep time")
    }

    func setMotionSync(_ enabled: Bool) throws {
        try verifiedByteWrite(address: VGNAddress.motionSync, value: enabled ? 1 : 0, label: "motion sync")
    }

    func setAngle(_ enabled: Bool) throws {
        try verifiedByteWrite(address: VGNAddress.angle, value: enabled ? 1 : 0, label: "angle")
    }

    func setRipple(_ enabled: Bool) throws {
        try verifiedByteWrite(address: VGNAddress.ripple, value: enabled ? 1 : 0, label: "ripple")
    }

    func setFPS20K(_ enabled: Bool) throws {
        try verifiedByteWrite(address: VGNAddress.fps20K, value: enabled ? 1 : 0, label: "FPS 20K")
    }

    /// `da.setSensorAngleTune`: range -30...30, stored as signed byte.
    func setAngleTune(_ value: Int) throws {
        guard (-30...30).contains(value) else {
            throw VGNDeviceError.invalidValue("angle tune must be -30...30")
        }
        let raw = UInt8(bitPattern: Int8(value))
        try verifiedByteWrite(address: VGNAddress.angleTune, value: raw, label: "angle tune")
    }

    func setAngleTuneState(_ enabled: Bool) throws {
        try verifiedByteWrite(address: VGNAddress.angleTuneState, value: enabled ? 1 : 0, label: "angle tune state")
    }

    // MARK: Whole-page backup restore

    /// `da.writeMouseFlash(flash)`: writes the full 256-byte user config page
    /// in 10-byte chunks, then reads all 256 bytes back.
    func restoreFlashPage(_ flash: [UInt8], expectedFingerprint: VGNFingerprint? = nil) throws {
        guard flash.count >= 256 else {
            throw VGNDeviceError.invalidValue("restore needs at least 256 flash bytes")
        }
        if transport.productID == 0x1A05, !MasterPage.valid(flash) {
            throw VGNDeviceError.invalidValue("Incomplete receiver configuration")
        }
        if let expectedFingerprint {
            let (current, _) = try readFingerprint()
            guard current.cid == expectedFingerprint.cid, current.mid == expectedFingerprint.mid else {
                throw VGNDeviceError.invalidValue("backup fingerprint CID/MID does not match this mouse")
            }
        }
        try requireOnline()
        let page = Array(flash[0..<256])
        try writeEEPROM(address: 0, data: page)
        let actual = try readEEPROM(address: 0, length: 256)
        guard actual == page else {
            let firstDiff = zip(actual, page).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset
            throw VGNDeviceError.verificationFailed(
                field: "EEPROM page 0x0000–0x00FF" + (firstDiff.map { String(format: " (first diff at 0x%04X)", $0) } ?? ""),
                expected: page,
                actual: actual
            )
        }
    }
}
