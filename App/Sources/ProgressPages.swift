import SwiftUI
import Charts
import RepWiseCore

// The pages behind Progress, as approved on Dec 21. Same as Android's ProgressPages.kt.

struct LockedCard: View {
    let title: String, blurb: String
    let action: () -> Void
    var body: some View { Rows([Line("sparkles", title, blurb, action: action) { Text(tr("Pro")).font(Typo.label).foregroundStyle(Brand.link) }.any()]) }
}

private func proEnd(_ locked: Bool) -> AnyView { locked ? Text(tr("Pro")).font(Typo.label).foregroundStyle(Brand.link).any() : Arrow().any() }

/// A white tile behind the exercise pictures, so they look the same on every card.
struct LiftPic: View {
    let name: String
    var size: CGFloat = 44
    var body: some View { ExerciseThumb(name: name, size: size).background(.white, in: RoundedRectangle(cornerRadius: 13)).clipShape(RoundedRectangle(cornerRadius: 13)) }
}

struct EmptyBox: View {
    let title: String, text: String
    init(_ title: String, _ text: String) { self.title = title; self.text = text }
    var body: some View {
        VStack(spacing: 10) {
            BarbellPicture(name: "l00").frame(height: 110).frame(maxWidth: .infinity)
            Text(title).font(Typo.title).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
            Small(text, center: true)
        }
        .padding(18).background(Brand.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

// MARK: - Lifts

/// Your fastest growing lift on the bar, then every lift with its trend, then records, badges and the strength chart.
struct ProgressLiftsTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void

    private var lifts: [BestLift] {
        let tracked = model.stats.tracked.map(\.id)
        return Array(model.bestLifts.sorted { a, b in
            let ia = tracked.firstIndex(of: a.exerciseId) ?? Int.max, ib = tracked.firstIndex(of: b.exerciseId) ?? Int.max
            return ia != ib ? ia < ib : (a.bodyweightOnly ? 1 : 0, -a.bestMaxKg) < (b.bodyweightOnly ? 1 : 0, -b.bestMaxKg)
        }.prefix(30))
    }

    private func star(_ lifts: [BestLift]) -> (BestLift, [MonthlyBar.Month])? {
        let barbell = Set(model.exercises.filter { $0.equipType == .barbell }.map(\.id))
        let all = lifts.filter { !$0.bodyweightOnly && barbell.contains($0.exerciseId) }.map { l in
            (l, MonthlyBar.of(model.exerciseStats(l.exerciseId).sessions.flatMap { d in d.sets.map { (d.at, $0.weightKg) } }))
        }
        func gain(_ m: [MonthlyBar.Month]) -> Double { guard let a = m.first, let b = m.last, m.count > 1 else { return 0 }; return (b.kg - a.kg) / max(a.kg, 1) }
        return all.filter { gain($0.1) > 0 }.max { gain($0.1) < gain($1.1) }
    }

    private func name(_ m: MonthlyBar.Month) -> String {
        var c = DateComponents(); c.year = 2026; c.month = m.month; c.day = 1
        return monthLabel(Calendar(identifier: .gregorian).date(from: c) ?? Date())
    }

    var body: some View {
        let list = lifts
        VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty { EmptyBox(tr("Your lifts show up here"), tr("Finish one workout and each lift gets its own line.")) }
            if let (l, m) = star(list), let a = m.first, let b = m.last { starCard(l, a, b) }
            if !list.isEmpty { Rows(list.map { l in row(l).any() }) }
            Caption(tr("More"))
            Rows([
                Line("trophy", tr("Records wall"), recordsLine) { open(.records) }.any(),
                Line("medal", tr("Badges and level"), model.xpLevel.total > 0 ? tr("Level {0}", model.xpLevel.level) : tr("Earn badges as you train")) { open(.badges) }.any(),
                Line("chart.xyaxis.line", tr("Strength chart"), tr("Estimated max for your main lifts")) { open(.strength) }.any(),
            ])
        }
    }

    private var recordsLine: String {
        model.recordHistory.first.map { tr("{0} records · newest {1}", model.recordHistory.filter { $0.record.kind != .heaviest }.count, $0.record.name) } ?? tr("Your records show up here.")
    }

    private func starCard(_ l: BestLift, _ a: MonthlyBar.Month, _ b: MonthlyBar.Month) -> some View {
        Button { open(.lift(l.exerciseId)) } label: {
            RedCard {
                HStack(spacing: 14) {
                    IconTile(icon: "dumbbell")
                    VStack(alignment: .leading, spacing: 2) { Text(l.name).font(Typo.title).foregroundStyle(Brand.ink).multilineTextAlignment(.leading); Small(tr("Your fastest growing lift")) }
                }
                BarbellPicture(name: String(format: "l%02d", min(Plates.load(b.kg).perSide.count, 4) * 9)).frame(maxWidth: .infinity).frame(height: 150)
                HStack {
                    Small(tr("{0} in {1}", Units.w(a.kg), name(a)))
                    Spacer()
                    Text(tr("{0} now", Units.w(b.kg))).font(Typo.bodyBold).foregroundStyle(Brand.up)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func row(_ l: BestLift) -> some View {
        let s = Array((model.stats.e1rmSeries[l.exerciseId] ?? model.exerciseStats(l.exerciseId).maxSeries).suffix(10)).map(\.value)
        let up = s.count >= 2 && s[s.count - 1] > s[0] * 1.005
        let best = l.bodyweightOnly ? tr("Best {0} reps", l.reps) : tr("Best {0}", Units.num(l.weightKg) + " × \(l.reps)")
        return Button { open(.lift(l.exerciseId)) } label: {
            HStack(spacing: 14) {
                LiftPic(name: l.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                    Small(best + (s.count >= 2 ? " · " + (up ? tr("going up") : tr("steady")) : ""))
                }
                Spacer(minLength: 0)
                if s.count >= 2 { TrendChart(values: s).frame(width: 78, height: 40).accessibilityHidden(true) }
            }
            .padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

// MARK: - History

/// A month of plates: red = you trained, gold = you set a record that day. Then that month's workouts.
struct ProgressHistoryTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @State private var back = 0
    @State private var picked: Date?
    @State private var toDelete: HistoryItem?
    private let cal = Calendar.current

    private func day(_ h: HistoryItem) -> Date { cal.startOfDay(for: Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)) }

    var body: some View {
        let thisMonth = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
        let month = cal.date(byAdding: .month, value: -back, to: thisMonth) ?? thisMonth
        let byDay = Dictionary(grouping: model.history, by: day)
        let recs = Dictionary(grouping: model.recordHistory.filter { $0.record.kind != .heaviest }, by: \.workoutId).mapValues(\.count)
        let inMonth = model.history.filter { cal.isDate(day($0), equalTo: month, toGranularity: .month) }.sorted { $0.workout.startedAt > $1.workout.startedAt }
        let shown = picked.flatMap { byDay[$0] } ?? inMonth
        let first = byDay.keys.min() ?? thisMonth
        VStack(alignment: .leading, spacing: 12) {
            RedCard {
                HStack {
                    Button { back += 1; picked = nil } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.disabled(month <= first).accessibilityLabel(tr("Previous month"))
                    Text(monthTitle(month) + " · " + (inMonth.count == 1 ? tr("1 workout") : tr("{0} workouts", inMonth.count))).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(maxWidth: .infinity)
                    Button { back = max(0, back - 1); picked = nil } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(back == 0).accessibilityLabel(tr("Next month"))
                }
                .tint(Brand.link)
                grid(month, byDay, recs)
                Small(tr("Gold = you set a record that day"), center: true)
            }
            if model.history.isEmpty { EmptyBox(tr("Your bar is waiting"), tr("Finished workouts will show up here.")) }
            else if shown.isEmpty { Small(tr("No workouts this month."), center: true) }
            else { Rows(shown.map { h in row(h, recs[h.workout.id] ?? 0).any() }) }
        }
        .alert(tr("Delete workout?"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
            Button(tr("Cancel"), role: .cancel) { toDelete = nil }
            Button(tr("Delete"), role: .destructive) { if let id = toDelete?.id { model.deleteWorkout(id) }; toDelete = nil }
        } message: { Text(tr("This also removes it from your stats and the coach's history.")) }
    }

    private func grid(_ month: Date, _ byDay: [Date: [HistoryItem]], _ recs: [Int64: Int]) -> some View {
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (cal.component(.weekday, from: month) + 5) % 7   // Monday first
        var c = cal; c.locale = Locale(identifier: I18n.lang)
        let s = c.veryShortStandaloneWeekdaySymbols
        let letters = s.count == 7 ? Array(s[1...]) + [s[0]] : []
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
            ForEach(Array(letters.enumerated()), id: \.offset) { _, l in Text(l).font(Typo.caps).foregroundStyle(Brand.muted).accessibilityHidden(true) }
            ForEach(100..<(100 + lead + count), id: \.self) { j in
                let n = j - 100 - lead + 1
                if n >= 1, let date = cal.date(byAdding: .day, value: n - 1, to: month) { cell(n, date, byDay[date] ?? [], recs) } else { Color.clear.frame(height: 46) }
            }
        }
    }

    @ViewBuilder private func cell(_ n: Int, _ date: Date, _ items: [HistoryItem], _ recs: [Int64: Int]) -> some View {
        if !items.isEmpty {
            let gold = items.contains { (recs[$0.workout.id] ?? 0) > 0 }
            Button { if items.count == 1 { open(.workout(items[0].workout.id)) } else { picked = picked == date ? nil : date } } label: { MiniPlate(text: "\(n)", gold: gold, size: 44) }
                .buttonStyle(.plain).frame(height: 46).accessibilityLabel(tr("{0}: trained", n) + (gold ? ", " + tr("New record") : ""))
        } else {
            Text("\(n)").font(Typo.body).foregroundStyle(date > Date() ? Brand.muted.opacity(0.5) : Brand.muted).frame(width: 40, height: 40)
                .overlay(Circle().stroke(cal.isDateInToday(date) ? Brand.link : .clear, lineWidth: 2)).frame(height: 46)
        }
    }

    private func row(_ h: HistoryItem, _ n: Int) -> some View {
        let line = tr("{0} min · {1} sets", h.durationMin, h.setCount) + (n == 0 ? "" : " · " + (n == 1 ? tr("1 record") : tr("{0} records", n)))
        return Button { open(.workout(h.workout.id)) } label: {
            HStack(spacing: 14) {
                MiniPlate(text: "\(cal.component(.day, from: day(h)))", gold: n > 0, size: 46)
                VStack(alignment: .leading, spacing: 2) { Text(h.workout.title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1); Small(line) }
                Spacer(minLength: 0)
                Arrow()
            }
            .padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
        .contextMenu { Button(tr("Delete workout"), role: .destructive) { toDelete = h } }
    }
}

func monthTitle(_ d: Date) -> String {
    let same = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year)
    return monthLabel(d) + (same ? "" : " \(Calendar.current.component(.year, from: d))")
}

// MARK: - Strength

struct StrengthPage: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Int64?
    @State private var range = 1
    @State private var showPro = false

    var body: some View {
        let s = model.stats
        RedPage(tr("Strength")) {
            if let sel = s.tracked.first(where: { $0.id == selected }) ?? s.tracked.first {
                ChipRow(options: s.tracked.map { ($0.id, $0.name) }, selected: sel.id) { selected = $0 }
                card(s.e1rmSeries[sel.id] ?? [])
                if let f = s.forecasts[sel.id] { milestone(f) }
                if model.pro { AdvancedChartsCard(stats: s) } else { LockedCard(title: tr("Advanced charts"), blurb: tr("Rep maxes and volume")) { showPro = true } }
            } else { EmptyBox(tr("No strength trend yet"), tr("Log a weighted exercise to see your strength trend.")) }
        }
        .navigationDestination(isPresented: $showPro) { ProView() }
    }

    private func card(_ all: [E1rmPoint]) -> some View {
        let weeks: Int? = [4, 12, nil][range]
        let cut = weeks.map { Int64(Date().timeIntervalSince1970 * 1000) - Int64($0) * 7 * 86_400_000 }
        let some = cut.map { c in all.filter { $0.timestamp >= c } } ?? all
        let pts = some.count < 2 && all.count >= 2 ? Array(all.suffix(2)) : some
        return RedCard {
            Caption(tr("Estimated max"))
            HStack(spacing: 10) {
                Text(pts.last.map { Units.num($0.value) } ?? "–").font(Typo.number(72)).foregroundStyle(Brand.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Units.label).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if pts.count >= 2 { change(pts[pts.count - 1].value - pts[0].value, weeks) }
                }
            }
            if pts.count < 2 { Small(tr("Log one more session of this exercise to see a trend.")) } else {
                TrendChart(values: pts.map { Units.toDisplay($0.value) }).frame(height: 170)
                HStack {
                    Small(monthLabel(Date(timeIntervalSince1970: Double(pts[0].timestamp) / 1000), short: true)); Spacer()
                    Small(monthLabel(Date(timeIntervalSince1970: Double(pts[pts.count - 1].timestamp) / 1000), short: true))
                }
            }
            Segments(options: [(0, tr("4 weeks")), (1, tr("12 weeks")), (2, tr("All"))], selected: range) { range = $0 }
        }
    }

    private func change(_ d: Double, _ weeks: Int?) -> some View {
        let span = weeks.map { tr("{0} weeks", $0) } ?? tr("all your workouts")
        return Small(d >= 0 ? tr("Up {0} in {1}", Units.w(d), span) : tr("Down {0} in {1}", Units.w(-d), span), d > 0 ? Brand.up : Brand.muted)
    }

    @ViewBuilder private func milestone(_ f: Forecast) -> some View {
        if model.pro {
            RedCard {
                HStack(spacing: 14) {
                    Ring(part: f.milestone.map { f.currentE1rm / $0 } ?? 0, size: 92, width: 7) { MiniPlate(text: f.milestone.map { Units.num($0) } ?? "–", size: 74) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.milestone.map { tr("Next milestone: {0}", Units.w($0)) } ?? tr("Next milestone")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Small(forecastText(f))
                    }
                }
            }
            Small(tr("An estimate from your logs, not a promise."))
        } else { LockedCard(title: tr("Next milestone"), blurb: tr("See when you'll hit your next milestone")) { showPro = true } }
    }
}

func forecastText(_ f: Forecast) -> String {
    if f.flat { return tr("Trend is flat. If it stays this way the coach will deload; you can also swap to a variation for a few weeks.") }
    let rate = "\(Fmt.signedOneDecimal(Units.toDisplay(f.kgPerWeek))) \(Units.label)"
    if let m = f.milestone, let eta = f.etaMillis { return tr("At this pace ({0}/week): {1} estimated max around {2}.", rate, Units.w(m), dateText(eta, .dateTime.month(.abbreviated).day().year())) }
    if let m = f.milestone { return tr("At this pace ({0}/week), {1} is more than a year away.", rate, Units.w(m)) }
    return tr("Trend: {0}/week.", rate)
}

// MARK: - Records

/// What's new this week in gold, then every lift's best set. Tap one for its story.
struct RecordsView: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @State private var group: MuscleGroup?
    @State private var story: LiftRef?
    struct LiftRef: Identifiable { let lift: BestLift; var id: Int64 { lift.exerciseId } }

    private func value(_ r: BestLift) -> String { r.bodyweightOnly ? tr("{0} reps", r.reps) : "\(Units.num(r.weightKg)) × \(r.reps)" }

    var body: some View {
        let best = model.bestLifts, now = model.nowMs
        let list = RecordsWall.list(best, muscleOf: model.muscleOf, group: group)
        RedPage(tr("Records")) {
            if best.isEmpty { EmptyBox(tr("Your records show up here"), tr("Your best set on every exercise shows up here.")) } else {
                if let r = best.filter({ RecordsWall.isNew($0, now: now) }).max(by: { $0.bestMaxKg < $1.bestMaxKg }) { newest(r) }
                ChipRow(options: [(nil as MuscleGroup?, tr("All"))] + Radar.axes.map { (Optional($0), $0.label) }, selected: Optional(group)) { group = $0 }
                if list.isEmpty { Small(tr("No records here yet.")) } else { Rows(list.map { r in row(r, now).any() }) }
                if model.account != nil { Rows([SwitchLine(nil, tr("Show my top 3 on my profile"), on: model.showTopLifts) { model.setShowTopLifts($0) }.any()]) }
                Rows([Line("medal", tr("Badges and level")) { open(.badges) }.any()])
            }
        }
        .sheet(item: $story) { r in LiftStoryPage(lift: r.lift) }
    }

    private func newest(_ r: BestLift) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ZStack { HexMedal(text: "", tier: 4, size: 100); Image(systemName: "trophy.fill").foregroundStyle(.white).font(.title2) }
                VStack(alignment: .leading, spacing: 2) { Caption(tr("New this week"), Brand.gold); Text(r.name).font(Typo.title).foregroundStyle(Brand.ink); Text(value(r)).font(Typo.number(40)).foregroundStyle(Brand.ink) }
            }
            ShareImageButton(title: r.name) { StoryCard(kind: .record(r)) }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.gold.opacity(0.55)))
    }

    private func row(_ r: BestLift, _ now: Int64) -> some View {
        Button { story = LiftRef(lift: r) } label: {
            HStack(spacing: 14) {
                ZStack { HexMedal(text: "", tier: RecordsWall.isNew(r, now: now) ? 4 : 2, size: 46); Image(systemName: r.bodyweightOnly ? "figure.strengthtraining.functional" : "dumbbell.fill").font(.caption2).foregroundStyle(.white) }
                VStack(alignment: .leading, spacing: 2) { Text(r.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading); Small(shortDay(r.at)) }
                Spacer(minLength: 0)
                Text(value(r)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            }
            .padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

/// One lift's best ever, month by month.
private struct LiftStoryPage: View {
    @Environment(AppModel.self) private var model
    let lift: BestLift
    var body: some View {
        FullPage(lift.name) {
            if let st = LiftStories.of(model.completedSets, exerciseId: lift.exerciseId, now: model.nowMs) { card(st) }
            ShareImageButton(title: lift.name) { StoryCard(kind: .record(lift)) }
        }
    }
    private func card(_ st: LiftStory) -> some View {
        RedCard {
            Caption(tr("BEST EVER"), Brand.gold)
            if let w = st.bestWeightKg, let r = st.bestReps {
                Text("\(Units.num(w)) × \(r)").font(Typo.number(56)).foregroundStyle(Brand.ink)
                Small([st.bestAt.map(shortDay), tr("estimated max {0}", Units.w(st.bestMaxKg))].compactMap { $0 }.joined(separator: " · "))
                WeekBars(values: st.monthly, labels: st.monthly.indices.map { i in monthLabel(Calendar.current.date(byAdding: .month, value: i - st.monthly.count + 1, to: Date()) ?? Date(), short: true) })
            } else { Text(tr("{0} reps", st.mostReps)).font(Typo.number(56)).foregroundStyle(Brand.ink) }
            line(tr("Most reps"), st.mostRepsWeightKg > 0 ? "\(Units.w(st.mostRepsWeightKg)) × \(st.mostReps)" : tr("{0} reps", st.mostReps))
            if st.bestMaxKg > 0 { line(tr("Best estimated max"), Units.w(st.bestMaxKg)) }
            if st.bestWorkoutKg > 0 { line(tr("Most in one workout"), Units.short(st.bestWorkoutKg) + " " + Units.label) }
        }
    }
    private func line(_ a: String, _ b: String) -> some View { HStack { Text(a).font(Typo.body); Spacer(); Text(b).font(Typo.bodyBold) }.foregroundStyle(Brand.ink).frame(minHeight: 40) }
}

// MARK: - Badges and level

/// The four badges on your trophy bar: the ones you chose, then your best. Kept on this phone.
enum TrophyBar {
    static let key = "trophyBar"
    static func ids(_ s: String) -> [String] { s.split(separator: ",").map(String.init).filter { id in Achievements.all.contains { $0.id == id } } }
    static func put(_ id: String, _ s: String) -> String { Array(([id] + ids(s).filter { $0 != id }).prefix(4)).joined(separator: ",") }
    /// Best first: the biggest plate goes on the inside.
    static func of(_ earned: [EarnedBadge], _ s: String) -> [EarnedBadge] {
        var out = ids(s).compactMap { id in earned.first { $0.def.id == id } }
        for b in earned.sorted(by: { $0.def.tier > $1.def.tier }) where !out.contains(where: { $0.def.id == b.def.id }) { out.append(b) }
        return out.prefix(4).sorted { $0.def.tier > $1.def.tier }
    }
}

/// A bar holding badge plates in their own metals.
struct TrophyBarPicture: View {
    let tiers: [Int]
    @State private var images: [UIImage] = []
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack { ForEach(Array(images.enumerated()), id: \.offset) { _, i in Image(uiImage: i).resizable().scaledToFit() } }
            .brightness(scheme == .dark ? 0 : -0.07).contrast(scheme == .dark ? 1 : 1.12)
            .task(id: tiers) {
                var out: [UIImage] = []
                for n in ["l00"] + tiers.prefix(4).enumerated().map({ "y\($0.offset)\(min(max($0.element, 0), 4))" }) { if let i = await BarbellArt.load(n) { out.append(i) } }
                images = out
            }
    }
}

private func kindTitle(_ k: BadgeKind) -> String {
    switch k {
    case .workouts: return tr("Workouts"); case .streak: return tr("Streaks"); case .volume: return tr("Weight lifted"); case .records: return tr("Records"); case .plateClub: return tr("Plate clubs")
    case .warmedUp, .balanced, .easyWeek: return tr("Training smart"); case .gymPartner, .crewGoal, .goodSport: return tr("Together")
    default: return tr("Milestones")
    }
}

struct BadgeRef: Identifiable { let badge: EarnedBadge; var id: String { badge.def.id } }

struct BadgesView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(TrophyBar.key) private var chosen = ""
    @State private var open: BadgeRef?
    private let surprises: Set<BadgeKind> = [.comeback, .chinUp, .year, .easyWeek, .finisher]

    var body: some View {
        let t = model.trophies, xp = model.xpLevel
        let top = TrophyBar.of(t.earned, chosen)
        RedPage(tr("Badges and level")) {
            TrophyBarPicture(tiers: top.map(\.def.tier)).frame(maxWidth: .infinity).frame(height: 176)
                .accessibilityElement().accessibilityLabel(tr("Your trophy bar") + ": " + top.map { $0.def.title() }.joined(separator: ", "))
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) { Text(tr("Your trophy bar")).font(Typo.title).foregroundStyle(Brand.ink); Small(top.isEmpty ? tr("Finish a workout to earn your first badge.") : tr("Your best badges")) }
                Spacer()
                Text("\(xp.level)").font(Typo.number(46)).foregroundStyle(Brand.ink); Small(tr("level"))
            }
            Meter(part: xp.fraction)
            Small(tr("{0} XP to level {1}", xp.needed - xp.into, xp.level + 1))
            if !t.next.isEmpty { Caption(tr("Up next")) }
            ForEach(t.next.prefix(3), id: \.def.id) { p in nextCard(p) }
            if let st = model.streak { NoteBox("flame", st.weeks == 0 ? tr("Start a streak this week") : tr("{0}-week streak", st.weeks), tr("Weeks count, not days: hit your {0} sessions any time this week.", st.target)) }
            ForEach(families(t.earned), id: \.0) { title, defs in family(title, defs, t.earned) }
            FullBodyBadgeCard()
        }
        .sheet(item: $open) { r in BadgeSheet(b: r.badge, earned: Set(t.earned.map(\.def.id))) }
    }

    /// Families in the order badges are listed. Surprise badges only show once you have them.
    private func families(_ earned: [EarnedBadge]) -> [(String, [BadgeDef])] {
        let have = Set(earned.map(\.def.id))
        var order: [String] = [], by: [String: [BadgeDef]] = [:]
        for d in Achievements.all where have.contains(d.id) || !surprises.contains(d.kind) {
            let k = kindTitle(d.kind)
            if by[k] == nil { order.append(k) }
            by[k, default: []].append(d)
        }
        return order.map { ($0, by[$0] ?? []) }
    }

    private func nextCard(_ p: BadgeProgress) -> some View {
        let big = p.def.kind == .volume || p.def.kind == .plateClub
        let left = big ? Units.whole(p.target - p.current) : "\(max(1, Int(p.target - p.current)))"
        return RedCard {
            HStack(spacing: 14) {
                HexMedal(text: p.def.medal(), tier: p.def.tier, size: 62)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.def.title()).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Small(p.def.kind == .streak ? tr("Hit your weekly goal {0} weeks in a row", p.def.threshold) : tr("{0} to go", left))
                }
                Spacer(minLength: 0)
                Text(big ? "\(Int(p.fraction * 100))%" : "\(Int(p.current))/\(Int(p.target))").font(Typo.number(30)).foregroundStyle(Brand.ink)
            }
            Meter(part: p.fraction)
        }
        .accessibilityElement(children: .combine)
    }

    private func family(_ title: String, _ defs: [BadgeDef], _ earned: [EarnedBadge]) -> some View {
        let by = Dictionary(earned.map { ($0.def.id, $0) }, uniquingKeysWith: { a, _ in a })
        return RedCard {
            Text(title).font(Typo.title).foregroundStyle(Brand.ink)
            Small(tr("{0} of {1} earned", defs.filter { by[$0.id] != nil }.count, defs.count))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 14) {
                ForEach(defs, id: \.id) { d in
                    let e = by[d.id]
                    Button { if let e { open = BadgeRef(badge: e) } } label: {
                        VStack(spacing: 4) {
                            HexMedal(text: d.medal(), tier: d.tier, earned: e != nil, size: 92)
                            Text(d.title()).font(Typo.jakarta(12, .semibold)).foregroundStyle(e != nil ? Brand.ink : Brand.muted).multilineTextAlignment(.center).lineLimit(2)
                            Small(e.map { shortDay($0.earnedAt) } ?? tr("Not yet"))
                        }
                    }
                    .buttonStyle(.plain).disabled(e == nil).accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// A plate you can spin, in the middle of a page: badge won, level up, founding member.
struct SpinPlate: View {
    let tier: Int, text: String
    var size: CGFloat = 220
    var ring: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [(tier == 4 ? Brand.gold : Brand.blue).opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: size * 0.85)).frame(width: size * 1.7, height: size * 1.7)
            if let ring { Ring(part: ring, size: size * 1.14, width: 8) { EmptyView() } }
            HexMedal(text: text, tier: tier, size: size).rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        }
        .frame(height: size * 1.3)
        .onTapGesture { spin() }
        .onAppear { spin() }
        .accessibilityElement().accessibilityLabel(text)
    }
    private func spin() { if !reduceMotion { withAnimation(.spring(response: 1.4, dampingFraction: 0.75)) { angle += 360 } } }
}

