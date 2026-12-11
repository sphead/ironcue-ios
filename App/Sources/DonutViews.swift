import SwiftUI
import RepWiseCore

extension MuscleGroup {
    /// One colour per muscle group, readable on light and dark cards (same as Android).
    var color: Color {
        switch self {
        case .chest: return Color(hex: 0x2563EB)
        case .back: return Color(hex: 0x0EA5E9)
        case .shoulders: return Color(hex: 0x8B5CF6)
        case .arms: return Color(hex: 0xF59E0B)
        case .legs: return Color(hex: 0x10B981)
        case .core: return Color(hex: 0xF43F5E)
        }
    }
}

/// Donut chart: slices are (fraction, colour) with small gaps between them.
struct Donut<Center: View>: View {
    let slices: [(Double, Color)]
    var size: CGFloat = 132
    var thickness: CGFloat = 22
    var track: Color = Brand.divider
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: thickness)
            let gap = slices.count > 1 ? 0.007 : 0
            ForEach(Array(starts.enumerated()), id: \.offset) { i, start in
                let f = slices[i].0
                if f > gap {
                    Circle()
                        .trim(from: start + gap / 2, to: start + f - gap / 2)
                        .stroke(slices[i].1, style: StrokeStyle(lineWidth: thickness, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
            }
            center()
        }
        .padding(thickness / 2)
        .frame(width: size, height: size)
    }

    private var starts: [Double] {
        var acc = 0.0
        return slices.map { s in defer { acc += s.0 }; return acc }
    }
}

/// Progress ring with a rounded end, used for the weekly goal.
struct GoalRing<Center: View>: View {
    let progress: Double
    var size: CGFloat = 84
    var thickness: CGFloat = 9
    var track: Color = .white.opacity(0.25)
    var color: Color = .white
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: thickness)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: thickness, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center()
        }
        .padding(thickness / 2)
        .frame(width: size, height: size)
    }
}

/// Progress card: share of sets per muscle group. Last 7 days is free; 30 and 90 days are Pro.
struct MuscleBalanceCard: View {
    @Environment(AppModel.self) private var model
    var onOpenPro: () -> Void
    @State private var days = 7

    var body: some View {
        let muscleOf = Dictionary(model.exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
        let b = MuscleBalance.compute(model.completedSets, muscleOf: muscleOf, days: days, now: Int64(Date().timeIntervalSince1970 * 1000))
        Card {
            Text(tr("Muscle balance")).font(Typo.headline).foregroundStyle(Brand.ink)
            HStack(spacing: 8) {
                ForEach([(7, tr("7 days")), (30, tr("30 days")), (90, tr("90 days"))], id: \.0) { d, label in
                    let locked = d != 7 && !model.pro
                    QuickReply(label: locked ? "\(label) · Pro" : label, selected: days == d) {
                        if locked { onOpenPro() } else { days = d }
                    }
                }
            }
            if b.total == 0 {
                Text(tr("Log a workout to see how your sets are spread across muscles.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                HStack(spacing: 18) {
                    Donut(slices: b.slices.map { ($0.share, $0.group.color) }) {
                        VStack(spacing: 0) {
                            Text("\(b.total)").font(Typo.jakarta(22, .heavy)).foregroundStyle(Brand.ink)
                            Text(tr("sets")).font(Typo.caps).foregroundStyle(Brand.muted)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(b.slices.map { "\($0.group.label) \(Int($0.share * 100 + 0.5))%" }.joined(separator: ", "))
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(b.slices, id: \.group) { s in
                            HStack(spacing: 8) {
                                Circle().fill(s.group.color).frame(width: 10, height: 10)
                                Text(s.group.label).font(Typo.body).foregroundStyle(Brand.ink)
                                Spacer(minLength: 4)
                                Text("\(Int(s.share * 100 + 0.5))%").font(Typo.label).foregroundStyle(Brand.ink)
                            }
                        }
                    }
                }
                if let h = b.headline {
                    Text(h).font(Typo.small).foregroundStyle(b.lagging != nil ? Brand.blueInk : Brand.muted)
                }
            }
            WeekRadar()
        }
    }
}

/// Big blue card at the top of the Coach: what's on today, this week's goal ring, and one Start button.
struct TodayHero: View {
    let plan: WorkoutPlan
    let inProgress: Bool
    let goal: WeekGoal?
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(inProgress ? tr("IN PROGRESS") : tr("TODAY · ABOUT {0} MIN", plan.estimatedMinutes))
                        .font(Typo.caps).foregroundStyle(Color(hex: 0xC9DAFF))
                    Text(plan.items.isEmpty ? tr("Rest day") : plan.title)
                        .font(Typo.jakarta(24, .heavy)).foregroundStyle(.white)
                    HStack(spacing: 6) {
                        ForEach(Array(plan.day.muscles.prefix(3)), id: \.self) { m in
                            Text(m.label).font(Typo.small).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                Spacer(minLength: 0)
                if let goal {
                    GoalRing(progress: goal.progress) {
                        VStack(spacing: 0) {
                            Text("\(goal.workouts)/\(goal.target)").font(Typo.headline).foregroundStyle(.white)
                            Text(tr("this week")).font(Typo.caps).foregroundStyle(Color(hex: 0xC9DAFF))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("{0} of {1} workouts this week", goal.workouts, goal.target))
                }
            }
            if let goal, goal.done {
                Text(tr("Weekly goal reached. Anything extra is a bonus.")).font(Typo.small).foregroundStyle(Color(hex: 0xDBE6FF))
            }
            Button(action: onStart) {
                Text(inProgress ? tr("Continue workout") : tr("Start workout"))
                    .font(Typo.headline)
                    .foregroundStyle(Brand.blue)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!inProgress && plan.items.isEmpty)
            .opacity(!inProgress && plan.items.isEmpty ? 0.6 : 1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blue, in: RoundedRectangle(cornerRadius: 22))
    }
}
