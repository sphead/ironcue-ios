import SwiftUI
import RepWiseCore

/// Progress in three tabs: This week (two numbers and the muscles you trained), Lifts (each lift with its trend,
/// then records and badges), and History (by month, with exercise pictures).
enum ProgressPane: Hashable { case week, lifts, history }

struct ProgressTabsView: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @Binding var tab: ProgressPane
    var start: () -> Void = {}

    var body: some View {
        // The answer first: how you do against yourself a month ago.
        let races = Race.list(model), ahead = races.filter { $0.now > $0.then }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 4) {
                    PageTitle(ahead == 0 ? tr("Progress") : ahead == races.count && ahead > 1 ? tr("You're ahead on all {0}", ahead) : tr("You're ahead on {0} of {1}", ahead, races.count))
                    BellButton(); AccountButton()
                }
                Segments(options: [(ProgressPane.week, tr("This week")), (.lifts, tr("Lifts")), (.history, tr("History"))], selected: tab) { tab = $0 }
                switch tab {
                case .week: ProgressWeekTab(open: open, races: races)
                case .lifts: ProgressLiftsTab(open: open)
                case .history: ProgressHistoryTab(open: open)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .tabPage()
    }
}

/// One row of words: a title, a line under it, and what's at the end. Only tappable with `action`.
struct PlainRow<End: View>: View {
    let title: String, sub: String?, action: (() -> Void)?
    @ViewBuilder let end: () -> End
    init(_ title: String, _ sub: String? = nil, action: (() -> Void)? = nil, @ViewBuilder end: @escaping () -> End) { self.title = title; self.sub = sub; self.action = action; self.end = end }
    private var row: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                if let sub, !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            end()
        }
        .padding(.vertical, 9).frame(minHeight: 56).contentShape(Rectangle())
    }
    var body: some View { if let action { Button(action: action) { row }.buttonStyle(.plain) } else { row.accessibilityElement(children: .combine) } }
    func any() -> AnyView { AnyView(self) }
}

// MARK: - This week