/// A moment worth stopping for: the plate, a line above, the title, what it means, and what you can do.
struct MomentView<B: View>: View {
    let tier: Int, plate: String
    var ring: Double? = nil
    let label: String, title: String, sub: String
    @ViewBuilder let buttons: () -> B
    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            SpinPlate(tier: tier, text: plate, ring: ring)
            Text(label.uppercased()).font(Typo.caps).kerning(1).foregroundStyle(tier == 4 ? Brand.gold : Brand.link)
            Text(title).font(Typo.jakarta(34, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
            Small(sub, center: true)
            Spacer(minLength: 0)
            VStack(spacing: 10, content: buttons)
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity).background(TabPageBackground()).tint(Brand.link)
    }
}

struct BadgeSheet: View {
    let b: EarnedBadge
    var earned: Set<String> = []
    @AppStorage(TrophyBar.key) private var chosen = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        MomentView(tier: b.def.tier, plate: b.def.medal(), label: tr("Badge"), title: b.def.title(), sub: b.def.description() + "\n" + tr("Earned {0}", shortDay(b.earnedAt))) {
            let on = TrophyBar.ids(chosen).contains(b.def.id)
            ShareImageButton(title: b.def.title()) { StoryCard(kind: .badge(b)) }
            BigButton(on ? tr("On your trophy bar") : tr("Put it on my trophy bar"), enabled: !on, quiet: true) { chosen = TrophyBar.put(b.def.id, chosen) }
            LineButton(tr("Close")) { dismiss() }
        }
    }
}

