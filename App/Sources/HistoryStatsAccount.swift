import SwiftUI
import Charts
import RepWiseCore

// MARK: - History

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var toDelete: HistoryItem?
    @State private var calendar = false

    private var byMonth: [(month: Date, items: [HistoryItem])] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: model.history) { item in
            cal.dateInterval(of: .month, for: Date(timeIntervalSince1970: Double(item.workout.startedAt) / 1000))!.start
        }
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!.sorted { $0.workout.startedAt > $1.workout.startedAt }) }
    }

    var body: some View {
        Group {
            Group {
                if model.history.isEmpty {
                    ContentUnavailableView(tr("Your history"), systemImage: "clock.arrow.circlepath",
                                           description: Text(tr("Finished workouts will show up here.")))
                } else {
                    VStack(spacing: 0) {
                        Picker("", selection: $calendar) {
                            Text(tr("List")).tag(false)
                            Text(tr("Calendar")).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        if calendar {
                            HistoryCalendarView()
                        } else {
                            List {
                                ForEach(byMonth, id: \.month) { group in
                                    Section(tr("{0} · {1} workouts", monthTitle(group.month), group.items.count)) {
                                        ForEach(group.items) { item in
                                            NavigationLink { WorkoutDetailView(workoutId: item.id) } label: { HistoryRowView(item: item) }
                                                .swipeActions {
                                                    Button(tr("Delete workout"), role: .destructive) { toDelete = item }
                                                }
                                        }
                                    }
                                }
                            }
                            .listStyle(.plain)
                        }
                    }
                }
            }
            .alert(tr("Delete workout?"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button(tr("Cancel"), role: .cancel) { toDelete = nil }
                Button(tr("Delete"), role: .destructive) {
                    if let id = toDelete?.id { model.deleteWorkout(id) }
                    toDelete = nil
                }
            } message: {
                Text(tr("This also removes it from your stats and the coach's history."))
            }
        }
    }
}

func monthTitle(_ d: Date) -> String {
    let cal = Calendar.current
    let same = cal.component(.year, from: d) == cal.component(.year, from: Date())
    return same ? d.formatted(.dateTime.month(.wide)) : d.formatted(.dateTime.month(.wide).year())
}

/// One short row: date, title, time · sets · first two exercises (+ how many more).
struct HistoryRowView: View {
    let item: HistoryItem

    var body: some View {
        let date = Date(timeIntervalSince1970: Double(item.workout.startedAt) / 1000)
        let top = item.exercises.prefix(2).joined(separator: ", ")
        let more = item.exercises.count - 2
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(Typo.small).foregroundStyle(Brand.muted)
                Text(date.formatted(.dateTime.day())).font(Typo.headline)
            }
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.workout.title).font(Typo.label).lineLimit(1)
                Text(tr("{0} min · {1} sets", item.durationMin, item.setCount) + (top.isEmpty ? "" : " · \(top)") + (more > 0 ? " +\(more)" : ""))
                    .font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// Month grid with training days marked. Tap a day to open its workout.
struct HistoryCalendarView: View {
    @Environment(AppModel.self) private var model
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
    @State private var picked: Date?

    var body: some View {
        let cal = Calendar.current
        let byDay = Dictionary(grouping: model.history) { cal.startOfDay(for: Date(timeIntervalSince1970: Double($0.workout.startedAt) / 1000)) }
        let firstMonth = byDay.keys.min().map { cal.dateInterval(of: .month, for: $0)!.start } ?? month
        let thisMonth = cal.dateInterval(of: .month, for: Date())!.start
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let weekday = cal.component(.weekday, from: month)   // 1 = Sunday
        let lead = (weekday + 5) % 7                           // Monday first
        let count = byDay.keys.filter { cal.isDate($0, equalTo: month, toGranularity: .month) }.reduce(0) { $0 + (byDay[$1]?.count ?? 0) }
        let symbols = cal.veryShortWeekdaySymbols                // Sunday first
        let monday = Array(symbols[1...]) + [symbols[0]]

        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Button { month = cal.date(byAdding: .month, value: -1, to: month)!; picked = nil } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        .disabled(month <= firstMonth).accessibilityLabel(tr("Previous month"))
                    Spacer()
                    Text(monthTitle(month)).font(Typo.headline)
                    Spacer()
                    Button { month = cal.date(byAdding: .month, value: 1, to: month)!; picked = nil } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .disabled(month >= thisMonth).accessibilityLabel(tr("Next month"))
                }
                Text(tr("{0} workouts", count)).font(Typo.small).foregroundStyle(Brand.muted)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(Array(monday.enumerated()), id: \.offset) { _, d in Text(d).font(Typo.small).foregroundStyle(Brand.muted) }
                    ForEach((0..<(lead + days)).map { $0 + 100 }, id: \.self) { j in
                        let i = j - 100
                        if i < lead {
                            Color.clear.frame(height: 40)
                        } else {
                            let date = cal.date(byAdding: .day, value: i - lead, to: month)!
                            let items = byDay[date] ?? []
                            let trained = !items.isEmpty
                            let isToday = cal.isDateInToday(date)
                            Group {
                                if trained, items.count == 1 {
                                    NavigationLink { WorkoutDetailView(workoutId: items[0].id) } label: { dayCell(i - lead + 1, trained: true, today: isToday, selected: false) }
                                } else {
                                    Button { if trained { picked = date } } label: { dayCell(i - lead + 1, trained: trained, today: isToday, selected: picked == date) }
                                        .disabled(!trained)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(trained ? tr("{0}: trained", i - lead + 1) : "\(i - lead + 1)")
                        }
                    }
                }
                if let p = picked, let items = byDay[p], items.count > 1 {
                    ForEach(items) { item in
                        NavigationLink { WorkoutDetailView(workoutId: item.id) } label: { HistoryRowView(item: item) }
                    }
                }
            }
            .padding(16)
        }
    }

    private func dayCell(_ n: Int, trained: Bool, today: Bool, selected: Bool) -> some View {
        Text("\(n)").font(Typo.body)
            .foregroundStyle(selected ? .white : trained ? Brand.blueInk : Brand.muted)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Circle().fill(selected ? Brand.blue : trained ? Brand.blueSoft : .clear))
            .overlay(Circle().stroke(today ? Brand.blue : .clear, lineWidth: 1))
    }
}

