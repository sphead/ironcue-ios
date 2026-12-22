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

struct TrophiesCard: View {
    var body: some View {
        NavigationLink { TrophiesView() } label: { TrophiesCardLabel() }
            .buttonStyle(.plain)
    }
}

struct TrophiesCardLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let t = model.trophies
        Group {
            HStack(spacing: 14) {
                if let latest = t.earned.first {
                    HexMedal(text: latest.def.medal(), tier: latest.def.tier, size: 56)
                } else {
                    HexMedal(text: "1", tier: 0, earned: false, size: 56)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Records and badges")).font(Typo.headline).foregroundStyle(Brand.ink)
                    Text(t.earned.first.map { tr("{0} badges · latest: {1}", t.earned.count, $0.def.title()) } ?? tr("Finish a workout to earn your first badge."))
                        .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Brand.muted)
            }
            .padding(16)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
    }
}

struct TrophiesView: View {
    var body: some View {
        ScrollView { TrophiesContent().padding(16) }
            .background(Brand.page)
            .navigationTitle(tr("Records and badges"))
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Badges, what's next and best lifts (also the Badges section of Progress).
struct TrophiesContent: View {
    @Environment(AppModel.self) private var model
    @State private var open: EarnedBadge?
    @State private var group: MuscleGroup?
    private let gold = Color(red: 0.96, green: 0.72, blue: 0.24)

    var body: some View {
        let t = model.trophies
        let best = model.bestLifts
        Group {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("BADGES")).font(Typo.caps).foregroundStyle(Brand.muted)
                if t.earned.isEmpty {
                    Text(tr("Finish a workout to earn your first badge.")).font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 16) {
                        ForEach(t.earned, id: \.def.id) { b in
                            Button { open = b } label: {
                                VStack(spacing: 6) {
                                    HexMedal(text: b.def.medal(), tier: b.def.tier, size: 92)
                                    Text(b.def.title()).font(Typo.small).foregroundStyle(Brand.ink)
                                        .multilineTextAlignment(.center).lineLimit(2)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(b.def.title())
                        }
                    }
                }
                if !t.next.isEmpty {
                    Text(tr("UP NEXT")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
                    ForEach(t.next, id: \.def.id) { p in
                        HStack(spacing: 12) {
                            HexMedal(text: p.def.medal(), tier: p.def.tier, earned: false, size: 68)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(p.def.title()).font(Typo.body).foregroundStyle(Brand.ink)
                                ProgressView(value: p.fraction)
                                Text(progressText(p)).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                        }
                        .padding(12)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                Text(tr("RECORDS WALL · {0}", best.count)).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
                if best.isEmpty {
                    Text(tr("Your best set on every exercise shows up here.")).font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    let top = RecordsWall.top3(best)
                    if !top.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(top, id: \.exerciseId) { r in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name.uppercased()).font(Typo.caps).foregroundStyle(gold).lineLimit(1)
                                    Text(Units.w(r.weightKg)).font(Typo.number(22)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                                    Text("× \(r.reps)").font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(red: 0.16, green: 0.14, blue: 0.07), in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(red: 0.35, green: 0.28, blue: 0.09)))
                            }
                        }
                    }
                    Toggle(tr("Show my top 3 on my public profile"), isOn: Binding(get: { model.showTopLifts }, set: { model.setShowTopLifts($0) }))
                        .font(Typo.body).tint(Brand.blue)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            PillChip(label: tr("All"), selected: group == nil) { group = nil }
                            ForEach(Radar.axes, id: \.self) { g in PillChip(label: g.label, selected: group == g) { group = g } }
                        }
                    }
                }
                let muscleOf = Dictionary(model.exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
                let now = Int64(Date().timeIntervalSince1970 * 1000)
                ForEach(RecordsWall.list(best, muscleOf: muscleOf, group: group), id: \.exerciseId) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(RecordsWall.isNew(r, now: now) ? "★ " + r.name + " · " + tr("New") : r.name).font(Typo.body).foregroundStyle(Brand.ink)
                            Text(r.bodyweightOnly ? tr("{0} reps · {1}", r.reps, dayText(r.at))
                                 : tr("{0} × {1} · est. max {2} · {3}", Units.w(r.weightKg), r.reps, Units.w(r.bestMaxKg), dayText(r.at)))
                                .font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        ShareImageButton(title: r.name, compact: true) { StoryCard(kind: .record(r)) }
                    }
                    .padding(.leading, 16).padding(.vertical, 8).padding(.trailing, 8)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .sheet(item: Binding(get: { open.map { BadgeBox(b: $0) } }, set: { open = $0?.b })) { box in
            BadgeSheet(b: box.b)
        }
    }

    private func progressText(_ p: BadgeProgress) -> String {
        switch p.def.kind {
        case .volume, .plateClub: return tr("{0} of {1}", Units.whole(p.current), Units.whole(p.target))
        default: return tr("{0} of {1}", Int(p.current), Int(p.target))
        }
    }
}

private struct BadgeBox: Identifiable { let b: EarnedBadge; var id: String { b.def.id } }

struct BadgeSheet: View {
    let b: EarnedBadge
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HexMedal(text: b.def.medal(), tier: b.def.tier, size: 120)
                Text(b.def.title()).font(Typo.jakarta(24, .heavy)).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
                Text(b.def.description()).font(Typo.body).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
                Text(tr("Earned {0}", dayText(b.earnedAt))).font(Typo.small).foregroundStyle(Brand.muted)
                ShareImageButton(title: b.def.title()) { StoryCard(kind: .badge(b)) }
                Spacer(minLength: 0)
            }
            .padding(24)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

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
