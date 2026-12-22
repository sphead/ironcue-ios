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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Segments(options: [(ProgressPane.week, tr("This week")), (.lifts, tr("Lifts")), (.history, tr("History"))], selected: tab) { tab = $0 }
                switch tab {
                case .week: ProgressWeekTab(open: open, start: start)
                case .lifts: ProgressLiftsTab(open: open)
                case .history: ProgressHistoryTab(open: open)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .tabPage()
    }
}

private func chevronRow(_ icon: String, _ title: String, _ sub: String?, locked: Bool = false, _ action: @escaping () -> Void) -> some View {
    Rows([Line(icon, title, sub, action: action) { if locked { Text(tr("Pro")).font(Typo.label).foregroundStyle(Brand.link) } else { Arrow() } }.any()])
}

// MARK: - This week

private struct ProgressWeekTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    let start: () -> Void
    @State private var back = false
    @State private var lastWeek = false
    @State private var tapped: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lastWeekSets: [(Muscle, Int)] {
        let now = Int64(Date().timeIntervalSince1970 * 1000), week: Int64 = 7 * 24 * 3_600_000
        let muscleOf = Dictionary(model.exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
        return MuscleWeek.setsPerMuscle(model.completedSets, muscleOf: muscleOf, from: now - 2 * week, to: now - week)
    }

    private func groupName(_ g: String) -> String {
        switch g {
        case "chest": return tr("Chest"); case "shoulders": return tr("Shoulders"); case "arms": return tr("Biceps")
        case "armsback": return tr("Triceps"); case "core": return tr("Core"); case "upperback": return tr("Upper back")
        case "back": return tr("Back"); case "glutes": return tr("Glutes"); case "legs": return tr("Quads")
        case "legsback": return tr("Hamstrings"); case "calves": return tr("Calves"); default: return g
        }
    }

    private func groupSets(_ g: String, _ week: [(Muscle, Int)]) -> Int {
        week.filter { MuscleWeek.bodyGroups($0.0).contains(g) }.map(\.1).max() ?? 0
    }

    var body: some View {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let w = ProgressWeek.compute(model.history.map { ($0.workout.startedAt, $0.volumeKg) }, now: now)
        let s = model.stats
        let levels = MuscleWeek.levels(s.weeklySets, target: s.weeklyTarget)
        VStack(alignment: .leading, spacing: 12) {
            LiftRaces()
            musclesCard(levels, w)
            if model.history.isEmpty {
                EmptyBox(tr("Your first week"), tr("Your first week starts with your first workout."))
            } else {
                chevronRow("chart.bar", tr("Muscle balance"), tr("Sets per muscle and what's behind")) { open(.muscles) }
            }
            chevronRow("scalemass", tr("Body"), BodyLog.latest(model.bodyLog, .weight).map { BodyLog.format(.weight, $0.value) } ?? tr("Weight and measurements · only you see it")) { open(.body) }
            if !model.history.isEmpty {
                chevronRow("flag", tr("Goals and monthly recap"), model.pro ? tr("Your strength goals and your month in numbers") : tr("Part of Pro"), locked: !model.pro) { open(.goals) }
            }
        }
    }

    private func liftedLine(_ w: ProgressWeek) -> String {
        let lifted: String = Units.short(w.liftedKg) + " " + tr("{0} lifted", Units.label)
        guard let c = w.changePct else { return lifted }
        let sign: String = c >= 0 ? "+" : "−"
        return lifted + " · " + sign + tr("{0}% vs last week", abs(c))
    }

    /// The next big muscle group with nothing yet this week, or the planned day.
    private func nextStep(_ plan: WorkoutPlan) -> String {
        let s = model.stats
        let heat = MuscleWeek.bodyHeat(s.weeklySets, target: s.weeklyTarget)
        guard let g = MuscleWeek.behind(heat, workoutsThisWeek: s.workoutsThisWeek).sorted().first else { return plan.title }
        return tr("No {0} yet this week", BodyMaps.label(g).lowercased())
    }

    private var startRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("NEXT BEST STEP")).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                Text(model.plan.map(nextStep) ?? "").font(Typo.headline).foregroundStyle(Brand.ink)
            }
            Spacer(minLength: 0)
            Button(action: start) {
                Text(tr("Start workout")).font(Typo.bodyBold).foregroundStyle(.white).padding(.horizontal, 18).frame(minHeight: 48)
                    .background(Brand.blue, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(SquishStyle())
        }
    }

    private func weekHead(_ w: ProgressWeek) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("This week")).font(Typo.title).foregroundStyle(Brand.ink)
                if w.liftedKg > 0 {
                    Text(liftedLine(w)).font(Typo.small).foregroundStyle((w.changePct ?? -1) >= 0 ? Brand.up : Brand.muted)
                }
            }
            Spacer()
            Text("\(w.workouts)").font(Typo.number(44)).foregroundStyle(Brand.ink)
            if let g = model.weekGoal { Text(tr("of {0}", g.target)).font(Typo.body).foregroundStyle(Brand.muted) }
        }
    }

    /// Big: your 3D body from the front and the back (turn it, tap a muscle), then shortcuts to the body screens.
    private func musclesCard(_ levels: [Muscle: MuscleWeek.Level], _ w: ProgressWeek) -> some View {
        let line = MuscleWeek.line(levels)
        return VStack(alignment: .leading, spacing: 10) {
            weekHead(w)
            // Your body (Meshy man or woman, approved Dec 13): drag sideways to turn; tap a muscle for its sets.
            let s = model.stats
            let week = lastWeek ? lastWeekSets : s.weeklySets
            let heat = MuscleWeek.bodyHeat(week, target: s.weeklyTarget)
            ZStack(alignment: .top) {
                Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: heat,
                           pulse: lastWeek ? [] : MuscleWeek.behind(heat, workoutsThisWeek: s.workoutsThisWeek),
                           replay: lastWeek ? 1 : 0, focus: tapped, highlight: tapped, accent: UIColor(Brand.blue),
                           reduceMotion: reduceMotion, onTap: { g in withAnimation(.easeOut(duration: 0.25)) { tapped = g } })
                    .frame(maxWidth: .infinity).frame(height: 340)
                    .overlay(WeekWipe(trigger: lastWeek))
            }
            // Tap a muscle: the camera eases in and a data card slides up; tap beside the body to go back.
            if let g = tapped {
                MuscleFocusCard(group: g, setsThisWeek: groupSets(g, week), onOpen: { open(.explore(g)) }, onPro: { open(.recovery) },
                                onClose: { withAnimation(.easeOut(duration: 0.25)) { tapped = nil } })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    shortcut(tr("Muscles"), "hand.tap") { open(.explore(nil)) }
                    shortcut(tr("Recovery"), "bolt.heart", pro: true) { open(.recovery) }
                    shortcut(tr("Month"), "calendar", pro: true) { open(.month) }
                    shortcut(tr("Share"), "square.and.arrow.up") { open(.shareWeek) }
                }
            }
            // What to train next: a big muscle group with nothing yet this week.
            if model.active == nil, model.plan?.items.isEmpty == false, model.weekGoal?.done != true { startRow }
            // Last week vs this week.
            Button { withAnimation(.easeInOut(duration: 0.2)) { lastWeek.toggle(); tapped = nil } } label: {
                Text(lastWeek ? tr("Show this week") : tr("Show last week")).font(Typo.label)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            Text(line ?? tr("Train and the muscles you work light up here.")).font(Typo.small).foregroundStyle(Brand.muted)
            HStack(spacing: 14) {
                legend(1, tr("Done this week"))
                legend(0, tr("Started"))
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Muscles this week") + ". " + (line ?? ""))
    }

    private func shortcut(_ title: String, _ icon: String, pro: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
                if pro && !model.pro { Image(systemName: "lock.fill").font(.caption2) }
            }
            .font(Typo.label).foregroundStyle(Brand.blueInk)
            .padding(.horizontal, 12).frame(minHeight: 36)
            .background(Brand.blueSoft, in: Capsule())
        }
        .buttonStyle(SquishStyle())
    }

    private func legend(_ opacity: Double, _ label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color(rgb: BodyMaps.shade(BodyScene.rgb(UIColor(Brand.blue)), opacity))).frame(width: 10, height: 10)
            Text(label).font(Typo.caps).foregroundStyle(Brand.muted)
        }
    }
}

