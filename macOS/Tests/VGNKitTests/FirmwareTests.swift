import Foundation
import Testing
@testable import VGNKit

/// Offline tests for the `.bin` container parser and packet construction
/// ported from VGN HUB's `Ho`/`Wo`/`qo` code. No hardware is touched.
@Suite struct FirmwareTests {
    /// Build a synthetic single-chip image exercising every header field the
    /// real updater checks (magic checksum 0x55555555 − sum, boot/normal IDs,
    /// embedded enterBoot / prepareBoot / write templates, payload).
    private func makeImage(
        normalVID: UInt16 = 0x391D, normalPID: UInt16 = 0x1A05,
        bootVID: UInt16 = 0x391D, bootPID: UInt16 = 0x1A06,
        firmwareLength: Int = 64,
        slaveAddress: UInt32 = 0,
        corruptCRC: Bool = false
    ) -> [UInt8] {
        let headerLen = 1024
        var bytes = [UInt8](repeating: 0, count: 8192 + firmwareLength)
        put32(&bytes, 4, UInt32(headerLen))
        put32(&bytes, 8, UInt32(firmwareLength))
        put32(&bytes, 12, slaveAddress)

        func putString(_ s: String, at offset: Int) {
            let u = Array(s.utf16).flatMap { [UInt8($0 & 0xff), UInt8($0 >> 8)] }
            for i in 0..<min(64, u.count) { bytes[offset + i] = u[i] }
        }
        putString(String(format: "vgn_%04x vid_%04x pid_%04x ok", 0, bootVID, bootPID), at: 151)
        putString(String(format: "vid_%04x pid_%04x mouse", normalVID, normalPID), at: 279)

        // enterBoot command: len=4, isFeature=1, reportID=6, payload [0xAA,0x55,0x01]
        bytes[407] = 4; bytes[408] = 1
        bytes[409] = 6; bytes[410] = 0xAA; bytes[411] = 0x55; bytes[412] = 0x01
        // prepareBoot: len=3, isFeature=0, reportID=6, payload [0xBB,0x02]
        bytes[471] = 3; bytes[472] = 0
        bytes[473] = 6; bytes[474] = 0xBB; bytes[475] = 0x02
        // write template: totalLen=49, feature=1, cmdByte=0xA1 (report id = cmdByte)
        // base address = 0x00001000 big-endian at offsets 7..10
        bytes[535] = 49; bytes[536] = 1; bytes[537] = 0xA1
        bytes[535 + 7] = 0x00; bytes[535 + 8] = 0x00; bytes[535 + 9] = 0x10; bytes[535 + 10] = 0x00

        var sum: UInt64 = 0
        for i in 8..<headerLen { sum += UInt64(bytes[i]) }
        let crc = UInt32(truncatingIfNeeded: Int64(0x55555555) - Int64(sum))
        put32(&bytes, 0, corruptCRC ? crc ^ 0x1 : crc)

        for i in 0..<firmwareLength { bytes[8192 + i] = UInt8((i * 7 + 3) & 0xff) }
        return bytes
    }

    private func put32(_ bytes: inout [UInt8], _ offset: Int, _ v: UInt32) {
        bytes[offset] = UInt8(v & 0xff)
        bytes[offset + 1] = UInt8((v >> 8) & 0xff)
        bytes[offset + 2] = UInt8((v >> 16) & 0xff)
        bytes[offset + 3] = UInt8((v >> 24) & 0xff)
    }

    @Test func parsesValidHeaderAndDeviceIDs() throws {
        let img = makeImage()
        let pkg = try FirmwarePackage(data: img)
        #expect(pkg.master.firmwareLength == 64)
        #expect(pkg.master.slaveAddress == 0)
        #expect(pkg.slave == nil)
        #expect(pkg.master.bootDevice == FirmwareDeviceID(vendorID: 0x391D, productID: 0x1A06))
        #expect(pkg.master.normalDevice == FirmwareDeviceID(vendorID: 0x391D, productID: 0x1A05))
        #expect(pkg.matchMode(forVendorID: 0x391D, productID: 0x1A05) == "normal")
        #expect(pkg.matchMode(forVendorID: 0x391D, productID: 0x1A06) == "boot")
        #expect(pkg.matchMode(forVendorID: 0x1234, productID: 0x5678) == nil)
    }

