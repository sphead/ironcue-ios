import ActivityKit
import SwiftUI
import WidgetKit

private let red = Color(red: 0xB8 / 255, green: 0x2A / 255, blue: 0x43 / 255)
private let rose = Color(red: 0xF0 / 255, green: 0x63 / 255, blue: 0x7A / 255)

/// The workout on the lock screen: current set, rest countdown, and Done / +30 s / Skip.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { ctx in
            LockScreenWorkout(title: ctx.attributes.title, state: ctx.state)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(ctx.state.exercise).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let end = ctx.state.restEndsAt, end > Date() {
                        Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().font(.headline).frame(maxWidth: 70)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ctx.state.detail).font(.subheadline).foregroundStyle(.secondary)
                        ActionRow(state: ctx.state)
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundStyle(rose)
            } compactTrailing: {
                if let end = ctx.state.restEndsAt, end > Date() {
                    Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().frame(maxWidth: 44)
                } else {
                    Text(ctx.state.canLog ? "•" : "✓")
                }
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundStyle(rose)
            }
        }
    }
}

private struct LockScreenWorkout: View {
    let title: String
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "dumbbell.fill").font(.caption).foregroundStyle(rose)
                Text(title).font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Spacer()
                if let end = state.restEndsAt, end > Date() {
                    Text(NSLocalizedString("Rest", comment: "")).font(.caption).foregroundStyle(.white.opacity(0.7))
                    Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().font(.title3.weight(.bold)).foregroundStyle(.white)
                        .frame(maxWidth: 70, alignment: .trailing)
                }
            }
            Text(state.exercise).font(.headline).foregroundStyle(.white).lineLimit(1)
            Text(state.detail).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
            if let end = state.restEndsAt, end > Date() { ProgressView(timerInterval: Date()...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.tint(red) }
            ActionRow(state: state)
        }
        .padding(14)
        // The heat bar: how much of the workout is done.
        .background(alignment: .leading) {
            if let d = state.done, let n = state.total, n > 0, d > 0 {
                GeometryReader { g in
                    LinearGradient(colors: [Color(red: 0.55, green: 0.12, blue: 0.19), Color(red: 0.73, green: 0.18, blue: 0.23), Color(red: 0.88, green: 0.4, blue: 0.17)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * CGFloat(min(1, Double(d) / Double(n))))
                }
            }
        }
    }
}

private struct ActionRow: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            if state.canLog {
                Button(intent: WorkoutActivityIntent(.done)) {
                    Text(NSLocalizedString("Log set", comment: "")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(red)
            }
            if let end = state.restEndsAt, end > Date() {
                Button(intent: WorkoutActivityIntent(.add30)) { Text("+30 s").frame(maxWidth: .infinity) }
                Button(intent: WorkoutActivityIntent(.skip)) {
                    Text(NSLocalizedString("Skip rest", comment: "")).frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(.bordered)
        .font(.subheadline.weight(.semibold))
    }
}
