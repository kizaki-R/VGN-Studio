import SwiftUI

enum Language: CaseIterable {
    case traditional, simplified, english
    static var preferred: Self {
        let tag = Locale.preferredLanguages.first ?? "zh-Hant"
        return preferred(for: tag)
    }
    static func preferred(for tag: String) -> Self {
        if tag.hasPrefix("zh-Hans") || ["zh-CN", "zh-SG"].contains(tag) { return .simplified }
        return tag.hasPrefix("zh") ? .traditional : .english
    }
    func text(_ zh: String, _ en: String, _ simplified: String? = nil) -> String {
        switch self {
        case .english: return en
        case .traditional: return zh
        case .simplified: return simplified ?? zh.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? zh
        }
    }
}

@MainActor
final class Setup: NSObject, ObservableObject, NSWindowDelegate, NSApplicationDelegate {
    @Published var language = Language.preferred
    @Published var launch = false
    @Published var progress = 0
    @Published var problem: Problem?
    @Published var previous: Installation.Release?
    let installer: Installation
    var window: NSWindow?
    var busy: Bool { (1...3).contains(progress) }
    var done: Bool { progress == 4 }

    init(_ installer: Installation) {
        self.installer = installer
        super.init()
        refresh()
    }

    // Keep the whole installer visible on compact displays.
    static func scale(for visible: NSSize) -> CGFloat {
        min(1, (visible.width - 24) / 824, (visible.height - 24) / 520)
    }

    func refresh() {
        problem = nil
        previous = nil
        do { previous = try installer.previous() }
        catch { problem = error as? Problem ?? .access }
    }

    func present(logo: NSImage, visibleSize: NSSize? = nil) {
        let available = visibleSize ?? NSScreen.main?.visibleFrame.size ?? NSSize(width: 848, height: 544)
        let scale = Self.scale(for: available)
        let size = NSSize(width: floor(824 * scale), height: floor(520 * scale))
        let view = InstallerView(setup: self, logo: logo)
            .scaleEffect(scale)
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "VGN Studio"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        // The artwork includes the title bar. Do not let NSHostingView add
        // a second title-bar inset to the fixed-size full-content window.
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(size)
        window.delegate = self
        self.window = window
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !busy }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        busy ? .terminateCancel : .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func open() {
        NSWorkspace.shared.openApplication(at: installer.destination, configuration: .init()) { app, _ in
            DispatchQueue.main.async {
                if app != nil { NSApp.terminate(nil) }
                else { self.problem = .launch }
            }
        }
    }

    func action() {
        guard !busy else { return }
        if problem == .launch || problem == .backup {
            NSWorkspace.shared.activateFileViewerSelecting([installer.destination])
            return
        }
        if problem != nil { refresh(); return }
        if done { open(); return }
        let plan = installer, old = previous
        progress = 1
        window?.standardWindowButton(.closeButton)?.isEnabled = false
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try plan.install(over: old, running: {
                        !NSRunningApplication.runningApplications(withBundleIdentifier: Installation.identifier).isEmpty
                    }, recycle: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
                    progress: { step in
                        if step < 4 { DispatchQueue.main.async { self.progress = step } }
                    })
                }.value
                progress = 4
                if launch { open() }
            } catch {
                progress = 0
                problem = error as? Problem ?? .access
            }
            window?.standardWindowButton(.closeButton)?.isEnabled = true
        }
    }
}

struct InstallerView: View {
    @ObservedObject var setup: Setup
    let logo: NSImage
    private func t(_ zh: String, _ en: String, _ simplified: String? = nil) -> String { setup.language.text(zh, en, simplified) }
    private var update: Bool { setup.previous != nil }
    private var reinstall: Bool {
        setup.previous == .init(version: setup.installer.version, build: setup.installer.build)
    }
    private var verb: String {
        if reinstall { return t("重新安裝", "Reinstall") }
        return update ? t("更新", "Update") : t("安裝", "Install")
    }
    private var action: String {
        if setup.problem == .launch || setup.problem == .backup { return t("在 Finder 中顯示", "Show in Finder") }
        if setup.problem != nil { return t("重新檢查", "Check again") }
        if setup.done { return t("開啟 VGN Studio", "Open VGN Studio", "打开 VGN Studio") }
        return "\(verb) VGN Studio"
    }

