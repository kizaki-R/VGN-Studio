import Foundation

/// Pure encoders/decoders for values stored in VGN's configuration EEPROM.
///
/// The encoding follows the `da` class in hub.vgnlab.com. Only sensor families
/// whose DPI values use VGN's simple 50-step encoding are supported for
/// writing here (Dragonfly 3 Master is in that group). The 3311 lookup table
/// and the PAW3955 six-byte record format would need separate work.
public enum VGNCodec {
    public static let reportRateChoices = [125, 250, 500, 1_000, 2_000, 4_000, 8_000]

    // MARK: Checksums

    /// CRC used for EEPROM records: sum the body bytes (8-bit), then 85 - sum.
    public static func recordChecksum<C: Collection>(_ body: C) -> UInt8 where C.Element == UInt8 {
        let sum = body.reduce(0) { ($0 + Int($1)) & 0xFF }
        return UInt8((85 - sum) & 0xFF)
    }

    public static func recordChecksumValid(_ record: [UInt8]) -> Bool {
        guard let last = record.last else { return false }
        return recordChecksum(record.dropLast()) == last
    }

    // MARK: Report rate

    /// Mirrors `da.setMsReportRate`: Hz <= 1000 is stored as `1000/Hz`;
    /// faster rates are stored as `(Hz/2000)*16`.
    public static func encodeReportRate(_ hz: Int) -> UInt8? {
        guard reportRateChoices.contains(hz) else { return nil }
        let raw = hz <= 1_000 ? 1_000 / hz : (hz / 2_000) * 16
        guard raw >= 0, raw <= 255 else { return nil }
        return UInt8(raw)
    }

    public static func decodeReportRate(_ raw: UInt8) -> Int? {
        guard raw != 0 else { return nil }
        if raw >= 16 { return Int(raw) / 16 * 2_000 }
        return 1_000 / Int(raw)
    }

    /// Valid rates after the hub's `maxReportRate` clamp (type 5 = 8000, etc.).
    public static func reportRateChoices(maxRate: Int) -> [Int] {
        reportRateChoices.filter { $0 <= maxRate }
    }

    // MARK: DPI

    private struct AxisEncoding {
        let value: Int
        let dpiEx: Int
    }

    private struct Range {
        let min: Int
        let max: Int
        let step: Int
        let dpiEx: Int
    }

    /// Ranges as laid out in the hub's `ca` table. `dpiMax` is the per-model
    /// clamp from `readHidBuffer` (36000 for MID 43).
    private static func ranges(sensorType: String) -> [Range]? {
        switch sensorType {
        case "3395":
            // The hub evaluates `eepromValueToDpi` with the DPIEx flag from
            // this second range (bit 0 = x2), and always divides by range[0].step.
            return [
                Range(min: 50, max: 26_000, step: 50, dpiEx: 0),
                Range(min: 26_100, max: 52_000, step: 100, dpiEx: 17),
            ]
        case "3950":
            return [Range(min: 50, max: 30_000, step: 50, dpiEx: 0)]
        case "3950u":
            return [Range(min: 50, max: 42_000, step: 50, dpiEx: 0)]
        default:
            return nil
        }
    }

    /// Mirrors `da.dpiToEepromValue` for the non-lookup sensors.
    private static func encodeAxis(_ value: Int, sensorType: String, dpiMax: Int) -> AxisEncoding? {
        guard let ranges = ranges(sensorType: sensorType),
              value >= 50, value <= dpiMax else { return nil }
        // `da.dpiToEepromValue` picks the last range whose minimum is <= value.
        var index = 0
        for i in stride(from: ranges.count - 1, through: 0, by: -1) where value >= ranges[i].min {
            index = i
            break
        }
        let dpiEx = ranges[index].dpiEx
        // From the hub: 3==index ? 4 : (index==1 || index==2) ? 2 : 1
        let divisor = index == 3 ? 4 : ((index == 1 || index == 2) ? 2 : 1)
        guard value % divisor == 0 else { return nil }
        let divided = value / divisor
        guard divided % ranges[0].step == 0 else { return nil }
        let encoded = divided / ranges[0].step - 1
        guard encoded >= 0, encoded <= 1023, dpiEx >= 0, dpiEx <= 255 else { return nil }
        return AxisEncoding(value: encoded, dpiEx: dpiEx)
    }

