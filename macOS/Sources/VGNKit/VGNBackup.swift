import Foundation

/// On-disk backup of the 256-byte user configuration page, plus enough
/// identity to avoid restoring a backup to a different model.
public struct VGNBackup: Codable, Sendable {
    public let formatVersion: Int
    public let createdAt: Date
    public let product: String
    public let vendorID: Int
    public let productID: Int
    public let cid: UInt8
    public let mid: UInt8
    public let linkType: UInt8
    /// Lower-case hex of the 256 bytes at EEPROM 0x0000–0x00FF.
    public let flashHex: String

    public var flashBytes: [UInt8]? {
        Self.bytes(fromHex: flashHex)
    }

    public static func bytes(fromHex hex: String) -> [UInt8]? {
        let clean = hex.filter { !$0.isWhitespace }
        guard clean.count % 2 == 0 else { return nil }
        var result: [UInt8] = []
        result.reserveCapacity(clean.count / 2)
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<next], radix: 16) else { return nil }
            result.append(byte)
            index = next
        }
        return result
    }

    public static func hexString(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}

public enum VGNBackupError: Error, CustomStringConvertible {
    case couldNotCreateDirectory(String)
    case invalidBackup(String)

    public var description: String {
        switch self {
        case .couldNotCreateDirectory(let reason): return "Could not create backup directory: \(reason)"
        case .invalidBackup(let reason): return "Invalid backup: \(reason)"
        }
    }
}

public enum VGNBackupStore {
    /// `~/Library/Application Support/VGN Studio/Backups`
    public static func defaultDirectory() throws -> URL {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw VGNBackupError.couldNotCreateDirectory("Application Support directory not found")
        }
        let directory = support.appendingPathComponent("VGN Studio/Backups", isDirectory: true)
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw VGNBackupError.couldNotCreateDirectory(error.localizedDescription)
        }
        return directory
    }

    @discardableResult
    public static func save(_ reading: VGNDeviceReading, directory: URL? = nil, date: Date = Date()) throws -> URL {
        guard reading.supportsVerifiedWrites, MasterPage.valid(reading.flash) else {
            throw VGNBackupError.invalidBackup("Unsupported or incomplete configuration")
        }
        let dir = try directory ?? defaultDirectory()
        let backup = VGNBackup(
            formatVersion: 1,
            createdAt: date,
            product: "\(reading.fingerprint.hubModelName) (USB: \(reading.productString))",
            vendorID: vgnVendorID,
            productID: reading.productID,
            cid: reading.fingerprint.cid,
            mid: reading.fingerprint.mid,
            linkType: reading.fingerprint.type,
            flashHex: VGNBackup.hexString(Array(reading.flash.prefix(256)))
        )
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let suffix = String(format: "%04X", UInt16.random(in: 0...UInt16.max))
        let url = dir.appendingPathComponent("vgn-backup-\(formatter.string(from: date))-\(suffix).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(backup)
        try data.write(to: url, options: .atomic)
        return url
    }

    public static func load(from url: URL) throws -> VGNBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(VGNBackup.self, from: Data(contentsOf: url))
        guard backup.formatVersion == 1, backup.vendorID == vgnVendorID,
              [0x1005, 0x1A05].contains(backup.productID), backup.cid == 118, backup.mid == 43 else {
            throw VGNBackupError.invalidBackup("Unsupported backup version or device")
        }
        guard let bytes = backup.flashBytes, bytes.count == 256 else {
            throw VGNBackupError.invalidBackup("flashHex is not exactly 256 bytes")
        }
        if !MasterPage.valid(bytes) {
            throw VGNBackupError.invalidBackup("Unsupported or incomplete configuration")
        }
        return backup
    }

    public static func list(directory: URL? = nil) throws -> [URL] {
        let dir = try directory ?? defaultDirectory()
        let urls = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
        return urls.filter { $0.pathExtension.lowercased() == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

public extension VGNMouseSession {
    /// The edit closure is unreachable if either read, identity check or
    /// persistence fails. Never retry this whole operation after a write.
    func withSafetyBackup<T>(expected: VGNDeviceReading, directory: URL? = nil,
                             edit: (VGNDeviceReading, URL) throws -> T) throws -> T {
        let before = try readForBackup()
        guard expected.supportsVerifiedWrites, before.productID == expected.productID,
              before.fingerprint.type == expected.fingerprint.type,
              before.profileIndex == expected.profileIndex else {
            throw VGNDeviceError.fingerprintFailed("Device or profile changed before editing.")
        }
        let url = try VGNBackupStore.save(before, directory: directory)
        return try edit(before, url)
    }
}