struct LevelUpView: View {
    let level: Xp.Level
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        MomentView(tier: 3, plate: "\(level.level)", ring: max(0.03, level.fraction), label: tr("Level up"), title: tr("Level {0}", level.level), sub: tr("{0} XP to level {1}", level.needed - level.into, level.level + 1)) {
            BigButton(tr("Continue")) { dismiss() }
        }
    }
}

/// Every muscle group in one week: which ones are left.
struct FullBodyBadgeCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let now = model.nowMs
        let per = BodyMaps.setsPerGroup(model.completedSets, muscleOf: model.muscleOf, from: WeekGoal.weekStart(now), to: now + 1)
        let hit = BodyMaps.groups.filter { (per[$0] ?? 0) > 0 }, left = BodyMaps.groups.filter { !hit.contains($0) }
        RedCard {
            HStack(spacing: 14) {
                BodyThumb(heat: Dictionary(uniqueKeysWithValues: hit.map { ($0, 1.0) }), female: model.bodyFemale).frame(width: 120)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Full body week")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Small(left.isEmpty ? tr("Every muscle group trained this week. Nice work.") : tr("Left: {0}", left.prefix(4).map { BodyMaps.label($0).lowercased() }.joined(separator: ", ")), left.isEmpty ? Brand.up : Brand.muted)
                }
                Spacer(minLength: 0)
                Text("\(hit.count)/\(BodyMaps.groups.count)").font(Typo.number(30)).foregroundStyle(Brand.ink)
            }
            Meter(part: Double(hit.count) / Double(BodyMaps.groups.count))
        }
    }
}

