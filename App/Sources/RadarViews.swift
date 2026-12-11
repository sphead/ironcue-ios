import SwiftUI
import RepWiseCore

/// One shape on a radar chart. `dashed` = a target outline.
struct RadarSeries {
    var values: [Double]
    var color: Color
    var dashed = false
    var filled = true
}

private struct RadarPolygon: Shape {
    var values: [Double]
    var inset: CGFloat
    func path(in rect: CGRect) -> Path {
        let n = values.count
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2 - inset
        var p = Path()
        for (i, v) in values.enumerated() {
            let a = -Double.pi / 2 + Double(i) * 2 * .pi / Double(n)
            let pt = CGPoint(x: c.x + r * CGFloat(min(max(v, 0), 1) * cos(a)), y: c.y + r * CGFloat(min(max(v, 0), 1) * sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// A spider chart over the six muscle groups.
struct RadarChart: View {
    var series: [RadarSeries]
    var size: CGFloat
    var labels = true
    var labelColor: Color = Brand.muted
    var gridColor: Color = Brand.line
    var description: String

    var body: some View {
        let inset: CGFloat = labels ? 26 : 4
        let n = Radar.axes.count
        ZStack {
            ForEach([0.33, 0.66, 1.0], id: \.self) { k in
                RadarPolygon(values: Array(repeating: k, count: n), inset: inset).stroke(gridColor, lineWidth: 1)
            }
            ForEach(Array(series.enumerated()), id: \.offset) { _, s in
                if s.filled && !s.dashed { RadarPolygon(values: s.values, inset: inset).fill(s.color.opacity(0.22)) }
                RadarPolygon(values: s.values, inset: inset)
                    .stroke(s.color, style: StrokeStyle(lineWidth: s.dashed ? 1.5 : 2.2, lineJoin: .round, dash: s.dashed ? [4, 4] : []))
            }
            if labels {
                ForEach(Array(Radar.axes.enumerated()), id: \.offset) { i, g in
                    let a = -Double.pi / 2 + Double(i) * 2 * .pi / Double(n)
                    let r = size / 2 - inset + 16
                    Text(g.label).font(.system(size: 10, weight: .bold)).foregroundStyle(labelColor)
                        .fixedSize()
                        .offset(x: r * CGFloat(cos(a)), y: r * CGFloat(sin(a)))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }
}

/// Colour dots with names under a radar.
struct RadarKey: View {
    var items: [(Color, String)]
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                HStack(spacing: 6) {
                    Circle().fill(it.0).frame(width: 9, height: 9)
                    Text(it.1).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }
}

private let pink = Color(red: 0xF4 / 255, green: 0x72 / 255, blue: 0xB6 / 255)

/// This week's shape against your target and last week, with a share button (the Sunday recap).
struct WeekRadar: View {
    @Environment(AppModel.self) private var model
    @State private var image: UIImage?

    var body: some View {
        let muscleOf = Dictionary(model.exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let start = Radar.monday(of: now)
        let week: Int64 = 7 * 86_400_000
        let thisWeek = Radar.counts(model.completedSets, muscleOf: muscleOf, from: start, to: start + week)
        let lastWeek = Radar.counts(model.completedSets, muscleOf: muscleOf, from: start - week, to: start)
        let target = Radar.target(daysPerWeek: model.profile?.daysPerWeek ?? 3)
        if thisWeek.values.reduce(0, +) + lastWeek.values.reduce(0, +) > 0 {
            let s = Radar.scaled([thisWeek, lastWeek, target])
            let total = thisWeek.values.reduce(0, +)
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("This week's shape")).font(Typo.label).foregroundStyle(Brand.ink)
                RadarChart(series: [RadarSeries(values: s[2], color: Brand.muted, dashed: true),
                                    RadarSeries(values: s[1], color: pink, filled: false),
                                    RadarSeries(values: s[0], color: Brand.blue)],
                           size: 220,
                           description: Radar.axes.map { "\($0.label) \(thisWeek[$0] ?? 0) / \(target[$0] ?? 0)" }.joined(separator: ", "))
                    .frame(maxWidth: .infinity)
                RadarKey(items: [(Brand.blue, tr("This week")), (pink, tr("Last week")), (Brand.muted, tr("Target"))])
                Text(Radar.compareLine(thisWeek, lastWeek)).font(Typo.small).foregroundStyle(Brand.muted)
                Button(tr("Share my week")) {
                    let r = ImageRenderer(content: WeekShareCard(now: s[0], last: s[1], target: s[2], sets: total))
                    r.scale = 3
                    if let img = r.uiImage { ImageShare.present(img, caption: tr("Tracked with Ironcue · ironcue.app")) }
                }
                .font(Typo.label).foregroundStyle(Brand.link)
            }
        }
    }
}

/// The shareable "My week" card.
struct WeekShareCard: View {
    let now: [Double], last: [Double], target: [Double]
    let sets: Int
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                LogoMark(size: 36, inverted: true)
                Text(tr("Ironcue")).font(Typo.jakarta(20, .heavy)).foregroundStyle(.white)
                Spacer()
            }
            Text(tr("MY WEEK")).font(Typo.caps).foregroundStyle(.white.opacity(0.8)).padding(.top, 10)
            Text(tr("{0} sets", sets)).font(Typo.number(44)).foregroundStyle(.white)
            RadarChart(series: [RadarSeries(values: target, color: .white.opacity(0.8), dashed: true),
                                RadarSeries(values: last, color: pink.opacity(0.9), filled: false),
                                RadarSeries(values: now, color: .white)],
                       size: 260, labelColor: .white, gridColor: .white.opacity(0.3), description: "")
            Text(tr("White: this week · pink: last week · dashed: target")).font(Typo.small).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
            Text("ironcue.app").font(Typo.jakarta(14, .heavy)).foregroundStyle(.white.opacity(0.9)).padding(.top, 6)
        }
        .padding(24)
        .frame(width: 360)
        .background(LinearGradient(colors: [Color(red: 0.23, green: 0.51, blue: 0.96), Color(red: 0.11, green: 0.31, blue: 0.85)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}
