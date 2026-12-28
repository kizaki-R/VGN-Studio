import Foundation
import Testing
@testable import VGNKit

/// Protocol-level virtual mouse. It speaks the same 16-byte framing as the real
/// device while keeping the EEPROM in memory, so every write frame and every
/// read-back can be tested without hardware.
final class VirtualVGNDevice: VGNTransport {
    enum VirtualDeviceError: Error {
        case cancelledByMatcher(UInt8)
        case invalidFrame
        case checksumMismatch
    }

    let productID: Int
    let productString: String
    var online = true
    var ignoreWrites = false
    var flash: [UInt8]
    private(set) var recordedFrames: [[UInt8]] = []

    init(flash: [UInt8], productID: Int = 6661, productString: String = "Dragonfly 3 Master+") {
        self.flash = flash
        self.productID = productID
        self.productString = productString
        if self.flash.count < 4096 { self.flash += [UInt8](repeating: 0, count: 4096 - self.flash.count) }
    }

    func frames(opcode: UInt8) -> [[UInt8]] {
        recordedFrames.filter { $0[0] == opcode }
    }

    func transfer(_ frame: [UInt8], timeout: TimeInterval, match: (([UInt8]) -> Bool)) throws -> [UInt8] {
        recordedFrames.append(frame)
        guard frame.count == 16 else { throw VirtualDeviceError.invalidFrame }
        guard frame[15] == VGNMouseSession.checksum(frame) else { throw VirtualDeviceError.checksumMismatch }

        let reply: [UInt8]
        switch frame[0] {
        case VGNOpcode.encryptionData.rawValue:
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 1
            r[4] = 8
            for i in 0..<4 { r[5 + i] = frame[5 + i] }
            r[9] = 118
            r[10] = 43
            r[11] = productID == 0x1005 ? 3 : 5
            reply = r
        case VGNOpcode.deviceOnline.rawValue:
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 3
            r[4] = 1
            r[5] = online ? 1 : 0
            r[6] = 0xFD; r[7] = 0xFD; r[8] = 0xBB
            reply = r
        case VGNOpcode.getDongleVersion.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 29; r[4] = 2; r[5] = 3; r[6] = 0
            reply = r
        case VGNOpcode.batteryLevel.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 4; r[4] = 2; r[5] = 75; r[6] = 0; r[7] = 0x0F; r[8] = 0xB6
            reply = r
        case VGNOpcode.getCurrentConfig.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 14; r[4] = 1; r[5] = 0
            reply = r
        case VGNOpcode.readVersionID.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 18; r[4] = 2; r[5] = 3; r[6] = 0x04
            reply = r
        case VGNOpcode.getLongRangeMode.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 23; r[4] = 10; r[5] = 0
            reply = r
        case VGNOpcode.getDongleRGBBarMode.rawValue:
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 25; r[1] = 1
            reply = r
        case VGNOpcode.readFlashData.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            let address = Int(frame[2]) << 8 | Int(frame[3])
            let count = Int(frame[4])
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 8
            r[2] = frame[2]; r[3] = frame[3]; r[4] = frame[4]
            for i in 0..<count where address + i < flash.count { r[5 + i] = flash[address + i] }
            reply = r
        case VGNOpcode.writeFlashData.rawValue:
            guard online else { throw HIDProbeError.timeout(command: frame[0], seconds: 0) }
            let address = Int(frame[2]) << 8 | Int(frame[3])
            let count = Int(frame[4])
            if !ignoreWrites {
                for i in 0..<count where address + i < flash.count { flash[address + i] = frame[5 + i] }
            }
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = 7; r[2] = frame[2]; r[3] = frame[3]; r[4] = frame[4]
            reply = r
        default:
            var r = [UInt8](repeating: 0, count: 16)
            r[0] = frame[0]; r[1] = 1
            reply = r
        }

        guard match(reply) else { throw VirtualDeviceError.cancelledByMatcher(frame[0]) }
        return reply
    }
}