// MARK: - Goals and recap

struct GoalsPage: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var showPro = false
    @State private var removing: GoalView?

    var body: some View {
        RedPage(tr("Goals and recap")) {
            if model.pro {
                ForEach(model.goals) { g in card(g) }
                if model.goals.isEmpty { EmptyBox(tr("No goals yet"), tr("Set a target like \"Bench 100 kg by June\" and I'll tell you each week if you're on track.")) }
                BigButton("+ " + tr("Add goal"), quiet: true) { adding = true }
            } else { LockedCard(title: tr("Strength goals"), blurb: tr("\"Bench 100 kg by June\" tracking, with a forecast of when you'll get there.")) { showPro = true } }
            if let r = model.recap, r.workouts > 0 { month(r) }
            if let t = ProTeasers.forecast(model.stats) { Rows([Line("exclamationmark.triangle", tr("Plateau forecast"), t, action: model.pro ? nil : { showPro = true }) { if !model.pro { proEnd(true) } }.any()]) }
            if !model.pro { LockedCard(title: tr("Monthly recap"), blurb: ProTeasers.recap(model.recap, month: monthName()) ?? tr("Your month in numbers: volume, records, biggest gains.")) { showPro = true } }
        }
        .sheet(isPresented: $adding) { AddGoalSheet() }
        .navigationDestination(isPresented: $showPro) { ProView() }
        .alert(tr("Remove this goal?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(tr("Keep it"), role: .cancel) {}
            Button(tr("Remove goal"), role: .destructive) { if let g = removing { model.removeGoal(g.goal.exerciseId) } }
        } message: { Text(tr("Your workouts stay. Only the target goes away.")) }
    }

    /// The goal in a ring: how close, by when, and whether you're on track.
    private func card(_ g: GoalView) -> some View {
        let part = min(1, max(0, (g.status.currentKg ?? 0) / max(g.goal.targetKg, 1)))
        let color: Color = switch g.status.state { case .achieved, .onTrack: Brand.up; case .behind, .missed: Brand.behind; case .needData: Brand.muted }
        let by = shortDay(g.goal.deadline)
        return RedCard(hot: true) {
            HStack(spacing: 16) {
                Ring(part: part, size: 112, width: 8) { MiniPlate(text: "\(Int(part * 100))%", size: 92) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(g.name).font(Typo.title).foregroundStyle(Brand.ink)
                    Small(g.status.currentKg.map { tr("{0} of {1} estimated max, by {2}", Units.num($0), Units.w(g.goal.targetKg), by) } ?? tr("{0} by {1}", Units.w(g.goal.targetKg), by))
                }
                Spacer(minLength: 0)
                Button { removing = g } label: { Image(systemName: "xmark").foregroundStyle(Brand.muted).frame(width: 44, height: 44) }.accessibilityLabel(tr("Remove goal"))
            }
            Small(g.status.message, color)
        }
    }

    /// This month in three numbers, and (Pro) its weeks as bars.
    private func month(_ r: MonthlyRecap) -> some View {
        let nums: [(String, String)] = [("\(r.workouts)", r.workouts == 1 ? tr("workout") : tr("workouts")), ("\(r.records)", r.records == 1 ? tr("record") : tr("records")), (Units.short(r.volumeKg), Units.label)]
        return RedCard {
            Caption(tr("{0} so far", monthLabel(Date())), Brand.link)
            HStack { ForEach(nums, id: \.1) { n, l in VStack(alignment: .leading, spacing: 0) { Text(n).font(Typo.number(44)).foregroundStyle(Brand.ink); Small(l) }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine) } }
            if model.pro {
                if let b = r.bestLift { Small(tr("Biggest gain: {0}, +{1}% estimated max", b.name, Int(b.pct.rounded()))) }
                if let m = r.topMuscle { Small(tr("Most trained: {0}", m.label.lowercased())) }
                let w = weeks
                if w.count > 1, (w.max() ?? 0) > 0 { WeekBars(values: w, labels: w.indices.map { $0 == w.count - 1 ? tr("Now") : tr("Wk {0}", $0 + 1) }) }
            }
        }
    }

    private var weeks: [Double] {
        let cal = Calendar.current, now = Date(), last = (cal.component(.day, from: now) - 1) / 7
        var out = Array(repeating: 0.0, count: last + 1)
        for h in model.history {
            let d = Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)
            if cal.isDate(d, equalTo: now, toGranularity: .month) { let w = (cal.component(.day, from: d) - 1) / 7; if w <= last { out[w] += h.volumeKg } }
        }
        return out
    }
}

