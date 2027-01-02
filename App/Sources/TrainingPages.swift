import SwiftUI
import RepWiseCore

// The pages behind Train, as approved on Dec 21. Same as Android's TrainingPages.kt.

/// How much you did, then finish, keep going or throw it away.
struct FinishSheet: View {
    let done: Int, total: Int
    /// Exercise and how many of its sets are open.
    var left: [(String, Int)] = []
    let finish: () -> Void
    let discard: () -> Void
    @Environment(\.dismiss) private var dismiss
    private func then(_ f: @escaping () -> Void) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: f) }
    var body: some View {
        BottomSheet(tr("Finish workout?")) {
            HStack(spacing: 16) {
                Ring(part: total > 0 ? Double(done) / Double(total) : 0, size: 92) { VStack(spacing: 0) { Text("\(done)").font(Typo.number(34)).foregroundStyle(Brand.ink); Small(tr("of {0}", total)) } }
                VStack(alignment: .leading, spacing: 2) {
                    let open = total - done
                    Text(open <= 0 ? tr("Every set is done") : open == 1 ? tr("1 set is still open") : tr("{0} sets are still open", open)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Small(tr("Only the sets you logged are saved. Your coach plans the next session from them."))
                }
            }
            if !left.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Caption(tr("STILL OPEN"))
                    ForEach(Array(left.prefix(5).enumerated()), id: \.offset) { _, l in
                        HStack { Text(l.0).font(Typo.bodyBold).foregroundStyle(Brand.ink); Spacer(); Small(l.1 == 1 ? tr("1 set") : tr("{0} sets", l.1)) }
                    }
                    if left.count > 5 { Small(tr("+ {0} more", left.count - 5)) }
                }
            }
            BigButton(tr("Finish and save")) { then(finish) }
            BigButton(tr("Keep going"), quiet: true) { dismiss() }
            Button { then(discard) } label: { Text(tr("Discard workout")).font(Typo.bodyBold).foregroundStyle(Brand.down).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain)
        }
    }
}

// MARK: - Today's plan

