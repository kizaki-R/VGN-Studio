import SwiftUI

/// Exercise the real setup view without a payload or access to Applications.
@main
struct Preview {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let info = NSDictionary(contentsOfFile: "Resources/Info.plist")!
        let plan = Installation(directory: dir, archive: dir, digest: "",
                                version: info["CFBundleShortVersionString"] as! String,
                                build: info["CFBundleVersion"] as! String)
        let logo = NSImage(contentsOfFile: "Resources/Logo1024.png")!
        let locales: [(String, Language)] = [("zh-Hant", .traditional), ("en", .english), ("zh-Hans", .simplified)]
        precondition(Language.preferred(for: "zh-CN") == .simplified)
        for compact in [false, true] {
            let setup = Setup(plan)
            let visible = compact ? NSSize(width: 720, height: 480) : NSSize(width: 1280, height: 720)
            setup.present(logo: logo, visibleSize: visible)
            let window = setup.window!
            let view = window.contentView!
            func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.28)) }
            func capture(_ name: String) throws {
                settle()
                precondition(window.frame.width <= visible.width && window.frame.height <= visible.height)
                precondition(view.bounds.size == window.frame.size)
                let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: image)
                let filename = "dmg-" + name + (compact ? "-compact" : "") + ".png"
                try image.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(filename))
            }
            for (tag, language) in locales {
                precondition(Language.preferred(for: tag) == language)
                setup.language = language
                setup.previous = nil
                setup.launch = false
                setup.progress = 0
                try capture("welcome-" + tag)
                setup.previous = .init(version: "1.0.0", build: "12")
                setup.launch = true
                try capture("upgrade-" + tag)
                if !compact {
                    setup.progress = 2
                    precondition(!setup.windowShouldClose(window))
                    try capture("busy-" + tag)
                    setup.progress = 0
                    setup.problem = .running
                    try capture("running-" + tag)
                    setup.problem = nil
                    setup.progress = 4
                    try capture("done-" + tag)
                }
            }
            setup.progress = 0
            setup.problem = .running
            settle()
            // Local AppKit key equivalents only, never post global key events.
            for (key, code, expected): (String, UInt16, Language) in [
                ("3", 20, .english), ("1", 18, .traditional), ("2", 19, .simplified)
            ] {
                let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: 0, windowNumber: window.windowNumber, context: nil,
                    characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
                let handled = window.performKeyEquivalent(with: event)
                settle()
                precondition(handled && setup.language == expected)
                print("PASS shortcut", key, "compact", compact)
            }
            // Return retries the harmless preflight on the error page.
            let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            let handled = window.performKeyEquivalent(with: enter)
            settle()
            precondition(handled && setup.problem == nil)
            print("PASS Return", compact)
            window.orderOut(nil)
            window.close()
        }
    }
}