enum ProgressTab: CaseIterable {
    case overview, strength, muscles, body, goals, badges
    var title: String {
        switch self {
        case .overview: return tr("Overview")
        case .strength: return tr("Strength")
        case .muscles: return tr("Muscles")
        case .body: return tr("Body")
        case .goals: return tr("Goals")
        case .badges: return tr("Badges")
        }
    }
}

struct StatsView: View {
    @Environment(AppModel.self) private var model
    /// One section on its own (the Progress home's detail screens), without the tab row.
    var only: ProgressTab? = nil
    @State private var selected: Int64?
    @State private var range = 1
    @State private var showPro = false
    @SceneStorage("progressTab") private var tabIndex = 0
    private var tab: ProgressTab {
        get { only ?? ProgressTab.allCases[min(max(tabIndex, 0), ProgressTab.allCases.count - 1)] }
        nonmutating set { tabIndex = ProgressTab.allCases.firstIndex(of: newValue) ?? 0 }
    }

    var body: some View {
        let s = model.stats
        Group {
            VStack(spacing: 0) {
                // Five short tabs instead of one long page.
                if only == nil { ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(ProgressTab.allCases.enumerated()), id: \.offset) { _, t in
                            Button { tab = t } label: {
                                Text(t.title).font(Typo.label)
                                    .padding(.horizontal, 14).frame(minHeight: 36)
                                    .foregroundStyle(tab == t ? Brand.blueInk : Brand.ink)
                                    .background(Capsule().fill(tab == t ? Brand.blueSoft : .clear))
                                    .overlay(Capsule().stroke(tab == t ? .clear : Brand.line))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tab == t ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                } }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case .overview:
                            if s.totalWorkouts > 0 { LevelCard(level: model.xpLevel) }
                            if s.totalWorkouts > 0, let r = model.recap { HighlightsCard(r: r) }
                            HStack(spacing: 10) {
                                tile(tr("Workouts"), "\(s.totalWorkouts)")
                                tile(tr("This week"), "\(s.workoutsThisWeek)")
                                tile(tr("Week volume"), Units.whole(s.volumeThisWeekKg))
                            }
                            if let st = model.streak { StreakCard(s: st) }
                            if let r = s.review { review(r) }
                            Button { tab = .badges } label: { TrophiesCardLabel() }.buttonStyle(.plain)
                        case .badges:
                            TrophiesContent()
                        case .strength:
                            trend(s)
                            if model.pro {
                                AdvancedChartsCard(stats: s)
                            } else if !s.tracked.isEmpty {
                                LockedCard(title: tr("Advanced charts"),
                                           blurb: tr("Heaviest weight, most reps and volume for each lift, rep maxes, weekly sets per muscle and your training calendar.")) { showPro = true }
                            }
                        case .muscles:
                            // Short version (approved Dec 19): the map, the 7/30/90 switch, one sentence and one button. Numbers live on a details screen.
                            BodyBalanceCard(onOpenPro: { showPro = true })
                            NavigationLink {
                                ScrollView {
                                    VStack(spacing: 12) {
                                        muscles(s)
                                        if let r = s.review { shortReview(r) }
                                    }
                                    .padding(16)
                                }
                                .background(Brand.page)
                                .navigationTitle(tr("Details")).navigationBarTitleDisplayMode(.inline)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tr("See details")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                        Text(tr("Sets per muscle and your week")).font(Typo.small).foregroundStyle(Brand.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(Brand.muted)
                                }
                                .padding(14).frame(minHeight: 56)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                            }
                            .buttonStyle(.plain)
                        case .body:
                            BodyCard()
                        case .goals:
                            if model.pro {
                                GoalsCard()
                                if let r = model.recap { RecapCard(r: r) }
                            } else {
                                if let t = ProTeasers.forecast(s) {
                                    LockedCard(title: tr("Plateau forecast"), blurb: t) { showPro = true }
                                }
                                LockedCard(title: tr("Strength goals"), blurb: tr("\"Bench 100 kg by June\" tracking.")) { showPro = true }
                                LockedCard(title: tr("Monthly recap"),
                                           blurb: ProTeasers.recap(model.recap, month: monthName()) ?? tr("Your month in numbers: volume, records, biggest gains.")) { showPro = true }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .background(Brand.page)
            .navigationDestination(isPresented: $showPro) { ProView() }
        }
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted)
            Text(value).font(Typo.number(28)).foregroundStyle(Brand.ink).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
    }

    private func pctChange(_ now: Double, _ before: Double) -> String {
        before > 0 ? "\(Fmt.signedOneDecimal((now - before) / before * 100))%" : "new"
    }

    /// The short week: sessions and volume, and what is under target. No lists.
    private func shortReview(_ r: WeeklyReview) -> some View {
        Card {
            Text(tr("Your week in review")).font(Typo.headline)
            Text(tr("{0}/{1} sessions · {2} volume", r.sessions, r.targetSessions, Units.whole(r.volumeKg)) +
                 (r.prevVolumeKg > 0 ? tr(" ({0} vs last week)", pctChange(r.volumeKg, r.prevVolumeKg)) : "")).font(Typo.body)
            if !r.undertrained.isEmpty {
                Text(tr("Under target: {0}", r.undertrained.map(\.label).joined(separator: ", "))).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
    }

    private func review(_ r: WeeklyReview) -> some View {
        Card {
            Text(tr("Your week in review")).font(Typo.headline)
            Text(tr("{0}/{1} sessions · {2} volume", r.sessions, r.targetSessions, Units.whole(r.volumeKg)) +
                 (r.prevVolumeKg > 0 ? tr(" ({0} vs last week)", pctChange(r.volumeKg, r.prevVolumeKg)) : ""))
                .font(Typo.body)
            if !r.liftChanges.isEmpty {
                Text(tr("Strength changes (estimated max)")).font(Typo.label).padding(.top, 4)
                ForEach(r.liftChanges, id: \.exerciseId) { c in
                    let up = c.now >= c.before
                    Text("\(up ? "▲" : "▼") \(c.name): \(Units.num(c.before)) → \(Units.w(c.now)) (\(pctChange(c.now, c.before)))")
                        .font(Typo.small).foregroundStyle(up ? Brand.up : Brand.down)
                }
            }
            if let t = r.bestSessionTitle, let at = r.bestSessionAt {
                Text(tr("Best session: {0} on {1}", t, dateText(at))).font(Typo.small).foregroundStyle(Brand.muted)
            }
            if !r.undertrained.isEmpty {
                Text(tr("Under target: {0}", r.undertrained.map(\.label).joined(separator: ", "))).font(Typo.small).foregroundStyle(Brand.muted)
            }
            Text(tr("Focus for next week")).font(Typo.label).padding(.top, 4)
            ForEach(r.focus, id: \.self) { Text("• \($0)").font(Typo.small) }
        }
    }

    @ViewBuilder
    private func trend(_ s: StatsState) -> some View {
        Card {
            Text(tr("Strength trend (estimated max)")).font(Typo.headline)
            if s.tracked.isEmpty {
                Text(tr("Log a weighted exercise to see your strength trend.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                let id = selected.flatMap { sel in s.tracked.first { $0.id == sel }?.id } ?? s.tracked[0].id
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(s.tracked) { ex in PillChip(label: ex.name, selected: ex.id == id) { selected = ex.id } }
                    }
                }
                let all = s.e1rmSeries[id] ?? []
                let cutoff: Int64? = [4, 12, nil][range].map { Int64(Date().timeIntervalSince1970 * 1000) - Int64($0) * 7 * 86_400_000 }
                let filtered = cutoff.map { c in all.filter { $0.timestamp >= c } } ?? all
                let pts = filtered.count < 2 && all.count >= 2 ? Array(all.suffix(2)) : filtered
                if pts.count < 2 {
                    Text(tr("Log one more session of this exercise to see a trend.")).font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    Chart(pts, id: \.timestamp) { p in
                        LineMark(x: .value(tr("Date"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                 y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.link)
                        PointMark(x: .value(tr("Date"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                  y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.link)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxisLabel(Units.label)
                    .frame(height: 180)
                    HStack(spacing: 8) {
                        ForEach(Array([tr("4 weeks"), tr("12 weeks"), tr("All")].enumerated()), id: \.offset) { i, l in
                            PillChip(label: l, selected: range == i) { range = i }
                        }
                    }
                    let latest = all.last!.value
                    let best = all.map(\.value).max()!
                    Text(tr("Latest {0} · Best {1}", Units.w(latest), Units.w(best))).font(Typo.small).foregroundStyle(Brand.muted)
                }
                if let f = s.forecasts[id] {
                    if model.pro {
                        Text(forecastText(f)).font(Typo.small).foregroundStyle(Brand.ink)
                    } else {
                        Button(tr("See when you'll hit your next milestone (Pro)")) { showPro = true }.font(Typo.label)
                    }
                }
            }
        }
    }

    private func forecastText(_ f: Forecast) -> String {
        if f.flat { return tr("Trend is flat. If it stays this way the coach will deload; you can also swap to a variation for a few weeks.") }
        let rate = "\(Fmt.signedOneDecimal(Units.toDisplay(f.kgPerWeek))) \(Units.label)"
        if let m = f.milestone, let eta = f.etaMillis {
            return tr("At this pace ({0}/week): {1} estimated max around {2}.", rate, Units.w(m), dateText(eta, .dateTime.month(.abbreviated).day().year()))
        }
        if let m = f.milestone { return tr("At this pace ({0}/week), {1} is more than a year away.", rate, Units.w(m)) }
        return tr("Trend: {0}/week.", rate)
    }

    private func muscles(_ s: StatsState) -> some View {
        Card {
            Text(tr("Sets per muscle, last 7 days")).font(Typo.headline)
            Text(tr("Target ≈ {0} hard sets per muscle per week for your goal.", s.weeklyTarget)).font(Typo.small).foregroundStyle(Brand.muted)
            ForEach(Array(s.weeklySets.enumerated()), id: \.offset) { _, pair in
                let m = pair.0
                let count = pair.1
                HStack(spacing: 10) {
                    Text(m.label).font(Typo.small).frame(width: 84, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Brand.divider)
                            Capsule().fill(Double(count) < Double(s.weeklyTarget) * 0.5 ? Brand.behind : (count >= s.weeklyTarget ? Brand.up : Brand.blue))
                                .frame(width: g.size.width * min(1, Double(count) / Double(max(s.weeklyTarget, 1))))
                        }
                    }
                    .frame(height: 10)
                    Text("\(count)").font(Typo.label).frame(width: 28, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("{0}: {1} of {2} sets", m.label, count, s.weeklyTarget))
            }
        }
    }
}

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
            Picker(tr("Exercise"), selection: Binding(get: { id }, set: { exerciseId = $0 })) {
                ForEach(stats.tracked) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.menu)
            Picker(tr("Chart"), selection: $metric) {
                ForEach(ChartMetric.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker(tr("Range"), selection: $range) {
                ForEach(ChartRange.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            if pts.count < 2 {
                Text(tr("Not enough sessions in this range yet. Try a longer range.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Chart(pts, id: \.timestamp) { p in
                    let d = Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)
                    if metric == .volume {
                        BarMark(x: .value(tr("Date"), d, unit: .day), y: .value(metric.label, display(p.value)))
                            .foregroundStyle(Brand.link)
                    } else {
                        LineMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.link)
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
                HStack(spacing: 0) {
                    ForEach(rm, id: \.reps) { r in
                        VStack(spacing: 2) {
                            Text(tr("{0} RM", r.reps)).font(Typo.caps).foregroundStyle(Brand.muted)
                            Text(Units.num(r.kg)).font(Typo.number(24)).foregroundStyle(Brand.ink)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Text(Units.label).font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var weeklyMuscle: some View {
        let pts = AdvancedCharts.weeklySets(model.completedSets, exercises: model.exercises, muscle: muscle, now: now)
        return Card {
            Text(tr("Weekly sets per muscle")).font(Typo.headline)
            Picker(tr("Muscle"), selection: $muscle) {
                ForEach(Muscle.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            Chart {
                ForEach(pts, id: \.timestamp) { p in
                    BarMark(x: .value(tr("Week"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000), unit: .weekOfYear),
                            y: .value(tr("Sets"), p.value))
                        .foregroundStyle(p.value >= Double(stats.weeklyTarget) ? Brand.up : Brand.blue)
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

/// Which part of settings a page shows (each row on You opens one); `.all` is the old single page.
enum AccountSection: String, Hashable { case all, look, pro, data, help, account
    var title: String {
        switch self {
        case .all: return tr("Settings"); case .look: return tr("Look and units"); case .pro: return tr("Pro and backup")
        case .data: return tr("Your data"); case .help: return tr("Help and legal"); case .account: return tr("Account")
        }
    }
}

struct AccountView: View {
    var section: AccountSection = .all
    @Environment(AppModel.self) private var model
    @State private var csvURL: URL?
    @State private var importing = false
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var deleteError: String?
    @State private var doc: LegalDoc?
    @State private var showSafety = false
    @State private var showHealthCheck = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @State private var appIcon = AppIconChoice.current
    @AppStorage(WorkoutLook.key) private var workoutDark = false
    @AppStorage(HowToCardPref.key) private var howToCards = true
    @State private var sampleMessage: String?
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        let all = section == .all
        List {
            if all || section == .account { Section {
                HStack(spacing: 14) {
                    LogoMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.profile?.displayName ?? model.account?.name ?? tr("Lifter")).font(Typo.headline)
                        Text(accountLine).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .padding(.vertical, 4)
            } }

            if section == .pro {
                Section(tr("Your plan")) {
                    NavigationLink { ProView() } label: { row(model.pro ? tr("Ironcue Pro is on") : tr("Ironcue Pro"), tr("Plans, what's included, manage or restore")) }
                }
                Section(tr("Backup")) { BackupRows() }
            }

            if all { Section(tr("Training")) {
                if let p = model.profile {
                    NavigationLink {
                        ProfileForm(isOnboarding: false, initial: p)
                    } label: {
                        row(tr("Training settings"), tr("Goal, experience, days, equipment, about you"))
                    }
                }
                NavigationLink { PlateCalculatorView() } label: { row(tr("Plate calculator"), tr("Your bar and plates")) }
                NavigationLink { ProView() } label: { row(tr("Ironcue Pro"), tr("Programs, training blocks, goals, ask the coach, forecasts")) }
                if model.account != nil {
                    NavigationLink { InviteView() } label: {
                        let spots = model.invite?.founder.flatMap { $0.number == nil && $0.left > 0 ? $0.left : nil }
                        row(tr("Invite friends"), spots.map { tr("Founding members: {0} of {1} spots left", $0, 100) } ?? tr("Earn Pro when friends train with Ironcue; they get 2 weeks"))
                    }
                }
            } }

            if all || section == .look { Section(all ? tr("App") : tr("Look and units")) {
                HStack {
                    Text(tr("Weight units"))
                    Spacer()
                    UnitSwitch(useLbs: model.useLbs) { model.toggleUnits() }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Appearance"))
                    Picker(tr("Appearance"), selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    // Workout screen: follow the appearance above, or always dark (easier under bright gym lights).
                    Text(tr("Workout screen")).font(Typo.label).padding(.top, 6)
                    Picker(tr("Workout screen"), selection: $workoutDark) {
                        Text(tr("Match phone")).tag(false)
                        Text(tr("Always dark")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(tr("Dark can be easier to read under bright gym lights.")).font(Typo.small).foregroundStyle(Brand.muted)
                    Toggle(tr("How-to pictures for new exercises"), isOn: $howToCards).padding(.top, 4)
                    // Colour
                    Text(tr("Colour")).font(Typo.label).padding(.top, 6)
                    HStack(spacing: 10) {
                        ForEach(AccentPreset.allCases) { c in
                            let on = AccentStore.shared.current == c
                            Button { AccentStore.shared.current = c } label: {
                                Circle().fill(Color(hex: c.values.main))
                                    .frame(width: 40, height: 40)
                                    .overlay { if on { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) } }
                                    .overlay(Circle().stroke(on ? Brand.ink : .clear, lineWidth: 3).padding(-3))
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(c.label)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    // App icon
                    Text(tr("App icon")).font(Typo.label).padding(.top, 6)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(AppIconChoice.allCases) { ic in
                                let on = appIcon == ic
                                Button {
                                    guard UIApplication.shared.supportsAlternateIcons, !on else { return }
                                    UIApplication.shared.setAlternateIconName(ic.iconName) { error in
                                        if error == nil { Task { @MainActor in appIcon = ic } }
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(ic.preview).resizable().frame(width: 56, height: 56)
                                            .clipShape(RoundedRectangle(cornerRadius: 13))
                                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(on ? Brand.blue : .clear, lineWidth: 3))
                                        Text(ic.label).font(Typo.caps).foregroundStyle(on ? Brand.blue : Brand.muted)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ic.label)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                Picker(tr("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
                if all { NotificationSettingsRows() }
            } }

            if all || section == .data { Section(tr("Health and sharing")) {
                AppleHealthRows()
                CardioRows()
                Toggle(isOn: Binding(get: { Telemetry.shared.choice == .yes }, set: { Telemetry.shared.setChoice($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Share usage and crash reports")).font(Typo.body)
                        Text(tr("Anonymous. Turning it off deletes what was sent.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
            } }

            if all { Section(tr("Backup")) { BackupRows() } }

            if all || section == .data { Section(tr("Export and import")) {
                if let url = csvURL {
                    ShareLink(item: url) { row(tr("Export my workouts (CSV)"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                } else {
                    Button { csvURL = model.exportCsvFile() } label: { row(tr("Prepare CSV export"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                }
                Button { importing = true } label: { row(tr("Import workouts (CSV)"), tr("From another app's export, or an Ironcue export")) }
            } }
            if section == .data {
                Section(tr("Health check")) {
                    Button { showHealthCheck = true } label: { row(tr("Retake health check"), tr("Update your answers if your health has changed")) }
                }
            }

            if all || section == .account { Section(tr("Session")) {
                if model.account != nil {
                    Button { confirmSignOut = true } label: { row(tr("Sign out"), tr("Your workouts stay on this iPhone")) }
                } else {
                    Button { model.signOut() } label: { row(tr("Sign in with Apple"), tr("Link your workouts to your Apple Account")) }
                }
            } }

            if all || section == .help { Section(tr("Help, safety and legal")) {
                Link(destination: URL(string: "https://ironcue.app/support/")!) { row(tr("Help and FAQ"), "ironcue.app/support") }
                Link(destination: URL(string: "mailto:\(LegalText.contact)?subject=Ironcue")!) { row(tr("Email support"), LegalText.contact) }
                Button { showSafety = true } label: { row(tr("When to stop"), tr("Warning signs during exercise")) }
                Button { showHealthCheck = true } label: { row(tr("Retake health check"), tr("Update your answers if your health has changed")) }
                Button { doc = .terms } label: { row(tr("Terms of Use"), nil) }
                Button { doc = .privacy } label: { row(tr("Privacy Policy"), nil) }
            } }

            if BuildInfo.isTestBuild && (all || section == .account) {
                Section {
                    Button {
                        let n = model.addSampleWorkouts()
                        sampleMessage = tr("Added {0} sample workouts over the last 8 weeks. See Progress and History.", n)
                    } label: {
                        row(model.hasSampleWorkouts ? tr("Replace sample workouts") : tr("Add sample workouts"),
                            tr("8 weeks of past sessions to try the charts, records and forecasts"))
                    }
                    if model.hasSampleWorkouts {
                        Button(role: .destructive) { model.removeSampleWorkouts(); sampleMessage = tr("Sample workouts removed.") } label: {
                            row(tr("Remove sample workouts"), tr("Your own workouts are kept"))
                        }
                    }
                    if let sampleMessage { Text(sampleMessage).font(Typo.small).foregroundStyle(Brand.up) }
                    Toggle(tr("Pro (testing)"), isOn: Binding(get: { model.testPro }, set: { model.setPro($0) })).font(Typo.body)
                } header: {
                    Text(tr("Testing"))
                } footer: {
                    Text(tr("Only in test builds; hidden in the store version. Logging your own workouts works as usual."))
                }
            }

            if all || section == .account { Section(tr("Danger zone")) {
                Button(role: .destructive) { confirmDelete = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Delete account and all data")).font(Typo.label)
                        Text(tr("Permanently erases everything Ironcue stores and signs you out")).font(Typo.small)
                    }
                }
            } }

            if all || section == .help { Section {
                Text(tr("Ironcue {0} · Not medical advice", version)).font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
                // Required by the RepDB Free Tier License: a visible link in the app's credits.
                Link(tr("Exercise data by RepDB (repdb.co)"), destination: URL(string: "https://repdb.co")!)
                    .font(Typo.small).tint(Brand.link)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear) }
        }
        .navigationTitle(section.title)
        .csvImport(isPresented: $importing)
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .sheet(isPresented: $showSafety) { SafetySheet() }
        .sheet(isPresented: $showHealthCheck) {
            NavigationStack {
                HealthCheckView(onSaved: { showHealthCheck = false })
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { showHealthCheck = false } } }
            }
        }
        .alert(tr("Sign out?"), isPresented: $confirmSignOut) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Sign out")) { model.signOut() }
        } message: {
            Text(tr("Your workouts stay on this iPhone. You'll go back to the sign-in screen."))
        }
        .alert(deleteError ?? "", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        }
        .alert(tr("Delete your account and all data?"), isPresented: $confirmDelete) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete everything"), role: .destructive) {
                Task { deleteError = await model.deleteAccountAndData() }
            }
        } message: {
            Text(tr("This permanently deletes your profile, workouts and feedback from this iPhone, removes your consents and signs you out. It can't be undone."))
        }
    }

    private var accountLine: String {
        var s = model.account != nil ? tr("Signed in with Apple") : tr("Not signed in · data on this iPhone only")
        if let c = model.profile?.createdAt {
            s += tr(" · Member since {0}", dateText(c, .dateTime.month(.abbreviated).year()))
        }
        if model.account != nil, let problem = model.serverSignInProblem { s += "\n" + problem }
        return s
    }

    private func row(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Typo.label).foregroundStyle(Brand.ink)
            if let subtitle { Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}


/// Account → Backup: automatic backup to your Ironcue account (same as Android).
struct BackupRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let b = model.backup
        if model.account == nil {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Sign in to back up")).font(Typo.label).foregroundStyle(Brand.ink)
                Text(tr("Keep your workouts safe if you lose or change your phone")).font(Typo.small).foregroundStyle(Brand.muted)
            }
        } else {
            Toggle(isOn: Binding(get: { b.enabled }, set: { b.setEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Back up automatically")).font(Typo.label).foregroundStyle(Brand.ink)
                    Text(status(b)).font(Typo.small)
                        .foregroundStyle(b.enabled && b.problem != nil && !b.running ? Brand.down : Brand.muted)
                }
            }
            if b.enabled {
                Button { b.syncSoon() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Back up now")).font(Typo.label).foregroundStyle(Brand.ink)
                        Text(tr("Also brings in workouts from your other phones")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .disabled(b.running)
            }
            if b.restoredWorkouts > 0 {
                Text(tr("Restored {0} workouts from your backup.", b.restoredWorkouts)).font(Typo.small).foregroundStyle(Brand.up)
            }
        }
    }

    private func status(_ b: BackupManager) -> String {
        if !b.enabled { return tr("Off. Your workouts are only on this phone.") }
        if b.running { return tr("Backing up…") }
        if let p = b.problem { return p }
        if let t = b.lastSyncAt {
            let mins = Int(Date().timeIntervalSince(t) / 60)
            let when: String
            if mins < 1 { when = tr("just now") }
            else if mins < 60 { when = tr("{0} min ago", mins) }
            else if mins < 24 * 60 { when = tr("{0} h ago", mins / 60) }
            else { when = t.formatted(.dateTime.day().month(.abbreviated)) }
            return tr("Backed up {0}", when)
        }
        return tr("Your workouts will be backed up to your account.")
    }
}


/// A choice chip that's at least 44 pt tall.
struct PillChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(Typo.label).lineLimit(1)
                .foregroundStyle(selected ? Brand.page : Brand.muted)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(selected ? Brand.ink : .clear, in: Capsule())
                .overlay(Capsule().stroke(selected ? .clear : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// TEMPORARY (testing only): remove before the production release, with PostRestore and its strings.
/// "Restore from my posts": brings back workouts you posted that are no longer in your history
/// (for example after reinstalling before they were backed up). Shows what it found and asks first.
struct PostRestoreRow: View {
    @Environment(AppModel.self) private var model
    @State private var loading = false
    @State private var found: [PostRestore.PostWorkout] = []
    @State private var confirm = false
    @State private var message: String?

    var body: some View {
        Button {
            Task { await look() }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Restore workouts from my posts")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("Adds workouts you posted that aren't in your history")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if loading { ProgressView() }
            }
            .frame(minHeight: 44)
        }
        .disabled(loading)
        .alert(tr("Add {0} workouts to your history?", found.count), isPresented: $confirm) {
            Button(tr("Add {0} workouts", found.count)) {
                let n = model.restoreFromPosts(found)
                found = []
                message = tr("Added {0} workouts to your history.", n)
            }
            Button(tr("Cancel"), role: .cancel) { found = [] }
        } message: {
            Text(found.map { Date(timeIntervalSince1970: Double($0.startedAt) / 1000).formatted(date: .abbreviated, time: .omitted) + " · " + $0.title }
                .joined(separator: "\n") + "\n\n" +
                 tr("Each comes back with the right exercises and number of sets. Every set uses that exercise's best set from the post, so totals may be a little higher than what you lifted."))
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(tr("OK"), role: .cancel) { message = nil }
        }
    }

    private func look() async {
        loading = true
        defer { loading = false }
        switch await model.postsMissingFromHistory() {
        case .failed(let m, _): message = m
        case .ok(let list):
            if list.isEmpty { message = tr("All your posted workouts are already in your history.") }
            else { found = list; confirm = true }
        }
    }
}
