import SwiftUI
import AppKit
import VGNKit

struct MainTabBar: View {
    @ObservedObject var model: DeviceViewModel

    private var items: [(Int, String, String)] {
        [
            (0, model.tr("tabOverview"), "square.grid.2x2.fill"),
            (1, model.tr("tabPerf"), "bolt.fill"),
            (2, model.tr("tabDPI"), "scope"),
            (3, model.tr("tabAdvanced"), "slider.horizontal.3"),
            (4, model.tr("tabFirmware"), "cpu"),
        ]
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(items, id: \.0) { item in
                let selected = model.selectedTab == item.0
                Button {
                    model.selectedTab = item.0
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.2)
                            .font(.system(size: 11, weight: .semibold))
                        Text(item.1)
                            .font(.system(size: 12.5, weight: selected ? .bold : .medium, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? Color.white : Theme.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color.white.opacity(selected ? 0 : 0.04))
                            if selected {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(LinearGradient(colors: [Theme.accent, Theme.violet], startPoint: .leading, endPoint: .trailing))
                            }
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(selected ? Color.white.opacity(0.2) : Color.white.opacity(0.06), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))
    }
}

// MARK: - Overview

struct OverviewTabView: View {
    @ObservedObject var model: DeviceViewModel
    @ObservedObject var hud: HUDController
    let reading: VGNDeviceReading

    private var lang: AppLanguage { model.language }

    var body: some View {
        VStack(spacing: 14) {
            OverviewHero(model: model, reading: reading)

            Card(model.tr("commonToggles"), icon: "switch.2") {
                Text(model.tr("hintTipOverview"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textFaint)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible(), spacing: 20)], spacing: 14) {
                    ToggleWithHint(title: model.tr("toggleMS"), subtitle: model.tr("subMS"), hint: Hints.motionSync, isOn: motionBinding, lang: lang)
                        .padding(10).background(boxBG)
                    ToggleWithHint(title: model.tr("toggleAngle"), subtitle: "Angle Correction", hint: Hints.angleCorrection, isOn: angleBinding, lang: lang)
                        .padding(10).background(boxBG)
                    ToggleWithHint(title: model.tr("toggleRipple"), subtitle: "Ripple Control", hint: Hints.ripple, isOn: rippleBinding, lang: lang)
                        .padding(10).background(boxBG)
                    ToggleWithHint(title: model.tr("toggleFPS"), subtitle: model.tr("subFPS"), hint: Hints.fps20k, isOn: fpsBinding, lang: lang)
                        .padding(10).background(boxBG)
                }
                .disabled(!model.editingEnabled)
            }

            Card(model.tr("hudCard"), icon: "pin.fill") {
                HStack(alignment: .center, spacing: 18) {
                    ToggleWithHint(
                        title: model.tr("hudPinTitle"),
                        subtitle: model.tr("hudPinSub"),
                        hint: Hints.hudPin,
                        isOn: pinnedBinding,
                        lang: lang
                    )
                    .frame(maxWidth: .infinity)
                    ToggleWithHint(
                        title: model.tr("hudAutoTitle"),
                        subtitle: model.tr("hudAutoSub"),
                        hint: Hints.hudAuto,
                        isOn: autoPopupBinding,
                        lang: lang
                    )
                    .frame(maxWidth: .infinity)
                    Button {
                        hud.previewNow()
                    } label: {
                        Label(model.tr("hudPreviewBtn"), systemImage: "play.fill")
                    }
                    .buttonStyle(CapsuleButtonStyle(prominent: true))
                    .help(Hints.hudPreviewHint.localized(lang).body)
                }
            }
        }
    }

    private var boxBG: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardInner)
    }

    private var motionBinding: Binding<Bool> { Binding(get: { reading.config.motionSync }, set: { model.setMotionSync($0) }) }
    private var angleBinding: Binding<Bool> { Binding(get: { reading.config.angle }, set: { model.setAngle($0) }) }
    private var rippleBinding: Binding<Bool> { Binding(get: { reading.config.ripple }, set: { model.setRipple($0) }) }
    private var fpsBinding: Binding<Bool> { Binding(get: { (reading.config.fps20k ?? 0) != 0 }, set: { model.setFPS20K($0) }) }
    private var pinnedBinding: Binding<Bool> { Binding(get: { hud.isPinned }, set: { hud.setPinned($0) }) }
    private var autoPopupBinding: Binding<Bool> { Binding(get: { hud.autoPopupOnDPIChange }, set: { hud.autoPopupOnDPIChange = $0 }) }
}

