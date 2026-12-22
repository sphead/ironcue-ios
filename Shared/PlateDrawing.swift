import SwiftUI

/// The workout plate, drawn the same in the app and in the Home Screen widget.
enum PlateDrawing {
    private static func ink(_ h: UInt32) -> Color { Color(.sRGB, red: Double((h >> 16) & 0xFF) / 255, green: Double((h >> 8) & 0xFF) / 255, blue: Double(h & 0xFF) / 255, opacity: 1) }

    static func face(_ c: inout GraphicsContext, _ size: CGSize, _ q: [Int], _ lit: Int?) {
        let k = min(size.width, size.height) / 400, o = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: o.x - r * k, y: o.y - r * k, width: 2 * r * k, height: 2 * r * k)) }
        c.fill(disc(190), with: .color(ink(0x7D1A2B)))
        c.fill(disc(158), with: .color(ink(0x26090F)))
        let red = GraphicsContext.Shading.linearGradient(Gradient(colors: [ink(0xE2506A), ink(0xB02A40), ink(0x6D1424)]),
                                                         startPoint: CGPoint(x: o.x - 140 * k, y: o.y - 160 * k), endPoint: CGPoint(x: o.x + 140 * k, y: o.y + 160 * k))
        for i in 0..<8 {
            let n = i < q.count ? min(max(q[i], 0), 6) : 0
            let a = Double(i) * .pi / 4 + 0.035, b = Double(i + 1) * .pi / 4 - 0.035
            var p = Path()
            p.addArc(center: o, radius: 152 * k, startAngle: .radians(a), endAngle: .radians(b), clockwise: false)
            p.addArc(center: o, radius: 92 * k, startAngle: .radians(b), endAngle: .radians(a), clockwise: true)
            p.closeSubpath()
            var d = c
            d.opacity = lit == nil || lit == i ? 1 : 0.28
            d.fill(p, with: n > 0 ? red : .color(ink(0x4D4950)))
            for g in 0..<n {
                let r = 92 + (CGFloat(g) + 0.5) * 60 / CGFloat(n), t = min(9, 34 / CGFloat(n))
                func line(_ r: CGFloat) -> Path { var l = Path(); l.addArc(center: o, radius: r * k, startAngle: .radians(a + 0.03), endAngle: .radians(b - 0.03), clockwise: false); return l }
                d.stroke(line(r + t * 0.45), with: .color(ink(0xFF8B9B).opacity(0.75)), lineWidth: 1.6 * k)
                d.stroke(line(r), with: .color(ink(0x4A0D18)), lineWidth: t * k)
            }
        }
    }

    static func rim(_ c: inout GraphicsContext, _ size: CGSize) {
        let k = min(size.width, size.height) / 400, o = CGPoint(x: size.width / 2, y: size.height / 2)
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: o.x - r * k, y: o.y - r * k, width: 2 * r * k, height: 2 * r * k)) }
        let shine = GraphicsContext.Shading.linearGradient(Gradient(stops: [.init(color: ink(0xFF97A6), location: 0), .init(color: ink(0xB52C43), location: 0.3), .init(color: ink(0x5C0F1D), location: 0.62), .init(color: ink(0xCF4057), location: 1)]),
                                                           startPoint: CGPoint(x: o.x - 190 * k, y: o.y - 190 * k), endPoint: CGPoint(x: o.x + 190 * k, y: o.y + 190 * k))
        c.stroke(disc(173), with: shine, lineWidth: 33 * k)
        c.fill(disc(84), with: .color(ink(0x1A070B)))
        c.stroke(disc(84), with: shine, lineWidth: 5 * k)
    }
}
