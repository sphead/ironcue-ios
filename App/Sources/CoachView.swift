import SwiftUI
import RepWiseCore

private let timeOptions: [Int?] = [nil, 30, 45, 60, 75]

/// The Today tab: what to do today, how to adjust it, and one note from the coach. No chat.
struct CoachView: View {
    @Environment(AppModel.self) private var model
    let goToWorkout: () -> Void
    let openPrograms: () -> Void
    /// Pushed from Home ("See the plan"): no navigation stack or header of its own.
    var embedded = false

    @State private var showTime = false
    @State private var showAvoid = false
    @State private var swapFor: PlannedExercise?
    @State private var showAsk = false
    @State private var showPro = false
    @State private var moreNotes = false
    @State private var about: ExerciseInfo?
    @State private var showAdjust = false

    private var editable: Bool { model.active == nil }
    private var minutes: Int? { model.profile?.sessionMinutes }
    private var painNote: String { tr("Pain that is sharp, sudden, spreading or doesn't go away should be checked by a health professional.") }

    @State private var askReminders = !Notifier.settings.asked

    var body: some View {
        if embedded {
            page.navigationTitle("").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { if model.pro { showAsk = true } else { showPro = true } } label: { Label(tr("Ask the coach"), systemImage: "bubble.left") }
                            Button(action: openPrograms) { Label(tr("Programs"), systemImage: "calendar") }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityLabel(tr("More options"))
                    }
                }
        } else {
            NavigationStack { page.toolbar(.hidden, for: .navigationBar) }
        }
    }

    private var page: some View {
            VStack(spacing: 0) {
                if !embedded { header }
                if let p = model.plan {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) { content(p) }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                    }
                    startBar(p)
                } else if let pv = model.planPreview {
                    previewHero(pv).padding(16)
                    Spacer()
                } else {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
            .background(Brand.page)
            .navigationDestination(isPresented: $showPro) { ProView() }
        .sheet(isPresented: $showAsk) { AskCoachSheet() }
        .sheet(isPresented: $showAdjust) {
            AdjustTodaySheet(openTime: { showAdjust = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showTime = true } },
                             openAvoid: { showAdjust = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showAvoid = true } })
        }
        .sheet(item: $about) { ExercisePage(exercise: $0) }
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

    private var hello: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 12 ? tr("Good morning") : (hour < 18 ? tr("Good afternoon") : tr("Good evening"))
    }

    private var programLine: String {
        guard let v = model.programView else { return tr("No program · choose one") }
        if v.locked { return v.program.name }
        if let _ = v.progress.weeks { return tr("{0} · Week {1} · {2}", v.program.name, v.progress.week, v.progress.day.title) }
        return tr("{0} · {1}", v.program.name, v.progress.day.title)
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    let first = (model.profile?.displayName ?? "").split(separator: " ").first.map(String.init) ?? ""
                    Text(first.isEmpty ? hello : "\(hello), \(first)").font(Typo.title).foregroundStyle(Brand.ink)
                    Button(action: openPrograms) {
                        Text(programLine).font(Typo.small).foregroundStyle(Brand.link).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button { if model.pro { showAsk = true } else { showPro = true } } label: {
                    Image(systemName: "bubble.left").font(.title3).foregroundStyle(Brand.ink).frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("Ask the coach"))
                BellButton()
                AccountButton()
            }
            .padding(.leading, 20).padding(.trailing, 12)
            .padding(.vertical, 10)
            Divider().overlay(Brand.line)
        }
        .background(Brand.card)
    }

    private func previewHero(_ pv: PlanPreview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("TODAY")).font(Typo.caps).foregroundStyle(Color(hex: 0xC9DAFF))
            Text(pv.title).font(Typo.title).foregroundStyle(.white)
            Text(tr("{0} min", pv.minutes) + " · " + pv.exercises.prefix(4).joined(separator: ", "))
                .font(Typo.small).foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 8) {
                ProgressView().tint(.white).controlSize(.small)
                Text(tr("Updating today's plan…")).font(Typo.small).foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blue, in: RoundedRectangle(cornerRadius: 22))
    }

    // MARK: content

    @ViewBuilder
    private func content(_ p: WorkoutPlan) -> some View {
        let warnings = p.notes.filter { $0.contains(painNote) }
        let others = p.notes.dropFirst().filter { !warnings.contains($0) }
        if model.legal.clearanceAdvised {
            NoteCard(text: tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell."), warning: true)
        }
        if !embedded {
            // The old Today tab (kept for the embedded-less path): week, reminders and the first-week card.
            if model.active == nil, let wp = model.weekPlan { WeekPlanCard(plan: wp) { model.dismissWeekPlan() } }
        }
        planTitle(p)
        if let (sug, day) = model.swapSuggestion {
            let todayTitle = model.programView?.progress.day.title ?? p.title
            SwapSuggestionCard(
                title: tr("{0} still tired?", sug.group.label),
                message: tr("Your {0} had {1} hard sets in the last 2 days. Doing {2} today lets them recover. {3} moves later this week.",
                         sug.group.label.lowercased(), sug.sets, day.day.title, todayTitle),
                doLabel: tr("Do {0} today", day.day.title), keepLabel: tr("Keep {0}", todayTitle),
                onDo: { model.swapProgramDay(day.position) }, onKeep: { model.keepTodaysDay() })
        }
        ForEach(warnings, id: \.self) { NoteCard(text: plainLanguage($0), warning: true) }

        if !p.items.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(p.items.enumerated()), id: \.element.exercise.id) { i, item in
                    PlanRow(item: item, adjusted: model.choices.loadAdjust[item.exercise.id] ?? 0, editable: editable,
                            onFeedback: { model.giveFeedback(item.exercise.id, $0) },
                            onSwap: { swapFor = item },
                            onAbout: { about = item.exercise })
                    if i < p.items.count - 1 { Divider().overlay(Brand.divider) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }

        if editable && !p.items.isEmpty {
            Button { showAdjust = true } label: {
                Label(tr("Adjust today") + adjustSummary, systemImage: "slider.horizontal.3")
                    .font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            }
            .buttonStyle(.plain)
        }

        // One coach note: why today looks like this. The rest behind "More".
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("COACH'S NOTE")).font(Typo.caps).foregroundStyle(Brand.muted)
            if !moreNotes {
                Text(tr("Tap an exercise to see why I picked it, or to tell me it's too heavy or too light.")).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2)
            }
            if moreNotes {
                ForEach(Array(others.enumerated()), id: \.offset) { _, n in Text(plainLanguage(n)).font(Typo.body).foregroundStyle(Brand.ink) }
                if !p.items.isEmpty {
                    Text(tr("Tap an exercise to see why I picked it, or to tell me it's too heavy or too light.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            if !others.isEmpty {
                Button(moreNotes ? tr("Less") : tr("More")) { withAnimation(.easeOut(duration: 0.2)) { moreNotes.toggle() } }
                    .font(Typo.label).foregroundStyle(Brand.link).frame(minHeight: 32)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }

    /// The program and week, the day's name and one line about it.
    private func planTitle(_ p: WorkoutPlan) -> some View {
        let pv = model.programView
        let label: String = {
            guard let pv, !pv.locked else { return tr("PICKED BY THE COACH") }
            if let w = pv.progress.weeks { return tr("{0} · WEEK {1} OF {2}", pv.program.name.uppercased(), pv.progress.week, w) }
            return pv.program.name.uppercased()
        }()
        let muscles = p.day.muscles.prefix(2).map { $0.label.lowercased() }.joined(separator: tr(" and "))
        return VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Typo.caps).foregroundStyle(Brand.link)
            Text(p.items.isEmpty ? tr("Rest day") : (p.program?.day.title ?? p.title)).font(Typo.jakarta(30, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
            if !p.items.isEmpty {
                Text([p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count), tr("about {0} min", p.estimatedMinutes), muscles]
                    .filter { !$0.isEmpty }.joined(separator: " · ")).font(Typo.body).foregroundStyle(Brand.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// " · 45 min, tired" after "Adjust today", so changes stay visible.
    private var adjustSummary: String {
        let parts = [minutes.map { tr("{0} min", $0) }, model.choices.feelingOff ? tr("tired") : nil,
                     model.choices.avoid.isEmpty ? nil : tr("avoiding {0}", model.choices.avoid.count)].compactMap { $0 }
        return parts.isEmpty ? "" : " · " + parts.joined(separator: ", ")
    }

    /// Adjust today: replaces the old chat bubbles ("I'm feeling off today").
    private var adjustChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                AdjustChip(icon: "timer", label: minutes == nil ? tr("Time") : tr("{0} min", minutes!), selected: minutes != nil) { showTime = true }
                AdjustChip(icon: "bed.double", label: tr("Feeling tired"), selected: model.choices.feelingOff) {
                    model.choices.feelingOff.toggle()
                }
                AdjustChip(icon: "nosign", label: model.choices.avoid.isEmpty ? tr("Avoid an area")
                                          : tr("Avoiding: {0}", Joint.allCases.filter { model.choices.avoid.contains($0) }.map { $0.label.lowercased() }.joined(separator: ", ")),
                           selected: !model.choices.avoid.isEmpty) { showAvoid = true }
            }
        }
    }

    /// One Start button, always in reach.
    private func startBar(_ p: WorkoutPlan) -> some View {
        VStack(spacing: 0) {
            Divider().overlay(Brand.line)
            Button {
                if model.active == nil { model.startPlannedWorkout() }
                goToWorkout()
            } label: {
                Text(model.active != nil ? tr("Continue workout") : (p.items.isEmpty ? tr("Rest day") : tr("Start workout")))
                    .font(Typo.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Brand.blue.opacity(model.active == nil && p.items.isEmpty ? 0.4 : 1), in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(model.active == nil && p.items.isEmpty)
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(Brand.page)
    }

    private func greeting(_ p: WorkoutPlan) -> String {
        let muscles = p.day.muscles.prefix(2).map { $0.label.lowercased() }.joined(separator: tr(" and "))
        let time: String
        if let m = minutes {
            time = p.estimatedMinutes <= m
                ? tr("I've fitted it to your {0} minutes (about {1}).", m, p.estimatedMinutes)
                : tr("The shortest safe version takes about {0} minutes, a bit over your {1}.", p.estimatedMinutes, m)
        } else {
            time = tr("It takes about {0} minutes.", p.estimatedMinutes)
        }
        let hello = ""   // the header already says hello
        if let pr = p.program {
            let at = pr.weeks.map { tr("Week {0} of {1} of {2}.", pr.week, $0, pr.programName) } ?? "\(pr.programName)."
            return tr("{0} {1} Today is {2}. {3}", hello, at, pr.day.title, time).trimmingCharacters(in: .whitespaces)
        }
        let day = p.day.label.lowercased()
        let firstSessionNotes = [
            tr("First session: weights are estimated from people with your build and experience, set light on purpose. Ironcue calibrates from what you log."),
            tr("First session: choose weights that leave 2–3 reps in the tank. Ironcue calibrates from what you log."),
        ]
        if let n = p.notes.first, firstSessionNotes.contains(n) {
            if p.items.contains(where: { ($0.sets.first?.weightKg ?? 0) > 0 }) {
                return tr("{0} Here's your first {1} day. I've estimated starting weights from people with your build, kept on the light side. If a set feels easy, go up a step. {2}", hello, day, time).trimmingCharacters(in: .whitespaces)
            }
            return tr("{0} Here's your first {1} day. Pick weights that feel challenging but leave 2–3 reps in the tank. I'll set the weights for you from next time. {2}", hello, day, time).trimmingCharacters(in: .whitespaces)
        }
        return tr("{0} Your {1} are {2}% recovered, so today is {3} day. {4}", hello, muscles, p.readinessPct, day, time).trimmingCharacters(in: .whitespaces)
    }
}

/// A plain note card (amber for safety warnings).
struct NoteCard: View {
    let text: String
    var warning = false
    var body: some View {
        Text(text)
            .font(Typo.body)
            .foregroundStyle(warning ? Brand.warnInk : Brand.ink)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(warning ? Brand.warnBg : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(warning ? Brand.warnBg : Brand.line))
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
    var onAbout: () -> Void = {}
    @State private var open = false

    private var setsSummary: String {
        let s = item.sets
        guard let f = s.first else { return "" }
        if item.exercise.timed {
            return s.allSatisfy({ $0.reps == f.reps }) ? tr("{0} sets of {1} s", s.count, f.reps) : tr("{0} sets", s.count)
        }
        return s.allSatisfy({ $0.reps == f.reps }) ? tr("{0} sets of {1}", s.count, f.reps) : "\(s.count) sets"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(alignment: .center, spacing: 12) {
                    ExerciseThumb(name: item.exercise.name, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        if let g = item.supersetGroup {
                            Text(tr("BACK TO BACK · PAIR {0}", String(UnicodeScalar(UInt8(64 + g))))).font(Typo.caps).foregroundStyle(Brand.link)
                        }
                        Text(item.exercise.name).font(Typo.label).foregroundStyle(Brand.ink)
                        Text(setsSummary).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.exercise.timed ? tr("Timed") : item.exercise.repsOnly ? tr("No weight") : loadText(item.sets.first?.weightKg, perHand: item.exercise.equipType == .dumbbell))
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
                    Button(tr("How to do it, your records and history →"), action: onAbout)
                        .font(Typo.label).foregroundStyle(Brand.link).frame(minHeight: 36)
                    if editable {
                        HStack(spacing: 8) {
                            if !item.exercise.repsOnly && !item.exercise.timed {
                                SmallAction(label: tr("Too heavy")) { onFeedback(.tooHeavy) }
                                SmallAction(label: tr("Too light")) { onFeedback(.tooLight) }
                            }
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
                            if m == current { Image(systemName: "checkmark").foregroundStyle(Brand.link) }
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
    @State private var more = false

    private func row(_ o: SwapChoice) -> some View {
        Button { onPick(o) } label: {
            HStack(spacing: 12) {
                ExerciseThumb(name: o.exercise.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(o.exercise.name).font(Typo.label).foregroundStyle(Brand.ink)
                    Text(o.preview).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            .padding(.vertical, 4)
        }
    }

    var body: some View {
        let best = options.filter(\.best)
        let rest = options.filter { !$0.best }
        NavigationStack {
            List {
                Section {
                    Text(tr("Machine taken or not feeling it? Same muscle and movement, with your weight carried over."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    if options.isEmpty {
                        Text(tr("Nothing else fits your equipment and the areas you're avoiding.")).font(Typo.body)
                    }
                }
                if !best.isEmpty {
                    Section(tr("Best matches")) { ForEach(best) { row($0) } }
                }
                if !rest.isEmpty {
                    if more || best.isEmpty {
                        Section(best.isEmpty ? "" : tr("Other options")) { ForEach(rest) { row($0) } }
                    } else {
                        Section { Button(tr("Show {0} more", rest.count)) { more = true } }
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

/// Monday plan: this week's workouts, focus, lighter week and streak, in a few lines.
struct WeekPlanCard: View {
    let plan: WeekPlan
    let onClose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("YOUR WEEK")).font(Typo.caps).foregroundStyle(Brand.link)
                Spacer()
                Button(tr("Got it"), action: onClose).font(Typo.label)
            }
            ForEach(plan.lines, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.ink) }
            Text(tr("A suggestion based on your history. Train within your own capacity.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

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

/// Today's workout in one card: what, how long, why, and the three quick changes.
struct TodayCard<Chips: View>: View {
    let plan: WorkoutPlan
    let program: ProgramView?
    let note: String
    let inProgress: Bool
    @ViewBuilder var chips: () -> Chips

    private var label: String {
        if inProgress { return tr("IN PROGRESS") }
        if let v = program, !v.locked {
            if let w = v.progress.weeks { return tr("{0} · WEEK {1} OF {2}", v.program.name.uppercased(), v.progress.week, w) }
            return v.program.name.uppercased()
        }
        return tr("TODAY")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(Typo.caps).foregroundStyle(Brand.blueInk)
            Text(plan.items.isEmpty ? tr("Rest day") : plan.title).font(Typo.title).foregroundStyle(Brand.ink)
            if !plan.items.isEmpty {
                Text([tr("{0} min", plan.estimatedMinutes),
                      plan.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", plan.items.count),
                      plan.day.muscles.prefix(2).map(\.label).joined(separator: tr(" and "))]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Typo.body).foregroundStyle(Brand.blueInk)
            }
            if !note.isEmpty { Text(note).font(Typo.body).foregroundStyle(Brand.ink) }
            chips()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.blueBorder))
    }
}

/// A quick change to today's plan (icon + words, 44 pt tall).
struct AdjustChip: View {
    let icon: String
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(label).font(Typo.label)
            }
            .foregroundStyle(selected ? .white : Brand.blueInk)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(selected ? Brand.blue : Brand.card, in: Capsule())
            .overlay(Capsule().stroke(selected ? Brand.blue : Brand.blueBorder))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}


private struct SwapSuggestionCard: View {
    let title: String, message: String, doLabel: String, keepLabel: String
    let onDo: () -> Void, onKeep: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Typo.headline).foregroundStyle(Brand.ink)
            Text(message).font(Typo.body).foregroundStyle(Brand.ink)
            HStack(spacing: 8) {
                Button(action: onDo) { Text(doLabel).lineLimit(1).frame(maxWidth: .infinity, minHeight: 40) }.buttonStyle(.borderedProminent)
                Button(action: onKeep) { Text(keepLabel).lineLimit(1).frame(maxWidth: .infinity, minHeight: 40) }.buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.blue))
    }
}

/// Everything that changes today's workout, in one sheet: time, feeling tired, avoid an area, do a different day.
private struct AdjustTodaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let openTime: () -> Void
    let openAvoid: () -> Void
    @State private var pickingDay = false
    @State private var picked: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !pickingDay { main } else { days }
                }
                .padding(18)
            }
            .background(Brand.page)
            .navigationTitle(pickingDay ? tr("Do a different day") : tr("Adjust today"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if pickingDay { Button(tr("Back")) { pickingDay = false; picked = nil } }
                }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var main: some View {
        let minutes = model.profile?.sessionMinutes
        Text(tr("TIME YOU HAVE")).font(Typo.caps).foregroundStyle(Brand.muted)
        HStack(spacing: 8) {
            ForEach([30, 45, 0], id: \.self) { m in
                let value: Int? = m == 0 ? nil : m
                let on = minutes == value
                Button { model.setSessionMinutes(value) } label: {
                    Text(m == 0 ? tr("Full") : tr("{0} min", m)).font(Typo.label)
                        .foregroundStyle(on ? .white : Brand.ink)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(on ? Brand.blue : Brand.card, in: Capsule())
                        .overlay(Capsule().stroke(on ? Brand.blue : Brand.line))
                }
                .buttonStyle(.plain)
            }
            Button(tr("Other"), action: openTime).font(Typo.label)
        }
        row(tr("Feeling tired"), tr("Lighter weights, fewer sets today"), on: model.choices.feelingOff) { model.choices.feelingOff.toggle() }
        row(tr("Avoid an area"), model.choices.avoid.isEmpty ? tr("Skip exercises that load a sore spot") : tr("Avoiding {0} areas · tap to change", model.choices.avoid.count),
            on: !model.choices.avoid.isEmpty, action: openAvoid)
        if model.programWeek.contains(where: { $0.state == .later }) {
            row(tr("Do a different day"), tr("Pick another day from this week"), on: false, chevron: true) { pickingDay = true }
        }
    }

    @ViewBuilder private var days: some View {
        let week = model.programWeek
        Text(tr("The day you skip moves later this week, so you still do every day.")).font(Typo.small).foregroundStyle(Brand.muted)
        ForEach(week, id: \.position) { d in
            let selectable = d.state == .later
            Button { if selectable { picked = d.position } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.day.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text(d.state == .done ? tr("Done this week") : d.state == .today ? tr("Today") : tr("Workout {0} of {1} this week", d.position + 1, week.count))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    if selectable { Image(systemName: picked == d.position ? "largecircle.fill.circle" : "circle").foregroundStyle(Brand.link) }
                }
                .padding(14)
                .background(picked == d.position ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(picked == d.position ? Brand.blue : Brand.line))
                .opacity(d.state == .done ? 0.5 : 1)
            }
            .buttonStyle(.plain).disabled(!selectable)
        }
        if let pick = week.first(where: { $0.position == picked }), let today = week.first(where: { $0.state == .today }) {
            Text(tr("{0} moves to workout {1} of {2} this week.", today.day.title, pick.position + 1, week.count)).font(Typo.small.weight(.bold)).foregroundStyle(Brand.up)
            PrimaryButton(title: tr("Do {0} today", pick.day.title)) { model.swapProgramDay(pick.position); dismiss() }
        }
    }

    private func row(_ title: String, _ sub: String, on: Bool, chevron: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if chevron { Image(systemName: "chevron.right").foregroundStyle(Brand.muted) }
                else if on { Image(systemName: "checkmark").foregroundStyle(Brand.link) }
            }
            .padding(14)
            .background(on ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(on ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain)
    }
}
