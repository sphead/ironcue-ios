import SwiftUI
import RepWiseCore

private let timeOptions: [Int?] = [nil, 30, 45, 60, 75]

struct CoachView: View {
    @Environment(AppModel.self) private var model
    let goToWorkout: () -> Void

    @State private var showTime = false
    @State private var showAvoid = false
    @State private var swapFor: PlannedExercise?
    @State private var showAccount = false
    @State private var showAsk = false
    @State private var showPro = false
    @State private var showPrograms = false
    @State private var editingRoutine: Routine?

    private var editable: Bool { model.active == nil }
    private var minutes: Int? { model.profile?.sessionMinutes }

    @State private var askReminders = !Notifier.settings.asked

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if let p = model.plan {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            messages(p)
                            if editable { programs }
                        }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                    }
                    if editable { quickReplies.padding(.bottom, 4) }
                } else {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showAccount) { AccountView() }
            .navigationDestination(isPresented: $showPro) { ProView() }
            .navigationDestination(isPresented: $showPrograms) { ProgramsView() }
        }
        .sheet(isPresented: $showAsk) { AskCoachSheet() }
        .sheet(item: $editingRoutine) { RoutineEditor(initial: $0) }
        .sheet(isPresented: $showTime) {
            TimeSheet(current: minutes) { model.setSessionMinutes($0); showTime = false }
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showAvoid) {
            AvoidSheet(initial: model.choices.avoid) { model.choices.avoid = $0; showAvoid = false }
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $swapFor) { item in
            SwapSheet(title: tr("Swap {0}", item.exercise.name), options: model.swapOptions(forPlanned: item)) { choice in
                model.swapPlanned(item.exercise.id, to: choice.exercise.id)
                swapFor = nil
            }
        }
    }

    // MARK: header

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                LogoMark(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Your coach")).font(Typo.title).foregroundStyle(Brand.ink)
                    Text(tr("Plans adapt to how you lift")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                UnitSwitch(useLbs: model.useLbs) { model.toggleUnits() }
                Button { showAccount = true } label: {
                    Image(systemName: "person.crop.circle")
                        .font(.title2)
                        .foregroundStyle(Brand.ink)
                        .frame(width: 44, height: 44)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                }
                .accessibilityLabel(tr("Your account"))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Divider().overlay(Brand.line)
        }
        .background(Brand.card)
    }

    // MARK: chat

    @ViewBuilder
    private func messages(_ p: WorkoutPlan) -> some View {
        TodayHero(plan: p, inProgress: model.active != nil, goal: model.weekGoal) {
            if model.active == nil { model.startPlannedWorkout() }
            goToWorkout()
        }
        if model.active == nil {
            ProgramCoachCard(view: model.programView) { showPrograms = true }
        }
        if askReminders && model.active == nil {
            ReminderInviteCard(daysPerWeek: model.profile?.daysPerWeek) { askReminders = false }
        }
        if model.legal.clearanceAdvised {
            CoachBubble(tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell."), warning: true)
        }
        CoachBubble(greeting(p))

        if model.choices.feelingOff { UserBubble(text: tr("I'm feeling off today")) }
        if !model.choices.avoid.isEmpty {
            UserBubble(
                text: tr("Avoiding my {0} today", Joint.allCases.filter { model.choices.avoid.contains($0) }.map { $0.label.lowercased() }.joined(separator: tr(" and "))),
                hint: editable ? tr("Tap to change") : nil,
                onTap: editable ? ({ showAvoid = true } as () -> Void) : nil
            )
        }

        if !p.items.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(p.items.enumerated()), id: \.element.exercise.id) { i, item in
                    PlanRow(item: item, adjusted: model.choices.loadAdjust[item.exercise.id] ?? 0, editable: editable,
                            onFeedback: { model.giveFeedback(item.exercise.id, $0) },
                            onSwap: { swapFor = item })
                    if i < p.items.count - 1 { Divider().overlay(Brand.divider) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }

        // Skip the first note: the greeting already says why this day was picked.
        ForEach(Array(p.notes.dropFirst().enumerated()), id: \.offset) { _, note in
            CoachBubble(plainLanguage(note), warning: note.contains(tr("Pain that is sharp, sudden, spreading or doesn't go away should be checked by a health professional.")))
        }
        if !p.items.isEmpty {
            CoachBubble(tr("Tap any exercise to see why I picked it, or to tell me it's too heavy or too light."))
        }
    }

    private func greeting(_ p: WorkoutPlan) -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = hour < 12 ? tr("Morning!") : (hour < 18 ? tr("Hi!") : tr("Evening!"))
        let muscles = p.day.muscles.prefix(2).map { $0.label.lowercased() }.joined(separator: tr(" and "))
        let time: String
        if let m = minutes {
            time = p.estimatedMinutes <= m
                ? tr("I've fitted it to your {0} minutes (about {1}).", m, p.estimatedMinutes)
                : tr("The shortest safe version takes about {0} minutes, a bit over your {1}.", p.estimatedMinutes, m)
        } else {
            time = tr("It takes about {0} minutes.", p.estimatedMinutes)
        }
        if let pr = p.program {
            let at = pr.weeks.map { tr("Week {0} of {1} of {2}.", pr.week, $0, pr.programName) } ?? "\(pr.programName)."
            return tr("{0} {1} Today is {2}. {3}", hello, at, pr.day.title, time)
        }
        let day = p.day.label.lowercased()
        let firstSessionNotes = [
            tr("First session: weights are estimated from people with your build and experience, set light on purpose. Ironcue calibrates from what you log."),
            tr("First session: choose weights that leave 2–3 reps in the tank. Ironcue calibrates from what you log."),
        ]
        if let n = p.notes.first, firstSessionNotes.contains(n) {
            if p.items.contains(where: { ($0.sets.first?.weightKg ?? 0) > 0 }) {
                return tr("{0} Here's your first {1} day. I've estimated starting weights from people with your build, kept on the light side. If a set feels easy, go up a step. {2}", hello, day, time)
            }
            return tr("{0} Here's your first {1} day. Pick weights that feel challenging but leave 2–3 reps in the tank. I'll set the weights for you from next time. {2}", hello, day, time)
        }
        return tr("{0} Your {1} are {2}% recovered, so today is {3} day. {4}", hello, muscles, p.readinessPct, day, time)
    }

    // MARK: your own programs (free; the coach fills in and adjusts the weights)

    @ViewBuilder private var programs: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("YOUR OWN ROUTINES")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 8)
            if model.routines.isEmpty {
                Text(tr("Build your own routine. The coach fills in the weights from your history and adjusts them as you get stronger."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            ForEach(model.routines) { r in
                HStack(spacing: 10) {
                    Button { editingRoutine = r } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(Typo.label).foregroundStyle(Brand.ink)
                            Text(tr("{0} exercises · tap to edit", r.items.count)).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button(tr("Start")) { model.startRoutine(r); goToWorkout() }
                        .font(Typo.label)
                        .buttonStyle(.borderedProminent)
                }
                .padding(14)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
            }
            if Routine.canCreate(count: model.routines.count, pro: model.pro) {
                Button { editingRoutine = Routine() } label: {
                    Label(model.pro ? tr("New program") : tr("New program ({0} of {1} used)", model.routines.count, Routine.freeLimit), systemImage: "plus").font(Typo.label)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.blueBorder, style: StrokeStyle(lineWidth: 1, dash: [5])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Brand.blue)
            } else {
                LockedCard(title: tr("Unlimited programs"),
                           blurb: tr("Free accounts can keep {0} programs. Go Pro to build as many as you like.", Routine.freeLimit)) { showPro = true }
            }
        }
    }

    private var quickReplies: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                QuickReply(label: minutes == nil ? tr("How much time?") : tr("Time: {0} min", minutes!)) { showTime = true }
                QuickReply(label: model.choices.feelingOff ? tr("Feeling better") : tr("Feeling off"), selected: model.choices.feelingOff) {
                    model.choices.feelingOff.toggle()
                }
                QuickReply(label: model.choices.avoid.isEmpty ? tr("Avoid an area") : tr("Avoiding {0}", model.choices.avoid.count),
                           selected: !model.choices.avoid.isEmpty) { showAvoid = true }
                QuickReply(label: tr("Ask the coach")) { if model.pro { showAsk = true } else { showPro = true } }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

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

struct PlanRow: View {
    let item: PlannedExercise
    let adjusted: Int
    let editable: Bool
    let onFeedback: (FeedbackKind) -> Void
    let onSwap: () -> Void
    @State private var open = false

    private var setsSummary: String {
        let s = item.sets
        guard let f = s.first else { return "" }
        return s.allSatisfy({ $0.reps == f.reps }) ? tr("{0} sets of {1}", s.count, f.reps) : "\(s.count) sets"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let g = item.supersetGroup {
                            Text(tr("BACK TO BACK · PAIR {0}", String(UnicodeScalar(UInt8(64 + g))))).font(Typo.caps).foregroundStyle(Brand.blue)
                        }
                        Text(item.exercise.name).font(Typo.label).foregroundStyle(Brand.ink)
                        Text(setsSummary).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(loadText(item.sets.first?.weightKg, perHand: item.exercise.equipType == .dumbbell))
                            .font(Typo.headline).foregroundStyle(Brand.ink)
                        if let d = item.deltaKg, d != 0 {
                            Text("\(d > 0 ? "↑" : "↓") \(Units.w(abs(d)))")
                                .font(Typo.caps)
                                .foregroundStyle(d > 0 ? Brand.up : Brand.muted)
                        }
                    }
                    Image(systemName: open ? "chevron.up" : "chevron.down").foregroundStyle(Brand.muted).padding(.leading, 6)
                }
                .frame(minHeight: 56)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? tr("Hide details") : tr("Show why"))

            if open {
                VStack(alignment: .leading, spacing: 6) {
                    (Text(tr("Why: ")).bold() + Text(plainLanguage(item.reason))).font(Typo.body).foregroundStyle(Brand.ink)
                    ForEach(item.details, id: \.self) { line in
                        Text("• \(plainLanguage(line))").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    if editable {
                        HStack(spacing: 8) {
                            SmallAction(label: tr("Too heavy")) { onFeedback(.tooHeavy) }
                            SmallAction(label: tr("Too light")) { onFeedback(.tooLight) }
                            SmallAction(label: tr("Swap"), icon: "arrow.left.arrow.right") { onSwap() }
                        }
                        .padding(.top, 4)
                        if adjusted != 0 {
                            Text(tr("Got it: weight {0} for today. I'll remember this next time.", adjusted < 0 ? tr("lowered") : tr("raised")))
                                .font(Typo.small).foregroundStyle(Brand.up)
                        }
                    }
                }
                .padding(12)
                .background(Brand.page, in: RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 12)
            }
        }
    }
}

