import SwiftUI
import RepWiseCore

/// The three answers that matter for the first workout; everything else starts with a sensible default.
struct QuickAnswers: Equatable { let goal: Goal; let daysPerWeek: Int; let equipment: Equipment; let experience: Experience }

/// First launch after the terms: three short questions, then the first workout. The health check is the last
/// question on screen 3 (one yes/no; "yes" asks to see a doctor first). Only the outcome is kept. Same as Android.
struct QuickSetupView: View {
    @Environment(AppModel.self) private var model
    @State private var page = 0
    @State private var goal: Goal?
    @State private var days = 3
    @State private var equipment: Equipment?
    @State private var experience: Experience?
    @State private var health: Bool?
    @State private var understood = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in Capsule().fill(i <= page ? Brand.blue : Brand.line).frame(height: 5) }
            }
            .padding(.horizontal, 20).padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("{0} OF 3", page + 1)).font(Typo.caps).foregroundStyle(Brand.muted)
                    switch page {
                    case 0:
                        title(tr("What's your main goal?"), tr("The coach plans around it. You can change it any time."))
                        choice(tr("Get stronger"), tr("Heavier lifts, lower reps"), goal == .strength) { goal = .strength }
                        choice(tr("Build muscle"), tr("More volume, moderate weights"), goal == .hypertrophy) { goal = .hypertrophy }
                        choice(tr("Get fit and healthy"), tr("Lighter weights, more reps, a bit of everything"), goal == .endurance) { goal = .endurance }
                    case 1:
                        title(tr("How often, and where?"), tr("Pick what fits a normal week."))
                        Text(tr("DAYS A WEEK")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 4)
                        HStack(spacing: 8) {
                            ForEach(2...6, id: \.self) { d in
                                Button { days = d } label: {
                                    Text("\(d)").font(Typo.title).foregroundStyle(days == d ? .white : Brand.ink)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .background(days == d ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 14))
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(days == d ? Brand.blue : Brand.line))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(days == d ? .isSelected : [])
                            }
                        }
                        Text(tr("WHERE YOU TRAIN")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
                        choice(tr("At a gym"), tr("Barbells, dumbbells, machines, cables"), equipment == .fullGym) { equipment = .fullGym }
                        choice(tr("At home with dumbbells"), tr("Adjustable dumbbells and a bench helps"), equipment == .dumbbells) { equipment = .dumbbells }
                        choice(tr("At home, no equipment"), tr("Bodyweight; a pull-up bar helps"), equipment == .bodyweight) { equipment = .bodyweight }
                    default:
                        title(tr("Have you lifted before?"), tr("So the first weights are about right."))
                        choice(tr("New to it"), tr("Less than a year, or a long break"), experience == .beginner) { experience = .beginner }
                        choice(tr("Some experience"), tr("1 to 3 years"), experience == .intermediate) { experience = .intermediate }
                        choice(tr("Experienced"), tr("3+ years of steady training"), experience == .advanced) { experience = .advanced }
                        Text(tr("ONE SAFETY QUESTION")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("Does any of this apply to you?")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            ForEach(LegalText.healthSigns, id: \.self) { Text("• " + $0).font(Typo.small).foregroundStyle(Brand.muted) }
                            HStack(spacing: 8) {
                                pill(tr("No"), health == false) { health = false }
                                pill(tr("Yes"), health == true) { health = true }
                            }
                            if health == true {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(tr("Please talk to a doctor first")).font(Typo.bodyBold)
                                    Text(tr("Based on your answers, get medical clearance before starting a strength program or training hard. Show your doctor what you plan to do. Until then, keep effort light and stop if you feel unwell.")).font(Typo.small)
                                    CheckRow(text: tr("I understand and will talk to a doctor before training hard."), checked: $understood)
                                }
                                .foregroundStyle(Brand.warnInk)
                                .padding(12).background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 12))
                            }
                            Text(tr("Your answer isn't saved or sent anywhere; Ironcue only remembers whether it recommended seeing a doctor."))
                                .font(Typo.caps).foregroundStyle(Brand.muted)
                        }
                        .padding(14).background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                    }
                    if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down) }
                }
                .padding(16)
            }
            VStack(spacing: 6) {
                PrimaryButton(title: page < 2 ? tr("Continue") : tr("See my first workout"), action: next)
                if page > 0 {
                    Button(tr("Back")) { page -= 1; error = nil }.font(Typo.label).frame(minHeight: 44)
                } else {
                    Text(tr("Next: days per week, then experience. Then your first workout.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 20)
        }
        .background(Brand.page)
    }

    private func next() {
        switch page {
        case 0: if goal == nil { error = tr("Pick one to continue.") } else { error = nil; page = 1 }
        case 1: if equipment == nil { error = tr("Pick where you train.") } else { error = nil; page = 2 }
        default:
            if experience == nil { error = tr("Pick one to continue.") }
            else if health == nil { error = tr("Please answer the safety question.") }
            else if health == true && !understood { error = tr("Please confirm you'll talk to a doctor.") }
            else if let goal, let equipment, let experience {
                model.quickAnswers = QuickAnswers(goal: goal, daysPerWeek: min(max(days, 2), 6), equipment: equipment, experience: experience)
                model.completeHealthCheck(clearanceAdvised: health == true)
            }
        }
    }

    private func title(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
            Text(s).font(Typo.body).foregroundStyle(Brand.muted)
        }
        .padding(.bottom, 6)
    }

    private func choice(_ t: String, _ s: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); error = nil } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).font(Typo.headline).foregroundStyle(Brand.ink)
                    Text(s).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(selected ? Brand.blue : Brand.muted)
            }
            .padding(14)
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func pill(_ label: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); error = nil } label: {
            Text(label).font(Typo.bodyBold).foregroundStyle(selected ? .white : Brand.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(selected ? Brand.blue : Brand.page, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
