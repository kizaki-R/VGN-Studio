import AppKit
import CryptoKit

enum Problem: Error {
    case running, conflict, newer, damaged, access, changed, launch, backup
}

struct Installation {
    let directory: URL
    let archive: URL
    let digest: String
    let version: String
    let build: String
    static let identifier = "local.vgnstudio.app"
    var destination: URL { directory.appendingPathComponent("VGN Studio.app") }

    struct Release: Equatable {
        let version: String
        let build: String
    }

    private func inspect(_ url: URL) throws -> Release? {
        let fm = FileManager.default
        // Read the plist directly. Bundle caches stale values across an update.
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw Problem.access
        }
        guard (info.st_mode & S_IFMT) == S_IFDIR,
              let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == Self.identifier,
              plist["CFBundleExecutable"] as? String == "VGNStudio",
              fm.isExecutableFile(atPath: url.appendingPathComponent("Contents/MacOS/VGNStudio").path),
              let v = plist["CFBundleShortVersionString"] as? String,
              let b = plist["CFBundleVersion"] as? String else { throw Problem.conflict }
        return Release(version: v, build: b)
    }

    func previous() throws -> Release? {
        let existing = try inspect(destination)
        if let old = existing, old.version.compare(version, options: .numeric) == .orderedDescending ||
            (old.version == version && old.build.compare(build, options: .numeric) == .orderedDescending) {
            throw Problem.newer
        }
        return existing
    }

    private func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Problem.damaged }
    }

    func install(over expected: Release?, running: () -> Bool,
                 recycle: (URL) throws -> Void, progress: (Int) -> Void) throws {
        let fm = FileManager.default
        func preflight() throws {
            guard try previous() == expected else { throw Problem.changed }
            guard !running() else { throw Problem.running }
        }
        try preflight()
        progress(1)
        guard let data = try? Data(contentsOf: archive),
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest
        else { throw Problem.damaged }
        let work = directory.appendingPathComponent(".VGN-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let staged = work.appendingPathComponent(destination.lastPathComponent)
        var keepBackup = false
        defer { if !keepBackup { try? fm.removeItem(at: work) } }
        progress(2)
        let verified = work.appendingPathComponent("Payload.zip")
        try data.write(to: verified, options: .withoutOverwriting)
        try run("/usr/bin/ditto", ["-x", "-k", verified.path, work.path])
        try fm.removeItem(at: verified)
        guard try inspect(staged) == Release(version: version, build: build) else { throw Problem.damaged }
        try run("/usr/bin/codesign", ["--verify", "--strict", "--deep", staged.path])
        progress(3)
        try preflight()
        // Stage on the same volume. Never remove an installed copy before a successful swap.
        let flags = UInt32(expected == nil ? RENAME_EXCL : RENAME_SWAP)
        guard renamex_np(staged.path, destination.path, flags) == 0 else { throw Problem.access }
        if expected != nil {
            keepBackup = true
            do {
                try recycle(staged)
                keepBackup = false
            } catch {
                // If Finder cannot move the old copy to the Trash, undo the swap.
                if renamex_np(staged.path, destination.path, UInt32(RENAME_SWAP)) == 0 {
                    keepBackup = false
                    throw Problem.access
                }
                throw Problem.backup
            }
        }
        progress(4)
    }
}