struct SmallAction: View {
    let label: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.footnote) }
                Text(label).font(Typo.label)
            }
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sheets

struct TimeSheet: View {
    let current: Int?
    let onPick: (Int?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(timeOptions, id: \.self) { m in
                    Button { onPick(m) } label: {
                        HStack {
                            Text(m.map { "\($0) minutes" } ?? tr("No limit")).font(Typo.body).foregroundStyle(Brand.ink)
                            Spacer()
                            if m == current { Image(systemName: "checkmark").foregroundStyle(Brand.blue) }
                        }
                    }
                }
            }
            .navigationTitle(tr("How much time do you have?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
        }
    }
}

struct AvoidSheet: View {
    let onSave: (Set<Joint>) -> Void
    @State private var picked: Set<Joint>
    @Environment(\.dismiss) private var dismiss

    init(initial: Set<Joint>, onSave: @escaping (Set<Joint>) -> Void) {
        self.onSave = onSave
        _picked = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Joint.allCases, id: \.self) { j in
                        Button {
                            if picked.contains(j) { picked.remove(j) } else { picked.insert(j) }
                        } label: {
                            HStack {
                                Text(j.label).font(Typo.body).foregroundStyle(Brand.ink)
                                Spacer()
                                Image(systemName: picked.contains(j) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(picked.contains(j) ? Brand.blue : Brand.muted)
                            }
                        }
                    }
                } footer: {
                    Text(tr("For today only: exercises that load these areas are left out. Nothing is saved. Ironcue can't assess pain; if it's sharp, sudden, spreading or doesn't go away, see a health professional."))
                }
            }
            .navigationTitle(tr("Avoid an area today"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Save")) { onSave(picked) } }
            }
        }
    }
}

struct SwapSheet: View {
    let title: String
    let options: [SwapChoice]
    let onPick: (SwapChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if options.isEmpty {
                    Text(tr("Nothing else fits your equipment and the areas you're avoiding.")).font(Typo.body)
                }
                ForEach(options) { o in
                    Button { onPick(o) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.exercise.name).font(Typo.label).foregroundStyle(Brand.ink)
                            Text(o.preview).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