    var body: some View {
        HStack(spacing: 0) {
            Brand(logo: logo, version: "\(setup.installer.version) (\(setup.installer.build))")
            VStack(alignment: .leading, spacing: 0) {
                languages.frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 22)
                if setup.busy || setup.done || setup.problem != nil {
                    Spacer()
                    activity
                } else {
                    options.padding(.top, 22)
                }
                Spacer(minLength: 8)
                if !setup.busy {
                    Button(action: setup.action) {
                        HStack(spacing: 10) {
                            Text(action)
                            Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold))
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .background(accent, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.16)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
                    Button(setup.done || setup.problem != nil ? t("關閉", "Close") : t("取消", "Cancel")) {
                        NSApp.terminate(nil)
                    }.buttonStyle(.plain).foregroundStyle(detail).keyboardShortcut(.cancelAction)
                        .frame(maxWidth: .infinity).frame(height: 49)
                }
            }.padding(.horizontal, 40).padding(.bottom, 12).frame(width: 472, height: 520)
                .background(Color(0x101522))
        }.frame(width: 824, height: 520).foregroundStyle(.white).ignoresSafeArea()
    }

    private var languages: some View {
        HStack(spacing: 2) {
            ForEach(Language.allCases, id: \.self) { lang in
                let label = lang.text("繁體", "EN", "简体")
                Button { setup.language = lang } label: {
                    Text(label).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(setup.language == lang ? .white : detail)
                        .frame(width: 48, height: 26).contentShape(Rectangle())
                        .background { if setup.language == lang { RoundedRectangle(cornerRadius: 7).fill(accent) } }
                }.buttonStyle(.plain)
                    .keyboardShortcut(lang == .traditional ? "1" : lang == .simplified ? "2" : "3", modifiers: .command)
                    .accessibilityLabel(lang.text("繁體中文", "English", "简体中文"))
                    .accessibilityAddTraits(setup.language == lang ? .isSelected : [])
            }
        }.padding(3).background(Color(0x1C263C), in: RoundedRectangle(cornerRadius: 10))
    }

    private var rule: some View { Rectangle().fill(Color(0x2B354B)).frame(height: 1) }
    private func row(_ icon: String, _ title: String, _ note: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color(0xA7C2FF)).frame(width: 38, height: 38)
                .background(Color(0x202C47), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(note).font(.system(size: 13)).foregroundStyle(detail)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(update ? "\(verb) VGN Studio" : t("歡迎使用 VGN Studio", "Welcome to VGN Studio"))
                .font(.system(size: 29, weight: .bold))
            Text(t("自訂 Dragonfly 3 Master 的 DPI、回報率與感測器。\n隨時從選單列切換 DPI。",
                   "Fine-tune your Dragonfly 3 Master and switch DPI right from the menu bar.", "自定义 Dragonfly 3 Master 的 DPI、回报率和传感器。\n随时从菜单栏切换 DPI。"))
                .font(.system(size: 15)).lineSpacing(4).foregroundStyle(detail)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            rule.padding(.vertical, 20)
            row("folder.fill", t("安裝位置", "Install location"), "/Applications/VGN Studio.app")
            HStack {
                let label = t("安裝後開啟 VGN Studio", "Open VGN Studio after setup", "安装后打开 VGN Studio")
                row("power", label, t("立即開始設定滑鼠", "Start customizing your mouse", "立即开始设置鼠标"))
                Toggle(label, isOn: $setup.launch).labelsHidden().toggleStyle(.switch).tint(Color(0x586FF6))
            }.padding(.top, 21)
            rule.padding(.vertical, 20)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                if let old = setup.previous {
                    Text(t("請先結束 VGN Studio。安裝後，原版本 \(old.version) (\(old.build)) 會移到垃圾桶，偏好設定會保留。",
                           "Quit VGN Studio first. Version \(old.version) (\(old.build)) will move to the Trash. Your preferences will be kept.", "请先退出 VGN Studio。安装后，旧版本 \(old.version) (\(old.build)) 将移到废纸篓，您的偏好设置会保留。"))
                } else {
                    Text(t("需要 macOS 13 或以上版本。\n首次開啟時，請依提示允許「輸入監控」。",
                           "Requires macOS 13 or later. Allow Input Monitoring when prompted on first launch.", "需要 macOS 13 或更高版本。\n首次打开时，请按提示允许“输入监控”。"))
                }
            }.font(.system(size: 13)).foregroundStyle(detail).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func message(_ issue: Problem) -> String {
        switch issue {
        case .running: return t("請先從選單列結束 VGN Studio，再重新檢查。", "Quit VGN Studio from the menu bar and check again.", "请先从菜单栏退出 VGN Studio，然后重新检查。")
        case .conflict: return t("安裝位置有其他同名項目。請在 Finder 確認後再試。", "Another item has the same name. Check Applications in Finder.")
        case .newer: return t("已安裝較新的版本，已保留現有 App。", "A newer version is already installed. It was left in place.")
        case .changed: return t("安裝位置的內容已變更，請重新檢查。", "The installed copy has changed. Check again.")
        case .damaged: return t("無法驗證安裝檔。請重新下載磁碟映像檔。", "Verification failed. Download a fresh disk image.", "无法验证安装文件，请重新下载磁盘映像。")
        case .access: return t("請確認磁碟空間及「應用程式」的寫入權限，或改用 PKG 安裝。", "Check free space and write access to Applications, or use the PKG installer.", "请检查磁盘空间和“应用程序”的写入权限，或改用 PKG 安装。")
        case .launch: return t("安裝已完成。請從「應用程式」手動開啟 VGN Studio。", "Installation finished. Open VGN Studio from Applications.", "安装已完成。请从“应用程序”打开 VGN Studio。")
        case .backup: return t("無法移動舊版。請在 Finder 確認「應用程式」內的版本。", "Could not move the previous copy. Check the version in Applications.", "无法移动旧版本，请在访达中检查“应用程序”中的版本。")
        }
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 18) {
            let issue = setup.problem
            let symbol = issue != nil ? "exclamationmark.triangle" : setup.done ? "checkmark" : "shippingbox"
            Image(systemName: symbol).font(.system(size: 27, weight: .medium))
                .foregroundStyle(issue != nil ? Color(0xFFC375) : Color(0x8FD9FF))
                .frame(width: 64, height: 64).background(Color(0x202F50), in: Circle())
            Text(setup.done ? t("安裝完成", "All set") : setup.busy ? t("正在安裝", "Installing VGN Studio") : t("安裝未完成", "Setup paused"))
                .font(.system(size: 29, weight: .bold))
            if let issue {
                Text(message(issue)).foregroundStyle(detail)
            } else if setup.busy {
                let steps = [t("正在驗證安裝檔…", "Verifying the archive…", "正在验证安装文件…"), t("正在解壓縮並檢查簽章…", "Unpacking and verifying the app…", "正在解压缩并检查签名…"), t("正在安裝至「應用程式」…", "Installing in Applications…", "正在安装到“应用程序”…")]
                Text(steps[setup.progress-1]).foregroundStyle(detail)
                ProgressView(value: Double(setup.progress), total: 4).tint(Color(0x6F8CFF))
            } else {
                Text(t("已將 VGN Studio \(setup.installer.version) 安裝至「應用程式」。", "VGN Studio \(setup.installer.version) is now in Applications.", "已将 VGN Studio \(setup.installer.version) 安装到“应用程序”。")).foregroundStyle(detail)
            }
        }.font(.system(size: 15)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }
}
