import SwiftUI
import RepWiseCore

/// Screens behind the Progress home tiles.
enum ProgressRoute: Hashable {
    case strength, muscles, review, records, goals, badges, history, body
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
                    case .strength: StrengthPage()
                    case .muscles: BalancePage(open: { path.append($0) })
                    case .review: ReviewPage()
                    case .goals: GoalsPage()
                    case .records: RecordsView(open: { path.append($0) })
                    case .badges: BadgesView()
                    case .history: RedPage(tr("History")) { ProgressHistoryTab(open: { path.append($0) }) }
                    case .body: BodyView()
                    case .explore(let g): MusclesExplorerView(start: g)
                    case .recovery: RecoveryView(openMuscle: { path.append(.explore($0)) })
                    case .month: MonthHeatView()
                    case .shareWeek: ShareWeekView()
                    case .workout(let id): WorkoutDetailView(workoutId: id, start: goToWorkout)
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

// MARK: - Best lifts and badges

