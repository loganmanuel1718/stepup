import SwiftUI
import StepCore

extension Color {
    static let ink = Color(nsColor: .labelColor)
    static let surface = Color(nsColor: .textBackgroundColor)
    static let panel = Color(nsColor: .controlBackgroundColor)
    static let line = Color.primary.opacity(0.105)
    static let cobalt = Color(red: 0.22, green: 0.33, blue: 0.96)
    static let swatches: [Color] = [.cobalt, Color(red: 0.46, green: 0.23, blue: 0.91),
        Color(red: 0, green: 0.54, blue: 0.53), Color(red: 0.85, green: 0.31, blue: 0.12),
        Color(red: 0.81, green: 0.19, blue: 0.43)]
}
extension Bottle {
    var tint: Color { Color.swatches.indices.contains(color) ? Color.swatches[color] : .cobalt }
}

struct BrandMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [.cobalt, Color(red: 0.15, green: 0.15, blue: 0.75)], startPoint: .top, endPoint: .bottom))
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.6).fill(.white.opacity(0.6 + Double(i) * 0.2))
                        .frame(width: 5, height: CGFloat(8 + i * 6))
                }
            }.transformEffect(.init(a: 1, b: 0, c: -0.2, d: 1, tx: 2, ty: 0))
        }.frame(width: 34, height: 34)
    }
}

/// A stack of glass panes on an isometric grid. Drawn at the window's backing resolution.
struct BottleArtwork: View {
    let tint: Color
    var body: some View {
        GeometryReader { frame in
            ZStack(alignment: .trailing) {
                LinearGradient(colors: [tint, tint, tint.opacity(0.72)], startPoint: .leading, endPoint: .trailing)
                    .background(.black)
                RadialGradient(colors: [Color.white.opacity(0.26), .clear],
                               center: UnitPoint(x: 0.77, y: 0), startRadius: 0, endRadius: 290)
                Canvas { context, size in
                    let center = CGPoint(x: size.width - 168, y: size.height / 2)
                    context.translateBy(x: center.x, y: center.y)
                    let s = min(size.height / 181, 1.25)
                    context.scaleBy(x: s, y: s)
                    var grid = Path()
                    for i in -14...14 {
                        let y = CGFloat(i) * 22
                        grid.move(to: CGPoint(x: -400, y: y - 194))
                        grid.addLine(to: CGPoint(x: 260, y: y + 126))
                        grid.move(to: CGPoint(x: -400, y: y + 194))
                        grid.addLine(to: CGPoint(x: 260, y: y - 126))
                    }
                    context.stroke(grid, with: .color(.white.opacity(0.14)), lineWidth: 0.7)
                    for i in -6...4 {
                        for j in -4...4 where (i + j).isMultiple(of: 2) {
                            let x = CGFloat(i) * 45.375
                            let y = CGFloat(j) * 44
                            context.fill(Path(ellipseIn: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8)),
                                         with: .color(.white.opacity(0.6)))
                        }
                    }
                    for i in 0...2 {
                        let offset = CGFloat(2 - i) * 24 - 23
                        let transform = CGAffineTransform(a: 0.85, b: 0.412, c: -0.85, d: 0.412, tx: 0, ty: offset)
                        let tile = Path(roundedRect: CGRect(x: -62, y: -62, width: 124, height: 124), cornerRadius: 14)
                            .applying(transform)
                        context.drawLayer { ctx in
                            ctx.addFilter(.shadow(color: .black.opacity(0.24), radius: 11, x: 0, y: 12))
                            ctx.fill(tile.offsetBy(dx: 0, dy: 6), with: .color(tint.opacity(0.95)))
                        }
                        for j in (1...6).reversed() {
                            context.fill(tile.offsetBy(dx: 0, dy: CGFloat(j)),
                                         with: .linearGradient(Gradient(colors: [.white.opacity(0.21), tint, .white.opacity(0.55), tint]),
                                                               startPoint: CGPoint(x: -96, y: offset), endPoint: CGPoint(x: 96, y: offset)))
                        }
                        let fill: [Color] = i == 2 ? [.white.opacity(0.85), .white.opacity(0.15), .white.opacity(0.55)]
                            : [.white.opacity(0.12), tint, .white.opacity(0.18)]
                        context.fill(tile, with: .linearGradient(Gradient(colors: fill), startPoint: CGPoint(x: -44, y: offset - 45), endPoint: CGPoint(x: 43, y: offset + 49)))
                        context.stroke(tile, with: .color(.white.opacity(i == 2 ? 0.95 : 0.55)), lineWidth: 1.2)
                        if i == 2 {
                            for x in [-29.0, 2.0] {
                                for y in [-29.0, 2.0] {
                                    let pane = Path(roundedRect: CGRect(x: x, y: y, width: 27, height: 27), cornerRadius: 1.5)
                                    context.fill(pane.applying(transform), with: .color(.white.opacity(0.96)))
                                }
                            }
                        }
                    }
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.32),
                    .init(color: .black, location: 0.7)], startPoint: .leading, endPoint: .trailing))
            }
        }.accessibilityHidden(true)
    }
}

