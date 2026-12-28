import Foundation

/// Accessory power data is separate from the USB configuration page.
/// Don't use the Mac's battery, another mouse, or a previous USB reading.
struct BluetoothBattery: Equatable {
    var percent: Int?
    var display: String { percent.map { "\($0)%" } ?? "—" }

    static func parse(_ output: String) -> Int? {
        let pattern = #"^\s*-\s*Dragonfly 3 Master(?:\s+\([^)]*\))?\s+(\d{1,3})%(?:;|\s|$)"#
        let rows = output.split(whereSeparator: \.isNewline).filter {
            $0.range(of: #"^\s*-\s*Dragonfly 3 Master(?:\s|$)"#, options: .regularExpression) != nil
        }
        guard rows.count == 1, let row = rows.first,
              let match = row.firstMatch(of: try! Regex(pattern)),
              let digits = match[1].substring, let value = Int(digits), value <= 100 else { return nil }
        return value
    }

    static func read() -> Int? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = ["-g", "accps"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return nil }
        return parse(String(decoding: data, as: UTF8.self))
    }
}
