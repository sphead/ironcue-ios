import SwiftUI
import RepWiseCore

/// Screens behind the Progress home tiles.
enum ProgressRoute: Hashable {
    case strength, muscles, records, goals, badges, history, body
    case workout(Int64)
}

private func pct(_ now: Double, _ before: Double) -> Int? { before > 0 ? Int(((now - before) / before * 100).rounded()) : nil }

/// Progress tab: a home with this week, four tiles, more, and your last workouts. Each tile opens its own screen.
struct ProgressHub: View {
    @Binding var showHistory: Bool
    @State private var path: [ProgressRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ProgressHomeView(open: { path.append($0) })
                .navigationDestination(for: ProgressRoute.self) { r in
                    switch r {
                    case .strength: StatsView(only: .strength).navigationTitle(tr("Strength")).navigationBarTitleDisplayMode(.inline)
                    case .muscles: StatsView(only: .muscles).navigationTitle(tr("Muscle balance")).navigationBarTitleDisplayMode(.inline)
                    case .goals: StatsView(only: .goals).navigationTitle(tr("Goals and monthly recap")).navigationBarTitleDisplayMode(.inline)
                    case .records: RecordsView(open: { path.append($0) })
                    case .badges: BadgesView()
                    case .history: HistoryView().navigationTitle(tr("History")).navigationBarTitleDisplayMode(.inline)
                    case .body: BodyView()
                    case .workout(let id): WorkoutDetailView(workoutId: id)
                    }
                }
        }
        .onChange(of: showHistory, initial: true) { _, on in
            if on { path = [.history]; showHistory = false }
        }
    }
}