/// Your main barbell lift: the headline, then the bar as it was each month. Nothing to show without a barbell lift.
/// Race your old self: your main lifts a month ago and today, on the way to a goal.
private struct LiftRaces: View {
    @Environment(AppModel.self) private var model

    private struct Race: Identifiable { let id: Int64, name: String, then: Double, now: Double, goal: Double }

    private var races: [Race] {
        let tracked = model.stats.tracked.map(\.id), now = model.nowMs
        let lifts = model.bestLifts.filter { !$0.bodyweightOnly }.sorted { a, b in
            let x = tracked.firstIndex(of: a.exerciseId) ?? Int.max, y = tracked.firstIndex(of: b.exerciseId) ?? Int.max
            return x != y ? x < y : a.bestMaxKg > b.bestMaxKg
        }
        var out: [Race] = []
        for l in lifts.prefix(12) where out.count < 3 {
            let sets = model.exerciseStats(l.exerciseId).sessions.flatMap { d in d.sets.map { (d.at, $0.weightKg) } }
            guard let p = LiftRace.pair(sets, now: now) else { continue }
            // Your own goal when it's still ahead, else the next round number about 10% up.
            let mine = model.goals.first { $0.goal.exerciseId == l.exerciseId }?.goal.targetKg ?? 0, best = max(p.then, p.now)
            let step = Units.lbs ? Units.fromDisplay(10) : 5
            out.append(Race(id: l.exerciseId, name: l.name, then: p.then, now: p.now, goal: mine > best ? mine : (best * 1.1 / step).rounded(.up) * step))
        }
        return out
    }

    var body: some View {
        let list = races
        if !list.isEmpty {
            let ahead = list.filter { $0.now > $0.then }.count, most = list.max { $0.now - $0.then < $1.now - $1.then }
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Race your old self")).font(Typo.jakarta(24, .heavy, relativeTo: .title2)).foregroundStyle(Brand.ink)
                RedCard {
                    ForEach(list) { r in RaceLane(name: r.name, then: r.then, now: r.now, goal: r.goal) }
                    Small(tr("Dashed: a month ago. Red: the last 30 days."))
                }
                if ahead > 0, let most, most.now > most.then {
                    NoteBox("flag.checkered", ahead == list.count ? tr("You're ahead on all of them") : tr("You're ahead on {0} of {1}", ahead, list.count), tr("{0} moved most: {1}", most.name, Units.w(most.now - most.then)))
                }
            }
        }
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
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}
