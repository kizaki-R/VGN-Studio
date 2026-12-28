import SwiftUI
import VGNKit

struct OverviewHero: View {
    @ObservedObject var model: DeviceViewModel
    let reading: VGNDeviceReading

    private var lang: AppLanguage { model.language }

    private var currentSlot: DragonflyConfig.DPISlot? {
        let i = reading.config.currentDPIIndex
        guard i >= 0, i < reading.config.dpis.count else { return nil }
        return reading.config.dpis[i]
    }

    private var currentColor: UInt32 { currentSlot?.color ?? Theme.accentHex }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.accentGradient)
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    Image(systemName: "computermouse.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 58, height: 58)
                .shadow(color: Theme.accent.opacity(0.35), radius: 14, x: 0, y: 6)

                VStack(alignment: .leading, spacing: 4) {
                    Text(reading.modelDisplayName)
                        .font(.system(size: 23, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 6) {
                        SmallPill(text: reading.connectionText(lang), color: Theme.cyan)
                        SmallPill(text: String(format: L10n.text("maxRateHz", lang: lang), reading.fingerprint.maxReportRate), color: Theme.accent)
                        if model.isLightPolling {
                            ProgressView().controlSize(.mini).padding(.leading, 4)
                        }
                    }
                }
                Spacer()
                StatusPill(busy: model.isBusy, offline: model.isOffline, hasReading: true, lang: lang, offlineKey: model.statusKey)
            }

            HStack(spacing: 12) {
                kpiBlock(
                    label: model.tr("kpiCurrentDPI"),
                    value: model.currentDPI.map(String.init) ?? "—",
                    accent: Color(rgb: currentColor)
                ) {
                    HStack(spacing: 4) {
                        miniStep("chevron.left") { model.stepActiveDPI(by: -1) }
                        Text(String(format: L10n.text("stageNum", lang: lang), reading.config.currentDPIIndex + 1))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                        miniStep("chevron.right") { model.stepActiveDPI(by: 1) }
                    }
                }

                kpiBlock(
                    label: model.tr("kpiRate"),
                    value: reading.config.reportRateHz.map { $0 >= 1000 ? "\($0 / 1000)K" : "\($0)" } ?? "—",
                    accent: Theme.accent
                ) {
                    Text(String(format: L10n.text("maxRateHz", lang: lang), reading.fingerprint.maxReportRate))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.textSecondary)
                }

                kpiBlock(label: model.tr("kpiLOD"), value: model.lodDisplayText, accent: Theme.cyan) {
                    Text(model.tr("lodDesc"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.textSecondary)
                }

                kpiBlock(label: model.tr("kpiBattery"), value: reading.batteryPercent.map { "\($0)%" } ?? "—", accent: Theme.mint) {
                    VStack(alignment: .leading, spacing: 4) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.1))
                                Capsule()
                                    .fill(Theme.mint)
                                    .frame(width: geo.size.width * CGFloat(min(max(reading.batteryPercent ?? 0, 0), 100)) / 100.0)
                            }
                        }
                        .frame(height: 5)
                        Text(model.tr(reading.charging == true ? "charging" : "notCharging"))
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 8) {
                Text(model.tr("quickSwitch"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                ForEach(model.quickDPIStages, id: \.index) { stage in
                    let isActive = stage.index == reading.config.currentDPIIndex
                    Button {
                        model.setActiveDPI(stage.index)
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(Color(rgb: stage.color)).frame(width: 7, height: 7)
                            Text("\(stage.dpi)")
                                .font(.system(size: 11.5, weight: isActive ? .bold : .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(isActive ? Color.white : Theme.textSecondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isActive ? Theme.accent.opacity(0.28) : Color.white.opacity(0.045))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(isActive ? Theme.accent.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                if reading.config.maxDPIStages < 8 {
                    Button {
                        model.addDPIStage()
                    } label: {
                        Text("+")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Theme.accent.opacity(0.14)))
                            .overlay(Circle().strokeBorder(Theme.accent.opacity(0.4), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help(Hints.addStage.localized(lang).body)
                    .accessibilityLabel(Hints.addStage.localized(lang).title)
                }
                Spacer()
                Text(model.tr("tapToSwitch"))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.15, green: 0.19, blue: 0.32), Color(red: 0.08, green: 0.10, blue: 0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Theme.accent.opacity(0.35), Theme.violet.opacity(0.18), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.32), radius: 20, x: 0, y: 10)
        .disabled(!model.editingEnabled)
    }

    private func kpiBlock<Detail: View>(label: String, value: String, accent: Color, @ViewBuilder detail: () -> Detail) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 6, height: 6)
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            detail()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.18))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    private func miniStep(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.09)))
        }
        .buttonStyle(.plain)
    }
}

private extension Theme {
    static let accentHex: UInt32 = 0x8AA1FF
}
