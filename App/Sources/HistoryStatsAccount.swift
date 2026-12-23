import SwiftUI
import Charts
import RepWiseCore

// MARK: - History

// MARK: - Advanced charts (Pro)

struct AdvancedChartsCard: View {
    @Environment(AppModel.self) private var model
    let stats: StatsState
    @State private var exerciseId: Int64?
    @State private var metric: ChartMetric = .heaviest
    @State private var range: ChartRange = .quarter
    @State private var muscle: Muscle = .chest

    private var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    var body: some View {
        let id = exerciseId.flatMap { e in stats.tracked.first { $0.id == e }?.id } ?? stats.tracked.first?.id
        VStack(alignment: .leading, spacing: 14) {
            if let id {
                liftChart(id)
                repMaxes(id)
            }
            weeklyMuscle
            calendar
        }
    }

    private func display(_ v: Double) -> Double { metric.isWeight ? Units.toDisplay(v) : v }
    private func text(_ v: Double, _ m: ChartMetric) -> String {
        switch m {
        case .mostReps: return tr("{0} reps", Int(v))
        case .volume: return Units.whole(v)
        default: return Units.w(v)
        }
    }

    private func liftChart(_ id: Int64) -> some View {
        let pts = AdvancedCharts.series(model.completedSets, exerciseId: id, metric: metric, range: range, now: now)
        return Card {
            HStack {
                Text(tr("Advanced charts")).font(Typo.headline)
                ProBadge()
            }
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(stats.tracked) { e in Chip(e.name, e.id == id) { exerciseId = e.id } } } }
            Chips(options: ChartMetric.allCases.map { ($0, $0.label) }, selected: { $0 == metric }) { metric = $0 }
            Segments(options: ChartRange.allCases.map { ($0, $0.label) }, selected: range) { range = $0 }
            if pts.count < 2 {
                Text(tr("Not enough sessions in this range yet. Try a longer range.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Chart(pts, id: \.timestamp) { p in
                    let d = Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)
                    if metric == .volume {
                        BarMark(x: .value(tr("Date"), d, unit: .day), y: .value(metric.label, display(p.value)))
                            .foregroundStyle(Brand.link)
                    } else {
                        LineMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.link).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        PointMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.link)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: metric == .volume))
                .chartYAxisLabel(metric.isWeight ? Units.label : tr("reps"))
                .frame(height: 190)
                let first = pts.first!.value, last = pts.last!.value
                let pct = first > 0 ? Int(((last - first) / first * 100).rounded()) : 0
                Text(tr("In this range: {0} → {1} ({2}{3}%)", text(first, metric), text(last, metric), pct >= 0 ? "+" : "", pct))
                    .font(Typo.small).foregroundStyle(pct >= 0 ? Brand.up : Brand.down)
            }
        }
    }

    @ViewBuilder private func repMaxes(_ id: Int64) -> some View {
        let rm = AdvancedCharts.repMaxes(model.completedSets, exerciseId: id, now: now)
        if !rm.isEmpty {
            Card {
                Text(tr("Your rep maxes")).font(Typo.headline)
                Text(tr("Estimated from your best set in the last 90 days.")).font(Typo.small).foregroundStyle(Brand.muted)
                let top = max(rm.map(\.kg).max() ?? 1, 1)
                ForEach(rm, id: \.reps) { r in
                    HStack(spacing: 8) {
                        Text(r.reps == 1 ? tr("1 rep") : tr("{0} reps", r.reps)).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(width: 70, alignment: .leading)
                        Meter(part: r.kg / top)
                        Text(Units.w(r.kg)).font(Typo.number(24)).foregroundStyle(Brand.ink).frame(width: 84, alignment: .trailing)
                    }
                    .frame(minHeight: 36).accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var weeklyMuscle: some View {
        let pts = AdvancedCharts.weeklySets(model.completedSets, exercises: model.exercises, muscle: muscle, now: now)
        return Card {
            Text(tr("Weekly sets per muscle")).font(Typo.headline)
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(Muscle.allCases, id: \.self) { m in Chip(m.label, m == muscle) { muscle = m } } } }
            Chart {
                ForEach(pts, id: \.timestamp) { p in
                    BarMark(x: .value(tr("Week"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000), unit: .weekOfYear),
                            y: .value(tr("Sets"), p.value))
                        .foregroundStyle(p.timestamp == pts.last?.timestamp ? Brand.blue : p.value >= Double(stats.weeklyTarget) ? Brand.up.opacity(0.55) : Brand.blue.opacity(0.35))
                }
                RuleMark(y: .value(tr("Target"), Double(stats.weeklyTarget)))
                    .foregroundStyle(Brand.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
            }
            .frame(height: 160)
            Text(tr("Last 12 weeks. Dashed line: your target of about {0} sets a week.", stats.weeklyTarget))
                .font(Typo.small).foregroundStyle(Brand.muted)
        }
    }

    private var calendar: some View {
        let cal = AdvancedCharts.calendar(model.completedSets, now: now)
        let weeks = cal.days.count / 7
        let total = cal.days.filter { $0 > 0 }.count
        return Card {
            Text(tr("Training calendar")).font(Typo.headline)
            Text(tr("{0} training days in the last {1} weeks", total, weeks)).font(Typo.small).foregroundStyle(Brand.muted)
            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let v = cal.days[w * 7 + d]
                            RoundedRectangle(cornerRadius: 3)
                                .fill(v < 0 ? Color.clear : (v == 0 ? Brand.divider : Brand.blue.opacity(v > 1 ? 1 : 0.75)))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("{0} training days in the last {1} weeks", total, weeks))
            Text(tr("Columns are weeks, Monday at the top.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}

// MARK: - Account

/// A choice chip that's at least 44 pt tall.
struct PillChip: View {
    let label: String, selected: Bool
    let action: () -> Void
    var body: some View { Chip(label, selected, action: action) }
}

