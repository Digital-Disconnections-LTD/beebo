import SwiftUI

extension Color {
    static let honey = Color(red: 1, green: 0.78, blue: 0.18)
    static let coral = Color(red: 1, green: 0.52, blue: 0.42)
    static let ink = Color(red: 0.115, green: 0.105, blue: 0.135)
}

struct Waveform: View {
    let level: Float
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !active || reduceMotion)) { context in
            let clock = active && !reduceMotion ? context.date.timeIntervalSinceReferenceDate * 3 : 0
            Canvas { canvas, size in
                let mid = size.height * 0.5
                let ink = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [Color.orange, .honey, Color(red: 1, green: 0.94, blue: 0.74), .honey, .orange]),
                    startPoint: .zero, endPoint: .init(x: size.width, y: 0))
                let count = max(12, Int(size.width / 5.3))
                let pitch = size.width / Double(count)
                for index in 0..<count {
                    let x = Double(index) / Double(count)
                    let volume = active ? 0.23 + 0.96 * Double(level) : 0.94
                    let envelope = pow(sin(.pi * x), 0.85) * (0.48 + 0.37 * sin(14 * x - clock - 2.45))
                    let wave = abs(cos(32 * x + clock * 0.78) + 0.26 * sin(123 * x - clock))
                    let height = min(mid, 1.8 + mid * volume * envelope * wave)
                    let rect = CGRect(x: (Double(index) + 0.22) * pitch, y: mid - height, width: pitch * 0.56, height: height * 2)
                    canvas.opacity = 0.32 + 0.68 * sin(.pi * x)
                    canvas.fill(Path(roundedRect: rect, cornerRadius: pitch / 2), with: ink)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