    /// Decode one axis the way the web hub's `eepromValueToDpi` does for its
    /// simple (non-lookup) sensor branches.
    private static func decodeAxis(_ encoded: Int, dpiEx: Int) -> Int {
        var value = (encoded + 1) * 50
        if dpiEx & 1 != 0 { value *= 2 }
        if dpiEx & 2 != 0 { value *= 2 }
        return value
    }

    /// Encode a 4-byte DPI record `[x, y, flags, crc]`. Returns nil when the
    /// value is not exactly representable for the given sensor.
    public static func encodeDPIRecord(x: Int, y: Int, sensorType: String, dpiMax: Int) -> [UInt8]? {
        guard let ex = encodeAxis(x, sensorType: sensorType, dpiMax: dpiMax),
              let ey = encodeAxis(y, sensorType: sensorType, dpiMax: dpiMax) else { return nil }
        let lowX = UInt8(ex.value & 0xFF)
        let lowY = UInt8(ey.value & 0xFF)
        let flags = UInt8((((ex.value >> 8) & 0x03) << 2)
            | (((ey.value >> 8) & 0x03) << 6)
            | (ex.dpiEx & 0x03)
            | ((ey.dpiEx & 0x03) << 4))
        var record = [lowX, lowY, flags, 0]
        record[3] = recordChecksum(record[0..<3])
        guard decodeDPIRecord(record, sensorType: sensorType)?.x == x,
              decodeDPIRecord(record, sensorType: sensorType)?.y == y else { return nil }
        return record
    }

    public static func decodeDPIRecord(_ record: [UInt8], sensorType: String) -> (x: Int, y: Int)? {
        guard record.count == 4, recordChecksumValid(record) else { return nil }
        let flags = record[2]
        let xEncoded = Int(record[0]) | (Int((flags & 0x0C) >> 2) << 8)
        let yEncoded = Int(record[1]) | (Int((flags & 0xC0) >> 6) << 8)
        let xFlags = flags & 0x03
        let yFlags = (flags & 0x30) >> 4
        // The x/y nibble in `flags` here carries the same 2-bit multiplier
        // meaning as the low bits of dpiEx in the simple encoding.
        func decode(_ encoded: Int, _ nibble: UInt8) -> Int {
            var v = (encoded + 1) * 50
            if nibble & 1 != 0 { v *= 2 }
            if nibble & 2 != 0 { v *= 2 }
            return v
        }
        return (decode(xEncoded, xFlags), decode(yEncoded, yFlags))
    }

    /// All exact DPI values the given sensor can store. The hub's UI only lets
    /// users pick representable values, so the editor uses this list too.
    public static func validDPIs(sensorType: String, dpiMax: Int) -> [Int] {
        var result: [Int] = []
        var value = 50
        while value <= dpiMax {
            if let record = encodeDPIRecord(x: value, y: value, sensorType: sensorType, dpiMax: dpiMax),
               decodeDPIRecord(record, sensorType: sensorType)?.x == value {
                result.append(value)
            }
            value += 50
        }
        return result
    }

    /// 4-byte colour record `[r, g, b, crc]`.
    public static func encodeDPIColor(_ rgb: UInt32) -> [UInt8] {
        var record = [
            UInt8((rgb >> 16) & 0xFF),
            UInt8((rgb >> 8) & 0xFF),
            UInt8(rgb & 0xFF),
            0,
        ]
        record[3] = recordChecksum(record[0..<3])
        return record
    }

    public static func rgbFromHex(_ text: String) -> UInt32? {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard trimmed.count == 6, let value = UInt32(trimmed, radix: 16) else { return nil }
        return value
    }

    public static func hexColor(_ rgb: UInt32) -> String {
        String(format: "#%06X", rgb)
    }
}
