import Foundation
import Testing
@testable import VGNKit

@Suite struct VGNCodecTests {
    private func loadFixture() throws -> [UInt8] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/dragonfly3-master-synthetic-0x100.hex")
        let text = try String(contentsOf: url, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var bytes: [UInt8] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            guard let byte = UInt8(text[index..<next], radix: 16) else {
                Issue.record("bad fixture hex at \(index)")
                break
            }
            bytes.append(byte)
            index = next
        }
        #expect(bytes.count == 256)
        return bytes
    }

    @Test func dpiRecordEncoderMatchesSyntheticRecords() throws {
        let flash = try loadFixture()
        let cases: [(stage: Int, dpi: Int)] = [
            (0, 1200), (1, 2000), (2, 3600), (3, 4800),
            (4, 6000), (5, 8000), (6, 36000), (7, 36000),
        ]
        for c in cases {
            let addr = Int(VGNAddress.dpiValuesBase) + 4 * c.stage
            let expected = Array(flash[addr..<(addr + 4)])
            let encoded = try #require(
                VGNCodec.encodeDPIRecord(x: c.dpi, y: c.dpi, sensorType: "3395", dpiMax: 36_000),
                "should encode \(c.dpi)"
            )
            #expect(encoded == expected, "stage \(c.stage) (\(c.dpi)) must match synthetic raw record")
            #expect(VGNCodec.recordChecksumValid(expected))
            #expect(VGNCodec.decodeDPIRecord(expected, sensorType: "3395")?.x == c.dpi)
        }
    }

    @Test func dpiRecordRangeRules() {
        #expect(VGNCodec.encodeDPIRecord(x: 49, y: 49, sensorType: "3395", dpiMax: 36_000) == nil)
        #expect(VGNCodec.encodeDPIRecord(x: 36_050, y: 36_050, sensorType: "3395", dpiMax: 36_000) == nil)
        #expect(VGNCodec.encodeDPIRecord(x: 1201, y: 1201, sensorType: "3395", dpiMax: 36_000) == nil)
        // Above 26,000 the 3395 branch halves first, so values step by 100.
        #expect(VGNCodec.encodeDPIRecord(x: 26_100, y: 26_100, sensorType: "3395", dpiMax: 36_000) != nil)
        #expect(VGNCodec.encodeDPIRecord(x: 36_000, y: 36_000, sensorType: "3395", dpiMax: 36_000) != nil)
        #expect(VGNCodec.encodeDPIRecord(x: 26_150, y: 26_150, sensorType: "3395", dpiMax: 36_000) == nil)
        #expect(VGNCodec.encodeDPIRecord(x: 26_150, y: 26_150, sensorType: "3950", dpiMax: 36_000) != nil)
        // Separate X/Y is supported by the 4-byte record.
        let xy = VGNCodec.encodeDPIRecord(x: 1200, y: 1600, sensorType: "3395", dpiMax: 36_000)
        #expect(xy != nil)
        #expect(VGNCodec.decodeDPIRecord(xy!, sensorType: "3395")?.x == 1200)
        #expect(VGNCodec.decodeDPIRecord(xy!, sensorType: "3395")?.y == 1600)
        #expect(VGNCodec.encodeDPIRecord(x: 800, y: 800, sensorType: "3955", dpiMax: 50_000) == nil)
    }

    @Test func validDPIList() {
        let values = VGNCodec.validDPIs(sensorType: "3395", dpiMax: 36_000)
        #expect(values.contains(1200))
        #expect(values.contains(26_050))
        #expect(values.contains(26_100))
        #expect(values.contains(36_000))
        #expect(!values.contains(1201))
        #expect(!values.contains(26_150))
        #expect(values == values.sorted())
        #expect(values.last == 36_000)
        #expect(values.allSatisfy { VGNCodec.encodeDPIRecord(x: $0, y: $0, sensorType: "3395", dpiMax: 36_000) != nil })
    }

    @Test func reportRateEncoding() {
        let expected: [(hz: Int, raw: UInt8)] = [
            (125, 8), (250, 4), (500, 2), (1000, 1),
            (2000, 16), (4000, 32), (8000, 64),
        ]
        for (hz, raw) in expected {
            #expect(VGNCodec.encodeReportRate(hz) == raw, "encode \(hz)")
            #expect(VGNCodec.decodeReportRate(raw) == hz, "decode \(raw)")
        }
        #expect(VGNCodec.encodeReportRate(3000) == nil)
        #expect(VGNCodec.reportRateChoices(maxRate: 4000) == [125, 250, 500, 1000, 2000, 4000])
        #expect(VGNCodec.reportRateChoices(maxRate: 8000) == [125, 250, 500, 1000, 2000, 4000, 8000])
    }

    @Test func syntheticFlashDecodesToExpectedValues() throws {
        let flash = try loadFixture()
        let fp = VGNFingerprint(cid: 118, mid: 43, type: 5)
        #expect(fp.hubModelName == "Dragonfly 3 Master")
        #expect(fp.hubDPIMax == 36_000)
        #expect(fp.maxReportRate == 8_000)
        #expect(!fp.isWired)

        let config = DragonflyConfig(flash: flash, fingerprint: fp)
        #expect(config.reportRateRaw == 1)
        #expect(config.reportRateHz == 1000)
        #expect(config.maxDPIStages == 6)
        #expect(config.currentDPIIndex == 4)
        #expect(config.lodRaw == 1)
        #expect(config.dpis.map { $0.x } == [1200, 2000, 3600, 4800, 6000, 8000, 36000, 36000])
        #expect(config.dpis.map { $0.y } == [1200, 2000, 3600, 4800, 6000, 8000, 36000, 36000])
        #expect(config.dpis.map { $0.color } == [0xFF0000, 0x0000FF, 0x00FF00, 0xFFFF00, 0x00FFFF, 0xFF00FF, 0xFF00FF, 0xFF00FF])
        for slot in config.dpis {
            #expect(VGNCodec.recordChecksumValid(slot.raw))
        }
        #expect(config.dpiEffectMode == 2)
        #expect(!config.dpiEffectOn)
        #expect(config.dpiEffectBrightnessRaw == 128)
        #expect(config.dpiEffectBrightnessIndex == 5)
        #expect(config.dpiEffectSpeed == 3)
        #expect(config.lightMode == 1)
        #expect(config.lightColor == 0xFF00FF)
        #expect(config.lightSpeed == 8)
        #expect(config.lightBrightness == 8)
        #expect(!config.lightOn)
        #expect(config.sleepTimeRaw == 6)
        #expect(config.debounceTimeRaw == 8)
        #expect(config.wheelDebounceTime == nil)
        #expect(config.motionSync)
        #expect(!config.angle)
        #expect(!config.ripple)
        #expect(config.performanceRaw == 6)
        #expect(config.performanceState == 0)
        #expect(config.sensorMode == 0)
        #expect(config.angleTune == 0)
        #expect(config.angleTuneState == 1)
        #expect(config.fps20k == 0)
        #expect(config.keys.count == 6)
        #expect(config.keys.map { $0.type } == [1, 1, 1, 2, 1, 2])
        #expect(config.keys.map { $0.value } == [0x0100, 0x0200, 0x0400, 0x0100, 0x1000, 0x0100])
    }

    @Test func colourEncodingMatchesSyntheticRecords() throws {
        let flash = try loadFixture()
        let colors: [UInt32] = [0xFF0000, 0x0000FF, 0x00FF00, 0xFFFF00, 0x00FFFF, 0xFF00FF, 0xFF00FF, 0xFF00FF]
        for (stage, color) in colors.enumerated() {
            let addr = Int(VGNAddress.dpiColorsBase) + 4 * stage
            let expected = Array(flash[addr..<(addr + 4)])
            let encoded = VGNCodec.encodeDPIColor(color)
            #expect(encoded == expected, "colour stage \(stage)")
            #expect(VGNCodec.recordChecksumValid(encoded))
        }
    }

    @Test func frameChecksums() {
        // Known frame fragments from da.sendCommand*: sum bytes 0..14, then 85-sum-reportId.
        let online = VGNMouseSession.makeFrame(opcode: .deviceOnline)
        #expect(online.count == 16)
        #expect(online[0] == 3)
        #expect(online[15] == VGNMouseSession.checksum(online))
        #expect(online[15] == UInt8((85 - 3 - 8) & 0xFF))

        let read = VGNMouseSession.makeReadFlashFrame(address: 250, length: 6)
        #expect(Array(read[0...4]) == [8, 0, 0, 250, 6])
        #expect(read[15] == VGNMouseSession.checksum(read))
    }
}
