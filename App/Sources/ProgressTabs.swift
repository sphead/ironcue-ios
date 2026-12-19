import SwiftUI
import RepWiseCore

/// Progress in three tabs: This week (two numbers and the muscles you trained), Lifts (each lift with its trend,
/// then records and badges), and History (by month, with exercise pictures).
enum ProgressPane: Hashable { case week, lifts, history }

struct ProgressTabsView: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @Binding var tab: ProgressPane

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker(tr("Show"), selection: $tab) {
                    Text(tr("This week")).tag(ProgressPane.week)
                    Text(tr("Lifts")).tag(ProgressPane.lifts)
                    Text(tr("History")).tag(ProgressPane.history)
                }
                .pickerStyle(.segmented)
                switch tab {
                case .week: ProgressWeekTab(open: open)
                case .lifts: ProgressLiftsTab(open: open)
                case .history: ProgressHistoryTab(open: open)
                }
            }
            .padding(16)
        }
        .background(Brand.page)
    }
}

/// A card with Brand colours.
private func card<C: View>(_ radius: CGFloat = 18, @ViewBuilder _ content: () -> C) -> some View {
    content()
        .background(Brand.card, in: RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(Brand.line))
}

private func chevronRow(_ title: String, _ sub: String?, locked: Bool = false, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        card(14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if let sub { Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2) }
                }
                Spacer()
                if locked { Image(systemName: "lock.fill").foregroundStyle(Brand.muted).accessibilityLabel(tr("Pro")) }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 14).frame(minHeight: 56)
        }
    }
    .buttonStyle(.plain)
}

// MARK: - This week

