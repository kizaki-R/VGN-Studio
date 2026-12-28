import Foundation

// This executable only installs inside a new, throwaway directory.
@main
struct Smoke {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".noindex")
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let setup = URL(fileURLWithPath: CommandLine.arguments[1])
        let metadata = NSDictionary(contentsOf: setup.appendingPathComponent("Contents/Info.plist"))!
        let zip = setup.appendingPathComponent("Contents/Resources/Payload.zip")
        func plan(_ digest: String) -> Installation {
            Installation(directory: root, archive: zip, digest: digest,
                         version: metadata["CFBundleShortVersionString"] as! String,
                         build: metadata["CFBundleVersion"] as! String)
        }
        let installer = plan(metadata["PayloadSHA256"] as! String)
        let app = installer.destination
        let backup = root.appendingPathComponent("previous")
        let plist = app.appendingPathComponent("Contents/Info.plist")
        func expect(_ issue: Problem, _ check: () throws -> Void) throws {
            do { try check(); fatalError("Expected \(issue)") }
            catch let error as Problem { precondition(error == issue) }
        }
        func run(_ i: Installation, old: Installation.Release? = nil, running: Bool = false, failMove: Bool = false) throws {
            var steps = [Int]()
            try i.install(over: old, running: { running }, recycle: { url in
                if failMove { throw Problem.access }
                try fm.moveItem(at: url, to: backup)
            }, progress: { steps.append($0) })
            precondition(steps == [1, 2, 3, 4])
        }
        try expect(.damaged) { try run(plan("bad")) }
        try expect(.running) { try run(installer, running: true) }
        try fm.createSymbolicLink(at: app, withDestinationURL: root)
        try expect(.conflict) { _ = try installer.previous() }
        try fm.removeItem(at: app)
        try Data("untouched".utf8).write(to: app)
        try expect(.conflict) { try run(installer) }
        let content = try String(contentsOf: app, encoding: .utf8)
        precondition(content == "untouched")
        try fm.removeItem(at: app)
        try run(installer)
        let new = try installer.previous()
        precondition(new == .init(version: installer.version, build: installer.build))
        try expect(.changed) { try run(installer) }
        let info = NSMutableDictionary(contentsOf: plist)!
        func version(_ v: String) {
            info["CFBundleShortVersionString"] = v
            precondition(info.write(to: plist, atomically: true))
        }
        version("999.0.0")
        try expect(.newer) { _ = try installer.previous() }
        version(installer.version)
        info["CFBundleVersion"] = "99999"
        precondition(info.write(to: plist, atomically: true))
        try expect(.newer) { _ = try installer.previous() }
        info["CFBundleVersion"] = "1"
        version("0.3.2")
        let old = try installer.previous()
        try expect(.access) { try run(installer, old: old, failMove: true) }
        let recovered = try installer.previous()
        precondition(old == recovered)
        try run(installer, old: old)
        let updated = try installer.previous()
        precondition(updated == new && fm.fileExists(atPath: backup.path))
        try fm.removeItem(at: backup)
        try run(installer, old: new)
        try fm.removeItem(at: backup)
        if CommandLine.arguments.count == 3 {
            // Use an isolated copy of a signed previous build, never the live app.
            try fm.removeItem(at: app)
            try fm.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[2]), to: app)
            let prior = try installer.previous()
            precondition(prior != nil && prior != new)
            let binary = app.appendingPathComponent("Contents/MacOS/VGNStudio")
            let original = try Data(contentsOf: binary)
            try expect(.access) { try run(installer, old: prior, failMove: true) }
            let restored = try Data(contentsOf: binary)
            precondition(restored == original)
            try run(installer, old: prior)
            let installed = try installer.previous()
            precondition(installed == new)
            print("PASS: signed upgrade and rollback", prior!.build, "->", installed!.build)
        }
        print("PASS: archive, running app, symlink, conflict, first install, stale state, downgrade, rollback, update, reinstall")
    }
}
