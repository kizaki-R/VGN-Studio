import SwiftUI

@main
struct InstallerApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let bundle = Bundle.main
        let plan = Installation(directory: URL(fileURLWithPath: "/Applications", isDirectory: true),
                                archive: bundle.resourceURL!.appendingPathComponent("Payload.zip"),
                                digest: bundle.infoDictionary?["PayloadSHA256"] as? String ?? "",
                                version: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
                                build: bundle.infoDictionary?["CFBundleVersion"] as? String ?? "")
        let setup = Setup(plan)
        app.delegate = setup
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "VGN Studio", action: nil, keyEquivalent: "")
        let actions = NSMenu()
        actions.addItem(withTitle: "Quit VGN Studio Installer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = actions
        app.mainMenu = menu
        setup.present(logo: NSImage(named: "Logo1024") ?? app.applicationIconImage)
        withExtendedLifetime(setup) { app.run() }
    }
}