/// New strength goal: the lift, a target with − and +, and by when.
struct AddGoalSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var exId: Int64?
    @State private var target: Double?
    @State private var weeks = 12
    @State private var date = Calendar.current.date(byAdding: .weekOfYear, value: 12, to: Date()) ?? Date()
    @State private var choosing = false

    private var options: [ExerciseInfo] { model.stats.tracked.isEmpty ? model.exercises.filter { $0.isCompound && $0.equipType != .bodyweight } : model.stats.tracked }

    var body: some View {
        let ex = options.first { $0.id == exId } ?? options.first
        let now = ex.flatMap { model.stats.e1rmSeries[$0.id]?.last?.value }.map { Units.toDisplay($0) }
        let step = Units.lbs ? 5.0 : 2.5
        // Starts a little above where you are, on a round number.
        let t = target ?? now.map { ($0 * 1.08 / step).rounded(.up) * step } ?? (Units.lbs ? 135 : 60)
        let diff = now.map { t - $0 }
        FullPage(tr("New strength goal")) {
            Rows([Line("dumbbell", ex?.name ?? tr("Pick an exercise"), now.map { tr("Your current estimated max: {0}", trimNum($0) + " " + Units.label) }) { choosing = true }.any()])
            BigStepper(label: tr("Target estimated max ({0})", Units.label), value: trimNum(t),
                       note: diff.map { $0 > 0 ? tr("{0} more than now", trimNum($0) + " " + Units.label) : tr("You're already there. Aim a little higher.") }, size: 76,
                       less: { target = max(step, t - step) }, more: { target = min(2000, t + step) })
            Caption(tr("By when"))
            Chips(options: [(4, tr("4 weeks")), (8, tr("8 weeks")), (12, tr("12 weeks")), (0, tr("Pick a date"))], selected: { $0 == weeks }) { w in
                weeks = w
                if w > 0 { date = Calendar.current.date(byAdding: .weekOfYear, value: w, to: Date()) ?? date }
            }
            if weeks == 0 { DatePicker(tr("By when"), selection: $date, in: Date().addingTimeInterval(86_400)..., displayedComponents: .date).datePickerStyle(.graphical).tint(Brand.blue) }
            pace(diff, now)
            BigButton(tr("Save goal"), enabled: ex != nil) { if let ex { model.addGoal(exerciseId: ex.id, targetDisplay: t, deadline: date); dismiss() } }
        }
        .sheet(isPresented: $choosing) {
            FullPage(tr("Pick an exercise")) {
                Rows(options.map { e in
                    Line("dumbbell", e.name, model.stats.e1rmSeries[e.id]?.last.map { tr("Estimated max {0}", Units.w($0.value)) }, action: { exId = e.id; target = nil; choosing = false }) { Tick(on: e.id == ex?.id) }.any()
                })
            }
        }
    }

    private func pace(_ diff: Double?, _ now: Double?) -> some View {
        let w = max(1, date.timeIntervalSinceNow / 604_800)
        let fast = (diff ?? 0) > 0 && (now ?? 0) > 0 && (diff ?? 0) / w / (now ?? 1) * 100 > 1.5
        return NoteBox("sparkles", fast ? tr("That's fast. More weeks gives you a better chance.") : tr("That gives you time to build up slowly."), tr("Estimated max is worked out from your sets. You never need to actually test it."))
    }
}

// MARK: - Muscles, recovery, month, balance

private func dotLabel(_ c: Color, _ t: String) -> some View { HStack(spacing: 6) { Circle().fill(c).frame(width: 10, height: 10); Text(t).font(Typo.small).foregroundStyle(Brand.muted) } }

private func depthLegend() -> some View {
    let a = BodyScene.rgb(UIColor(Brand.blue))
    return HStack(spacing: 14) { ForEach([(0.0, tr("Some sets")), (0.5, tr("Good week")), (1.0, tr("Lots"))], id: \.0) { h, l in dotLabel(Color(rgb: BodyMaps.shade(a, h)), l) } }.frame(maxWidth: .infinity)
}

/// Tap a muscle to find exercises for it, and add them to your next workout.
struct MusclesExplorerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var start: String? = nil
    @State private var group: String?
    @State private var back = false

    var body: some View {
        let s = model.stats
        RedPage(tr("Muscles")) {
            Segments(options: [(false, tr("Front")), (true, tr("Back"))], selected: back) { back = $0 }
            Body3DView(slots: [BodySlot(female: model.bodyFemale)], heat: MuscleWeek.bodyHeat(s.weeklySets, target: s.weeklyTarget), facing: back ? 1 : 0, highlight: group,
                       accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Tap a muscle"), onTap: { g in if let g { withAnimation { group = g } } })
                .frame(height: 420)
            Small(tr("Drag to turn · tap a muscle"), center: true)
            if let g = group { list(g) }
        }
        .onAppear { if group == nil, let st = start { group = st; back = ["upperback", "back", "glutes", "legsback", "armsback", "calves"].contains(st) } }
    }

    private func list(_ g: String) -> some View {
        let sets = model.stats.weeklySets.filter { MuscleWeek.bodyGroups($0.0).contains(g) }.map(\.1).max() ?? 0
        return RedCard(hot: true) {
            Text(BodyMaps.label(g)).font(Typo.title).foregroundStyle(Brand.ink)
            Small((sets == 1 ? tr("1 set this week") : tr("{0} sets this week", sets)) + " · " + (model.active != nil ? tr("+ adds it to the workout you're doing now.") : tr("+ adds it to your next workout.")))
            ForEach(BodyMaps.exercises(for: g, in: model.exercises, timesDone: model.timesDone)) { e in
                let on = model.upNext.contains(e.id) || (model.active?.sets.contains { $0.exerciseId == e.id } ?? false)
                Rectangle().fill(Brand.blueBorder).frame(height: 1)
                HStack(spacing: 12) {
                    LiftPic(name: e.name)
                    VStack(alignment: .leading, spacing: 2) { Text(e.name).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(e.equipType.label) }
                    Spacer(minLength: 0)
                    Button { if model.upNext.contains(e.id) { model.unqueueNext(e.id) } else { _ = model.queueNext(e.id) } } label: { Image(systemName: on ? "checkmark" : "plus").font(.body.weight(.bold)).foregroundStyle(on ? Brand.up : Brand.link).frame(width: 44, height: 44) }
                        .accessibilityLabel(on ? tr("Added") : tr("Add {0}", e.name))
                }
            }
        }
    }
}

