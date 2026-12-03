import SwiftUI

enum TabSelectionStyle: Int, CaseIterable {
    case off = 0, tide, fusion, chase, silver

    var title: String {
        switch self {
        case .off: return "关闭"
        case .tide: return "玻璃潮汐"
        case .fusion: return "双光融合"
        case .chase: return "三格追光"
        case .silver: return "银白追光"
        }
    }
}

/// A decorative layer. Only the selected tab instantiates an animation.
struct TabSelectionEffect: View {
    let style: TabSelectionStyle
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || reduceMotion)) { timeline in
            let time = reduceMotion ? 0.65 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                Self.draw(style, in: context, size: size, time: time)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func draw(_ style: TabSelectionStyle, in context: GraphicsContext, size: CGSize, time: Double) {
        let bounds = CGRect(origin: .zero, size: size)
        guard bounds.width > 1, bounds.height > 1 else { return }
        let shape = Capsule(style: .circular).path(in: bounds)
        var c = context
        c.clip(to: shape)
        let w = size.width, h = size.height
        switch style {
        case .off: break
        case .tide:
            let phase = time * 2 * .pi / 3.8
            var water = Path()
            water.move(to: CGPoint(x: 0, y: h))
            let steps = max(12, Int(w / 2))
            for index in 0...steps {
                let x = Double(index) / Double(steps)
                let y = 0.62 + 0.24 * sin(x * 6.2 - phase) + 0.09 * cos(x * 8.4 - phase * 0.8)
                water.addLine(to: CGPoint(x: x * w, y: y * h))
            }
            water.addLine(to: CGPoint(x: w, y: h))
            water.closeSubpath()
            c.fill(water, with: .linearGradient(Gradient(colors: [
                Color(red: 0.56, green: 0.63, blue: 1).opacity(0.6),
                Color(red: 0.30, green: 0.87, blue: 0.91).opacity(0.71),
                Color(red: 0.30, green: 0.55, blue: 0.98).opacity(0.67),
                Color(red: 0.69, green: 0.52, blue: 0.95).opacity(0.65)
            ]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
            c.clip(to: water)
            glow(in: c, x: w * (0.5 + 0.43 * sin(phase)), y: h * 0.72,
                 rx: w * 0.32, ry: h * 0.9, color: Color(red: 0.75, green: 1, blue: 0.98))
        case .fusion:
            let phase = time * 2 * .pi / 4.4
            let x = w * (0.5 + 0.33 * sin(phase)), y = h * (0.53 + 0.12 * cos(phase))
            glow(in: c, x: w * (0.5 - 0.30 * sin(phase)), y: h * (0.62 - 0.13 * cos(phase)),
                 rx: w * 0.27, ry: h * 0.84, color: Color(red: 0.82, green: 0.64, blue: 1))
            glow(in: c, x: x, y: y, rx: w * 0.245, ry: h * 0.78,
                 color: Color(red: 0.50, green: 0.96, blue: 0.96))
            glow(in: c, x: x - w * 0.065, y: y - h * 0.28, rx: w * 0.115, ry: h * 0.28,
                 color: .white.opacity(0.75))
        case .chase:
            c.fill(shape, with: .color(Color(red: 0.08, green: 0.15, blue: 0.20)))
            for index in 0..<3 {
                let phase = 2 * .pi * (time / 1.65 - Double(index) / 3)
                let strength = (1 + cos(phase)) / 2
                let height = h * (0.34 + 0.36 * strength)
                let rect = CGRect(x: w * (0.13 + Double(index) * 0.28), y: (h - height) / 2,
                                  width: w * 0.18, height: height)
                c.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(
                    Color(red: 0.40 + 0.60 * strength, green: 0.53 + 0.47 * strength,
                          blue: 0.60 + 0.40 * strength)))
            }
        case .silver:
            let inset = min(1.05, min(w, h) / 4)
            let rect = bounds.insetBy(dx: inset, dy: inset)
            let rim = Capsule(style: .circular).path(in: rect)
            c.stroke(rim, with: .color(.white.opacity(0.16)), lineWidth: 1)
            // Layer nested, increasingly short dashes so each head has one continuous tapered tail.
            let length = 2 * abs(rect.width - rect.height) + .pi * min(rect.width, rect.height)
            let head = (time / 3.65 + 0.18).truncatingRemainder(dividingBy: 1)
            for (offset, intensity) in [(0.0, 1.0), (0.476, 0.65)] {
                for step in 0..<18 {
                    let reach = length * (0.23 - Double(step) * 0.0125)
                    let phase = reach - length * (head + offset)
                    c.stroke(rim, with: .color(.white.opacity(intensity * (0.036 + 0.008 * Double(step)))),
                             style: StrokeStyle(lineWidth: 1.35, lineCap: .round,
                                                dash: [reach, length - reach], dashPhase: phase))
                }
            }
        }
    }

    private static func glow(in context: GraphicsContext, x: CGFloat, y: CGFloat,
                             rx: CGFloat, ry: CGFloat, color: Color) {
        var c = context
        c.translateBy(x: x, y: y)
        c.scaleBy(x: rx, y: ry)
        let gradient = Gradient(stops: [.init(color: color.opacity(0.80), location: 0),
                                       .init(color: color.opacity(0.55), location: 0.48),
                                       .init(color: color.opacity(0), location: 1)])
        c.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
               with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: 1))
    }
}