struct AppGlyph: View {
    let kind: Glyph
    var size: CGFloat = 52
    var body: some View {
        ZStack {
            switch kind {
            case .terminal:
                RoundedRectangle(cornerRadius: 11)
                    .fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.3), lineWidth: 1))
                Text(">_").font(.system(size: 26, weight: .medium, design: .monospaced)).foregroundStyle(.white).offset(y: -2)
            case .files:
                Image(systemName: "folder.fill").font(.system(size: 45))
                    .foregroundStyle(LinearGradient(colors: [.orange, .yellow], startPoint: .bottom, endPoint: .top))
                RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 41, height: 25)
                RoundedRectangle(cornerRadius: 5).fill(LinearGradient(colors: [Color(red: 1, green: 0.87, blue: 0.39), .orange], startPoint: .top, endPoint: .bottom))
                    .frame(width: 52, height: 29).offset(y: 5)
            case .wordpad, .notepad:
                let pad = kind == .notepad
                let color: Color = pad ? .cyan : .indigo
                RoundedRectangle(cornerRadius: 7).fill(color.gradient).frame(width: 41, height: 49)
                RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 35, height: 38).offset(y: 2)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().fill(color.opacity(0.52)).frame(width: i == 4 ? 15 : 26, height: 1.5)
                    }
                }.offset(y: 3)
                if pad {
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { _ in Capsule().fill(Color(white: 0.29)).frame(width: 3, height: 8) }
                    }.offset(y: -22)
                } else {
                    Image(systemName: "pencil").font(.system(size: 33, weight: .bold))
                        .foregroundStyle(Color.orange.gradient).shadow(color: .black.opacity(0.15), radius: 1).offset(x: 10, y: 8)
                }
            default:
                let color: Color = kind == .installer ? .orange : kind == .link ? .teal : .cobalt
                RoundedRectangle(cornerRadius: 12).fill(color.gradient)
                Image(systemName: kind == .installer ? "shippingbox.fill" : kind == .link ? "arrow.up.forward.app" : "macwindow")
                    .font(.system(size: 27, weight: .medium)).foregroundStyle(.white)
            }
        }
        .frame(width: 52, height: 52)
        .shadow(color: .black.opacity(0.14), radius: 2, y: 2)
        .scaleEffect(size / 52)
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct BorderCard: ViewModifier {
    @State private var hover = false
    func body(content: Content) -> some View {
        content
            .background(hover ? Color.cobalt.opacity(0.045) : Color.panel.opacity(0.32), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(hover ? Color.cobalt.opacity(0.45) : Color.line))
            .onHover { hover = $0 }
    }
}

struct QuietButton: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 11).frame(height: 31)
            .background(.primary.opacity(configuration.isPressed ? 0.12 : hover ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 8))
            .onHover { hover = $0 }
    }
}