/// One line from the coach; tap to read the rest.
private struct CoachNote: View {
    let first: String, more: [String]
    @State private var open = false
    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(first).font(Typo.body).foregroundStyle(Brand.muted).lineLimit(open ? nil : 1)
                    if open { ForEach(more, id: \.self) { Small($0) } }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct CoachView: View {
    @Environment(AppModel.self) private var model
    let goToWorkout: () -> Void
    let openPrograms: () -> Void
    /// Pushed from Home ("See the plan"): no navigation stack of its own.
    var embedded = false
    @State private var asking = false
    @State private var adjusting = false
    @State private var avoiding = false
    @State private var showPro = false
    @State private var open: PlannedExercise?
    @State private var swapFor: PlannedExercise?
    @State private var about: ExerciseInfo?
    @Namespace private var fluid

    private var editable: Bool { model.active == nil }
    private var minutes: Int? { model.profile?.sessionMinutes }
    private var pain: String { tr("Pain that is sharp, sudden, spreading or doesn't go away should be checked by a health professional.") }

    var body: some View { if embedded { page } else { NavigationStack { page } } }

    private var page: some View {
        RedPage(tr("Today")) { if let p = model.plan { content(p) } else { loading } }
            .safeAreaInset(edge: .bottom) { startBar }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button(tr("Ask the coach"), systemImage: "bubble.left") { if model.pro { asking = true } else { showPro = true } }
                        Button(tr("Programs"), systemImage: "calendar", action: openPrograms)
                    } label: { Image(systemName: "ellipsis") }.accessibilityLabel(tr("More options"))
                }
            }
            .navigationDestination(isPresented: $showPro) { ProView() }
            .sheet(isPresented: $asking) { AskCoachSheet() }
            .sheet(isPresented: $adjusting) { AdjustTodaySheet(openAvoid: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { avoiding = true } }) }
            .sheet(isPresented: $avoiding) { AvoidSheet(initial: model.choices.avoid) { model.choices.avoid = $0 } }
            .sheet(item: $about) { ExercisePage(exercise: $0).fluidPage($0.name, fluid) }
            .sheet(item: $open) { item in
                PlanItemSheet(item: item, editable: editable, swap: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { swapFor = item } }, about: { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { about = item.exercise } })
            }
            .sheet(item: $swapFor) { item in
                SwapSheet(title: tr("Swap {0}", item.exercise.name), options: model.swapOptions(forPlanned: item)) { c in model.swapPlanned(item.exercise.id, to: c.exercise.id); swapFor = nil }
            }
    }

    @ViewBuilder private var loading: some View {
        if let pv = model.planPreview { Text(pv.title).font(Typo.jakarta(30, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink); Small(tr("Updating today's plan…")) }
        Skeleton()
    }

    private var startBar: some View {
        let empty = model.plan?.items.isEmpty ?? true
        return BigButton(model.active != nil ? tr("Continue workout") : empty ? tr("Rest day") : tr("Start workout"), enabled: model.active != nil || !empty) {
            if model.active == nil { model.startPlannedWorkout() }
            goToWorkout()
        }
        .padding(.horizontal, 18).padding(.vertical, 10).background(Brand.page)
    }

    @ViewBuilder private func content(_ p: WorkoutPlan) -> some View {
        head(p)
        if model.legal.clearanceAdvised { NoteBox("exclamationmark.triangle", tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell.")) }
        ForEach(p.notes.filter { $0.contains(pain) }, id: \.self) { NoteBox("exclamationmark.triangle", plainLanguage($0)) }
        if let (sug, day) = model.swapSuggestion { tiredCard(p, sug.group.label, sug.sets, day) }
        if p.items.isEmpty { EmptyBox(tr("Rest day"), p.notes.first.map(plainLanguage) ?? tr("Everything is still recovering. A rest day or light cardio is a good choice.")) } else {
            Rows(p.items.map { item in row(item).any() })
            if editable { chips(p) }
            CoachNote(first: greeting(p, minutes).trimmingCharacters(in: .whitespacesAndNewlines), more: p.notes.dropFirst().filter { !$0.contains(pain) }.prefix(2).map(plainLanguage))
        }
        if editable, let wp = model.weekPlan { weekCard(wp) }
    }

    private func head(_ p: WorkoutPlan) -> some View {
        let v = model.programView.flatMap { $0.locked ? nil : $0 }
        let sub = v.map { v in v.progress.weeks.map { tr("Week {0} of {1} of {2}", v.progress.week, $0, v.program.name) } ?? v.program.name } ?? tr("Picked by the coach")
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.items.isEmpty ? tr("Rest day") : p.program?.day.title ?? p.title).font(Typo.jakarta(30, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
                Small(sub)
            }
            Spacer(minLength: 0)
            BodyThumb(heat: heatOf(p.items.map(\.exercise)), female: model.bodyFemale).frame(width: 110)
        }
    }

    private func weekCard(_ wp: WeekPlan) -> some View {
        RedCard {
            Caption(tr("YOUR WEEK"), Brand.link)
            ForEach(wp.lines, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.ink) }
            Small(tr("A suggestion based on your history. Train within your own capacity."))
            BigButton(tr("Got it"), quiet: true) { model.dismissWeekPlan() }
        }
    }

    /// Today's muscles are still tired and a fresher day is later this week.
    private func tiredCard(_ p: WorkoutPlan, _ muscle: String, _ sets: Int, _ day: WeekDayEntry) -> some View {
        let today = model.programView?.progress.day.title ?? p.title
        return RedCard(hot: true) {
            Text(tr("{0} still tired?", muscle)).font(Typo.title).foregroundStyle(Brand.ink)
            Text(tr("Your {0} had {1} hard sets in the last 2 days. Doing {2} today lets them recover. {3} moves later this week.", muscle.lowercased(), sets, day.day.title, today)).font(Typo.body).foregroundStyle(Brand.ink)
            BigButton(tr("Do {0} today", day.day.title)) { model.swapProgramDay(day.position) }
            BigButton(tr("Keep {0}", today), quiet: true) { model.keepTodaysDay() }
        }
    }

    private func chips(_ p: WorkoutPlan) -> some View {
        let parts = [minutes.map { tr("{0} min", $0) }, model.choices.feelingOff ? tr("tired") : nil, model.choices.avoid.isEmpty ? nil : tr("avoiding {0}", model.choices.avoid.count)].compactMap { $0 }
        return Flow {
            iconChip("clock", tr("{0} min", p.estimatedMinutes), false)
            iconChip("pencil", tr("Adjust today") + (parts.isEmpty ? "" : " · " + parts.joined(separator: ", ")), !parts.isEmpty)
        }
    }

    private func iconChip(_ icon: String, _ text: String, _ on: Bool) -> some View {
        Button { adjusting = true } label: {
            HStack(spacing: 8) { Image(systemName: icon).foregroundStyle(Brand.link); Text(text).foregroundStyle(Brand.ink).lineLimit(1) }
                .font(Typo.label).padding(.horizontal, 16).frame(minHeight: 44)
                .background(on ? Brand.blueSoft : Brand.card, in: Capsule()).overlay(Capsule().stroke(on ? Brand.blueBorder : Brand.edge))
        }
        .buttonStyle(.plain)
    }

    private func row(_ item: PlannedExercise) -> some View {
        Button { open = item } label: {
            HStack(spacing: 14) {
                // The picture opens how to do it; the rest of the row says why the coach picked it.
                TurnsOver(name: item.exercise.name) { LiftPic(name: $0, size: 46) }.fluidSource(item.exercise.name, fluid)
                    .highPriorityGesture(TapGesture().onEnded { about = item.exercise })
                VStack(alignment: .leading, spacing: 2) {
                    if let g = item.supersetGroup { Text(tr("BACK TO BACK · PAIR {0}", String(UnicodeScalar(UInt8(64 + min(max(g, 1), 26)))))).font(Typo.caps).foregroundStyle(Brand.link) }
                    Text(item.exercise.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
                    Small(planLine(item))
                }
                Spacer(minLength: 0)
                if let d = item.deltaKg, d != 0 { Text("\(d > 0 ? "↑" : "↓") \(Units.w(abs(d)))").font(Typo.label).foregroundStyle(d > 0 ? Brand.up : Brand.muted) }
                Arrow()
            }
            .padding(.vertical, 8).frame(minHeight: 66).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAction(named: tr("How to do it")) { about = item.exercise }
    }
}

/// "5 sets of 6 · 75 lb"
func planLine(_ item: PlannedExercise) -> String {
    let s = item.sets
    guard let f = s.first else { return "" }
    let same = s.allSatisfy { $0.reps == f.reps }
    if item.exercise.timed { return same ? tr("{0} sets of {1} s", s.count, f.reps) : tr("{0} sets", s.count) }
    let sets = same ? tr("{0} sets of {1}", s.count, f.reps) : tr("{0} sets", s.count)
    guard !item.exercise.repsOnly, let w = f.weightKg, w > 0 else { return sets }
    return sets + " · " + Units.w(w)
}

func greeting(_ p: WorkoutPlan, _ minutes: Int?) -> String {
    let time: String
    if let m = minutes {
        time = p.estimatedMinutes <= m ? tr("I've fitted it to your {0} minutes (about {1}).", m, p.estimatedMinutes) : tr("The shortest safe version takes about {0} minutes, a bit over your {1}.", p.estimatedMinutes, m)
    } else { time = tr("It takes about {0} minutes.", p.estimatedMinutes) }
    func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
    if let pr = p.program {
        let at = pr.weeks.map { tr("Week {0} of {1} of {2}.", pr.week, $0, pr.programName) } ?? "\(pr.programName)."
        return clean(tr("{0} {1} Today is {2}. {3}", "", at, pr.day.title, time))
    }
    let day = p.day.label.lowercased()
    let firstNotes = [tr("First session: weights are estimated from people with your build and experience, set light on purpose. Ironcue calibrates from what you log."),
                      tr("First session: choose weights that leave 2–3 reps in the tank. Ironcue calibrates from what you log.")]
    if let n = p.notes.first, firstNotes.contains(n) {
        return clean(p.items.contains { ($0.sets.first?.weightKg ?? 0) > 0 }
            ? tr("{0} Here's your first {1} day. I've estimated starting weights from people with your build, kept on the light side. If a set feels easy, go up a step. {2}", "", day, time)
            : tr("{0} Here's your first {1} day. Pick weights that feel challenging but leave 2–3 reps in the tank. I'll set the weights for you from next time. {2}", "", day, time))
    }
    return clean(tr("{0} Your {1} are {2}% recovered, so today is {3} day. {4}", "", p.day.muscles.prefix(2).map { $0.label.lowercased() }.joined(separator: tr(" and ")), p.readinessPct, day, time))
}

/// Why the coach picked it, and what you can change.
private struct PlanItemSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: PlannedExercise
    let editable: Bool
    let swap: () -> Void
    let about: () -> Void
    var body: some View {
        let adjusted = model.choices.loadAdjust[item.exercise.id] ?? 0
        let weights = editable && !item.exercise.repsOnly && !item.exercise.timed
        BottomSheet(item.exercise.name) {
            Small(planLine(item))
            Caption(tr("Why"), Brand.link)
            Text(plainLanguage(item.reason)).font(Typo.body).foregroundStyle(Brand.ink)
            ForEach(item.details, id: \.self) { Small("• " + plainLanguage($0)) }
            if adjusted != 0 { Small(tr("Got it: weight {0} for today. I'll remember this next time.", adjusted < 0 ? tr("lowered") : tr("raised")), Brand.up) }
            Rows([
                Line("book", tr("How to do it"), tr("Your records and history too")) { dismiss(); about() }.any(),
                editable ? Line("arrow.left.arrow.right", tr("Swap exercise"), tr("Best matches for the same muscles")) { dismiss(); swap() }.any() : nil,
                weights ? Line("heart", tr("Too heavy"), nil, action: { model.giveFeedback(item.exercise.id, .tooHeavy) }) { EmptyView() }.any() : nil,
                weights ? Line("plus", tr("Too light"), nil, action: { model.giveFeedback(item.exercise.id, .tooLight) }) { EmptyView() }.any() : nil,
            ])
            BigButton(tr("Close"), quiet: true) { dismiss() }
        }
    }
}

/// Everything that changes today's workout: time, feeling tired, avoid an area, do a different day.
private struct AdjustTodaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let openAvoid: () -> Void
    @State private var pickingDay = false
    @State private var picked: Int?

    var body: some View { BottomSheet(pickingDay ? tr("Do a different day") : tr("Adjust today")) { if pickingDay { days } else { main } } }

    @ViewBuilder private var main: some View {
        Caption(tr("TIME YOU HAVE"))
        Segments(options: [(30, "30"), (45, "45"), (60, "60"), (0, tr("Full"))], selected: model.profile?.sessionMinutes ?? 0) { model.setSessionMinutes($0 == 0 ? nil : $0) }
        Rows([
            SwitchLine("heart", tr("Feeling tired"), tr("Lighter weights, fewer sets today"), on: model.choices.feelingOff) { model.choices.feelingOff = $0 }.any(),
            Line("figure.arms.open", tr("Avoid an area"), model.choices.avoid.isEmpty ? tr("Skip exercises that load a sore spot") : tr("Avoiding {0} areas · tap to change", model.choices.avoid.count)) { dismiss(); openAvoid() }.any(),
            model.programWeek.contains { $0.state == .later } ? Line("arrow.left.arrow.right", tr("Do a different day"), tr("Pick another day from this week")) { pickingDay = true }.any() : nil,
        ])
        BigButton(tr("Done")) { dismiss() }
    }

    @ViewBuilder private var days: some View {
        let week = model.programWeek, pick = week.first { $0.position == picked }, today = week.first { $0.state == .today }
        ForEach(week, id: \.position) { d in dayCard(d) }
        if let pick, let today { Small(tr("{0} moves to workout {1} of {2} this week.", today.day.title, pick.position + 1, week.count)) } else { Small(tr("The day you skip moves later this week, so you still do every day.")) }
        BigButton(pick.map { tr("Do {0} today", $0.day.title) } ?? tr("Pick a day"), enabled: pick != nil) { if let pick { model.swapProgramDay(pick.position); dismiss() } }
        BigButton(tr("Back"), quiet: true) { pickingDay = false; picked = nil }
    }

    private func dayCard(_ d: WeekDayEntry) -> some View {
        let later = d.state == .later, on = picked == d.position
        return Button { if later { picked = d.position } } label: {
            RedCard(hot: on) {
                HStack(spacing: 12) {
                    BodyThumb(heat: model.heatOfNames(d.day.slots.compactMap { $0.names.first }), female: model.bodyFemale).frame(width: 84)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.day.title).font(Typo.title).foregroundStyle(Brand.ink)
                        Small(d.state == .done ? tr("Done this week") : d.state == .today ? tr("Today's plan") : tr("{0} exercises", d.day.slots.count))
                    }
                    Spacer(minLength: 0)
                    if later { Tick(on: on) }
                }
            }
            .opacity(d.state == .done ? 0.5 : 1)
        }
        .buttonStyle(.plain).disabled(!later).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Leave body areas out of today's session. No pain scores, nothing saved, no diagnosis; cleared when you finish.
