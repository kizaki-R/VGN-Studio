import SwiftUI
import AppKit
import VGNKit

/// Compact popover shown from the macOS menu bar. All edits go through the
/// same verified DeviceViewModel methods (auto-backup + read-back).
struct MenuBarPanelView: View {
    @ObservedObject var model: DeviceViewModel
    @ObservedObject var hud: HUDController
    @Environment(\.openWindow) private var openWindow
    var autoRefresh = true
    /// Vertical scrolling inside the fixed-size panel keeps the MenuBarExtra
    /// window at one constant height while states change (loading → offline →
    /// reconnecting → connected) and while inline `?` hints expand.
    var useScrollView = true
    /// Fixed window height in the real app. `nil` lets ImageRenderer snapshots
    /// draw the natural content height (ImageRenderer can't paint ScrollView).
    var fixedHeight: CGFloat? = MenuBarPanelView.fixedPanelHeight

    static let fixedPanelWidth: CGFloat = 332
    static let fixedPanelHeight: CGFloat = 580

    init(model: DeviceViewModel, hud: HUDController, autoRefresh: Bool = true,
         useScrollView: Bool = true, fixedHeight: CGFloat? = MenuBarPanelView.fixedPanelHeight) {
        self.model = model
        self.hud = hud
        self.autoRefresh = autoRefresh
        self.useScrollView = useScrollView
        self.fixedHeight = fixedHeight
    }

    private var lang: AppLanguage { model.language }

    private var ratePills: [Choice] {
        model.reading?.reportRateChoices.map {
            Choice(id: $0, label: $0 >= 1_000 ? "\($0 / 1_000)K" : "\($0)")
        } ?? []
    }

    private var lodPills: [Choice] {
        model.reading?.lodChoices.map { Choice(id: Int($0.value), label: $0.label.replacingOccurrences(of: " ", with: "")) } ?? []
    }

    private var rateBinding: Binding<Int> {
        Binding(
            get: { model.reading?.config.reportRateHz ?? ratePills.first?.id ?? 0 },
            set: { model.setReportRate($0) }
        )
    }

    private var lodBinding: Binding<Int> {
        Binding(
            get: { Int(model.reading?.config.lodRaw ?? 1) },
            set: { if let raw = UInt8(exactly: $0) { model.setLOD(raw) } }
        )
    }

    private var motionBinding: Binding<Bool> {
        Binding(get: { model.reading?.config.motionSync ?? false }, set: { model.setMotionSync($0) })
    }