    @Test func rejectsBadCRCAndShortFiles() {
        let bad = makeImage(corruptCRC: true)
        do {
            _ = try FirmwarePackage(data: bad)
            Issue.record("corrupted CRC should be rejected")
        } catch {
            #expect(error is FirmwareError)
        }
        do {
            _ = try FirmwarePackage(data: [0x01, 0x02, 0x03])
            Issue.record("short file should be rejected")
        } catch {
            #expect(error is FirmwareError)
        }
    }

    @Test func parsesDualChipSlaveImage() throws {
        // Build a file with slave at offset 0x2000.
        let slaveLen = 32
        var data = makeImage(firmwareLength: 64, slaveAddress: 0x3000)
        // Extend & write valid slave header at 0x2000.
        let slaveHeader = makeImage(normalVID: 0x391D, normalPID: 0x1A07, bootVID: 0x391D, bootPID: 0x1A08, firmwareLength: slaveLen)
        data += [UInt8](repeating: 0, count: 0x3000 - data.count)
        data += slaveHeader
        let pkg = try FirmwarePackage(data: data)
        let slave = try #require(pkg.slave)
        #expect(slave.fileStart == 0x3000)
        #expect(slave.firmwareLength == slaveLen)
        #expect(slave.normalDevice.productID == 0x1A07)
        #expect(pkg.matchMode(forVendorID: 0x391D, productID: 0x1A07) == nil) // master metadata governs entry match
    }

    @Test func extractsCommandBlocksAndWritesFlashPackets() throws {
        let img = makeImage()
        let pkg = try FirmwarePackage(data: img)
        let info = pkg.master

        let enter = info.commandBlock(.enterBoot, in: pkg.data)
        #expect(enter.isFeature)
        #expect(enter.reportID == 6)
        #expect(enter.payload == [0xAA, 0x55, 0x01])
        #expect(enter.fullReport == [6, 0xAA, 0x55, 0x01])

        let prep = info.commandBlock(.prepareBoot, in: pkg.data)
        #expect(!prep.isFeature)
        #expect(prep.reportID == 6)
        #expect(prep.payload == [0xBB, 0x02])

        let tpl = info.writePacketTemplate(in: pkg.data)
        #expect(tpl.totalLen == 49)
        #expect(tpl.isFeature)
        #expect(tpl.baseAddress == 0x1000)
        #expect(tpl.reportID == 0xA1)

        let payload = Array(pkg.data[8192..<(8192 + 32)])
        let normal = info.buildFlashPacket(template: tpl, address: 0x1000, payloadBytes: payload, isLast: false)
        #expect(normal.frame49[0] == 0xA1)
        #expect(normal.frame49[1] == 177)          // 0xB1
        #expect(normal.frame49[2] == 192)          // 0xC0 non-final chunk
        #expect(normal.frame49[3] == 32)
        #expect(Array(normal.frame49[5...8]) == [0x00, 0x00, 0x10, 0x00]) // big-endian address
        #expect(Array(normal.frame49[9..<17]) == [UInt8](repeating: 0, count: 8))
        #expect(Array(normal.frame49[17..<49]) == payload)

        let lastPayload = Array(pkg.data[(8192 + 32)..<(8192 + 64)])
        let last = info.buildFlashPacket(template: tpl, address: 0x1020, payloadBytes: lastPayload, isLast: true)
        #expect(last.frame49[2] == 193)            // 0xC1 final chunk
        #expect(Array(last.frame49[5...8]) == [0x00, 0x00, 0x10, 0x20])
        // Trailing bytes beyond payload remain 0xFF padding as in qo's template.
        let partialPayload = Array(pkg.data[(8192 + 32)..<(8192 + 40)])
        let partial = info.buildFlashPacket(template: tpl, address: 0x1020, payloadBytes: partialPayload, isLast: true)
        #expect(partial.frame49[3] == 8)
        #expect(partial.frame49[25..<49].allSatisfy { $0 == 0xFF })
    }
}
