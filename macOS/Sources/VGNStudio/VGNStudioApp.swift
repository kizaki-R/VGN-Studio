import SwiftUI

@main
struct VGNStudioApp: App {
    @StateObject private var model = DeviceViewModel()
    @StateObject private var hud = HUDController()

    var body: some Scene {
        WindowGroup("VGN Studio", id: "main") {
            ContentView(model: model, hud: hud)
        }
        .defaultSize(width: 960, height: 840)
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("VGN Studio") {
                Button(model.tr("rescan")) { model.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.isBusy)
                Divider()
                Button(L10n.text("hudBtn", lang: model.language)) { hud.previewNow() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra {
            MenuBarPanelView(model: model, hud: hud)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "computermouse.fill")
                if model.reading != nil || model.isBluetooth {
                    Text(model.menuBarText)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