private func loadSyntheticFlashForWriteTests() throws -> [UInt8] {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("fixtures/dragonfly3-master-synthetic-0x100.hex")
    let text = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    var bytes: [UInt8] = []
    var index = text.startIndex
    while index < text.endIndex {
        let next = text.index(index, offsetBy: 2)
        bytes.append(try #require(UInt8(text[index..<next], radix: 16)))
        index = next
    }
    #expect(bytes.count == 256)
    return bytes
}

@Suite struct VirtualDeviceWriteTests {
    @Test func readDeviceOnVirtualDevice() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        let session = VGNMouseSession(transport: device)
        let reading = try session.readDevice()
        #expect(reading.fingerprint.cid == 118)
        #expect(reading.fingerprint.mid == 43)
        #expect(reading.fingerprint.type == 5)
        #expect(reading.sensorType == "3395")
        #expect(reading.dpiMax == 36_000)
        #expect(reading.supportsVerifiedWrites)
        #expect(reading.reportRateChoices.last == 8_000)
        #expect(reading.batteryPercent == 75)
        #expect(reading.batteryMillivolts == 4022)
        #expect(reading.online)
    }

    @Test func lightweightPollingUpdatesDPIRateAndBatteryWithoutFullRead() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        let session = VGNMouseSession(transport: device)
        let before = try session.readDevice()
        #expect(device.frames(opcode: 8).count == 26)

        // Simulate the physical DPI button switching to stage index 1, and a
        // polling-rate change to 4000 Hz (raw 32).
        device.flash[4] = 1
        device.flash[5] = 84
        device.flash[0] = 32
        device.flash[1] = 53
        let framesBefore = device.frames(opcode: 8).count

        let polled = try session.pollLightState(basedOn: before)
        #expect(polled.config.currentDPIIndex == 1)
        #expect(polled.config.reportRateHz == 4000)
        #expect(polled.batteryPercent == 75)
        // Non-polled fields (e.g. stage 0 DPI, motion sync) must survive intact.
        #expect(polled.config.dpis[0].x == 1200)
        #expect(polled.config.motionSync == true)
        #expect(device.frames(opcode: 8).count - framesBefore == 2, "12 bytes = two small ReadFlashData requests, not 26")
    }

    @Test func allVerifiedSettersChangeOnlyTheirRecords() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        let session = VGNMouseSession(transport: device)

        try session.setReportRate(2000, maxRate: 8000)
        #expect(device.flash[0] == 16)
        #expect(device.flash[1] == 85 - 16)
        let writeFrame = try #require(device.frames(opcode: 7).first)
        #expect(Array(writeFrame[0..<7]) == [7, 0, 0, 0, 2, 16, 69])
        #expect(VGNMouseSession.checksum(writeFrame) == writeFrame[15])

        try session.setMaxDPIStages(5)
        #expect(device.flash[2] == 5 && device.flash[3] == 80)
        try session.setCurrentDPIIndex(2)
        #expect(device.flash[4] == 2 && device.flash[5] == 83)
        try session.setLOD(2, sensorType: "3395")
        #expect(device.flash[10] == 2 && device.flash[11] == 83)
        try session.setSleepTime(12)
        #expect(device.flash[173] == 12 && device.flash[174] == 73)
        try session.setMotionSync(false)
        #expect(device.flash[171] == 0 && device.flash[172] == 85)
        try session.setAngle(true)
        #expect(device.flash[175] == 1 && device.flash[176] == 84)
        try session.setRipple(true)
        #expect(device.flash[177] == 1 && device.flash[178] == 84)
        try session.setFPS20K(true)
        #expect(device.flash[225] == 1 && device.flash[226] == 84)
        try session.setAngleTune(-5)
        #expect(device.flash[189] == 251 && device.flash[190] == 90)
        try session.setAngleTuneState(false)
        #expect(device.flash[191] == 0 && device.flash[192] == 85)

        let value = 16_000
        let record = try #require(VGNCodec.encodeDPIRecord(x: value, y: value, sensorType: "3395", dpiMax: 36_000))
        try session.setDPIRecord(stage: 7, x: value, y: value, sensorType: "3395", dpiMax: 36_000)
        #expect(Array(device.flash[(12 + 4 * 7)..<(12 + 4 * 7 + 4)]) == record)
        let colorRecord = VGNCodec.encodeDPIColor(0x00A8FF)
        try session.setDPIColor(stage: 7, rgb: 0x00A8FF)
        #expect(Array(device.flash[(44 + 4 * 7)..<(44 + 4 * 7 + 4)]) == colorRecord)

        let reading = try session.readDevice()
        #expect(reading.config.reportRateHz == 2000)
        #expect(reading.config.maxDPIStages == 5)
        #expect(reading.config.currentDPIIndex == 2)
        #expect(reading.config.lodRaw == 2)
        #expect(reading.config.sleepTimeRaw == 12)
        #expect(reading.config.motionSync == false)
        #expect(reading.config.angle == true)
        #expect(reading.config.ripple == true)
        #expect(reading.config.fps20k == 1)
        #expect(reading.config.angleTune == -5)
        #expect(reading.config.angleTuneState == 0)
        #expect(reading.config.dpis[7].x == value)
        #expect(reading.config.dpis[7].color == 0x00A8FF)
    }

    @Test func ignoredWriteIsCaughtByReadbackVerification() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        device.ignoreWrites = true
        let session = VGNMouseSession(transport: device)

        // The original motion sync byte is 1; the device acknowledges the write
        // but silently keeps the old record, so the read-back must fail.
        #expect(throws: VGNDeviceError.self) {
            try session.setMotionSync(false)
        }
        #expect(device.flash[171] == 1)
    }

    @Test func offlineDeviceThrowsMouseOfflineBeforeAnyEepromRead() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        device.online = false
        let session = VGNMouseSession(transport: device)

        #expect(throws: VGNDeviceError.self) {
            _ = try session.readDevice()
        }
        #expect(device.frames(opcode: 8).isEmpty, "must not send ReadFlashData when mouse is offline")
        #expect((try? session.setMotionSync(false)) == nil)
    }

    @Test func backupRoundTripAndFullPageRestore() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        let session = VGNMouseSession(transport: device)
        let before = try session.readDevice()

        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("vgn-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let url = try VGNBackupStore.save(before, directory: temp, date: Date(timeIntervalSince1970: 1_767_000_000))
        let backup = try VGNBackupStore.load(from: url)
        #expect(backup.cid == 118 && backup.mid == 43 && backup.linkType == 5)
        #expect(backup.flashBytes == Array(original[0..<256]))
        #expect(try VGNBackupStore.list(directory: temp).map(\.lastPathComponent) == [url.lastPathComponent])

        // Make a handful of edits, then restore the whole 256-byte page.
        try session.setReportRate(4000)
        try session.setMotionSync(false)
        try session.setDPIColor(stage: 0, rgb: 0x123456)
        #expect(device.flash[0] != original[0])
        #expect(device.flash[44] != original[44])

        try session.restoreFlashPage(try #require(backup.flashBytes), expectedFingerprint: before.fingerprint)
        #expect(Array(device.flash[0..<256]) == Array(original[0..<256]))

        let after = try session.readDevice()
        #expect(after.config.reportRateHz == 1000)
        #expect(after.config.motionSync == true)
        #expect(after.config.dpis[0].color == 0xFF0000)
    }

    @Test func rejectsUnrepresentableValuesBeforeTouchingDevice() throws {
        let original = try loadSyntheticFlashForWriteTests()
        let device = VirtualVGNDevice(flash: original)
        let session = VGNMouseSession(transport: device)

        #expect(throws: VGNDeviceError.self) { try session.setReportRate(3000) }
        #expect(throws: VGNDeviceError.self) { try session.setDPIRecord(stage: 0, x: 1201, y: 1201, sensorType: "3395", dpiMax: 36_000) }
        #expect(throws: VGNDeviceError.self) { try session.setDPIRecord(stage: 0, x: 36_050, y: 36_050, sensorType: "3395", dpiMax: 36_000) }
        #expect(throws: VGNDeviceError.self) { try session.setLOD(3, sensorType: "3395") }
        #expect(throws: VGNDeviceError.self) { try session.setAngleTune(31) }
        #expect(device.frames(opcode: 7).isEmpty, "invalid input must not send any write frames")
    }
}