struct AvoidSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let initial: Set<Joint>
    let onSave: (Set<Joint>) -> Void
    @State private var chosen: Set<Joint>
    init(initial: Set<Joint>, onSave: @escaping (Set<Joint>) -> Void) { self.initial = initial; self.onSave = onSave; _chosen = State(initialValue: initial) }
    var body: some View {
        let changes = model.changedByAvoiding(chosen.subtracting(initial))
        BottomSheet(tr("Avoid an area today")) {
            Small(tr("I'll leave out exercises that load these areas for today's session only. Nothing is saved."))
            Chips(options: Joint.allCases.map { ($0, $0.label) }, selected: { chosen.contains($0) }) { j in if chosen.contains(j) { chosen.remove(j) } else { chosen.insert(j) } }
            if !changes.isEmpty { NoteBox("arrow.left.arrow.right", changes.count == 1 ? tr("1 exercise changes") : tr("{0} exercises change", changes.count), changes.joined(separator: ", ")) }
            Small(tr("Ironcue can't assess pain or injuries. Pain that is sharp, sudden, spreading or doesn't go away ") + tr("should be checked by a health professional. Chest pain, or pain with dizziness or shortness ") + tr("of breath: stop and call your local emergency number."), Brand.warnInk)
            HStack(spacing: 10) { BigButton(tr("Clear"), quiet: true) { onSave([]); dismiss() }; BigButton(tr("Apply")) { onSave(chosen); dismiss() } }
        }
    }
}