private struct ProgressWeekTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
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
            HStack(spacing: 10) {
                number("\(w.workouts)", w.workouts == 1 ? tr("workout") : tr("workouts"), {
                    guard let g = model.weekGoal else { return nil }
                    let left = g.target - g.workouts
                    return left <= 0 ? tr("Goal reached") : tr("{0} to go", left)
                }(), good: model.weekGoal?.done ?? false)
                number(Units.short(w.liftedKg), tr("{0} lifted", Units.label),
                       w.changePct.map { ($0 >= 0 ? "+" : "−") + tr("{0}% vs last week", abs($0)) }, good: (w.changePct ?? -1) >= 0)
            }
            musclesCard(levels)
            if model.history.isEmpty {
                Text(tr("Your first week starts with your first workout."))
                    .font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity).padding(.vertical, 8)
            } else {
                chevronRow(tr("Muscle balance"), tr("Sets per muscle and what's behind")) { open(.muscles) }
            }
            chevronRow(tr("Body"), BodyLog.latest(model.bodyLog, .weight).map { BodyLog.format(.weight, $0.value) } ?? tr("Weight and measurements · only you see it")) { open(.body) }
            if !model.history.isEmpty {
                chevronRow(tr("Goals and monthly recap"), model.pro ? tr("Your strength goals and your month in numbers") : tr("Part of Pro"), locked: !model.pro) { open(.goals) }
            }
        }
    }

    private func number(_ v: String, _ label: String, _ sub: String?, good: Bool) -> some View {
        card {
            VStack(alignment: .leading, spacing: 2) {
                // Smaller sizes instead of scaling: scaled condensed digits lost their tops ("0" looked like "U").
                ViewThatFits(in: .horizontal) {
                    ForEach([34, 28, 22], id: \.self) { sz in
                        Text(v).font(Typo.number(CGFloat(sz))).foregroundStyle(Brand.ink).lineLimit(1).fixedSize().padding(.top, 2)
                    }
                }
                Text(label).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                Text(sub ?? " ").font(Typo.label).foregroundStyle(good ? Brand.up : Brand.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// Big: your 3D body from the front and the back (turn it, tap a muscle), then shortcuts to the body screens.
    private func musclesCard(_ levels: [Muscle: MuscleWeek.Level]) -> some View {
        let line = MuscleWeek.line(levels)
        return VStack(alignment: .leading, spacing: 10) {
            Text(tr("Muscles this week")).font(Typo.headline).foregroundStyle(Brand.ink)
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
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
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

private struct ProgressLiftsTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void

    var body: some View {
        let tracked = model.stats.tracked.map(\.id)
        // Lifts you track first (in that order), then the rest by estimated max.
        let lifts = model.bestLifts.sorted { a, b in
            let ia = tracked.firstIndex(of: a.exerciseId) ?? Int.max, ib = tracked.firstIndex(of: b.exerciseId) ?? Int.max
            return ia != ib ? ia < ib : (a.bodyweightOnly ? 1 : 0, -a.bestMaxKg) < (b.bodyweightOnly ? 1 : 0, -b.bestMaxKg)
        }
        VStack(alignment: .leading, spacing: 10) {
            if lifts.isEmpty {
                Text(tr("Your lifts show up here after your first workout.")).font(Typo.body).foregroundStyle(Brand.muted).padding(.vertical, 8)
            }
            ForEach(lifts.prefix(30), id: \.exerciseId) { l in liftRow(l) }
            Text(tr("RECORDS AND BADGES")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
            let recs = model.recordHistory.filter { $0.record.kind != .heaviest }
            chevronRow(tr("Records wall"), model.recordHistory.first.map { tr("{0} records · newest {1}", recs.count, $0.record.name) } ?? tr("Your records show up here.")) { open(.records) }
            chevronRow(tr("Badges and level"), model.xpLevel.total > 0 ? tr("Level {0}", model.xpLevel.level) : tr("Earn badges as you train")) { open(.badges) }
            chevronRow(tr("Strength chart"), tr("Estimated max for your main lifts")) { open(.strength) }
        }
    }

    private func liftRow(_ l: BestLift) -> some View {
        let series = Array((model.stats.e1rmSeries[l.exerciseId] ?? model.exerciseStats(l.exerciseId).maxSeries).suffix(10)).map(\.value)
        let up = series.count >= 2 && series.last! > series.first! * 1.005
        let best = l.bodyweightOnly ? tr("Best {0} reps", l.reps) : tr("Best {0}", Units.num(l.weightKg) + " × \(l.reps)")
        return Button { open(.lift(l.exerciseId)) } label: {
            card(16) {
                HStack(spacing: 12) {
                    ExerciseThumb(name: l.name, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(best).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer(minLength: 8)
                    if series.count >= 2 {
                        Sparkline(values: series).stroke(up ? Brand.up : Brand.muted, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .frame(width: 64, height: 22)
                            .accessibilityHidden(true)
                    }
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                }
                .padding(12)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(l.name + ", " + best + (series.count >= 2 ? ", " + (up ? tr("going up") : tr("steady")) : ""))
    }
}

// MARK: - History

private struct ProgressHistoryTab: View {
    @Environment(AppModel.self) private var model
    let open: (ProgressRoute) -> Void
    @State private var toDelete: HistoryItem?

    var body: some View {
        let cal = Calendar.current
        let groups = Dictionary(grouping: model.history) { cal.dateInterval(of: .month, for: Date(timeIntervalSince1970: Double($0.workout.startedAt) / 1000))!.start }
        let months = groups.keys.sorted(by: >)
        let records = Dictionary(grouping: model.recordHistory.filter { $0.record.kind != .heaviest }, by: \.workoutId).mapValues(\.count)
        VStack(alignment: .leading, spacing: 10) {
            if model.history.isEmpty {
                Text(tr("Finished workouts will show up here.")).font(Typo.body).foregroundStyle(Brand.muted).padding(.vertical, 8)
            } else {
                HStack {
                    Spacer()
                    Button(tr("Calendar")) { open(.history) }.font(Typo.label).frame(minHeight: 44)
                }
            }
            ForEach(months, id: \.self) { m in
                let items = groups[m]!.sorted { $0.workout.startedAt > $1.workout.startedAt }
                Text((monthTitle(m) + " · " + (items.count == 1 ? tr("1 workout") : tr("{0} workouts", items.count))).uppercased())
                    .font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 6)
                ForEach(items) { h in row(h, records[h.workout.id] ?? 0) }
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

    private func row(_ h: HistoryItem, _ recs: Int) -> some View {
        let date = Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)
        let line = tr("{0} min · {1} sets", h.durationMin, h.setCount) + (recs == 0 ? "" : " · 🏆 " + (recs == 1 ? tr("1 record") : tr("{0} records", recs)))
        return Button { open(.workout(h.workout.id)) } label: {
            card(16) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(spacing: 0) {
                        Text(date.formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).weekday(.abbreviated)).uppercased())
                            .font(Typo.caps).foregroundStyle(Brand.muted)
                        Text(date.formatted(.dateTime.day())).font(Typo.number(26)).foregroundStyle(Brand.ink)
                    }
                    .frame(width: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(h.workout.title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(line).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                        HStack(spacing: 4) {
                            ForEach(Array(h.exercises.prefix(4).enumerated()), id: \.offset) { _, n in ExerciseThumb(name: n, size: 26) }
                            if h.exercises.count > 4 { Text("+\(h.exercises.count - 4)").font(Typo.caps).foregroundStyle(Brand.muted) }
                        }
                        .accessibilityHidden(true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                }
                .padding(12)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(h.workout.title + ", " + date.formatted(date: .complete, time: .omitted) + ", " + line + ", " + h.exercises.prefix(4).joined(separator: ", "))
        .contextMenu { Button(tr("Delete workout"), role: .destructive) { toDelete = h } }
    }
}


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
