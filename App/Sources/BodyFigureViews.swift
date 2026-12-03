import SwiftUI
import RepWiseCore

/// Shared outlines (100 × 214 units), same as the Android app.
enum BodyShapes {
    static let male = "M50 4 C57 4 61 9 61 16 C61 23 57 28 53 29 L53 33 C60 34 69 35 73 39 C77 43 78 50 79 58 L82 84 C83 92 84 100 84 106 C84 110 81 111 80 107 L76 88 C75 82 73 70 72 62 L71 74 C70 84 70 92 71 100 C73 112 72 126 70 140 L68 170 C67 184 67 196 68 206 C68 211 62 212 61 207 L58 172 C57 162 54 140 51 120 L50 118 L49 120 C46 140 43 162 42 172 L39 207 C38 212 32 211 32 206 C33 196 33 184 32 170 L30 140 C28 126 27 112 29 100 C30 92 30 84 29 74 L28 62 C27 70 25 82 24 88 L20 107 C19 111 16 110 16 106 C16 100 17 92 18 84 L21 58 C22 50 23 43 27 39 C31 35 40 34 47 33 L47 29 C43 28 39 23 39 16 C39 9 43 4 50 4 Z"
    static let female = "M50 5 C56.5 5 60.5 9.5 60.5 16 C60.5 22.5 56.5 27.5 52.5 28.5 L52.5 33 C58 34 65 35 68 39 C72 43 73 50 74 58 L77 84 C78 92 79 100 79 106 C79 110 76 111 75 107 L71 88 C70 82 68 70 67 62 C66.5 69 65 75 64.5 80 C66.5 89 72 97 72 108 C72 122 70 132 69 140 L67 170 C66 184 66 196 67 206 C67 211 61 212 60 207 L57 172 C56 162 54 140 51 122 L50 120 L49 122 C46 140 44 162 43 172 L40 207 C39 212 33 211 33 206 C34 196 34 184 33 170 L31 140 C30 132 28 122 28 108 C28 97 33.5 89 35.5 80 C35 75 33.5 69 33 62 C32 70 30 82 29 88 L25 107 C24 111 21 110 21 106 C21 100 22 92 23 84 L26 58 C27 50 28 43 32 39 C35 35 42 34 47.5 33 L47.5 28.5 C43.5 27.5 39.5 22.5 39.5 16 C39.5 9.5 43.5 5 50 5 Z"
    static let hair = "M38.5 17 C37 7 43 2.5 50 2.5 C57.5 2.5 63 7 61.5 17 C61 13 58 9 50 9 C43 9 39.5 12.5 38.5 17 Z M59 10 C66 13 67 24 63.5 33 C62.5 27 61 21 59.5 17 Z"

    struct Spot { let area: BodyArea; let x: CGFloat; let y: CGFloat; let rx: CGFloat; let ry: CGFloat }

    static let front: [Spot] = [
        Spot(area: .shoulders, x: 29.5, y: 42, rx: 7.5, ry: 6.5), Spot(area: .shoulders, x: 70.5, y: 42, rx: 7.5, ry: 6.5),
        Spot(area: .chest, x: 42, y: 50, rx: 8.5, ry: 6.5), Spot(area: .chest, x: 58, y: 50, rx: 8.5, ry: 6.5),
        Spot(area: .arms, x: 23.5, y: 63, rx: 5, ry: 11), Spot(area: .arms, x: 76.5, y: 63, rx: 5, ry: 11),
        Spot(area: .core, x: 50, y: 74, rx: 9, ry: 15),
        Spot(area: .legs, x: 39.5, y: 128, rx: 8.5, ry: 24), Spot(area: .legs, x: 60.5, y: 128, rx: 8.5, ry: 24),
        Spot(area: .calves, x: 37.5, y: 186, rx: 5, ry: 13), Spot(area: .calves, x: 62.5, y: 186, rx: 5, ry: 13),
    ]
    static let back: [Spot] = [
        Spot(area: .shoulders, x: 29.5, y: 42, rx: 7.5, ry: 6.5), Spot(area: .shoulders, x: 70.5, y: 42, rx: 7.5, ry: 6.5),
        Spot(area: .upperBack, x: 50, y: 42, rx: 14, ry: 7), Spot(area: .back, x: 50, y: 62, rx: 15, ry: 13),
        Spot(area: .armsBack, x: 23.5, y: 63, rx: 5, ry: 11), Spot(area: .armsBack, x: 76.5, y: 63, rx: 5, ry: 11),
        Spot(area: .glutes, x: 43, y: 108, rx: 8.5, ry: 9), Spot(area: .glutes, x: 57, y: 108, rx: 8.5, ry: 9),
        Spot(area: .legsBack, x: 39.5, y: 138, rx: 8, ry: 20), Spot(area: .legsBack, x: 60.5, y: 138, rx: 8, ry: 20),
        Spot(area: .calves, x: 37.5, y: 182, rx: 5.5, ry: 13), Spot(area: .calves, x: 62.5, y: 182, rx: 5.5, ry: 13),
    ]