/// The best matches first; the rest behind "Show more". Shared with the workout.
struct SwapSheet: View {
    let title: String
    let options: [SwapChoice]
    let onPick: (SwapChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var more = false
    var body: some View {
        let best = options.filter(\.best), rest = options.filter { !$0.best }
        BottomSheet(title) {
            if options.isEmpty { Text(tr("Nothing else fits your equipment and the areas you're avoiding.")).font(Typo.body).foregroundStyle(Brand.ink) }
            if !best.isEmpty { Caption(tr("Best matches")); rows(best) }
            if !rest.isEmpty {
                if more || best.isEmpty { if !best.isEmpty { Caption(tr("Other options")) }; rows(Array(rest.prefix(40))) }
                else { Button(tr("Show {0} more", rest.count)) { more = true }.font(Typo.bodyBold).foregroundStyle(Brand.link).frame(minHeight: 44) }
            }
            BigButton(tr("Cancel"), quiet: true) { dismiss() }
        }
    }
    private func rows(_ l: [SwapChoice]) -> some View {
        Rows(l.map { o in
            Button { onPick(o) } label: {
                HStack(spacing: 14) {
                    LiftPic(name: o.exercise.name)
                    VStack(alignment: .leading, spacing: 2) { Text(o.exercise.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading); Small(o.preview) }
                    Spacer(minLength: 0)
                    Text(tr("Use")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                }
                .padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(.plain).any()
        })
    }
}

// MARK: - A program, and finding one

struct SafetyNote: View { var body: some View { NoteBox("info.circle", tr("Programs and weights are suggestions. Lift what feels right for your body today, and stop if anything hurts.")) } }

/// A program: its muscles, its weeks, its days, and one button.
struct ProgramPage: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var pm
    let pick: ProgramPick
    /// Other programs for the same goal (switch between them here).
    var alternatives: [TrainingProgram] = []
    let onStarted: () -> Void
    let onOpenPro: () -> Void
    @State private var days = 0
    @State private var switching = false
    @State private var other: TrainingProgram?
    @State private var openDay: Int?

    private var p: TrainingProgram { other ?? pick.program }
    private var current: ProgramView? { model.programView }
    private var isCurrent: Bool { current?.program.id == p.id }
    private var chosen: Int { days > 0 ? days : isCurrent ? current?.active.daysPerWeek ?? pick.daysPerWeek : other == nil ? pick.daysPerWeek : p.dayOptions.first ?? 3 }

    var body: some View {
        FullPage(p.name) {
            BodyThumb(heat: model.heatOfNames(p.days.flatMap { d in d.slots.compactMap { $0.names.first } }), female: model.bodyFemale).frame(width: 300).frame(maxWidth: .infinity)
            if !alternatives.isEmpty { ChipRow(options: alternatives.map { ($0.id, $0.name) }, selected: p.id) { id in other = id == pick.program.id ? nil : alternatives.first { $0.id == id }; days = 0; openDay = nil } }
            Text(p.blurb).font(Typo.body).foregroundStyle(Brand.ink)
            Small([p.goal, p.level.label, p.needs == .fullGym ? tr("Full gym") : tr("Gym or dumbbells"), p.free ? tr("Free") : tr("Pro")].joined(separator: " · "))
            weeksCard
            if p.dayOptions.count > 1 { Caption(tr("DAYS PER WEEK")); Segments(options: p.dayOptions.map { ($0, "\($0)") }, selected: chosen) { days = $0 } }
            Caption(tr("WHAT YOU'LL DO"))
            dayRows
            if !p.free, !model.pro { proCard }
            crewPart
            Small(tr("Your weights carry over from your history. If you can't do an exercise, the coach swaps in the same movement."))
            SafetyNote()
        } actions: {
            ShareLink(item: URL(string: "https://ironcue.app")!, message: Text(p.name + (p.weeks.map { " · " + tr("{0} weeks", $0) } ?? "") + " · " + tr("{0} days a week", chosen))) { Image(systemName: "square.and.arrow.up") }
        } bottom: { button }
        .alert(tr("Switch to {0}?", p.name), isPresented: $switching) {
            Button(tr("Switch")) { start() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: { Text(tr("You'll start {0} from week 1. Your workouts, records and weights all carry over.", p.name)) }
    }

    private func start() { if model.startProgram(p, daysPerWeek: chosen, trial: false) { onStarted() } else { onOpenPro() } }

    @ViewBuilder private var button: some View {
        if !model.canFollow(p) {
            BigButton(tr("Unlock with Pro"), action: onOpenPro)
            Small(tr("New Pro subscribers can try it free for 1 week. Cancel anytime in the App Store before the week ends and you won't be charged."), center: true)
        } else if isCurrent {
            if chosen != current?.active.daysPerWeek { BigButton(tr("Restart with {0} days", chosen)) { start() } } else { BigButton(tr("You're on this program"), quiet: true) { onStarted() } }
        } else if current != nil { BigButton(tr("Switch to this program")) { switching = true } } else { BigButton(tr("Start my plan")) { start() } }
    }

    private var weeksCard: some View {
        RedCard {
            HStack { Text(p.weeks.map { tr("{0} weeks", $0) } ?? tr("As long as you like")).font(Typo.title).foregroundStyle(Brand.ink); Spacer(); Small(tr("{0} days a week", chosen)) }
            if let n = p.weeks {
                let at = isCurrent ? current?.progress.week ?? 1 : 1
                Flow(spacing: 4) { ForEach(1...max(n, 1), id: \.self) { w in weekDot(w, at) } }.accessibilityHidden(true)
                if !p.deloadWeeks.isEmpty { Small(tr("Lighter weeks so you recover: {0}", p.deloadWeeks.sorted().map(String.init).joined(separator: ", "))) }
                if !isCurrent {
                    let end = Calendar.current.date(byAdding: .weekOfYear, value: n, to: Date()) ?? Date()
                    Small(tr("Start today and you finish around {0}. Miss a day and the plan moves with you.", end.formatted(Date.FormatStyle().day().month(.wide).locale(Locale(identifier: I18n.lang)))))
                }
            }
            if p.phases.count > 1 { let t = p.phases.map { tr("from week {0}: {1}", $0.fromWeek, $0.name) }.joined(separator: " · "); Small(t.prefix(1).uppercased() + t.dropFirst()) }
        }
    }

    private func weekDot(_ w: Int, _ at: Int) -> some View {
        let light = p.deloadWeeks.contains(w)
        return VStack(spacing: 2) {
            ZStack {
                if w < at { Circle().fill(Brand.blue) } else { Circle().inset(by: 1.5).stroke(w == at ? Brand.link : Brand.track, lineWidth: 3) }
            }
            .frame(width: light ? 14 : 20, height: light ? 14 : 20).frame(height: 22)
            Text("\(w)").font(Typo.caps).foregroundStyle(w == at ? Brand.ink : Brand.muted)
        }
        .frame(width: 24)
    }

    private var dayRows: some View {
        // Free: the first day in full, the rest by name (Pro runs the plan for you).
        let full = model.canFollow(p) ? Int.max : ProgramCatalog.previewFullDays(p, pro: model.pro)
        var seen = Set<Int>()
        let order = p.rotation(chosen).filter { seen.insert($0).inserted }
        return Rows(order.enumerated().map { n, i in dayRow(n, p.days[i], n < full).any() })
    }

    private func dayRow(_ n: Int, _ d: ProgramDay, _ can: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { openDay = openDay == n ? nil : n } } label: {
                HStack(spacing: 14) {
                    MiniPlate(text: "\(n + 1)", size: 44)
                    VStack(alignment: .leading, spacing: 2) { Text(d.title).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(tr("{0} exercises", d.slots.count)) }
                    Spacer(minLength: 0)
                    Image(systemName: can ? (openDay == n ? "chevron.up" : "chevron.down") : "lock.fill").font(.caption).foregroundStyle(Brand.muted)
                }
                .padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!can)
            if can, openDay == n {
                VStack(spacing: 6) {
                    ForEach(Array(d.slots.enumerated()), id: \.offset) { _, s in
                        HStack { Text(tr(s.names.first ?? "")).font(Typo.body).foregroundStyle(Brand.ink); Spacer(); Small(s.repMin == s.repMax ? "\(s.sets) × \(s.repMin)" : "\(s.sets) × \(s.repMin)–\(s.repMax)") }
                    }
                }
                .padding(.leading, 58).padding(.bottom, 12)
            }
        }
    }

    private var proCard: some View {
        RedCard {
            Caption(tr("WHAT PRO ADDS"), Brand.link)
            ForEach([tr("The coach suggests every weight from your history"), tr("It changes week by week, with lighter weeks to recover"), tr("It keeps your place, even after a missed week")], id: \.self) { l in
                HStack(alignment: .top, spacing: 10) { Image(systemName: "checkmark").foregroundStyle(Brand.up); Text(l).font(Typo.body).foregroundStyle(Brand.ink) }
            }
        }
    }

    @ViewBuilder private var crewPart: some View {
        if let crew = pm.crew, crew.members.count >= 2, model.canFollow(p) || crew.ownerPro, !(isCurrent && current?.active.together == true) {
            BigButton(tr("Follow together with {0}", crew.othersLabel(pm.myId)), quiet: true) { model.startCrewProgram(p, daysPerWeek: chosen); onStarted() }
            Small(tr("Same exercises for everyone, each at your own level with your own weights. Stronger lifters get a short bonus block."))
        }
    }
}

/// Four questions, one per page, then your best fit.
struct QuizPage: View {
    @Environment(\.dismiss) private var dismiss
    @State private var experience: Experience
    @State private var days: Int
    @State private var equipment: Equipment
    @State private var goal: QuizGoal?
    @State private var step = 0
    let onPick: (ProgramPick) -> Void
    init(experience: Experience, days: Int, equipment: Equipment, onPick: @escaping (ProgramPick) -> Void) {
        _experience = State(initialValue: experience); _days = State(initialValue: min(6, max(2, days))); _equipment = State(initialValue: equipment == .fullGym ? .fullGym : .dumbbells); self.onPick = onPick
    }

    private var result: ProgramRecommendation? { step == 4 ? ProgramCatalog.recommend(QuizAnswers(goal: goal ?? .general, daysPerWeek: days, equipment: equipment, experience: experience)) : nil }
    private var title: String {
        switch step {
        case 0: return tr("What's your main goal?")
        case 1: return tr("How many days a week can you train?")
        case 2: return tr("Where do you train?")
        case 3: return tr("How long have you been lifting?")
        default: return tr("Your best fit")
        }
    }

    var body: some View {
        FullPage(tr("Find my program"), back: { if step == 0 { dismiss() } else { step -= 1 } }) {
            if step < 4 { HStack(spacing: 12) { Meter(part: Double(step + 1) / 4); Small(tr("{0} of 4", step + 1)) } }
            Text(title).font(Typo.jakarta(26, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
            questions
        } bottom: {
            if let r = result { BigButton(tr("See {0}", r.best.program.name)) { onPick(r.best) } } else { BigButton(tr("Next"), enabled: step > 0 || goal != nil) { step += 1 } }
        }
    }

    private func icon(_ g: QuizGoal) -> String {
        switch g { case .strength: return "dumbbell"; case .lean: return "flame"; case .comeback: return "arrow.counterclockwise"; case .general: return "heart"; default: return "figure.strengthtraining.traditional" }
    }

    @ViewBuilder private var questions: some View {
        switch step {
        case 0: ForEach(QuizGoal.allCases, id: \.self) { g in choice(icon(g), g.label, nil, goal == g) { goal = g } }
        case 1:
            choice("calendar", tr("2 days"), tr("Full body each time"), days == 2) { days = 2 }
            choice("calendar", tr("3 days"), tr("A good start for most people"), days == 3) { days = 3 }
            choice("calendar", tr("4 days"), tr("Upper and lower days"), days == 4) { days = 4 }
            choice("calendar", tr("5 or 6 days"), tr("More focus on each muscle"), days >= 5) { days = 5 }
        case 2:
            choice("dumbbell", tr("A full gym"), nil, equipment == .fullGym) { equipment = .fullGym }
            choice("house", tr("At home, with dumbbells"), nil, equipment == .dumbbells) { equipment = .dumbbells }
        case 3: ForEach(Experience.allCases, id: \.self) { x in choice("chart.line.uptrend.xyaxis", x.label, x.blurb, experience == x) { experience = x } }
        default:
            if let r = result {
                ProgramThumb(program: r.best.program, pro: true) { onPick(r.best) }
                Caption(tr("Also a good fit:"))
                HStack(alignment: .top, spacing: 10) { ForEach(r.alternatives) { a in ProgramThumb(program: a.program, pro: true) { onPick(a) } } }
            }
        }
    }

    private func choice(_ icon: String, _ title: String, _ sub: String?, _ on: Bool, _ go: @escaping () -> Void) -> some View { Rows(hot: on, [Line(icon, title, sub, action: go) { Tick(on: on) }.any()]) }
}

// MARK: - Your own routines

/// Free: a few; Pro: unlimited.
struct RoutinesSection: View {
    @Environment(AppModel.self) private var model
    let onStarted: () -> Void
    let openPro: () -> Void
    @State private var editing: Routine?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.routines.isEmpty { EmptyBox(tr("Make your own routine"), tr("Build your own routine. The coach fills in the weights from your history and adjusts them as you get stronger.")) }
            ForEach(model.routines) { r in card(r) }
            if Routine.canCreate(count: model.routines.count, pro: model.pro) {
                LineButton(model.pro ? tr("New routine") : tr("New routine ({0} of {1} used)", model.routines.count, Routine.freeLimit)) { editing = Routine() }
            } else { LockedCard(title: tr("Unlimited routines"), blurb: tr("Free accounts can keep {0} routines. Go Pro to build as many as you like.", Routine.freeLimit), action: openPro) }
        }
        .sheet(item: $editing) { RoutineEditor(initial: $0) }
    }
    private func card(_ r: Routine) -> some View {
        RedCard {
            HStack(spacing: 14) {
                BodyThumb(heat: heatOf(r.items.compactMap { model.exercise($0.exerciseId) }), female: model.bodyFemale).frame(width: 104)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).font(Typo.title).foregroundStyle(Brand.ink)
                    Small(tr("{0} exercises · about {1} min", r.items.count, r.items.reduce(0) { $0 + $1.sets } * 3))
                    if let h = model.history.first(where: { $0.workout.title == r.name }) { Small(tr("Last done {0}", shortDay(h.workout.startedAt))) }
                }
                Spacer(minLength: 0)
                ShareRoutineButton(routine: r)
            }
            HStack(spacing: 10) {
                BigButton(tr("Start"), enabled: model.active == nil) { model.startRoutine(r); onStarted() }
                BigButton(tr("Edit"), quiet: true) { editing = r }
            }
        }
    }
}

