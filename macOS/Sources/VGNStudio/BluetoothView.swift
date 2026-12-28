import SwiftUI

struct BluetoothView: View {
    @ObservedObject var model: DeviceViewModel
    @ObservedObject var hud: HUDController
    @StateObject private var test = BluetoothActivityTest()
    let battery: BluetoothBattery

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 18) {
                Image(systemName: "computermouse.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 7) {
                    Text("Dragonfly 3 Master").font(.system(size: 24, weight: .bold, design: .rounded))
                    SmallPill(text: "Bluetooth Low Energy", color: Theme.cyan)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.tr("kpiBattery")).font(.callout).foregroundStyle(Theme.textSecondary)
                    Text(battery.display).font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.mint)
                    if let percent = battery.percent {
                        ProgressView(value: Double(percent), total: 100).tint(Theme.mint)
                    }
                }.frame(width: 132, alignment: .leading)
            }
            .padding(26)
            .background(LinearGradient(colors: [Theme.accent.opacity(0.16), Theme.card],
                                       startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.stroke))
            Card(model.tr("btMonitor"), icon: "battery.75percent") {
                HStack(spacing: 16) {
                    Text(model.tr(battery.percent == nil ? "btNoBattery" : "btBatteryInfo"))
                        .foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { hud.previewNow() } label: {
                        Label(model.tr("hudBtn"), systemImage: "rectangle.on.rectangle")
                    }.buttonStyle(CapsuleButtonStyle(prominent: true))
                }
            }
            Card(model.tr("btTestTitle"), icon: "waveform.path.ecg") {
                Text(model.tr("btTestInfo")).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Button {
                        if test.remaining > 0 { test.stop() } else { test.start() }
                    } label: {
                        Text(test.remaining > 0 ? model.tr("btStop", test.remaining) : model.tr("btStart"))
                    }.buttonStyle(CapsuleButtonStyle())
                    if let counts = test.results {
                        Text(model.tr("btCounts", counts.motion, counts.buttons, counts.empty, counts.other))
                            .monospacedDigit().foregroundStyle(Theme.cyan)
                    } else if test.failed {
                        Text(model.tr("btTestFailed")).foregroundStyle(Theme.amber)
                    }
                }
            }
            Card(model.tr("btSettings"), icon: "slider.horizontal.3") {
                Text(model.connectionHint).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .font(.system(size: 13))
        .onDisappear { test.stop() }
    }
}