// MARK: - Performance

struct PerformanceTabView: View {
    @ObservedObject var model: DeviceViewModel
    let reading: VGNDeviceReading

    private var lang: AppLanguage { model.language }
    private var ratePills: [Choice] {
        reading.reportRateChoices.map { Choice(id: $0, label: $0 >= 1_000 ? "\($0 / 1_000)K" : "\($0)") }
    }
    private var lodPills: [Choice] {
        reading.lodChoices.map { Choice(id: Int($0.value), label: $0.label.replacingOccurrences(of: " ", with: "")) }
    }
    private var sleepPills: [Choice] {
        reading.sleepTimeChoices.map { Choice(id: Int($0.value), label: $0.label) }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Card(model.tr("cardRateLOD"), icon: "waveform") {
                    VStack(alignment: .leading, spacing: 14) {
                        labeled(model.tr("rateLabel"), hint: Hints.reportRate)
                        PillSegmented(options: ratePills, selection: rateBinding)

                        Divider().overlay(Theme.stroke)
                        labeled(model.tr("lodLabel"), hint: Hints.lod)
                        PillSegmented(options: lodPills, selection: lodBinding)

                        Divider().overlay(Theme.stroke)
                        HStack(spacing: 6) {
                            Text(model.tr("sleepLabel")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                            HintCircle(hint: Hints.sleep, lang: lang)
                            Spacer()
                            Picker("", selection: sleepBinding) {
                                ForEach(sleepPills) { choice in Text(choice.label).tag(choice.id) }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 118)
                        }
                    }
                    .disabled(!model.editingEnabled)
                }
                .frame(maxWidth: .infinity, alignment: .top)

                Card(model.tr("sensorSwitches"), icon: "slider.horizontal.3") {
                    VStack(spacing: 9) {
                        ToggleWithHint(title: model.tr("toggleMS"), subtitle: model.tr("subSyncShort"), hint: Hints.motionSync, isOn: motionBinding, lang: lang)
                        Divider().overlay(Theme.stroke)
                        ToggleWithHint(title: model.tr("toggleAngle"), subtitle: "Angle Correction", hint: Hints.angleCorrection, isOn: angleBinding, lang: lang)
                        Divider().overlay(Theme.stroke)
                        ToggleWithHint(title: model.tr("toggleRipple"), subtitle: "Ripple Control", hint: Hints.ripple, isOn: rippleBinding, lang: lang)
                        Divider().overlay(Theme.stroke)
                        ToggleWithHint(title: model.tr("toggleFPS"), subtitle: model.tr("subFPSPower"), hint: Hints.fps20k, isOn: fpsBinding, lang: lang)
                    }
                    .disabled(!model.editingEnabled)
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }

            Card(model.tr("currentReadout"), icon: "checkmark.seal") {
                HStack(spacing: 12) {
                    Text(String(format: L10n.text("debounceLabel", lang: lang), Int(reading.config.debounceTimeRaw)))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                    HintCircle(hint: Hints.debounce, lang: lang)
                    Spacer()
                    Text(String(format: L10n.text("motionAngleSummary", lang: lang),
                                model.tr(reading.config.motionSync ? "onState" : "offState"),
                                model.tr(reading.config.angle ? "onState" : "offState")))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func labeled(_ title: String, hint: HintText) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
            HintCircle(hint: hint, lang: lang)
        }
    }

    private var rateBinding: Binding<Int> {
        Binding(get: { reading.config.reportRateHz ?? ratePills.first?.id ?? 1000 }, set: { model.setReportRate($0) })
    }
    private var lodBinding: Binding<Int> {
        Binding(get: { Int(reading.config.lodRaw) }, set: { if let v = UInt8(exactly: $0) { model.setLOD(v) } })
    }
    private var sleepBinding: Binding<Int> {
        Binding(get: { Int(reading.config.sleepTimeRaw) }, set: { if let v = UInt8(exactly: $0) { model.setSleepTime(v) } })
    }
    private var motionBinding: Binding<Bool> { Binding(get: { reading.config.motionSync }, set: { model.setMotionSync($0) }) }
    private var angleBinding: Binding<Bool> { Binding(get: { reading.config.angle }, set: { model.setAngle($0) }) }
    private var rippleBinding: Binding<Bool> { Binding(get: { reading.config.ripple }, set: { model.setRipple($0) }) }
    private var fpsBinding: Binding<Bool> { Binding(get: { (reading.config.fps20k ?? 0) != 0 }, set: { model.setFPS20K($0) }) }
}

// MARK: - DPI

struct DPITabPage: View {
    @ObservedObject var model: DeviceViewModel
    let reading: VGNDeviceReading
    let onEdit: (Int) -> Void

    private var lang: AppLanguage { model.language }
    private var stageIndices: [Int] {
        Array(0..<min(max(reading.config.maxDPIStages, 1), min(8, reading.config.dpis.count)))
    }

    var body: some View {
        VStack(spacing: 12) {
            Card(model.tr("cardDPISegments"), icon: "scope") {
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(model.tr("enabledStages")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                            HintCircle(hint: Hints.dpiStages, lang: lang)
                        }
                        Picker("", selection: Binding(get: { reading.config.maxDPIStages }, set: { model.setStageCount($0) })) {
                            ForEach(1...8, id: \.self) { Text(String(format: L10n.text("stagesUnit", lang: lang), $0)).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.menu).frame(width: 96)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.tr("currentStage")).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                        Picker("", selection: Binding(get: { reading.config.currentDPIIndex }, set: { model.setActiveDPI($0) })) {
                            ForEach(stageIndices, id: \.self) { Text(String(format: L10n.text("stageOption", lang: lang), $0 + 1)).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.menu).frame(width: 96)
                    }

                    HStack(spacing: 8) {
                        Button {
                            model.addDPIStage()
                        } label: {
                            Label(model.tr("addStageBtn"), systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(CapsuleButtonStyle(prominent: reading.config.maxDPIStages < 8))
                        .disabled(reading.config.maxDPIStages >= 8 || !model.editingEnabled)
                        HintCircle(hint: Hints.addStage, lang: lang)

                        Button {
                            model.removeLastDPIStage()
                        } label: {
                            Label(model.tr("removeStageBtn"), systemImage: "minus.circle")
                        }
                        .buttonStyle(CapsuleButtonStyle())
                        .disabled(reading.config.maxDPIStages <= 1 || !model.editingEnabled)
                    }

                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    Text(model.tr("dpiHintSide")).font(.system(size: 10.5)).foregroundStyle(Theme.textFaint)
                    HintCircle(hint: Hints.dpiValue, lang: lang)
                    Spacer()
                }
            }
            .disabled(!model.editingEnabled)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 10) {
                ForEach(stageIndices, id: \.self) { index in
                    stageCard(index)
                }
            }
        }
    }

    private func stageCard(_ index: Int) -> some View {
        let slot = reading.config.dpis[index]
        let isActive = reading.config.currentDPIIndex == index
        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("\(index + 1)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(isActive ? Color.white : Theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(isActive ? Theme.accent : Color.white.opacity(0.08)))
                Text(slot.x.map { "\($0) DPI" } ?? "—")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                if isActive { SmallPill(text: model.tr("inUsePill"), color: Theme.mint) }
                Spacer()
                Button {
                    onEdit(index)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help(model.tr("editTip"))
            }
            HStack {
                Circle().fill(Color(rgb: slot.color)).frame(width: 10, height: 10)
                Text(VGNCodec.hexColor(slot.color))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button(isActive ? model.tr("currentUsing") : model.tr("switchToStage")) { model.setActiveDPI(index) }
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .buttonStyle(.plain)
                    .foregroundStyle(isActive ? Theme.textFaint : Theme.accent)
                    .disabled(isActive || !model.editingEnabled)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isActive ? Theme.accent.opacity(0.11) : Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isActive ? Theme.accent.opacity(0.45) : Theme.stroke, lineWidth: 1)
        )
        .disabled(!model.editingEnabled)
    }
}

// MARK: - Advanced

struct AdvancedTabPage: View {
    @ObservedObject var model: DeviceViewModel
    let reading: VGNDeviceReading

    private var lang: AppLanguage { model.language }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Card(model.tr("cardAngle"), icon: "angle") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(model.tr("angleTuneVal")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                            HintCircle(hint: Hints.angleTuneValue, lang: lang)
                            Spacer()
                        }
                        HStack(spacing: 12) {
                            Spacer()
                            Button { model.setAngleTune(max(-30, (reading.config.angleTune ?? 0) - 1)) } label: {
                                Image(systemName: "minus").frame(width: 22, height: 22)
                            }
                            .buttonStyle(CapsuleButtonStyle()).disabled((reading.config.angleTune ?? 0) <= -30)
                            Text("\(reading.config.angleTune ?? 0)°")
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(width: 62)
                            Button { model.setAngleTune(min(30, (reading.config.angleTune ?? 0) + 1)) } label: {
                                Image(systemName: "plus").frame(width: 22, height: 22)
                            }
                            .buttonStyle(CapsuleButtonStyle()).disabled((reading.config.angleTune ?? 0) >= 30)
                            Spacer()
                        }
                    }
                    Divider().overlay(Theme.stroke)
                    ToggleWithHint(
                        title: model.tr("angleTuneEnableTitle"),
                        subtitle: model.tr("angleTuneEnableSub"),
                        hint: Hints.angleTuneState,
                        isOn: Binding(get: { reading.config.angleTuneState == 1 }, set: { model.setAngleTuneState($0) }),
                        lang: lang
                    )
                }
                .disabled(!model.editingEnabled)
            }
            .frame(maxWidth: .infinity, alignment: .top)

            Card(model.tr("cardDeviceInfo"), icon: "cpu") {
                VStack(spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                        InfoTile(label: model.tr("lblModel"), value: reading.modelDisplayName)
                        InfoTile(label: model.tr("lblConnection"), value: reading.connectionText(model.language))
                        InfoTile(label: model.tr("lblFw"), value: reading.deviceVersion ?? "—", monospaced: true)
                        InfoTile(label: model.tr("lblDongleFw"), value: reading.dongleVersion ?? "—", monospaced: true)
                        InfoTile(label: "USB ID", value: String(format: "%04X:%04X", 0x391D, reading.productID), monospaced: true)
                        InfoTile(label: model.tr("lblMaxDPI"), value: "\(reading.dpiMax) DPI")
                    }
                    Divider().overlay(Theme.stroke)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.tr("lastBackup"))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                        Text(model.lastBackupPath ?? model.tr("noBackupYet"))
                            .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.textFaint)
                            .lineLimit(2).truncationMode(.middle)
                        HStack {
                            Button(model.tr("backupNow")) { model.saveSnapshot() }
                                .disabled(!model.editingEnabled)
                            if let path = model.lastBackupPath {
                                Button(model.tr("showInFinder")) {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                                }
                            }
                        }
                        .buttonStyle(CapsuleButtonStyle())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}