struct RecoveryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var openMuscle: (String) -> Void
    @State private var showPro = false

    var body: some View {
        let now = model.nowMs, muscleOf = model.muscleOf, sets = model.completedSets
        let r = BodyMaps.recovery(sets, muscleOf: muscleOf, now: now)
        let best = BodyMaps.bestToday(r)
        let tired = BodyMaps.groups.filter { r[$0] == .resting }
        RedPage(tr("Recovery")) {
            Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], fixed: model.pro ? colors(r) : [:], accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Recovery map"))
                .frame(height: 360).blur(radius: model.pro ? 0 : 6)
            HStack(spacing: 16) { dotLabel(Color(rgb: BodyMaps.ready), tr("Ready")); dotLabel(Color(rgb: BodyMaps.almost), tr("Almost")); dotLabel(Color(rgb: BodyMaps.resting), tr("Resting")) }.frame(maxWidth: .infinity)
            if !model.pro { LockedCard(title: tr("Recovery map"), blurb: tr("See which muscles are rested and ready, and which need another day.")) { showPro = true } } else {
                RedCard {
                    Caption(tr("Best today"), Brand.link)
                    Text(best.isEmpty ? tr("A rest day") : best.prefix(2).map(BodyMaps.label).joined(separator: " " + tr("and") + " ")).font(Typo.jakarta(26, .heavy)).foregroundStyle(Brand.ink)
                    if best.isEmpty { Small(tr("Everything is still recovering. A rest day or light cardio is a good choice.")) }
                    if let g = best.first { BigButton(tr("Find exercises for {0}", BodyMaps.label(g).lowercased())) { openMuscle(g) } }
                }
                if !tired.isEmpty { Rows(tired.prefix(4).map { t in Line("clock", BodyMaps.label(t), tr("Needs about {0} more hours", BodyMaps.hoursToReady(t, sets, muscleOf: muscleOf, now: now)), action: nil) { EmptyView() }.any() }) }
                Small(tr("A guide from your logged sets, not medical advice. Go by how you feel."))
            }
        }
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }

    private func colors(_ r: [String: BodyMaps.Recovery]) -> [String: UIColor] {
        var out: [String: UIColor] = [:]
        for g in BodyMaps.groups { out[g] = UIColor(Color(rgb: r[g] == .resting ? BodyMaps.resting : r[g] == .almost ? BodyMaps.almost : BodyMaps.ready)) }
        return out
    }
}

struct MonthHeatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var monthsBack = 0
    /// -1 = whole month, otherwise the week number (0-based).
    @State private var week = -1
    @State private var showPro = false
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }

    var body: some View {
        let first = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
        let start = cal.date(byAdding: .month, value: -monthsBack, to: first) ?? first, end = cal.date(byAdding: .month, value: 1, to: start) ?? start
        let weeks: [(Date, Date)] = (0..<6).compactMap { i in
            guard let a = cal.date(byAdding: .day, value: 7 * i, to: start), a < end, let b = cal.date(byAdding: .day, value: 7, to: a) else { return nil }
            return (a, min(end, b))
        }
        let span = weeks.indices.contains(week) ? weeks[week] : (start, end)
        let per = BodyMaps.setsPerGroup(model.completedSets, muscleOf: model.muscleOf, from: Int64(span.0.timeIntervalSince1970 * 1000), to: Int64(span.1.timeIntervalSince1970 * 1000))
        let heat = BodyMaps.heat(per, target: max(1, model.stats.weeklyTarget) * (week < 0 ? 4 : 1))
        let top = Array(per.filter { $0.key != "upperback" && $0.value > 0 }.sorted { $0.value > $1.value }.prefix(2))
        RedPage(tr("Month heat map")) {
            if model.pro {
                HStack {
                    Button { monthsBack += 1; week = -1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel(tr("Earlier"))
                    Text(monthTitle(start)).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(maxWidth: .infinity)
                    Button { monthsBack = max(0, monthsBack - 1); week = -1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(monthsBack == 0).accessibilityLabel(tr("Later"))
                }
                .tint(Brand.link)
                Segments(options: weeks.indices.map { ($0, tr("Wk {0}", $0 + 1)) } + [(-1, tr("Month"))], selected: week) { week = $0 }
            }
            Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: model.pro ? heat : [:], replay: week + 1 + monthsBack * 10, accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Month heat map"))
                .frame(height: 360).blur(radius: model.pro ? 0 : 6)
            depthLegend()
            if !model.pro { LockedCard(title: tr("Month heat map"), blurb: tr("Your whole month on the body, week by week.")) { showPro = true } }
            else if !top.isEmpty {
                RedCard {
                    Caption(tr("Most trained"))
                    HStack { ForEach(top, id: \.key) { g, n in VStack(alignment: .leading, spacing: 2) { Text(BodyMaps.label(g)).font(Typo.title).foregroundStyle(Brand.ink); Small(n == 1 ? tr("1 set") : tr("{0} sets", n)) }.frame(maxWidth: .infinity, alignment: .leading) } }
                }
            }
        }
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }
}

/// A bar with a white line where your goal is.
private struct GoalBar: View {
    let part: Double, line: Double, ok: Bool
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Brand.track).frame(height: 8)
                Capsule().fill(ok ? Brand.up : Brand.blue).frame(width: g.size.width * CGFloat(min(1, max(0, part))), height: 8)
                Rectangle().fill(Brand.ink).frame(width: 2, height: 18).offset(x: g.size.width * CGFloat(min(1, line)))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 20)
    }
}

/// Sets per muscle group against your goal, and the one thing that would even it out.
struct BalancePage: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @State private var days = 7
    @State private var showPro = false

    var body: some View {
        let now = model.nowMs, from = now - Int64(days) * 86_400_000
        let counts = Radar.counts(model.completedSets, muscleOf: model.muscleOf, from: from, to: now + 1)
        let target = Radar.target(daysPerWeek: model.weekGoal?.target ?? 3)
        let per = Dictionary(MuscleWeek.setsPerMuscle(model.completedSets, muscleOf: model.muscleOf, from: from, to: now + 1), uniquingKeysWith: +)
        RedPage(tr("Muscle balance")) {
            Segments(options: [7, 30, 90].map { ($0, tr("{0} days", $0) + ($0 != 7 && !model.pro ? " · Pro" : "")) }, selected: days) { if $0 != 7, !model.pro { showPro = true } else { days = $0 } }
            if counts.values.reduce(0, +) == 0 { EmptyBox(tr("Nothing to balance yet"), tr("Log a workout to see how your sets are spread across muscles.")) } else {
                RedCard { ForEach(rows(counts, target), id: \.0) { g, week, goal in line(g.label, week, goal) } }
                Small(tr("The line is about how many hard sets a week your goal needs. Numbers are sets per week."))
                fix(BodyMaps.balance(per))
                Rows([Line("list.bullet", tr("Your week in review"), model.stats.review.map { tr("{0} of {1} sessions", $0.sessions, $0.targetSessions) } ?? tr("Sets per muscle and your week")) { open(.review) }.any()])
            }
        }
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }

    private func rows(_ counts: [MuscleGroup: Int], _ target: [MuscleGroup: Int]) -> [(MuscleGroup, Double, Double)] {
        Radar.axes.map { g in (g, Double(counts[g] ?? 0) / (Double(days) / 7), Double(max(1, target[g] ?? 1))) }.sorted { $0.1 / $0.2 > $1.1 / $1.2 }
    }

    private func line(_ label: String, _ week: Double, _ goal: Double) -> some View {
        HStack(spacing: 8) {
            Text(label).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.8).frame(width: 92, alignment: .leading)
            GoalBar(part: week / (goal * 1.6), line: 1 / 1.6, ok: week >= goal * 0.8)
            Text("\(Int(week.rounded()))").font(Typo.number(24)).foregroundStyle(Brand.ink).frame(width: 40, alignment: .trailing)
        }
        .frame(minHeight: 34).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func fix(_ b: BodyMaps.Balance) -> some View {
        if let h = b.headline {
            let ex = b.fix.flatMap { m in MuscleWeek.bodyGroups(m).first }.flatMap { BodyMaps.exercises(for: $0, in: model.exercises, timesDone: model.timesDone, limit: 1).first }
            RedCard(hot: true) {
                HStack(spacing: 14) {
                    BodyThumb(heat: Dictionary(b.behind.map { ($0, 1.0) }, uniquingKeysWith: { a, _ in a }), female: model.bodyFemale).frame(width: 116)
                    Text(h).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                }
                if let ex {
                    let on = model.upNext.contains(ex.id)
                    BigButton(on ? tr("Added: {0}", ex.name) : model.active != nil ? tr("Add {0} to this workout", ex.name) : tr("Add {0} to my next workout", ex.name), enabled: !on) { _ = model.queueNext(ex.id) }
                }
            }
        } else { NoteBox("checkmark", tr("Nicely balanced. Keep it up.")) }
    }
}