    private var angleBinding: Binding<Bool> {
        Binding(get: { model.reading?.config.angle ?? false }, set: { model.setAngle($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if useScrollView {
                ScrollView(.vertical, showsIndicators: false) {
                    contentColumn
                }
            } else {
                contentColumn
            }
            footer
        }
        .padding(14)
        .frame(width: Self.fixedPanelWidth, height: fixedHeight, alignment: .topLeading)
        .background(
            ZStack {
                Color(red: 0.07, green: 0.08, blue: 0.13)
                LinearGradient(
                    colors: [Theme.accent.opacity(0.10), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
        .onAppear {
            if autoRefresh {
                model.start()
                model.refreshFromMenu()
            }
        }
    }

    /// Everything above the footer. Lives inside the ScrollView (real app) so
    /// offline banners / inline hint cards change scroll content, never the
    /// MenuBarExtra window's height.
    private var contentColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            topBar
            HStack {
                LanguageSwitcher(lang: lang) { model.setLanguage($0) }
                Spacer()
                if hud.isShown {
                    Text(model.tr(hud.isPinned ? "hudPinnedStatus" : "hudShowStatus"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }

            if let reading = model.reading {
                if !model.isOffline {
                    connectedBody(reading)
                } else {
                    offlineBanner
                    connectedBody(reading)
                        .opacity(0.45)
                }
            } else if let battery = model.bluetooth {
                Card(model.tr("kpiBattery"), icon: "battery.75percent") {
                    Text(battery.display)
                        .font(.system(size: 32, weight: .bold, design: .rounded)).foregroundStyle(Theme.mint)
                    Text(model.tr(battery.percent == nil ? "btNoBattery" : "btBatteryInfo"))
                        .font(.callout).foregroundStyle(Theme.textSecondary)
                    Button(model.tr("hudBtn")) { hud.previewNow() }.buttonStyle(CapsuleButtonStyle())
                }
                Text(model.connectionHint).font(.callout).foregroundStyle(Theme.textSecondary)
            } else {
                loadingOrOfflineBody
            }

            if model.needsInputMonitoring {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill").foregroundStyle(Theme.amber)
                    Text(model.tr("permNeedBanner")).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Button(model.tr("permOpenShort")) { model.openInputMonitoringSettings() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.amber.opacity(0.12)))
            } else if let error = model.errorMessage, !model.isOffline {
                Text(error)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.danger)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var topBar: some View {
        HStack(spacing: 9) {
            LogoMarkView(size: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text(model.reading?.modelDisplayName ?? (model.isBluetooth ? "Dragonfly 3 Master" : "VGN"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 5) {
                    Circle()
                        .fill(model.isBusy || model.isLightPolling ? Theme.accent : (model.isOfflineLikeState ? Theme.amber : Theme.mint))
                        .frame(width: 5, height: 5)
                    Text(statusText)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textSecondary)
                    if let battery = model.reading?.batteryPercent, !model.isOffline {
                        Text("· " + String(format: L10n.text("batteryLabel", lang: lang), battery))
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }

            Spacer(minLength: 4)

            if model.isBusy || model.isLightPolling || model.showsReconnectProgress {
                ProgressView().controlSize(.mini)
            }
            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.tr("rescan"))
            .disabled(model.isBusy)
        }
    }

    private var statusText: String {
        if model.isBusy { return model.tr("readingState") }
        if model.isOffline || model.isBluetooth { return model.connectionTitle }
        if model.reading == nil { return model.isAutoReconnecting ? model.tr("menuAutoScan") : model.tr("notConnected") }
        return model.tr("connected")
    }

    private func connectedBody(_ reading: VGNDeviceReading) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // DPI card
            VStack(spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(model.tr("kpiCurrentDPI"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                            Circle()
                                .fill(Color(rgb: currentColor(reading)))
                                .frame(width: 7, height: 7)
                        }
                        Text(model.currentDPI.map(String.init) ?? "—")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        roundIconButton("chevron.left", label: "−") { model.stepActiveDPI(by: -1) }
                        roundIconButton("chevron.right", label: "+") { model.stepActiveDPI(by: 1) }
                    }
                }

                HStack(spacing: 6) {
                    ForEach(model.quickDPIStages, id: \.index) { stage in
                        let active = stage.index == reading.config.currentDPIIndex
                        Button {
                            model.setActiveDPI(stage.index)
                        } label: {
                            VStack(spacing: 3) {
                                Circle().fill(Color(rgb: stage.color)).frame(width: 6, height: 6)
                                Text("\(stage.dpi)")
                                    .font(.system(size: 10.5, weight: active ? .bold : .medium, design: .rounded))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(active ? Color.white : Theme.textSecondary)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(active ? Theme.accent.opacity(0.3) : Color.white.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(active ? Theme.accent.opacity(0.65) : Color.white.opacity(0.06), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    if reading.config.maxDPIStages < 8 {
                        Button {
                            model.addDPIStage()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 26, height: 34)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                        .help(Hints.addStage.localized(lang).body)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))

            // Polling rate
            VStack(alignment: .leading, spacing: 6) {
                Text(model.tr("menuRateLabel"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                PillSegmented(options: ratePills, selection: rateBinding, compact: true)
            }

            // LOD
            if !lodPills.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.tr("menuLODLabel"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    PillSegmented(options: lodPills, selection: lodBinding, compact: true)
                }
            }

            // Quick toggles
            VStack(alignment: .leading, spacing: 8) {
                ToggleWithHint(title: "Motion Sync", hint: Hints.motionSync, isOn: motionBinding, lang: lang, compact: true, hintStyle: .inline)
                ToggleWithHint(title: model.tr("menuAngleTitle"), hint: Hints.angleCorrection, isOn: angleBinding, lang: lang, compact: true, hintStyle: .inline)
            }
            .padding(.top, 2)
            Divider().overlay(Theme.stroke)
            VStack(alignment: .leading, spacing: 8) {
                ToggleWithHint(
                    title: model.tr("hudPinMenu"),
                    hint: Hints.hudPin,
                    isOn: Binding(get: { hud.isPinned }, set: { hud.setPinned($0) }),
                    lang: lang,
                    compact: true,
                    hintStyle: .inline
                )
                ToggleWithHint(
                    title: model.tr("hudAutoMenu"),
                    hint: Hints.hudAuto,
                    isOn: Binding(get: { hud.autoPopupOnDPIChange }, set: { hud.autoPopupOnDPIChange = $0 }),
                    lang: lang,
                    compact: true,
                    hintStyle: .inline
                )
            }
        }
        .disabled(!model.editingEnabled)
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.zzz.fill").foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.connectionTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(model.connectionHint)
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button(model.tr("retryShort")) { model.refresh() }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Theme.accent)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.amber.opacity(0.12)))
    }

    private var loadingOrOfflineBody: some View {
        VStack(spacing: 10) {
            if model.isBusy {
                ProgressView().controlSize(.regular)
                Text(model.tr("menuLoading"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Image(systemName: model.issue == .sleeping ? "moon.zzz.fill" : "computermouse.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.amber)
                Text(model.isOffline ? model.connectionTitle : model.tr("menuNotConnected"))
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(model.isOffline ? model.connectionHint : model.tr("menuAutoHint"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button(model.tr("rescan")) { model.refresh() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .controlSize(.small)
            }
            if let error = model.errorMessage, model.isOffline == false {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.danger)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                openMainWindow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "macwindow")
                    Text(model.tr("openFullSettings"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.white)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.accent, Theme.violet], startPoint: .leading, endPoint: .trailing))
                )
            }
            .buttonStyle(.plain)

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Quit VGN Studio")
        }
    }

    private func roundIconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.white.opacity(0.09)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(label)
    }

    private func currentColor(_ reading: VGNDeviceReading) -> UInt32 {
        let i = reading.config.currentDPIIndex
        guard i >= 0, i < reading.config.dpis.count else { return 0x8AA1FF }
        return reading.config.dpis[i].color
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        // Bring an existing window forward even if openWindow deferred.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            for window in NSApp.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
    }
}

struct MenuToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Theme.mint)
        }
        .padding(.horizontal, 2)
    }
}
