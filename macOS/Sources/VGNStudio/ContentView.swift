import SwiftUI

struct DPIStageTarget: Identifiable {
    let id: Int
}

struct ContentView: View {
    @ObservedObject var model: DeviceViewModel
    @ObservedObject var hud: HUDController
    var autoStart = true
    /// Default false: tabs fit on one screen. Tests can also pass false to let
    /// ImageRenderer paint every card without a ScrollView clipping content.
    var useScrollView = false

    init(model: DeviceViewModel, hud: HUDController, autoStart: Bool = true, useScrollView: Bool = false) {
        self.model = model
        self.hud = hud
        self.autoStart = autoStart
        self.useScrollView = useScrollView
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.reading != nil {
                MainTabBar(model: model)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            if useScrollView {
                ScrollView { mainArea }
            } else {
                mainArea
            }
            Spacer(minLength: 0)
            footer
        }
        .background(Theme.background)
        .preferredColorScheme(.dark)
        .environment(\.layoutDirection, .leftToRight)
        // Keep the toolbar and footer reachable on shorter displays.
        .frame(minWidth: 960, minHeight: useScrollView ? 560 : 840)
        .onAppear {
            hud.attach(to: model)
            if autoStart { model.start() }
            #if DEBUG
            // Development-only hook for previewing the native HUD during UI work.
            // Release builds never contain this launch environment switch.
            if ProcessInfo.processInfo.environment["VGN_HUD_PREVIEW"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { hud.previewNow() }
            }
            #endif
        }
        .onChange(of: model.bluetooth) { _ in
            if hud.isShown && hud.isPinned { hud.previewNow() }
        }
        .sheet(item: $model.editingStage) { target in
            if let reading = model.reading, target.id < reading.config.dpis.count {
                DPIEditSheet(model: model, stage: target.id, initial: reading.config.dpis[target.id])
            }
        }
    }

    @ViewBuilder
    private var mainArea: some View {
        VStack(spacing: 12) {
            banners
            if let reading = model.reading {
                Group {
                    switch model.selectedTab {
                    case 0:
                        OverviewTabView(model: model, hud: hud, reading: reading)
                    case 1:
                        PerformanceTabView(model: model, reading: reading)
                    case 2:
                        DPITabPage(model: model, reading: reading) { stage in
                            if model.editingEnabled { model.editingStage = DPIStageTarget(id: stage) }
                        }
                    case 3:
                        AdvancedTabPage(model: model, reading: reading)
                    default:
                        FirmwareTabView(model: model)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
            } else if let battery = model.bluetooth {
                BluetoothView(model: model, hud: hud, battery: battery)
            } else {
                emptyState
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    private var header: some View {
        HStack(spacing: 12) {
            LogoMarkView(size: 38)

            VStack(alignment: .leading, spacing: 1) {
                Text("VGN Studio")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(model.tr(model.isBluetooth ? "btMonitor" : "appSubtitle"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 8)

            LanguageSwitcher(lang: model.language) { model.setLanguage($0) }

            StatusPill(busy: model.isBusy, offline: model.isOffline, hasReading: model.reading != nil, lang: model.language, bluetooth: model.isBluetooth, offlineKey: model.statusKey)

            Button {
                model.refresh()
            } label: {
                Label(model.tr("rescan"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(CapsuleButtonStyle())
            .disabled(model.isBusy || model.isFlashingFirmware)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var banners: some View {
        if model.isOffline && model.reading != nil {
            NoticeBanner(icon: "antenna.radiowaves.left.and.right.slash", color: Theme.amber,
                         text: model.connectionTitle + " · " + model.tr("cachedReading"))
        } else if model.needsInputMonitoring {
            InputMonitoringBanner(model: model)
        } else if let message = model.errorMessage {
            NoticeBanner(
                icon: "exclamationmark.triangle.fill",
                color: Theme.danger,
                text: message
            )
        }
        if let reading = model.reading, !reading.supportsVerifiedWrites {
            NoticeBanner(
                icon: "lock.fill",
                color: Theme.amber,
                text: String(format: L10n.text("readonlyFmt", lang: model.language), reading.fingerprint.hubModelName)
            )
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer().frame(height: 30)
            ZStack {
                Circle().fill(Theme.accent.opacity(0.11)).frame(width: 78, height: 78)
                Image(systemName: model.isOffline && model.issue == .sleeping ? "moon.zzz.fill" : "computermouse.fill")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.accent)
                if model.showsReconnectProgress {
                    ProgressView().controlSize(.small).offset(x: 32, y: 30)
                }
            }
            Text(model.isOffline ? model.connectionTitle : (model.isBusy ? model.tr("emptyBusyTitle") : model.tr("emptyConnectTitle")))
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(model.isOffline ? model.connectionHint : model.tr("emptyConnectBody"))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.refresh()
            } label: {
                Label(model.tr("rescan"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .controlSize(.large)
            .disabled(model.isBusy || model.isFlashingFirmware)
            .padding(.top, 4)
            if model.isBusy || model.showsReconnectProgress {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(model.showsReconnectProgress ? model.tr("statusReconnecting") : model.tr("emptyBusyTitle"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 2)
            }
            Spacer().frame(height: 20)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1)
        )
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.isBusy ? Theme.accent : (model.isOffline ? Theme.amber : (model.reading == nil && !model.isBluetooth ? Theme.textFaint : Theme.mint)))
                .frame(width: 6, height: 6)
            Text(model.isBluetooth && !model.isBusy ? model.tr("btFooter") : model.isOffline && !model.isBusy ? model.connectionHint : (model.statusNote ?? (model.reading == nil ? model.tr("footerNotConnected") : model.tr("statusMonitor"))))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer()
            if hud.isShown {
                Text(model.tr(hud.isPinned ? "hudPinnedStatus" : "hudShowStatus"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            Text("VGN Studio v\(AppInfo.version) (\(AppInfo.build)) · \(model.tr("footerRight"))")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.textFaint)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.16))
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }
}