/// Your week in review: sessions, volume, strength changes, sets per muscle and what to focus on.
struct ReviewPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = model.stats, target = max(1, s.weeklyTarget)
        let scale = max(Double(target) * 1.5, Double(s.weeklySets.map(\.1).max() ?? 0))
        RedPage(tr("Your week in review")) {
            if let r = s.review {
                RedCard {
                    HStack {
                        big("\(r.sessions)/\(r.targetSessions)", tr("sessions"))
                        big(Units.short(r.volumeKg), Units.label + (r.prevVolumeKg > 0 ? tr(" ({0} vs last week)", "\(Fmt.signedOneDecimal((r.volumeKg - r.prevVolumeKg) / r.prevVolumeKg * 100))%") : ""))
                    }
                }
                if !r.liftChanges.isEmpty {
                    Caption(tr("Strength changes (estimated max)"))
                    Rows(r.liftChanges.map { c in
                        HStack { Text(c.name).font(Typo.bodyBold).foregroundStyle(Brand.ink); Spacer(); Text("\(Units.num(c.before)) → \(Units.w(c.now))").font(Typo.bodyBold).foregroundStyle(c.now >= c.before ? Brand.up : Brand.muted) }.frame(minHeight: 52).any()
                    })
                }
                if !r.focus.isEmpty { RedCard { Caption(tr("Focus for next week"), Brand.link); ForEach(r.focus, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.ink) } } }
            }
            Caption(tr("Sets per muscle, last 7 days"))
            RedCard {
                ForEach(Array(s.weeklySets.enumerated()), id: \.offset) { _, p in
                    HStack(spacing: 8) {
                        Text(p.0.label).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1).frame(width: 104, alignment: .leading)
                        GoalBar(part: Double(p.1) / scale, line: Double(target) / scale, ok: Double(p.1) >= Double(target) * 0.8)
                        Text("\(p.1)").font(Typo.number(24)).foregroundStyle(Brand.ink).frame(width: 34, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
                Small(tr("Target ≈ {0} hard sets per muscle per week for your goal.", s.weeklyTarget))
            }
        }
    }
    private func big(_ n: String, _ l: String) -> some View { VStack(alignment: .leading, spacing: 0) { Text(n).font(Typo.number(44)).foregroundStyle(Brand.ink); Small(l) }.frame(maxWidth: .infinity, alignment: .leading) }
}

// MARK: - Share your week

struct ShareWeekView: View {
    @Environment(AppModel.self) private var model
    @State private var style = 0   // 0 body, 1 body + lifts, 2 just numbers
    @State private var bodyImage: UIImage?

    var body: some View {
        RedPage(tr("Share your week")) {
            card.frame(width: 300, height: 533).clipShape(RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0x6A2636))).frame(maxWidth: .infinity)
            Segments(options: [(0, tr("Body")), (1, tr("Body + lifts")), (2, tr("Just numbers"))], selected: style) { style = $0 }
            BigButton(tr("Share or save")) {
                let r = ImageRenderer(content: card.frame(width: 300, height: 533)); r.scale = 3.6
                if let img = r.uiImage { ImageShare.present(img, caption: tr("My week on Ironcue")) }
            }
        }
        .task {
            let s = model.stats
            bodyImage = BodyScene.picture(slots: [BodySlot(female: model.bodyFemale)], heat: MuscleWeek.bodyHeat(s.weeklySets, target: s.weeklyTarget), accent: UIColor(Brand.blue), size: CGSize(width: 600, height: 1100))
        }
    }

    private var lifts: [String] {
        let names = Dictionary(model.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }), from = WeekGoal.weekStart(model.nowMs)
        var best: [Int64: LoggedSet] = [:]
        for s in model.completedSets where s.startedAt >= from && s.weightKg > 0 { if (best[s.exerciseId]?.weightKg ?? -1) < s.weightKg { best[s.exerciseId] = s } }
        return best.values.sorted { $0.weightKg > $1.weightKg }.prefix(3).map { "\(names[$0.exerciseId] ?? "") · \(Units.w($0.weightKg)) × \($0.reps)" }
    }

    private var card: some View {
        let w = ProgressWeek.compute(model.history.map { ($0.workout.startedAt, $0.volumeKg) }, now: model.nowMs)
        let grey = Color(hex: 0xA8A9B2)
        return ZStack(alignment: .top) {
            BarbellArt.night
            Image(uiImage: BarbellArt.now("l09")).resizable().scaledToFill().frame(width: 300, height: 130).clipped()
            VStack(alignment: .leading, spacing: 4) {
                Color.clear.frame(height: 96)
                Text(tr("MY WEEK · {0}", shortDay(WeekGoal.weekStart(model.nowMs)).uppercased())).font(Typo.caps).foregroundStyle(Color(hex: 0xF0637A))
                HStack {
                    VStack(alignment: .leading, spacing: 0) { Text("\(w.workouts)").font(Typo.number(52)).foregroundStyle(.white); Text(w.workouts == 1 ? tr("workout") : tr("workouts")).font(Typo.small).foregroundStyle(grey) }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) { Text(Units.short(w.liftedKg)).font(Typo.number(52)).foregroundStyle(.white); Text(tr("{0} lifted", Units.label)).font(Typo.small).foregroundStyle(grey) }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if style != 0 { ForEach(lifts, id: \.self) { Text("★ " + $0).font(Typo.small).foregroundStyle(.white).lineLimit(1) } }
                if style != 2, let img = bodyImage { Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity) } else { Spacer(minLength: 0) }
                Text(tr("Tracked with Ironcue")).font(Typo.small).foregroundStyle(grey).frame(maxWidth: .infinity)
            }
            .padding(18)
        }
    }
}

// MARK: - One past workout