private struct ProgressWeekTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    let races: [Race]
    @State private var lastWeek = false
    @State private var tapped: String?
    @State private var bodyPages = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lastWeekSets: [(Muscle, Int)] {
        let now = Int64(Date().timeIntervalSince1970 * 1000), week: Int64 = 7 * 24 * 3_600_000
        let muscleOf = Dictionary(model.exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
        return MuscleWeek.setsPerMuscle(model.completedSets, muscleOf: muscleOf, from: now - 2 * week, to: now - week)
    }

    private func groupSets(_ g: String, _ week: [(Muscle, Int)]) -> Int {
        week.filter { MuscleWeek.bodyGroups($0.0).contains(g) }.map(\.1).max() ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            muscles
            if !races.isEmpty { lifts }
            rows
        }
        .sheet(isPresented: $bodyPages) {
            OptionsSheet(title: tr("Muscles and recovery"), options: [
                SheetOption("hand.tap", tr("Muscles"), tr("Tap a muscle to see its exercises")) { open(.explore(nil)) },
                SheetOption("chart.bar", tr("Muscle balance"), tr("Sets per muscle and what's behind")) { open(.muscles) },
                SheetOption("bolt.heart", tr("Recovery"), model.pro ? nil : tr("Part of Pro")) { open(.recovery) },
                SheetOption("calendar", tr("Month"), model.pro ? nil : tr("Part of Pro")) { open(.month) },
            ])
        }
    }

    /// Your body, front and back: drag sideways to turn; tap a muscle for its sets.
    private var muscles: some View {
        let s = model.stats, week = lastWeek ? lastWeekSets : s.weeklySets, heat = MuscleWeek.bodyHeat(week, target: s.weeklyTarget)
        return VStack(spacing: 4) {
            Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: heat,
                       pulse: lastWeek ? [] : MuscleWeek.behind(heat, workoutsThisWeek: s.workoutsThisWeek),
                       replay: lastWeek ? 1 : 0, focus: tapped, highlight: tapped, accent: UIColor(Brand.blue),
                       reduceMotion: reduceMotion, onTap: { g in withAnimation(.easeOut(duration: 0.25)) { tapped = g } })
                .frame(maxWidth: .infinity).frame(height: 330)
                .overlay(WeekWipe(trigger: lastWeek))
            // Tap a muscle: the camera eases in and its numbers slide up; tap beside the body to go back.
            if let g = tapped {
                MuscleFocusCard(group: g, setsThisWeek: groupSets(g, week), onOpen: { open(.explore(g)) }, onPro: { open(.recovery) },
                                onClose: { withAnimation(.easeOut(duration: 0.25)) { tapped = nil } })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if model.history.isEmpty { Small(tr("Train and the muscles you work light up here."), center: true).padding(.vertical, 10) } else {
                Button { withAnimation(.easeInOut(duration: 0.2)) { lastWeek.toggle(); tapped = nil } } label: {
                    Text(lastWeek ? tr("Show this week") : tr("Show last week")).font(Typo.label).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Muscles this week") + ". " + (MuscleWeek.line(MuscleWeek.levels(s.weeklySets, target: s.weeklyTarget)) ?? ""))
    }

    /// Your main lifts today, and how far they are from a month ago.
    private var lifts: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(races) { r in
                    let more = r.now - r.then
                    VStack(spacing: 0) {
                        Text(r.name).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center).lineLimit(2)
                        Text(Units.num(r.now)).font(Typo.number(46)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
                        Text(abs(more) < 0.05 ? tr("Same") : (more > 0 ? "+" : "−") + Units.w(abs(more))).font(Typo.bodyBold).foregroundStyle(more > 0.05 ? Brand.up : Brand.muted)
                    }
                    .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
            Small(tr("Compared with a month ago"), center: true)
        }
        .padding(.vertical, 8)
    }

    private var rows: some View {
        let now = Int64(Date().timeIntervalSince1970 * 1000), w = ProgressWeek.compute(model.history.map { ($0.workout.startedAt, $0.volumeKg) }, now: now)
        let trained = !model.history.isEmpty, pro = model.pro
        return Rows([
            PlainRow(tr("This week"), w.liftedKg > 0 ? liftedLine(w) : nil) { Text(model.weekGoal.map { tr("{0} of {1}", w.workouts, $0.target) } ?? "\(w.workouts)").font(Typo.number(30)).foregroundStyle(Brand.ink) }.any(),
            PlainRow(tr("Muscles and recovery"), action: { bodyPages = true }) { Arrow() }.any(),
            trained ? PlainRow(tr("Records"), action: { open(.records) }) { Arrow() }.any() : nil,
            trained ? PlainRow(tr("Goals and monthly recap"), pro ? nil : tr("Part of Pro"), action: { open(.goals) }) { Arrow() }.any() : nil,
            PlainRow(tr("Body"), BodyLog.latest(model.bodyLog, .weight).map { BodyLog.format(.weight, $0.value) } ?? tr("Only you see it"), action: { open(.body) }) { Arrow() }.any(),
            trained ? PlainRow(tr("Share my week"), action: { open(.shareWeek) }) { Arrow() }.any() : nil,
        ])
    }

    private func liftedLine(_ w: ProgressWeek) -> String {
        let lifted: String = Units.short(w.liftedKg) + " " + tr("{0} lifted", Units.label)
        guard let c = w.changePct else { return lifted }
        let sign: String = c >= 0 ? "+" : "−"
        return lifted + ", " + sign + tr("{0}% vs last week", abs(c))
    }
}

/// Your main lifts (three at most) a month ago and in the last 30 days.
private struct Race: Identifiable {
    let id: Int64, name: String, then: Double, now: Double

    @MainActor static func list(_ model: AppModel) -> [Race] {
        let tracked = model.stats.tracked.map(\.id), now = model.nowMs
        let lifts = model.bestLifts.filter { !$0.bodyweightOnly }.sorted { a, b in
            let x = tracked.firstIndex(of: a.exerciseId) ?? Int.max, y = tracked.firstIndex(of: b.exerciseId) ?? Int.max
            return x != y ? x < y : a.bestMaxKg > b.bestMaxKg
        }
        var out: [Race] = []
        for l in lifts.prefix(12) where out.count < 3 {
            let sets = model.exerciseStats(l.exerciseId).sessions.flatMap { d in d.sets.map { (d.at, $0.weightKg) } }
            guard let p = LiftRace.pair(sets, now: now) else { continue }
            out.append(Race(id: l.exerciseId, name: l.name, then: p.then, now: p.now))
        }
        return out
    }
}

/// The body picture with this week's muscles coloured in: full colour when done, faded when started.
struct MuscleWeekPicture: View {
    let levels: [Muscle: MuscleWeek.Level]
    let back: Bool

    var body: some View {
        let side = back ? "back" : "front"
        let areas = MuscleWeek.areaLevels(levels).filter { $0.key.hasPrefix(side + "_") }
        ZStack {
            Image("mw_\(side)_base").resizable().interpolation(.high).scaledToFit()
            ForEach(areas.keys.sorted(), id: \.self) { a in
                Image("mw_\(a)").resizable().interpolation(.high).scaledToFit()
                    .opacity(areas[a] == .done ? 1 : 0.45)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Lifts

// MARK: - History

/// The data card for a tapped muscle (approved Dec 19): recovery ring (Pro), last trained, sets this week, top lift.
struct MuscleFocusCard: View {
    @Environment(AppModel.self) private var model
    let group: String
    let setsThisWeek: Int
    var onOpen: () -> Void
    var onPro: () -> Void
    var onClose: () -> Void

    var body: some View {
        let f = BodyMaps.focus(group, model.completedSets, muscleOf: model.muscleOf, now: model.nowMs)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(BodyMaps.label(group)).font(Typo.headline).foregroundStyle(Brand.ink)
                Spacer()
                Button(tr("Close"), action: onClose).font(Typo.label).tint(Brand.blue)
            }
            HStack(spacing: 14) {
                Button(action: { if !model.pro { onPro() } }) {
                    ZStack {
                        Circle().stroke(Brand.line, lineWidth: 6)
                        Circle().trim(from: 0, to: model.pro ? CGFloat(f.recovered) / 100 : 0)
                            .stroke(Brand.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text(model.pro ? "\(f.recovered)%" : tr("Pro")).font(Typo.label.weight(.bold)).foregroundStyle(Brand.ink)
                    }
                    .frame(width: 64, height: 64)
                }
                .buttonStyle(.plain).disabled(model.pro)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.pro ? (f.recovered >= 100 ? tr("Recovered") : tr("Recovering")) : tr("Recovery details are Pro"))
                        .font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Group {
                        switch f.daysAgo {
                        case nil: Text(tr("Not trained yet"))
                        case 0: Text(tr("Last trained today"))
                        case 1: Text(tr("Last trained yesterday"))
                        case let d?: Text(tr("Last trained {0} days ago", d))
                        }
                        Text(setsThisWeek == 1 ? tr("1 set this week") : tr("{0} sets this week", setsThisWeek))
                        if let t = f.top {
                            let name = model.exercises.first { $0.id == t.id }?.name ?? ""
                            Text(tr("Top lift: {0}", "\(name) · \(Units.w(t.kg)) × \(t.reps)"))
                        }
                    }
                    .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            Button(tr("Exercises for it") + " ›", action: onOpen).font(Typo.label).tint(Brand.blue)
        }
        .modifier(GroupLook(pad: 14))
    }
}
