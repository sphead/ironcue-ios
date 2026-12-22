import SwiftUI
import RepWiseCore

// MARK: - Hex medal (badges)

/// Medal colours by tier: bronze, silver, gold, blue, purple, black, emerald (same as Android).
let badgeTiers: [UInt32] = [0xC2742F, 0x8A94A6, 0xD4A20B, 0x2563EB, 0x7C3AED, 0x1F2937, 0x059669]
func tierColor(_ tier: Int) -> Color { Color(hex: badgeTiers[min(max(tier, 0), badgeTiers.count - 1)]) }

/// Pointy-top hexagon, the shape of the Ironcue mark.
struct HexShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3
            let pt = CGPoint(x: c.x + r * sin(a), y: c.y - r * cos(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// A badge as a weight plate: iron, bronze, steel, red, gold. Not earned yet: grey and faded.
struct HexMedal: View {
    let text: String
    let tier: Int
    var earned = true
    var size: CGFloat = 64

    /// The five plates, cut from one picture once.
    private static let plates: [UIImage] = {
        guard let url = Bundle.main.url(forResource: "bar_med", withExtension: "webp"), let d = try? Data(contentsOf: url),
              let cg = UIImage(data: d)?.cgImage else { return [] }
        let w = cg.width / 5
        return (0..<5).compactMap { cg.cropping(to: CGRect(x: $0 * w, y: 0, width: w, height: cg.height)).map { UIImage(cgImage: $0) } }
    }()

    var body: some View {
        ZStack {
            let i = min(max(tier, 0), 4)
            if Self.plates.indices.contains(i) {
                Image(uiImage: Self.plates[i]).resizable().interpolation(.high).saturation(earned ? 1 : 0).opacity(earned ? 1 : 0.4)
            }
            Text(text)
                .font(Typo.number(size * (text.count <= 2 ? 0.25 : text.count == 3 ? 0.19 : 0.15)))
                .foregroundStyle(earned ? .white : Brand.muted)
                .lineLimit(1).offset(x: -size * 0.025, y: -size * 0.015)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Your newest badges in one row, on You.
struct BadgeShelf: View {
    @Environment(AppModel.self) private var model
    let all: () -> Void
    var body: some View {
        let t = model.trophies
        RedCard {
            HStack {
                Text(tr("Badges")).font(Typo.headline).foregroundStyle(Brand.ink)
                Spacer()
                Button(tr("See all"), action: all).font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(minHeight: 44)
            }
            if t.earned.isEmpty { Text(tr("Finish a workout to earn your first badge.")).font(Typo.small).foregroundStyle(Brand.muted) }
            else {
                HStack(spacing: 8) {
                    ForEach(t.earned.prefix(5), id: \.def.id) { b in
                        HexMedal(text: b.def.medal(), tier: b.def.tier, size: 54).accessibilityHidden(false).accessibilityLabel(b.def.title())
                    }
                }
            }
        }
    }
}

private func dayText(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
}

// MARK: - Progress tab card + screen

// MARK: - Story-sized share cards (360 × 640 points, rendered at 3× = 1080 × 1920)

struct StoryCard: View {
    enum Kind { case badge(EarnedBadge), record(BestLift), together(names: [String], title: String, subtitle: String)
        case lifter(name: String, username: String, level: Int, program: String?, lifts: [(String, String)]) }
    let kind: Kind

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                LogoMark(size: 40, inverted: true)
                (Text("Iron").foregroundColor(.white) + Text("cue").foregroundColor(Color(hex: 0xFFD5DB)))
                    .font(Typo.jakarta(20, .heavy))
                Spacer()
            }
            .padding(.top, 36)
            Spacer()
            switch kind {
            case .badge(let b):
                ZStack {
                    Circle().fill(.white.opacity(0.18)).frame(width: 226, height: 226)
                    HexMedal(text: b.def.medal(), tier: b.def.tier, size: 220)
                }
                .padding(.bottom, 28)
                Text(tr("BADGE EARNED")).font(Typo.jakarta(13, .heavy)).foregroundStyle(Color(hex: 0xFFD5DB))
                Text(b.def.title()).font(Typo.jakarta(30, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 6)
                Text(b.def.description()).font(Typo.jakarta(16)).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center).padding(.top, 8)
                Text(dayText(b.earnedAt)).font(Typo.jakarta(14)).foregroundStyle(Color(hex: 0xFFD5DB)).padding(.top, 14)
            case .lifter(let name, let username, let level, let program, let lifts):
                Text(tr("Level {0}", level)).font(Typo.jakarta(20, .heavy)).foregroundStyle(Color(hex: 0xFFD5DB))
                Text(name).font(Typo.jakarta(40, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 8)
                Text((["@" + username] + (program.map { [$0] } ?? [])).joined(separator: " · ")).font(Typo.jakarta(15)).foregroundStyle(.white.opacity(0.9)).padding(.top, 6)
                VStack(spacing: 16) {
                    ForEach(Array(lifts.prefix(3).enumerated()), id: \.offset) { _, l in
                        VStack(spacing: 0) {
                            Text(l.0).font(Typo.jakarta(15)).foregroundStyle(.white.opacity(0.9))
                            Text(l.1).font(Typo.number(38)).foregroundStyle(.white)
                        }
                    }
                }
                .padding(.top, 36)
            case .together(let names, let title, let subtitle):
                Text(tr("TRAINED TOGETHER")).font(Typo.jakarta(15, .heavy)).foregroundStyle(Color(hex: 0xFFD5DB))
                Text(([tr("Me")] + names.prefix(5)).joined(separator: " + ")).font(Typo.jakarta(30, .heavy)).foregroundStyle(.white)
                    .multilineTextAlignment(.center).padding(.top, 12)
                Text(title).font(Typo.jakarta(20)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 14)
                Text(subtitle).font(Typo.number(22)).foregroundStyle(Color(hex: 0xFFE3E8)).padding(.top, 8)
                Text(tr("Training live with friends on Ironcue, wherever we are.")).font(Typo.jakarta(15)).foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center).padding(.top, 50)
            case .record(let r):
                Image(uiImage: BarbellArt.now("face")).resizable().scaledToFit().frame(width: 330, height: 200).padding(.bottom, 14)
                Text(tr("PERSONAL RECORD")).font(Typo.jakarta(15, .heavy)).foregroundStyle(Color(hex: 0xFFD5DB))
                Text(r.name).font(Typo.jakarta(32, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 10)
                Text(r.bodyweightOnly ? tr("{0} reps", r.reps) : "\(Fmt.number(Units.toDisplay(r.weightKg))) \(Units.label) × \(r.reps)")
                    .font(Typo.number(76)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 18)
                if !r.bodyweightOnly && r.reps > 1 {
                    Text(tr("Estimated max {0}", Units.w(r.bestMaxKg))).font(Typo.jakarta(18)).foregroundStyle(.white.opacity(0.9)).padding(.top, 6)
                }
                Text(dayText(r.at)).font(Typo.jakarta(14)).foregroundStyle(Color(hex: 0xFFD5DB)).padding(.top, 14)
                Text(tr("Planned by my coach in Ironcue")).font(Typo.jakarta(15)).foregroundStyle(.white.opacity(0.85)).padding(.top, 24)
            }
            Spacer()
            HStack(alignment: .bottom) {
                Spacer().frame(width: 62)
                Spacer()
                Text("ironcue.app").font(Typo.jakarta(14, .heavy)).foregroundStyle(Color(hex: 0xFFE3E8))
                Spacer()
                ShareQR(size: 54)
            }
            .padding(.bottom, 28)
        }
        .padding(.horizontal, 28)
        .frame(width: 360, height: 640)
        .background(BarbellArt.night)
        .environment(\.colorScheme, .light)
    }
}

/// Renders a card to an image and offers the share sheet (Instagram, Facebook, WhatsApp, Messages, …).
struct ShareImageButton<Card: View>: View {
    let title: String
    var compact = false
    @ViewBuilder let card: () -> Card
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Button { ImageShare.present(image, caption: tr("Tracked with Ironcue · ironcue.app")) } label: {
                    if compact {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Brand.link).frame(width: 44, height: 44)
                    } else {
                        Label(tr("Share"), systemImage: "square.and.arrow.up")
                            .font(Typo.headline).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .accessibilityLabel(tr("Share {0}", title))
            } else {
                ProgressView().frame(width: compact ? 44 : nil, height: compact ? 44 : 52)
            }
        }
        .task {
            let renderer = ImageRenderer(content: card())
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}