/// A past workout: its muscles and numbers, then each exercise with its sets as chips (tap one to fix it).
struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workoutId: Int64
    var start: () -> Void = {}
    @State private var editing: WorkoutSet?
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false
    @State private var moving: WorkoutSet?
    @State private var movingToNew: WorkoutSet?
    @State private var composing: PostDraft?
    @State private var setUpFirst: PostDraft?
    @State private var afterSetUp: PostDraft?

    var body: some View {
        RedPage(model.workout(workoutId)?.title ?? tr("Workout")) {
            if let w = model.workout(workoutId) { content(w) } else { EmptyBox(tr("Workout not found"), tr("This workout was deleted.")) }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { menu } }
        .task { if model.account != nil, model.socialProfile == nil { await model.loadSocial() } }
        .sheet(item: $composing) { d in PostComposer(summary: d.summary) }
        .sheet(item: $setUpFirst, onDismiss: { if model.socialProfile?.isPublic == true, let d = afterSetUp { composing = d }; afterSetUp = nil }) { d in ProfileEditor().onAppear { afterSetUp = d } }
        .sheet(item: $editing) { s in
            let block = model.workout(workoutId)?.sets.filter { $0.order == s.order } ?? []
            EditSetSheet(set: s, name: model.exercise(s.exerciseId)?.name, number: (block.firstIndex { $0.id == s.id } ?? 0) + 1, timed: model.exercise(s.exerciseId)?.timed == true, canDelete: (model.workout(workoutId)?.sets.count ?? 0) > 1,
                         onSave: { model.editSet(workoutId: workoutId, $0) }, onDelete: { model.deleteSet(workoutId: workoutId, setId: s.id) },
                         onMove: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { moving = s } })
        }
        .confirmationDialog(tr("Move to which exercise?"), isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let s = moving, let w = model.workout(workoutId) {
                ForEach(w.blocks.map(\.order).filter { $0 != s.order }, id: \.self) { o in
                    Button(w.sets.first { $0.order == o }.flatMap { model.exercise($0.exerciseId)?.name } ?? tr("Exercise")) { model.moveSet(workoutId: workoutId, s, toOrder: o) }
                }
                Button(tr("Another exercise…")) { movingToNew = s }
                Button(tr("Cancel"), role: .cancel) {}
            }
        }
        .sheet(item: $movingToNew) { s in
            ExercisePicker(exercises: model.exercises, onPick: { ex in model.moveSetToNewExercise(workoutId: workoutId, s, exerciseId: ex.id); movingToNew = nil }, equipment: model.profile?.equipment, title: tr("Move set to…"))
        }
        .alert(tr("Rename workout"), isPresented: $renaming) {
            TextField(tr("Name"), text: $newTitle)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Save")) { model.renameWorkout(workoutId, newTitle) }
        }
        .alert(tr("Delete workout?"), isPresented: $confirmDelete) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive) { model.deleteWorkout(workoutId); dismiss() }
        } message: { Text(tr("This also removes it from your stats and the coach's history.")) }
    }

    private var menu: some View {
        Menu {
            if canPost { Button(tr("Post to feed"), systemImage: "person.2") { post() } }
            Button(tr("Rename workout"), systemImage: "pencil") { newTitle = model.workout(workoutId)?.title ?? ""; renaming = true }
            Button(tr("Delete workout"), systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: { Image(systemName: "ellipsis") }.accessibilityLabel(tr("More"))
    }

    private var canPost: Bool { model.account != nil && model.workout(workoutId)?.finishedAt != nil }
    private func post() {
        guard let s = model.postSummary(for: workoutId) else { return }
        if model.socialProfile?.isPublic == true { composing = PostDraft(summary: s) } else { setUpFirst = PostDraft(summary: s) }
    }

    @ViewBuilder private func content(_ w: Workout) -> some View {
        let item = model.history.first { $0.id == workoutId }
        let won = Set(model.recordHistory.filter { $0.workoutId == workoutId && $0.record.kind != .heaviest }.map(\.record.exerciseId))
        RedCard {
            HStack(spacing: 18) {
                BodyThumb(heat: heatOf(Set(w.sets.map(\.exerciseId)).compactMap { model.exercise($0) }), female: model.bodyFemale).frame(width: 150)
                VStack(alignment: .leading, spacing: 0) {
                    number("\(w.sets.filter(\.completed).count)", tr("sets"))
                    if let item { number("\(item.durationMin)", tr("min")); number(Units.short(item.volumeKg), Units.label) }
                }
            }
        }
        Small(tr("{0} · tap a set to fix it", dateText(w.startedAt)))
        ForEach(w.blocks.map { DetailBlock(order: $0.order, sets: $0.sets) }) { b in blockCard(b, won) }
        if item != nil { BigButton(tr("Do it again")) { model.repeatWorkout(workoutId); start() } }
        if canPost { BigButton(tr("Post to feed"), quiet: true) { post() } }
        if let item { ShareCardButton(summary: model.shareSummary(item)) }
        Small(tr("Changes update your stats and your coach's next plan."))
    }

    private func number(_ n: String, _ u: String) -> some View { HStack(alignment: .lastTextBaseline, spacing: 5) { Text(n).font(Typo.number(36)).foregroundStyle(Brand.ink); Small(u) } }

    private func blockCard(_ b: DetailBlock, _ won: Set<Int64>) -> some View {
        let id = b.sets.first?.exerciseId ?? 0, ex = model.exercise(id), gold = won.contains(id)
        return RedCard {
            HStack(spacing: 14) {
                if gold { ZStack { HexMedal(text: "", tier: 4, size: 48); Image(systemName: "trophy.fill").font(.caption2).foregroundStyle(.white) } } else { LiftPic(name: ex?.name ?? "") }
                VStack(alignment: .leading, spacing: 2) { Text(ex?.name ?? tr("Exercise")).font(Typo.bodyBold).foregroundStyle(Brand.ink); if gold { Small(tr("New record"), Brand.gold) } }
            }
            Flow { ForEach(b.sets) { s in Chip(text(s, ex), false) { editing = s } } }
        }
    }

    private func text(_ s: WorkoutSet, _ ex: ExerciseInfo?) -> String {
        (ex?.timed == true ? tr("{0} s", s.reps) : s.weightKg > 0 ? "\(Units.num(s.weightKg)) × \(s.reps)" : tr("{0} reps", s.reps)) + (s.rir.map { tr("  ·  {0} left", $0) } ?? "")
    }
}

/// Fix one set of a past workout: − and + (tap a number to type it), how hard it was, move it or delete it.
struct EditSetSheet: View {
    let set: WorkoutSet
    var name: String? = nil
    var number = 0
    var timed = false
    let canDelete: Bool
    let onSave: (WorkoutSet) -> Void
    let onDelete: () -> Void
    var onMove: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var weight: Double?
    @State private var reps: Int?
    @State private var left: Int?
    @State private var loaded = false
    @State private var typing: String?
    @State private var text = ""

    var body: some View {
        let step = Units.lbs ? 5.0 : 2.5, shown = Units.toDisplay(max(0, set.weightKg))
        let w = weight ?? shown, r = reps ?? set.reps, most = timed ? 3600 : 200
        BottomSheet(number > 0 ? tr("Edit set {0}", number) : tr("Edit set")) {
            if let name { Small(name) }
            if !timed { BigStepper(label: Units.label, value: trimNum(w), size: 54, less: { weight = max(0, w - step) }, more: { weight = min(2000, w + step) }, tap: { text = trimNum(w); typing = "w" }) }
            BigStepper(label: timed ? tr("seconds") : tr("reps"), value: "\(r)", size: 54, less: { reps = max(1, r - (timed ? 5 : 1)) }, more: { reps = min(most, r + (timed ? 5 : 1)) }, tap: { text = "\(r)"; typing = "r" })
            if !timed { Caption(tr("Reps left")); Segments(options: [(0, "0"), (1, "1"), (2, "2"), (3, "3"), (4, "4+")], selected: left.map { min($0, 4) }) { left = left == $0 ? nil : $0 } }
            Rows([
                onMove.map { m in Line("arrow.left.arrow.right", tr("Move to another exercise")) { dismiss(); m() }.any() },
                canDelete ? Line("trash", tr("Delete this set")) { onDelete(); dismiss() }.any() : nil,
            ])
            BigButton(tr("Save changes")) {
                var s = set
                // An unchanged weight is saved exactly as it was (no rounding from switching units).
                s.weightKg = timed ? 0 : (w == shown ? set.weightKg : Units.fromDisplay(w)); s.reps = r; s.rir = timed ? nil : left
                onSave(s); dismiss()
            }
        }
        .onAppear { if !loaded { left = set.rir; loaded = true } }
        .alert(typing == "w" ? tr("Weight ({0})", Units.label) : timed ? tr("Seconds") : tr("Reps"), isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } })) {
            TextField("", text: $text).keyboardType(typing == "w" ? .decimalPad : .numberPad)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Done")) {
                if typing == "w" { if let v = Double(text.replacingOccurrences(of: ",", with: ".")), v.isFinite, (0...2000).contains(v) { weight = v } }
                else if let v = Int(text), (1...most).contains(v) { reps = v }
            }
        }
    }
}
