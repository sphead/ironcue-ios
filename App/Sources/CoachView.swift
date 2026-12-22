import SwiftUI
import RepWiseCore


// MARK: - Building blocks

struct CoachBubble: View {
    let text: String
    var warning = false
    init(_ text: String, warning: Bool = false) { self.text = text; self.warning = warning }

    var body: some View {
        HStack {
            Text(text)
                .font(Typo.body)
                .foregroundStyle(warning ? Brand.warnInk : Brand.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(warning ? Brand.warnBg : Brand.card,
                            in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18)
                    .stroke(warning ? Brand.warnBg : Brand.line))
                .frame(maxWidth: 330, alignment: .leading)
            Spacer(minLength: 0)
        }
    }
}

struct UserBubble: View {
    let text: String
    var hint: String? = nil
    var onTap: (() -> Void)? = nil

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(Typo.label).foregroundStyle(.white)
                if let hint { Text(hint).font(Typo.small).foregroundStyle(Color(hex: 0xDBE6FF)) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Brand.blue, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18))
            .frame(maxWidth: 290, alignment: .trailing)
            .onTapGesture { onTap?() }
            .accessibilityAddTraits(onTap != nil ? .isButton : [])
        }
    }
}

struct QuickReply: View {
    let label: String
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(Typo.label)
                .foregroundStyle(selected ? .white : Brand.blueInk)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(selected ? Brand.blue : Brand.blueSoft, in: Capsule())
                .overlay(Capsule().stroke(selected ? Brand.blue : Brand.blueBorder))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Sheets

/// Asked once on the Today screen. Nothing is sent until the user says yes.
struct ShareUsageCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Help make Ironcue better?")).font(Typo.headline).foregroundStyle(Brand.blueInk)
            Text(tr("Share anonymous usage numbers (which days you open the app and how many workouts you finish) and crash reports. Never your workouts, weights, body or health data, and never linked to your account. Change it any time in Account."))
                .font(Typo.small).foregroundStyle(Brand.blueInk)
            HStack(spacing: 8) {
                Button(tr("Yes, share")) { Telemetry.shared.setChoice(true) }.buttonStyle(.borderedProminent)
                Button(tr("No thanks")) { Telemetry.shared.setChoice(false) }.buttonStyle(.borderless)
            }
            .font(Typo.label)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.blueBorder))
    }
}


// MARK: - Today (week strip + today card)

/// Monday to Sunday: a green dot for each day you trained, today in blue.
struct WeekStripRow: View {
    let days: [StripDay]
    let goal: WeekGoal?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let g = goal {
                Text(g.done ? tr("Weekly goal reached. Anything extra is a bonus.") : tr("{0} of {1} workouts this week", g.workouts, g.target))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            HStack(spacing: 0) {
                ForEach(days, id: \.date) { d in
                    let today = d.state == .today || d.state == .todayDone
                    let trained = d.state == .done || d.state == .todayDone
                    VStack(spacing: 6) {
                        Text(d.letter).font(Typo.label).foregroundStyle(today ? Brand.ink : Brand.muted).fontWeight(today ? .bold : .regular)
                        ZStack {
                            if trained { Circle().fill(Brand.up) }
                            else if today { Circle().fill(Brand.blue) }
                            else { Circle().stroke(Brand.line, lineWidth: 1.5) }
                            if trained && today { Circle().stroke(Brand.blue, lineWidth: 2) }
                        }
                        .frame(width: 12, height: 12)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(d.date.formatted(Date.FormatStyle().weekday(.wide).locale(Locale(identifier: I18n.lang)))
                                        + (trained ? ", " + tr("trained") : "") + (today ? ", " + tr("today") : ""))
                }
            }
        }
    }
}

