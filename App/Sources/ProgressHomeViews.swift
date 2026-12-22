import SwiftUI
import RepWiseCore

/// Screens behind the Progress home tiles.
enum ProgressRoute: Hashable {
    case strength, muscles, records, goals, badges, history, body
    // 3D body screens (approved Dec 13).
    case explore(String?), recovery, month, shareWeek
    case workout(Int64)
    case lift(Int64)
}

/// Progress tab: This week, Lifts and History (ProgressTabs.swift). Each row opens its own screen.
struct ProgressHub: View {
    @Binding var showHistory: Bool
    var goToWorkout: () -> Void = {}
    @State private var path: [ProgressRoute] = []
    @State private var tab: ProgressPane = .week
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack(path: $path) {
            ProgressTabsView(open: { path.append($0) }, tab: $tab, start: { model.startPlannedWorkout(); goToWorkout() })
                .navigationTitle(tr("Progress"))
                .navigationBarTitleDisplayMode(.large)
                .toolbar { ToolbarItem(placement: .primaryAction) { BellButton() }; ToolbarItem(placement: .primaryAction) { AccountButton() } }
                .navigationDestination(for: ProgressRoute.self) { r in
                    switch r {
                    case .strength: StatsView(only: .strength).navigationTitle(tr("Strength")).navigationBarTitleDisplayMode(.inline)
                    case .muscles: StatsView(only: .muscles).navigationTitle(tr("Muscle balance")).navigationBarTitleDisplayMode(.inline)
                    case .goals: StatsView(only: .goals).navigationTitle(tr("Goals and monthly recap")).navigationBarTitleDisplayMode(.inline)
                    case .records: RecordsView(open: { path.append($0) })
                    case .badges: BadgesView()
                    case .history: HistoryView().navigationTitle(tr("History")).navigationBarTitleDisplayMode(.inline)
                    case .body: BodyView()
                    case .explore(let g): MusclesExplorerView(start: g)
                    case .recovery: RecoveryView(openMuscle: { path.append(.explore($0)) })
                    case .month: MonthHeatView()
                    case .shareWeek: ShareWeekView()
                    case .workout(let id): WorkoutDetailView(workoutId: id)
                    case .lift(let id):
                        if let e = model.exercises.first(where: { $0.id == id }) { ExercisePage(exercise: e).toolbar(.hidden, for: .navigationBar) }
                    }
                }
        }
        .onChange(of: showHistory, initial: true) { _, on in
            if on { tab = .history; path = []; showHistory = false }
        }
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
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Brand.blue : (isNew ? gold : Brand.line), lineWidth: isNew || selected ? 1.5 : 1))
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
                FullBodyBadgeCard()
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
