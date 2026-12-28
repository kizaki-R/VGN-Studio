import SwiftUI
import VGNKit

struct DPIEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: DeviceViewModel
    let stage: Int
    let initial: DragonflyConfig.DPISlot

    @StateObject private var draft: DPIEditDraft

    init(model: DeviceViewModel, stage: Int, initial: DragonflyConfig.DPISlot) {
        self.model = model
        self.stage = stage
        self.initial = initial
        _draft = StateObject(wrappedValue: DPIEditDraft(initial: initial))
    }

    private var validValues: [Int] {
        model.reading?.validDPIValues ?? []
    }

    private var parsedValue: Int? {
        Int(draft.text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var isValid: Bool {
        guard let parsedValue else { return false }
        return validValues.contains(parsedValue) && draft.rgb != nil
    }

    private var previewColor: UInt32 {
        draft.rgb ?? initial.color
    }

    private let presets = [400, 800, 1200, 1600, 3200, 6400, 8000, 16000, 32000]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(format: L10n.text("editDPITitle", lang: model.language), stage + 1))
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.tr("editDPISub"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(CapsuleButtonStyle())
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.tr("dpiValueLabel"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    TextField("1200", text: $draft.text)
                        .textFieldStyle(.plain)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(isValid ? Theme.mint.opacity(0.35) : Theme.amber.opacity(0.36), lineWidth: 1)
                        )
                    Text("DPI")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
                Group {
                    if parsedValue == nil {
                        Label(model.tr("dpiErrNotInt"), systemImage: "info.circle")
                            .foregroundStyle(Theme.textSecondary)
                    } else if validValues.contains(parsedValue ?? 0) {
                        Label(model.tr("dpiOkExact"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.mint)
                    } else {
                        Label(String(format: L10n.text("dpiErrUnrep", lang: model.language), parsedValue ?? 0), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.amber)
                    }
                }
                .font(.system(size: 11.5, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.tr("presetLabel"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(presets.filter { validValues.contains($0) }, id: \.self) { preset in
                        Button {
                            draft.text = "\(preset)"
                        } label: {
                            Text("\(preset)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                        .buttonStyle(CapsuleButtonStyle(prominent: parsedValue == preset))
                    }
                }
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.tr("colorLabel"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    TextField("#RRGGBB", text: $draft.hexText)
                        .accessibilityLabel(model.tr("colorHex"))
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .textFieldStyle(.roundedBorder).frame(width: 122)
                        .foregroundStyle(draft.rgb == nil ? Theme.amber : Theme.textPrimary)
                }
                Text(draft.rgb == nil ? model.tr("invalidHex") : "#RRGGBB")
                    .font(.system(size: 11)).foregroundStyle(draft.rgb == nil ? Theme.amber : Theme.textFaint)
                Spacer()
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(rgb: previewColor))
                    .frame(width: 52, height: 32)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    )
                ColorPicker("", selection: Binding(
                    get: { Color(rgb: previewColor) },
                    set: { if let rgb = $0.rgbHex { draft.hexText = VGNCodec.hexColor(rgb) } }
                ), supportsOpacity: false)
                    .labelsHidden()
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.04)))

            if let localError = draft.localError {
                Label(localError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.amber)
            }

            HStack {
                Text(String(format: L10n.text("currentLabel", lang: model.language), initial.x.map(String.init) ?? "—", VGNCodec.hexColor(initial.color)))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.textFaint)
                Spacer()
                Button(model.tr("cancelBtn")) { dismiss() }
                    .buttonStyle(CapsuleButtonStyle())
                Button(model.tr("applyBtn")) { apply() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(!isValid || !model.editingEnabled)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(
            ZStack {
                Theme.backgroundTop
                LinearGradient(
                    colors: [Theme.accent.opacity(0.06), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
    }

    private func apply() {
        guard let value = parsedValue, validValues.contains(value) else {
            draft.localError = model.tr("localErrEncode")
            return
        }
        guard model.editingEnabled, let rgb = draft.rgb else {
            draft.localError = model.tr("localErrColor")
            return
        }
        draft.localError = nil
        if !(initial.x == value && initial.y == value && initial.color == rgb) {
            model.applyDPIEdit(stage: stage, value: value, rgb: rgb)
        }
        dismiss()
    }
}

/// Reference-type draft so the sheet can use @StateObject (normal property
/// wrapper) instead of the SwiftUI @State macro. The Command Line Tools
/// toolchain used for this project does not ship the SwiftUIMacros plugin.
final class DPIEditDraft: ObservableObject {
    @Published var text: String
    @Published var hexText: String
    var rgb: UInt32? { Self.parseHex(hexText) }

    static func parseHex(_ text: String) -> UInt32? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.utf8.count == 6, value.allSatisfy({ $0.isHexDigit }) else { return nil }
        return UInt32(value, radix: 16)
    }
    @Published var localError: String?

    init(initial: DragonflyConfig.DPISlot) {
        self.text = initial.x.map(String.init) ?? ""
        self.hexText = VGNCodec.hexColor(initial.color)
        self.localError = nil
    }
}