/// Name, exercises with sets and reps, in the order you want them.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var routine: Routine
    @State private var picking = false
    @State private var error: String?
    @State private var deleting = false
    @State private var editing: Cell?
    @Environment(\.accessibilityReduceMotion) private var still
    struct Cell: Identifiable { let index: Int, sets: Bool; var id: String { "\(index)\(sets)" } }
    init(initial: Routine) { _routine = State(initialValue: initial) }
    private func name(_ i: Int) -> String { routine.items.indices.contains(i) ? model.exercise(routine.items[i].exerciseId)?.name ?? tr("Exercise") : "" }

    var body: some View {
        FullPage(routine.id == 0 ? tr("New routine") : tr("Edit routine")) {
            Caption(tr("Name"))
            TextField(tr("e.g. Push day"), text: $routine.name).box().onChange(of: routine.name) { _, n in if n.count > 40 { routine.name = String(n.prefix(40)) }; error = nil }
            if let error { Small(error, Brand.down) }
            ForEach(slots, id: \.id) { s in row(s.at, s.item) }
            if routine.items.count < Routine.maxItems { BigButton("+ " + tr("Add exercise"), quiet: true) { picking = true } }
            Small(tr("The coach fills in the weights from your history when you start."))
            if routine.id != 0 { Button { deleting = true } label: { Text(tr("Delete routine")).font(Typo.bodyBold).foregroundStyle(Brand.down).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.plain) }
        } actions: { Button(tr("Save")) { if let e = model.saveRoutine(routine) { error = e } else { dismiss() } }.fontWeight(.bold) }
        .sheet(isPresented: $picking) {
            ExercisePicker(exercises: model.exercises, onPick: { ex in add([ex]) }, equipment: model.profile?.equipment, onPickMany: { add($0) }, title: tr("Add to routine"))
        }
        .sheet(item: $editing) { c in stepper(c) }
        .alert(tr("Delete this routine?"), isPresented: $deleting) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive) { model.deleteRoutine(routine.id); dismiss() }
        } message: { Text(tr("Workouts you already did with it stay in your history.")) }
    }

    /// Each exercise keeps its own card, so moving one glides past the others.
    private var slots: [(id: String, at: Int, item: RoutineItem)] {
        var seen: [Int64: Int] = [:]
        return routine.items.enumerated().map { i, it in seen[it.exerciseId, default: 0] += 1; return ("\(it.exerciseId)-\(seen[it.exerciseId]!)", i, it) }
    }
    private func glide(_ f: () -> Void) { withAnimation(still ? nil : .snappy(duration: 0.3), f) }

    private func add(_ l: [ExerciseInfo]) { routine.items += l.prefix(Routine.maxItems - routine.items.count).map { RoutineItem(exerciseId: $0.id) }; picking = false }

    private func row(_ i: Int, _ item: RoutineItem) -> some View {
        RedCard {
            HStack(spacing: 8) {
                VStack(spacing: 0) {
                    Button { glide { routine.items.swapAt(i, i - 1) } } label: { Image(systemName: "chevron.up").frame(width: 40, height: 28) }.disabled(i == 0).accessibilityLabel(tr("Move {0} up", name(i)))
                    Button { glide { routine.items.swapAt(i, i + 1) } } label: { Image(systemName: "chevron.down").frame(width: 40, height: 28) }.disabled(i >= routine.items.count - 1).accessibilityLabel(tr("Move {0} down", name(i)))
                }
                .tint(Brand.muted)
                LiftPic(name: name(i))
                Text(name(i)).font(Typo.bodyBold).foregroundStyle(Brand.ink).padding(.leading, 4)
                Spacer(minLength: 0)
                Button { glide { if routine.items.indices.contains(i) { routine.items.remove(at: i) } } } label: { Image(systemName: "xmark").foregroundStyle(Brand.muted).frame(width: 44, height: 44) }.accessibilityLabel(tr("Remove {0}", name(i)))
            }
            HStack(spacing: 10) { cell(tr("Sets"), item.sets) { editing = Cell(index: i, sets: true) }; cell(tr("Reps"), item.reps) { editing = Cell(index: i, sets: false) } }
        }
    }

    private func cell(_ l: String, _ v: Int, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack { Text(l).font(Typo.bodyBold); Spacer(); Text("\(v)").font(Typo.number(26)) }.foregroundStyle(Brand.ink).padding(.horizontal, 16).frame(minHeight: 54)
                .background(Brand.chip, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
    }

    private func stepper(_ c: Cell) -> some View {
        let range = c.sets ? Routine.setRange : Routine.repRange
        let v = routine.items.indices.contains(c.index) ? (c.sets ? routine.items[c.index].sets : routine.items[c.index].reps) : 0
        func put(_ n: Int) {
            guard routine.items.indices.contains(c.index) else { return }
            let x = min(max(n, range.lowerBound), range.upperBound)
            if c.sets { routine.items[c.index].sets = x } else { routine.items[c.index].reps = x }
        }
        return BottomSheet(name(c.index)) { BigStepper(label: c.sets ? tr("Sets") : tr("Reps"), value: "\(v)", less: { put(v - 1) }, more: { put(v + 1) }); BigButton(tr("Done")) { editing = nil } }
    }
}

