import SwiftUI

struct Card<Content: View>: View {
    let title: String
    let icon: String
    let content: Content

    init(_ title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.075), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.14), Theme.stroke], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 8)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
    }
}

struct StatusPill: View {
    let busy: Bool
    let offline: Bool
    let hasReading: Bool
    var lang: AppLanguage = .zhHant
    var bluetooth = false
    var offlineKey = "offline"

    private var color: Color {
        if busy { return Theme.accent }
        if bluetooth { return Theme.mint }
        if offline { return Theme.amber }
        return hasReading ? Theme.mint : Theme.textFaint
    }

    private var label: String {
        if busy { return L10n.text("readingState", lang: lang) }
        if bluetooth { return L10n.text("bluetoothOnly", lang: lang) }
        if offline { return L10n.text(offlineKey, lang: lang) }
        return hasReading ? L10n.text("connected", lang: lang) : L10n.text("notConnected", lang: lang)
    }

    var body: some View {
        HStack(spacing: 6) {
            if busy {
                ProgressView()
                    .controlSize(.mini)
                    .progressViewStyle(.circular)
                    .tint(color)
            } else {
                Circle().fill(color).frame(width: 7, height: 7)
            }
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(color.opacity(0.12)))
        .overlay(Capsule().strokeBorder(color.opacity(0.24), lineWidth: 1))
    }
}

struct NoticeBanner: View {
    let icon: String
    let color: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.11)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 1))
    }
}

struct SmallPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.16)))
    }
}

struct InfoTile: View {
    let label: String
    let value: String
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: monospaced ? .monospaced : .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CapsuleButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(prominent ? Color.black.opacity(0.85) : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(
                    prominent
                        ? Theme.accent.opacity(configuration.isPressed ? 0.75 : 1.0)
                        : Color.white.opacity(configuration.isPressed ? 0.13 : 0.07)
                )
            )
            .overlay(Capsule().strokeBorder(prominent ? Color.clear : Theme.stroke, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1.0)
    }
}

extension View {
    func cardControlWidth() -> some View {
        self.frame(minWidth: 138, alignment: .trailing)
    }
}

struct InputMonitoringBanner: View {
    @ObservedObject var model: DeviceViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.tr("permBannerTitle"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.tr("permBannerBody"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button {
                    model.openInputMonitoringSettings()
                } label: {
                    Label(model.tr("permOpenBtn"), systemImage: "gearshape.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)

                Button(model.tr("permRestartBtn")) { model.relaunchApp() }
                    .buttonStyle(CapsuleButtonStyle())

                Button(model.tr("rescan")) { model.refresh() }
                    .buttonStyle(CapsuleButtonStyle())
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.amber.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.amber.opacity(0.32), lineWidth: 1)
        )
    }
}

struct LanguageSwitcher: View {
    let lang: AppLanguage
    let onSelect: (AppLanguage) -> Void

    var body: some View {
        HStack(spacing: 3) {
            ForEach(AppLanguage.allCases) { item in
                let selected = item == lang
                Button {
                    onSelect(item)
                } label: {
                    Text(item.shortName)
                        .font(.system(size: 10.5, weight: selected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(selected ? Color.white : Theme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selected ? Theme.accent.opacity(0.85) : Color.white.opacity(0.04))
                        )
                }
                .buttonStyle(.plain)
                .help(item.fullName)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.stroke, lineWidth: 1))
    }
}

struct LogoMarkView: View {
    var size: CGFloat = 38

    var body: some View {
        if let ns = NSImage(named: "LogoMark") {
            Image(nsImage: ns)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(Theme.accentGradient)
                Image(systemName: "computermouse.fill").font(.system(size: size * 0.45)).foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

/// Clean clickable segment pills (no native menu chrome). For Option labels,
/// use plain strings without thousands separators so pills stay narrow.
struct PillSegmented: View {
    let options: [Choice]
    @Binding var selection: Int
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(options) { option in
                let selected = selection == option.id
                Button {
                    selection = option.id
                } label: {
                    Text(option.label)
                        .font(.system(size: compact ? 11 : 12, weight: selected ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Color.white : Theme.textSecondary)
                        .padding(.horizontal, compact ? 8 : 10)
                        .padding(.vertical, compact ? 5 : 7)
                        .frame(maxWidth: compact ? nil : .infinity)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.white.opacity(selected ? 0.0 : 0.05))
                                if selected {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(LinearGradient(colors: [Theme.accent, Theme.violet], startPoint: .leading, endPoint: .trailing))
                                }
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selected ? Theme.accent.opacity(0.65) : Color.white.opacity(0.07), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
