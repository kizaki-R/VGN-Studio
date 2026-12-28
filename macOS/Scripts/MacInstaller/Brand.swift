import SwiftUI

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

let accent = LinearGradient(colors: [Color(0x416FF5), Color(0x7454EA)],
                            startPoint: .leading, endPoint: .trailing)
let detail = Color(0xB1BFDA)

struct Brand: View {
    let logo: NSImage
    let version: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(0x102650), Color(0x090F26), Color(0x251C54)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(0x386FFF).opacity(0.48), .clear],
                           center: UnitPoint(x: 0.5, y: 0.43), startRadius: 60, endRadius: 235)
            Canvas { ctx, size in
                let center = CGPoint(x: 176, y: 224)
                for i in 1...150 {
                    let p = CGPoint(x: (i * 173 * i + i * 41) % 353, y: (i * 89 + i * i) % 521)
                    let r: CGFloat = i % 9 == 0 ? 2 : 1
                    ctx.fill(Path(ellipseIn: CGRect(origin: p, size: CGSize(width: r, height: r))),
                             with: .color(Color(0x92D6FF).opacity(0.25 + Double(i % 5) / 10)))
                }
                for r: CGFloat in [174, 198, 226, 263] {
                    let ring = CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r)
                    ctx.stroke(Path(ellipseIn: ring), with: .color(Color(0x679DFF).opacity(0.23)), lineWidth: 0.8)
                }
                for i in 0..<180 {
                    let angle = Double(i) * .pi / 90
                    func point(_ r: Double) -> CGPoint {
                        CGPoint(x: center.x + cos(angle)*r, y: center.y + sin(angle)*r)
                    }
                    var tick = Path()
                    tick.move(to: point(151))
                    tick.addLine(to: point(i % 15 == 0 ? 165 : i % 5 == 0 ? 159 : 155))
                    ctx.stroke(tick, with: .color(Color(0x8EDAFF).opacity(i % 5 == 0 ? 0.85 : 0.34)),
                               lineWidth: i % 15 == 0 ? 1.6 : 0.8)
                }
                for i in 0...3 {
                    let y = CGFloat(408 + 7*i)
                    var wave = Path()
                    wave.move(to: CGPoint(x: 0, y: y))
                    wave.addCurve(to: CGPoint(x: 352, y: y-45), control1: CGPoint(x: 100, y: y-90),
                                  control2: CGPoint(x: 230, y: y+65))
                    ctx.stroke(wave, with: .color(Color(0x598CFF).opacity(0.22)), lineWidth: 0.8)
                }
            }
            Image(nsImage: logo).resizable().interpolation(.high).frame(width: 350, height: 350)
                .mask(RadialGradient(stops: [.init(color: .white, location: 0.86),
                                             .init(color: .clear, location: 1)],
                                     center: UnitPoint(x: 0.5, y: 0.472), startRadius: 0, endRadius: 151))
                .position(x: 176, y: 234)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Path { p in
                        for x: CGFloat in [0, 8] {
                            p.move(to: CGPoint(x: x, y: 15))
                            p.addLine(to: CGPoint(x: x+6, y: 0))
                            p.addLine(to: CGPoint(x: x+11, y: 0))
                            p.addLine(to: CGPoint(x: x+5, y: 15))
                            p.closeSubpath()
                        }
                        p.move(to: CGPoint(x: 16, y: 15))
                        p.addLine(to: CGPoint(x: 20, y: 5))
                        p.addLine(to: CGPoint(x: 25, y: 15))
                    }.fill(Color(0xA8CAFF)).frame(width: 25, height: 15)
                    Text("KIZAKI WORKS").font(.system(size: 11, weight: .bold)).tracking(1.5)
                }.foregroundStyle(Color(0xD7E7FF))
                Spacer()
                Text("VGN Studio").font(.system(size: 38, weight: .bold))
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo")
                    Text("macOS  •  Apple Silicon  •  v\(version)")
                }.font(.system(size: 13, weight: .medium)).foregroundStyle(Color(0xC4D6FF))
            }.padding(.top, 42).padding(.bottom, 37)
        }.frame(width: 352, height: 520).clipped()
    }
}