struct ProgressHomeView: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void

    var body: some View {
        let s = model.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                numbersCard
                rows(s)
                HStack {
                    Text(tr("RECENT WORKOUTS")).font(Typo.caps).foregroundStyle(Brand.muted)
                    Spacer()
                    Button(tr("All history")) { open(.history) }.font(Typo.label).frame(minHeight: 44)
                }
                .padding(.top, 4)
                if model.history.isEmpty {
                    Text(tr("Finished workouts will show up here.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                ForEach(model.history.prefix(3)) { h in
                    Button { open(.workout(h.workout.id)) } label: { HistoryRowView(item: h) }
                        .buttonStyle(.plain)
                    Divider().overlay(Brand.divider)
                }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Progress"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .primaryAction) { AccountButton() } }
    }

    /// Three numbers first (workouts, weight lifted, new records this week) and 8 weeks of workouts.
    private var numbersCard: some View {
        var cal = Calendar(identifier: .iso8601); cal.timeZone = .current
        let monday = Int64((cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()).timeIntervalSince1970 * 1000)
        let week: Int64 = 7 * 86_400_000
        let thisWeek = model.history.filter { $0.workout.startedAt >= monday }
        let lifted = thisWeek.reduce(0) { $0 + $1.volumeKg }
        let newRecords = model.recordHistory.filter { $0.at >= monday && $0.record.kind != .heaviest }.count
        let perWeek: [Int] = (0...7).reversed().map { w in
            let from = monday - Int64(w) * week
            return model.history.filter { $0.workout.startedAt >= from && $0.workout.startedAt < from + week }.count
        }
        let top = max(perWeek.max() ?? 0, model.weekGoal?.target ?? 1, 1)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(tr("This week")).font(Typo.headline).foregroundStyle(Brand.ink)
                Spacer()
                if let g = model.weekGoal {
                    Text(tr("{0} of {1}", g.workouts, g.target) + (model.streak.flatMap { $0.weeks > 0 ? " · " + tr("{0} wk streak", $0.weeks) : nil } ?? ""))
                        .font(Typo.label).foregroundStyle(g.done ? Brand.up : Brand.muted)
                }
            }
            HStack(alignment: .top) {
                bigNumber("\(thisWeek.count)", tr("workouts"))
                bigNumber(Units.short(lifted), tr("{0} lifted", Units.label))
                bigNumber("\(newRecords)", tr("new records"))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("WORKOUTS PER WEEK · 8 WEEKS")).font(Typo.caps).foregroundStyle(Brand.muted)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(perWeek.enumerated()), id: \.offset) { i, n in
                        RoundedRectangle(cornerRadius: 5).fill(i == perWeek.count - 1 ? Brand.blue : Brand.blueBorder)
                            .frame(maxWidth: .infinity).frame(height: 64 * max(0.06, Double(n) / Double(top)))
                    }
                }
                .frame(height: 64, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("Workouts per week, last 8 weeks: {0}", perWeek.map(String.init).joined(separator: ", ")))
            }
        }
        .padding(16)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }

    private func bigNumber(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(Typo.number(30)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(Typo.label).foregroundStyle(Brand.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func rows(_ s: StatsState) -> some View {
        let target = max(s.weeklyTarget, 1)
        let behind = s.weeklySets.filter { Double($0.1) < Double(target) * 0.5 }.min { $0.1 < $1.1 }?.0
        let recs = model.recordHistory.filter { $0.record.kind != .heaviest }
        navLine(tr("Records wall"), model.recordHistory.first.map { tr("{0} records · newest {1}", recs.count, $0.record.name) } ?? tr("Your records show up here.")) { open(.records) }
        navLine(tr("Muscle balance"), s.weeklySets.allSatisfy { $0.1 == 0 } ? tr("No sets this week yet") : (behind.map { tr("{0} is behind this week", $0.label) } ?? tr("On target"))) { open(.muscles) }
        navLine(tr("Strength"), s.tracked.first.map { tr("Estimated max for {0} and more", $0.name) } ?? tr("Log a weighted exercise to see your strength trend.")) { open(.strength) }
        navLine(tr("History"), tr("{0} workouts", model.history.count)) { open(.history) }
        navLine(tr("Body"), BodyLog.latest(model.bodyLog, .weight).map { BodyLog.format(.weight, $0.value) } ?? tr("Weight and measurements · only you see it")) { open(.body) }
        navLine(tr("Goals and monthly recap"), model.pro ? tr("Your strength goals and your month in numbers") : tr("Part of Pro"), locked: !model.pro) { open(.goals) }
        navLine(tr("Best lifts and badges"), model.xpLevel.total > 0 ? tr("Level {0}", model.xpLevel.level) : nil) { open(.badges) }
    }

    private var weekCard: some View {
        let g = model.weekGoal
        let left = g.map { max(0, $0.target - $0.workouts) }
        let line = [
            g == nil ? nil : (left == 0 ? tr("Weekly goal reached. Anything extra is a bonus.")
                              : left == 1 ? tr("One more workout to hit your goal.") : tr("{0} more workouts to hit your goal.", left!)),
            model.streak.flatMap { $0.weeks > 0 ? tr("{0} wk streak", $0.weeks) : nil },
        ].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 14) {
            GoalRing(progress: g?.progress ?? 0, size: 64, thickness: 7, track: Brand.line, color: Brand.up) {
                Text(g.map { "\($0.workouts)/\($0.target)" } ?? "–").font(Typo.number(18)).foregroundStyle(Brand.ink)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("This week")).font(Typo.headline).foregroundStyle(Brand.ink)
                if !line.isEmpty { Text(line).font(Typo.small).foregroundStyle(Brand.muted) }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        .accessibilityElement(children: .combine)
    }

    private func tile<C: View>(_ title: String, _ route: ProgressRoute, @ViewBuilder _ content: () -> C) -> some View {
        Button { open(route) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted)
                Spacer(minLength: 0)
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 132, maxHeight: 132, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }

    private func strengthTile(_ s: StatsState) -> some View {
        let first = s.tracked.first
        let series = Array((first.flatMap { s.e1rmSeries[$0.id] } ?? []).suffix(12))
        return tile(tr("Strength"), .strength) {
            if series.count >= 2, let first {
                Sparkline(values: series.map(\.value)).stroke(Brand.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .frame(height: 34)
                let ch = pct(series.last!.value, series.first!.value)
                Text(first.name + (ch.map { " · " + ($0 >= 0 ? "+\($0)%" : "\($0)%") } ?? ""))
                    .font(Typo.label).foregroundStyle((ch ?? 0) >= 0 ? Brand.up : Brand.muted).lineLimit(1)
            } else {
                Text(tr("Log a weighted exercise to see your strength trend.")).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(3)
            }
        }
    }

    private func musclesTile(_ s: StatsState) -> some View {
        let target = max(s.weeklyTarget, 1)
        let behind = s.weeklySets.filter { Double($0.1) < Double(target) * 0.5 }.min { $0.1 < $1.1 }?.0
        return tile(tr("Muscle balance"), .muscles) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(s.weeklySets.prefix(6).enumerated()), id: \.offset) { _, pair in
                    let f = min(1, max(0.08, Double(pair.1) / Double(target)))
                    RoundedRectangle(cornerRadius: 3).fill(Double(pair.1) < Double(target) * 0.5 ? Brand.behind : Brand.blue)
                        .frame(width: 12, height: 36 * f)
                }
            }
            .frame(height: 36, alignment: .bottom)
            Text(s.weeklySets.allSatisfy { $0.1 == 0 } ? tr("No sets this week yet") : (behind.map { tr("{0} is behind", $0.label) } ?? tr("On target")))
                .font(Typo.label).foregroundStyle(behind != nil ? Brand.behind : Brand.up).lineLimit(1)
        }
    }

    private var recordsTile: some View {
        let monthStart = Int64((Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()).timeIntervalSince1970 * 1000)
        let n = model.recordHistory.filter { $0.at >= monthStart && $0.record.kind != .heaviest }.count
        return tile(tr("Records"), .records) {
            Text("\(n)").font(Typo.number(32)).foregroundStyle(Brand.ink)
            Text(model.recordHistory.first.map { tr("Latest: {0}", $0.record.name) } ?? tr("Your records show up here."))
                .font(Typo.label).foregroundStyle(Brand.muted).lineLimit(1)
        }
    }

    private var bodyTile: some View {
        let log = model.bodyLog
        let latest = BodyLog.latest(log, .weight)
        return tile(tr("Body"), .body) {
            if let latest {
                Text(BodyLog.format(.weight, latest.value)).font(Typo.number(26)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
                let ch = BodyLog.change(log, .weight, days: 30, now: Int64(Date().timeIntervalSince1970 * 1000))
                Text(ch.map { tr("{0} in 30 days", ($0 > 0 ? "+" : ($0 < 0 ? "−" : "±")) + BodyLog.format(.weight, abs($0))) } ?? tr("Log again to see the trend."))
                    .font(Typo.label).foregroundStyle(Brand.muted).lineLimit(1)
            } else {
                Text(tr("Log your weight")).font(Typo.headline).foregroundStyle(Brand.ink)
                Text(tr("Only you see it.")).font(Typo.label).foregroundStyle(Brand.muted)
            }
        }
    }

    private func navLine(_ title: String, _ sub: String?, locked: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if let sub { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                Spacer()
                if locked { Image(systemName: "lock.fill").foregroundStyle(Brand.muted).accessibilityLabel(tr("Pro")) }
                Image(systemName: "chevron.right").foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 14).frame(minHeight: 56)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

/// A small trend line (no axes).
struct Sparkline: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count >= 2, let lo = values.min(), let hi = values.max() else { return p }
        let span = hi - lo > 0 ? hi - lo : 1
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: rect.maxY - rect.height * CGFloat((v - lo) / span))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// MARK: - Records

struct RecordsView: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @State private var selected: Int64?

    var body: some View {
        // Lifts with weight first (heaviest estimated max first), then bodyweight ones.
        let lifts = model.bestLifts.sorted { ($0.bodyweightOnly ? 1 : 0, -$0.bestMaxKg) < ($1.bodyweightOnly ? 1 : 0, -$1.bestMaxKg) }
        let pick = lifts.first { $0.exerciseId == selected } ?? lifts.first
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let story = pick.flatMap { LiftStories.of(model.completedSets, exerciseId: $0.exerciseId, now: now) }
        let newIds = Set(model.recordHistory.filter { now - $0.at >= 0 && now - $0.at <= 7 * 86_400_000 }.map(\.record.exerciseId))
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if lifts.isEmpty {
                    Text(tr("Your records show up here.")).font(Typo.body).foregroundStyle(Brand.muted)
                } else {
                    Text(tr("Pick a lift to see how far you've come")).font(Typo.body).foregroundStyle(Brand.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(lifts.prefix(12), id: \.exerciseId) { l in PillChip(label: l.name, selected: pick?.exerciseId == l.exerciseId) { selected = l.exerciseId } }
                        }
                    }
                    if let story { storyCard(story) }
                    Text(tr("ALL LIFTS")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(lifts, id: \.exerciseId) { l in
                            plaque(l, isNew: newIds.contains(l.exerciseId), selected: l.exerciseId == pick?.exerciseId) { selected = l.exerciseId }
                        }
                    }
                }
                Button(tr("Best lifts and badges")) { open(.badges) }.font(Typo.label).frame(minHeight: 44)
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Records wall"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private let gold = Color(hex: 0xF5B83D)

    private func storyCard(_ st: LiftStory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("BEST EVER")).font(Typo.caps).foregroundStyle(gold)
            if let w = st.bestWeightKg, let r = st.bestReps {
                Text("\(Units.w(w)) × \(r)").font(Typo.number(34)).foregroundStyle(Brand.ink)
                Text([st.bestAt.map(dayText), tr("estimated max {0}", Units.w(st.bestMaxKg))].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                let top = max(st.monthly.max() ?? 0, 1)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(st.monthly.enumerated()), id: \.offset) { i, v in
                        RoundedRectangle(cornerRadius: 4).fill(v <= 0 ? Brand.line : (i == st.monthly.count - 1 ? gold : Brand.blue))
                            .frame(maxWidth: .infinity).frame(height: 64 * max(0.05, v / top))
                    }
                }
                .frame(height: 64, alignment: .bottom).padding(.top, 6)
                .accessibilityElement(children: .ignore).accessibilityLabel(tr("Best estimated max each month, last 8 months"))
                Text(tr("Best each month, last 8 months")).font(Typo.caps).foregroundStyle(Brand.muted)
            } else {
                Text(tr("{0} reps", st.mostReps)).font(Typo.number(34)).foregroundStyle(Brand.ink)
                if let t = st.mostRepsAt { Text(dayText(t)).font(Typo.small).foregroundStyle(Brand.muted) }
            }
            Divider().overlay(Brand.divider)
            storyRow(tr("Most reps"), st.mostRepsWeightKg > 0 ? "\(Units.w(st.mostRepsWeightKg)) × \(st.mostReps)" : tr("{0} reps", st.mostReps), st.mostRepsAt)
            if st.bestMaxKg > 0 { storyRow(tr("Best estimated max"), Units.w(st.bestMaxKg), st.bestAt) }
            if st.bestWorkoutKg > 0 { storyRow(tr("Most in one workout"), Units.short(st.bestWorkoutKg) + " " + Units.label, st.bestWorkoutAt) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }

    private func storyRow(_ label: String, _ value: String, _ at: Int64?) -> some View {
        HStack {
            Text(label).font(Typo.body).foregroundStyle(Brand.ink)
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(value).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                if let at { Text(dayText(at)).font(Typo.caps).foregroundStyle(Brand.muted) }
            }
        }
        .frame(minHeight: 40)
    }

    private func plaque(_ l: BestLift, isNew: Bool, selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isNew ? tr("NEW THIS WEEK") : dayText(l.at).uppercased()).font(Typo.caps).foregroundStyle(isNew ? gold : Brand.muted).lineLimit(1)
                Text(l.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(l.bodyweightOnly || l.weightKg <= 0 ? tr("{0} reps", l.reps) : "\(Units.w(l.weightKg)) × \(l.reps)")
                    .font(Typo.number(20)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Brand.blue : (isNew ? gold : Brand.line), lineWidth: isNew || selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private func line(_ r: DatedRecord) -> some View {
        let kind: String
        let value: String
        switch r.record.kind {
        case .estimatedMax: kind = tr("Estimated max"); value = Units.w(r.record.value)
        case .heaviest: kind = tr("Heaviest"); value = Units.w(r.record.value)
        case .mostReps: kind = tr("Most reps"); value = tr("{0} reps", Int(r.record.value))
        case .longestHold: kind = tr("Longest hold"); value = tr("{0} s", Int(r.record.value))
        }
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.record.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                Text("\(kind) · \(dateText(r.at))").font(Typo.small).foregroundStyle(Brand.muted)
            }
            Spacer()
            Text(value).font(Typo.number(20)).foregroundStyle(Brand.ink)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Best lifts and badges

struct BadgesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if model.xpLevel.total > 0 { LevelCard(level: model.xpLevel) }
                if let st = model.streak { StreakCard(s: st) }
                TrophiesContent()
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Best lifts and badges"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func dayText(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
}