/// A 4 to 8 week block: a lighter week and a test week, while the coach picks your days.
struct ProgramCard: View {
    @Environment(AppModel.self) private var model
    @State private var ending = false
    var body: some View {
        RedCard(hot: model.blockStatus != nil) {
            Text(tr("Training block")).font(Typo.title).foregroundStyle(Brand.ink)
            if let s = model.blockStatus {
                Text(tr("Week {0} of {1} · ", s.week, s.weeks) + (s.phase == .build ? tr("building") : s.phase == .lighter ? tr("lighter week") : tr("test week"))).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                SetPieces(done: s.week - 1, total: s.weeks)
                Small(tr("Your coach adjusts each session to the week you're in."))
                BigButton(tr("End program"), quiet: true) { ending = true }
            } else {
                Small(tr("Run a 4–8 week block: build weeks, a planned lighter week to recover, then a test week to set new bests."))
                HStack(spacing: 10) { ForEach([4, 6, 8], id: \.self) { n in BigButton(tr("{0} weeks", n), quiet: true) { model.startBlock(weeks: n) } } }
            }
        }
        .alert(tr("End this program?"), isPresented: $ending) {
            Button(tr("Keep going"), role: .cancel) {}
            Button(tr("End program"), role: .destructive) { model.endBlock() }
        } message: { Text(tr("Your workouts are kept. The coach goes back to normal week-to-week planning.")) }
    }
}

