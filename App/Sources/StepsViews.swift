import SwiftUI
import RepWiseCore

private func stepCount(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: I18n.lang))) }

/// One line in "This week": today's steps. Only when "Show my steps" is on. Same as Android StepsUi.kt.
struct StepsLine: View {
    @Environment(\.scenePhase) private var phase
    @State private var days: [Int]?
    @State private var open = false
    #if TEST_TOOLS
    static var sample: [Int]?
    #endif

    private func load() async {
        #if TEST_TOOLS
        if let s = Self.sample { days = s; return }
        #endif
        days = await HealthSync.readSteps()
    }

    var body: some View {
        // The empty stack keeps the reading going while there's nothing to show.
        VStack(spacing: 0) {
            if let d = days {
                Rectangle().fill(Brand.line).frame(height: 1)
                Button { open = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "figure.walk").font(.system(size: 18, weight: .semibold)).foregroundStyle(Brand.link).frame(width: 24)
                        Text(d.last == 1 ? tr("1 step today") : tr("{0} steps today", stepCount(d.last ?? 0))).font(Typo.jakarta(15, .semibold)).foregroundStyle(Brand.ink)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Brand.muted)
                    }
                    .frame(minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $open) { StepsPage(days: d) { HealthSync.stepsEnabled = false; days = nil } }
            }
        }
        .task(id: phase) { if phase == .active { await load() } }
        .onAppear { Task { await load() } }
    }
}

/// Today's steps and the last 7 days. Tap a bar for that day.
struct StepsPage: View {
    let days: [Int]
    let off: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Int?

    private func day(_ i: Int, _ f: String) -> String {
        let d = Calendar.current.date(byAdding: .day, value: i - (days.count - 1), to: Date()) ?? Date()
        let df = DateFormatter(); df.locale = Locale(identifier: I18n.lang); df.dateFormat = f
        return df.string(from: d)
    }

    var body: some View {
        let last = days.count - 1, at = min(picked ?? last, last), top = max(1, days.max() ?? 1)
        FullPage(tr("Steps")) {
            VStack(spacing: 2) {
                Text(stepCount(days[at])).font(Typo.number(76)).monospacedDigit().foregroundStyle(Brand.ink)
                Text(at == last ? tr("steps today") : tr("steps on {0}", day(at, "EEEE"))).font(Typo.jakarta(16)).foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 24)
            RedCard {
                HStack { Text(tr("Last 7 days")).font(Typo.bodyBold).foregroundStyle(Brand.ink); Spacer(); Small(tr("{0} a day", stepCount(days.reduce(0, +) / max(1, days.count)))) }
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(days.enumerated()), id: \.offset) { i, n in
                        Button { picked = i } label: {
                            VStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 9).fill(i == at ? Brand.blue : Brand.blueBorder).frame(width: 26, height: 12 + 150 * CGFloat(n) / CGFloat(top))
                                Text(day(i, "EEEEE")).font(Typo.jakarta(14, .bold)).foregroundStyle(i == at ? Brand.link : Brand.muted)
                            }
                            .frame(maxWidth: .infinity, minHeight: 200, alignment: .bottom).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day(i, "EEEE") + ", " + tr("{0} steps", stepCount(n))).accessibilityAddTraits(i == at ? .isSelected : [])
                    }
                }
            }
            Small(tr("Read from Apple Health. Your steps stay on this phone."), center: true).frame(maxWidth: .infinity)
            Button { off(); dismiss() } label: { Text(tr("Turn steps off")).font(Typo.jakarta(15, .bold)).foregroundStyle(Brand.link).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain)
            if days.allSatisfy({ $0 == 0 }) { Small(tr("Only zeros? In the Health app, open Sharing, Apps, Ironcue and allow Steps."), center: true).frame(maxWidth: .infinity) }
        }
    }
}