    /// Parses the absolute M, L, C and Z commands these outlines use.
    static func path(_ d: String) -> Path {
        var p = Path()
        let tokens = d.replacingOccurrences(of: ",", with: " ").split(separator: " ").map(String.init)
        var i = 0
        var cmd: Character = "M"
        func num() -> CGFloat? {
            guard i < tokens.count, let v = Double(tokens[i]) else { return nil }
            i += 1
            return CGFloat(v)
        }
        while i < tokens.count {
            if let c = tokens[i].first, c.isLetter { cmd = c; i += 1; if c == "Z" || c == "z" { p.closeSubpath(); continue } }
            switch cmd {
            case "M":
                guard let x = num(), let y = num() else { return p }
                p.move(to: CGPoint(x: x, y: y)); cmd = "L"
            case "L":
                guard let x = num(), let y = num() else { return p }
                p.addLine(to: CGPoint(x: x, y: y))
            case "C":
                guard let x1 = num(), let y1 = num(), let x2 = num(), let y2 = num(), let x = num(), let y = num() else { return p }
                p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            default:
                return p
            }
        }
        return p
    }

    static let malePath = path(male)
    static let femalePath = path(female)
    static let hairPath = path(hair)
}

/// The body outline scaled into its frame (aspect kept, centred).
private struct BodyOutline: Shape {
    let source: Path
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 100, rect.height / 214)
        let dx = rect.minX + (rect.width - 100 * s) / 2, dy = rect.minY + (rect.height - 214 * s) / 2
        return source.applying(CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: dx, ty: dy))
    }
}

/// Woman or man on the program pictures. Saved on the phone; defaults from the profile's sex.
enum BodyPrefs {
    static let key = "bodyFigure"
    static func woman(stored: String, profileSex: String?) -> Bool {
        switch stored {
        case "woman": return true
        case "man": return false
        default: return profileSex == "F"
        }
    }
}

/// A soft body outline (front or back) with the worked areas glowing blue: bright for the main focus, lighter for the rest.
struct BodyFigure: View {
    let levels: [BodyArea: Int]
    let back: Bool
    let woman: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width / 100, g.size.height / 214)
            let dx = (g.size.width - 100 * s) / 2, dy = (g.size.height - 214 * s) / 2
            let outline = BodyOutline(source: woman ? BodyShapes.femalePath : BodyShapes.malePath)
            ZStack(alignment: .topLeading) {
                outline.fill(scheme == .dark ? Color(hex: 0x3A4150) : Color(hex: 0xD3D9E3))
                if woman { BodyOutline(source: BodyShapes.hairPath).fill(scheme == .dark ? Color(hex: 0x2A2F39) : Color(hex: 0xB7C0CE)) }
                ZStack(alignment: .topLeading) {
                    ForEach(Array((back ? BodyShapes.back : BodyShapes.front).enumerated()), id: \.offset) { _, spot in
                        let lv = levels[spot.area] ?? 0
                        if lv > 0 {
                            Ellipse()
                                .fill(lv >= 2 ? Color(hex: 0x3B82F6) : Color(hex: 0x6EA8FF).opacity(0.75))
                                .frame(width: spot.rx * 2 * s, height: spot.ry * 2 * s)
                                .blur(radius: 1.8 * s)
                                .position(x: dx + spot.x * s, y: dy + spot.y * s)
                        }
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
                .mask(outline)
            }
        }
        .aspectRatio(100.0 / 214.0, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((back ? tr("Back of the body") : tr("Front of the body")) + ": "
                            + (BodyMap.mainText(levels).map { tr("works {0}", $0) } ?? tr("works the whole body")))
    }
}