// MARK: - How to do it, your own exercise

/// The exercise's video. Nothing for your own exercises.
struct PoseCard: View {
    let name: String
    var body: some View { ExerciseVideo(name: name) }
}

/// The movement in numbered steps, then what to avoid.
struct HowToCards: View {
    let name: String
    var video = true
    var body: some View {
        if video { PoseCard(name: name) }
        if let h = ExerciseHowTo.forName(name) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(([h.setup] + h.cues).enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .top, spacing: 16) {
                        Text("\(i + 1)").font(Typo.number(46)).foregroundStyle(Brand.link).frame(width: 26, alignment: .leading).offset(y: -9).frame(height: 40, alignment: .top)
                        VStack(alignment: .leading, spacing: 1) { if i == 0 { Text(tr("Set up")).font(Typo.headline).foregroundStyle(Brand.ink) }; text(t) }
                    }
                    .accessibilityElement(children: .combine)
                }
                VStack(alignment: .leading, spacing: 1) { Text(tr("Avoid")).font(Typo.bodyBold).foregroundStyle(Brand.behind); text(h.mistake, Brand.behind) }
            }
        } else { text(tr("This is your own exercise, so there are no instructions. Move with control and stop if anything hurts.")) }
        Small(tr("General guidance only, not a substitute for in-person coaching. Stop if you feel pain."))
    }
    private func text(_ t: String, _ c: Color = Brand.ink) -> some View { Text(t).font(Typo.jakarta(16)).foregroundStyle(c).fixedSize(horizontal: false, vertical: true) }
}

struct HowToSheet: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    var body: some View { FullPage(name) { HowToCards(name: name) } bottom: { BigButton(tr("Got it")) { dismiss() } } }
}

struct CustomExerciseSheet: View {
    let onSave: (String, Muscle, EquipType, Bool) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle: Muscle = .chest
    @State private var equip: EquipType = .dumbbell
    @State private var compound = true
    @State private var error: String?
    var body: some View {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        FullPage(tr("Create an exercise")) {
            Caption(tr("Name"))
            TextField(tr("e.g. Sled drag"), text: $name).box().onChange(of: name) { _, n in if n.count > 40 { name = String(n.prefix(40)) }; error = nil }
            if let error { Small(error, Brand.down) }
            Caption(tr("Main muscle"))
            BodyThumb(heat: Dictionary(MuscleWeek.bodyGroups(muscle).map { ($0, 1.0) }, uniquingKeysWith: { a, _ in a })).frame(width: 220).frame(maxWidth: .infinity)
            Chips(options: Muscle.allCases.map { ($0, $0.label) }, selected: { $0 == muscle }) { muscle = $0 }
            Caption(tr("Equipment"))
            Chips(options: EquipType.allCases.map { ($0, $0.label) }, selected: { $0 == equip }) { equip = $0 }
            Rows([SwitchLine(nil, tr("Uses several joints"), tr("Like a press, row or squat (not a curl or raise)"), on: compound) { compound = $0 }.any()])
        } actions: { Button(tr("Add")) { if let e = onSave(clean, muscle, equip, compound) { error = e } else { dismiss() } }.fontWeight(.bold).disabled(clean.isEmpty) }
    }
}

// MARK: - Plates

/// The loaded bar, then each plate for one side.
struct PlateLoadView: View {
    let load: PlateLoad
    var body: some View {
        let top = Units.lbs ? 45.0 : 25.0
        VStack(spacing: 10) {
            BarbellPicture(name: String(format: "l%02d", min(load.perSide.count, 4) * 9)).frame(maxWidth: .infinity).frame(height: 180)
            if load.perSide.isEmpty { Text(tr("No plates: just the bar.")).font(Typo.bodyBold).foregroundStyle(Brand.ink) } else {
                Small(tr("On each side"))
                Flow(spacing: 12) {
                    ForEach(Array(load.perSide.enumerated()), id: \.offset) { _, p in
                        ZStack { HexMedal(text: "", tier: p >= top * 0.5 ? 3 : 0, size: 46 + 26 * p / top); Text(plateNo(p)).font(Typo.number(19)).foregroundStyle(.white) }.accessibilityElement(children: .combine)
                    }
                }
            }
            if !load.exact { Small(tr("Can't make exactly {0} {1} with your plates; {2} {3} short. Use the closest you can.", plateNo(load.total), Units.label, trimNum(load.remainder), Units.label), Brand.behind, center: true) }
        }
        .frame(maxWidth: .infinity)
    }
}

struct PlatesSheet: View {
    let weightKg: Double
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let load = Plates.load(weightKg)
        BottomSheet(tr("Load {0} {1}", trimNum(load.total), Units.label)) {
            PlateLoadView(load: load)
            Small(tr("Bar {0} {1}", plateNo(load.bar), Units.label) + ". " + tr("Uses your bar and plates from the plate calculator."))
            BigButton(tr("Done")) { dismiss() }
        }
    }
}

struct PlateCalculatorView: View {
    @State private var setup = PlatePrefs.load()
    @State private var total = Units.lbs ? 135.0 : 60.0
    @State private var typing = false
    @State private var text = ""
    var body: some View {
        let lbs = Units.lbs, step = lbs ? 5.0 : 2.5
        RedPage(tr("Plate calculator")) {
            RedCard(hot: true) {
                Caption(tr("Total weight ({0})", Units.label))
                HStack {
                    RoundKey("minus", tr("Less weight")) { total = max(0, total - step) }
                    Button { text = trimNum(total); typing = true } label: { Text(trimNum(total)).font(Typo.number(68)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity) }.buttonStyle(.plain).accessibilityHint(tr("Type a value"))
                    RoundKey("plus", tr("More weight")) { total = min(2000, total + step) }
                }
                PlateLoadView(load: Plates.load(Units.fromDisplay(total), lbs: lbs, bar: setup.bar(lbs), available: setup.plates(lbs)))
            }
            Caption(tr("YOUR BAR"))
            Chips(options: (lbs ? Plates.barsLb : Plates.barsKg).map { ($0, "\(plateNo($0)) \(Units.label)") }, selected: { $0 == setup.bar(lbs) }) { if lbs { setup.barLb = $0 } else { setup.barKg = $0 }; PlatePrefs.save(setup) }
            Caption(tr("YOUR PLATES"))
            Chips(options: (lbs ? Plates.lb : Plates.kg).map { ($0, plateNo($0)) }, selected: { (lbs ? setup.plateLb : setup.plateKg).contains($0) }) { p in
                if lbs { setup.plateLb.formSymmetricDifference([p]) } else { setup.plateKg.formSymmetricDifference([p]) }
                PlatePrefs.save(setup)
            }
            Small(tr("Your bar and plates are also used for warm-ups and the plate helper during workouts."))
        }
        .alert(tr("Total weight ({0})", Units.label), isPresented: $typing) {
            TextField("", text: $text).keyboardType(.decimalPad)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Done")) { if let v = Double(text.replacingOccurrences(of: ",", with: ".")), v.isFinite, (0...2000).contains(v) { total = v } }
        }
    }
}

// MARK: - Ask the coach

/// Questions you can tap, and answers from your own logs. No typing: the coach only answers what it knows.
struct AskCoachSheet: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        FullPage(tr("Ask the coach")) {
            if model.chat.isEmpty { EmptyBox(tr("What do you want to know?"), tr("Answers come from your own logs, on your phone. I can't assess pain or give diet plans.")) }
            ForEach(model.chat.suffix(40)) { l in
                Text(l.text).font(Typo.body).foregroundStyle(l.fromUser ? Color.white : Brand.ink).padding(.horizontal, 16).padding(.vertical, 13)
                    .background(l.fromUser ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(l.fromUser ? Color.clear : Brand.line))
                    .frame(maxWidth: 300, alignment: l.fromUser ? .trailing : .leading).frame(maxWidth: .infinity, alignment: l.fromUser ? .trailing : .leading)
            }
        } actions: { if !model.chat.isEmpty { Button(tr("Clear")) { model.clearChat() } } } bottom: {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(model.chatSuggestions, id: \.self) { q in Chip(q, false) { model.ask(q) } } } }
        }
    }
}
