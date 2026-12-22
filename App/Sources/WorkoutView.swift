import SwiftUI
import RepWiseCore

struct WorkoutView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(WorkoutLook.key) private var alwaysDark = false
    let goToCoach: () -> Void
    var onFinished: () -> Void = {}
    /// Set when the workout is shown full screen: hides it and keeps it running.
    var onMinimize: (() -> Void)? = nil

    var body: some View {
        Group {
            if let w = model.active {
                FocusWorkout(workout: w, onFinished: onFinished, onMinimize: onMinimize)
            } else {
                NoActiveWorkout(goToCoach: goToCoach)
            }
        }
        .overlay { RecordBurst(trigger: model.recordBurst, name: model.recordName, from: model.broke.from, to: model.broke.to, reps: model.broke.reps) }
        .toolbarBackground(model.active != nil ? Focus.bg : Brand.card, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .modifier(WorkoutScheme(alwaysDark: alwaysDark))
    }
}

/// The workout screen follows the phone's light or dark mode, unless "Always dark" is chosen in Look and units.
private struct WorkoutScheme: ViewModifier {
    let alwaysDark: Bool
    func body(content: Content) -> some View {
        if alwaysDark { content.environment(\.colorScheme, .dark) } else { content }
    }
}

private struct NoActiveWorkout: View {
    @Environment(AppModel.self) private var model
    let goToCoach: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack { Spacer(); AccountButton() }
            Spacer()
            Image(systemName: "dumbbell").font(.system(size: 48)).foregroundStyle(Brand.link)
            JoinLiveCard()
            Text(tr("No workout yet today")).font(Typo.title).foregroundStyle(Brand.ink)
            PrimaryButton(title: tr("See today's plan"), action: goToCoach)
            SecondaryButton(title: tr("Log my own workout")) { model.startEmptyWorkout() }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Brand.page)
    }
}

private struct Block: Identifiable {
    let order: Int
    let sets: [WorkoutSet]
    var id: Int { order }
}

struct FocusWorkout: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    @Environment(\.openAccount) private var openAccount
    let workout: Workout
    let onFinished: () -> Void
    var onMinimize: (() -> Void)? = nil

    /// "Hide" on a how-to strip turns them off in both workout views.
    @AppStorage(HowToCardPref.key) private var howToCards = true
    private var howToCounts: [Int64: Int] { HowToCard.counts(model.completedSets, excludingWorkout: workout.id) }
    private func showsHowTo(_ exerciseId: Int64) -> Bool {
        howToCards && HowToCard.show(experience: model.profile?.experience, timesDone: howToCounts[exerciseId] ?? 0)
    }

    /// Short how-to hints show only for the first few workouts.
    @AppStorage("workoutsSeen") private var workoutsSeen = 0
    private var tips: Bool { workoutsSeen < 3 }

    @State private var focusId: Int64?
    /// The exercise you're on, shared by both views: changing the view never moves you to another exercise.
    @State private var onOrder: Int?
    /// One-set view: the big rest ring after a set, until you skip it, edit, or the rest ends.
    #if TEST_TOOLS
    static var startResting = false
    @State private var restView = FocusWorkout.startResting
    #else
    @State private var restView = false
    #endif
    @State private var showPicker = false
    @State private var confirmFinish = false
    @State private var saveRoutine = false
    @State private var routineName = ""
    @State private var confirmDiscard = false
    @State private var swapRef: WorkoutSet?
    @State private var showSafety = false
    @State private var inviting = false
    @State private var howTo: HowToName?
    @State private var platesFor: PlateWeight?
    @State private var showCustom = false
    /// false = checklist (default), true = one big set at a time.
    @AppStorage("workoutFocus") private var focusMode = false
    @State private var bar: UndoBar?
    /// "Set 2 of 3 logged · 20 × 12", shown on the rest bar until the next set.
    @State private var lastLogged: String?
    /// Focus mode: the exercise just finished. We wait here until you tap "Next" — nothing jumps on its own.
    @State private var finishedOrder: Int?

    /// All sets in display order (block, then set index).
    private var sets: [WorkoutSet] { workout.blocks.flatMap(\.sets) }
    private var blocks: [Block] { workout.blocks.map { Block(order: $0.order, sets: $0.sets) } }
    private var focused: WorkoutSet? {
        if let s = sets.first(where: { $0.id == focusId }) { return s }
        if finishedOrder != nil { return nil }
        let open = sets.filter { !$0.completed }
        return CurrentExercise.pick(open: open.map(\.order), on: onOrder).flatMap { o in open.first { $0.order == o } }
    }
    /// The rest ring takes the set card's place.
    private var bigRest: Bool {
        guard focusMode, restView, let f = focused, !f.completed, let end = model.restEndsAt else { return false }
        return end > Date()
    }

    /// "Next: Dead Bug × 8" for the rest bar.
    private var nextUpLabel: String? {
        guard let n = sets.first(where: { !$0.completed }) else { return nil }
        let ex = model.exercise(n.exerciseId)
        let reps = n.targetReps ?? n.reps
        let what = ex?.timed == true ? tr("{0} s", reps) : "× \(reps)"
        return tr("Next: {0} {1}", ex?.name ?? tr("Next exercise"), what)
    }

    var body: some View {
        // Only the clock and the rest timer tick every second; the set buttons are not redrawn under your finger.
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { context in header(now: context.date) }
            ScrollViewReader { proxy in ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    FriendRequestBanner(dark: scheme == .dark)
                    LivePromptBanner()
                    LiveStripView()
                    if focusMode {
                        focusArea.id("focusCard")
                        overview.id(model.useLbs)
                    } else {
                        if sets.isEmpty {
                            Text(tr("Add an exercise to start. I'll fill in the weights from your history.")).font(Typo.body).foregroundStyle(Focus.muted)
                        }
                        ChecklistBody(
                            workout: workout,
                            onSwap: { swapRef = $0 },
                            onHowTo: { howTo = HowToName(name: $0) },
                            onPlates: { platesFor = PlateWeight(kg: $0) },
                            onBar: { b in bar = b; if b.logged { lastLogged = b.message } },
                            chosenOrder: $onOrder
                        )
                        .id(model.useLbs)
                        footer.padding(.horizontal, 14).padding(.vertical, 4).background(Focus.card, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Focus.border))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
            .onChange(of: focused?.order, initial: true) { _, o in if focusMode, let o { onOrder = o } }
            // After logging, bring the set card back into view (no scrolling to check where you are).
            .onChange(of: lastLogged) { _, v in
                guard v != nil, focusMode else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("focusCard", anchor: .top) }
            }
            }
            // One rest timer, always in the same place: a bar above the tab bar.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let end = model.restEndsAt, end > context.date, !bigRest {
                    RestBar(left: end.timeIntervalSince(context.date), total: model.restTotal,
                            logged: lastLogged, next: nextUpLabel,
                            onAdd: { model.extendRest(30) }, onSkip: { model.skipRest() })
                }
            }
            if let b = bar {
                HStack(spacing: 8) {
                    if b.logged { Image(systemName: "checkmark.circle.fill").foregroundStyle(Focus.done) }
                    Text(b.message).font(Typo.label).foregroundStyle(Focus.text).lineLimit(2)
                    Spacer()
                    Button(b.showUndo ? tr("Undo") : tr("OK")) { if b.showUndo { b.undo() }; bar = nil }
                        .font(Typo.label).foregroundStyle(Focus.accent).frame(minHeight: 44)
                }
                .padding(.horizontal, 16)
                .background(Focus.control)
                .task(id: b.id) {
                    try? await Task.sleep(nanoseconds: b.logged ? 3_000_000_000 : 5_000_000_000)
                    if bar?.id == b.id { bar = nil }
                }
            }
        }
        // Heat rises with every set you log, and sinks while you rest.
        .background {
            ZStack {
                Focus.bg.ignoresSafeArea()
                if bigRest {
                    TimelineView(.periodic(from: .now, by: 1)) { c in
                        HeatFill(part: 0.62 * min(1, max(0, (model.restEndsAt?.timeIntervalSince(c.date) ?? 0) / max(model.restTotal, 1))))
                    }
                } else { HeatFill(part: sets.isEmpty ? 0 : 0.78 * Double(sets.filter(\.completed).count) / Double(sets.count)) }
            }
        }
        // Dark only inside this screen. (preferredColorScheme would switch the whole window, so sheets,
        // the tab bar and other tabs turned dark while their own colours stayed light.)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showPicker) {
            ExercisePicker(exercises: model.exercises, onPick: { model.addExercise($0.id); showPicker = false },
                           onCreate: { showPicker = false; showCustom = true }, equipment: model.profile?.equipment,
                           onPickMany: { list in model.addExercises(list.map(\.id)); showPicker = false })
        }
        .sheet(item: $swapRef) { ref in
            SwapSheet(title: tr("Swap {0}", model.exercise(ref.exerciseId)?.name ?? tr("exercise")),
                      options: model.swapOptions(inWorkout: ref.exerciseId, refWeight: ref.targetWeightKg ?? (ref.weightKg > 0 ? ref.weightKg : nil))) { choice in
                model.swapInWorkout(order: ref.order, to: choice.exercise.id)
                focusId = nil
                swapRef = nil
            }
        }
        .sheet(isPresented: $showSafety) { SafetySheet() }
        .sheet(isPresented: $inviting) { TrainTogetherSheet(onStarted: {}) }
        .sheet(item: $howTo) { h in
            if let ex = model.exercises.first(where: { $0.name == h.name }) { ExercisePage(exercise: ex) } else { HowToSheet(name: h.name) }
        }
        .sheet(item: $platesFor) { PlatesSheet(weightKg: $0.kg) }
        .sheet(isPresented: $showCustom) {
            CustomExerciseSheet { name, muscle, equip, compound in
                model.addCustomExercise(name: name, muscle: muscle, equip: equip, compound: compound)
            }
        }
        .alert(tr("Save this as a routine for later?"), isPresented: $saveRoutine) {
            TextField(tr("Name"), text: $routineName)
            Button(tr("Save routine")) { _ = model.saveActiveAsRoutine(routineName); model.discardWorkout() }
            Button(tr("Don't save"), role: .destructive) { model.discardWorkout() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Nothing is logged yet. Keep these exercises as a routine and start it when you're ready."))
        }
        .sheet(isPresented: $confirmFinish) {
            FinishSheet(done: sets.filter(\.completed).count, total: sets.count, finish: { workoutsSeen += 1; model.finishWorkout(); onFinished() }, discard: { confirmDiscard = true })
        }
        .alert(tr("Discard this workout?"), isPresented: $confirmDiscard) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Discard"), role: .destructive) { model.discardWorkout() }
        } message: {
            Text(tr("Everything logged in this session will be deleted."))
        }
    }

    private func finish() {
        // Nothing logged: offer to keep it as a routine instead of an empty workout.
        if !sets.isEmpty && !sets.contains(where: \.completed) { routineName = workout.title; saveRoutine = true } else { confirmFinish = true }
    }

    private func header(now: Date) -> some View {
        VStack(spacing: 6) {
            ZStack {
                if model.clockStarted {
                    Text(fmtDuration(Int(now.timeIntervalSince1970) - Int(workout.startedAt / 1000))).font(Typo.number(30)).foregroundStyle(Focus.text)
                } else {
                    Button(tr("Start")) { model.startClock() }.font(Typo.headline).foregroundStyle(Focus.accent).frame(minHeight: 44)
                }
                headerButtons
            }
            // How far you are: a line, what's done, and Finish always in reach.
            let done = sets.filter(\.completed).count
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Focus.track)
                    Capsule().fill(Focus.fill).frame(width: g.size.width * (sets.isEmpty ? 0 : CGFloat(done) / CGFloat(sets.count)))
                }
            }
            .frame(height: 8)
            .animation(.easeOut(duration: 0.3), value: done)
            .accessibilityHidden(true)
            HStack {
                Text(model.clockStarted
                     ? tr("{0} of {1} exercises done", blocks.filter { $0.sets.allSatisfy(\.completed) }.count, blocks.count) + " · " + tr("{0} of {1} sets", done, sets.count)
                     : "\(workout.title) · " + tr("Planning · not started"))
                    .font(Typo.small).foregroundStyle(Focus.muted)
                Spacer()
                Button(tr("Finish"), action: finish).font(Typo.label).foregroundStyle(Focus.accent).frame(minHeight: 40)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    private var headerButtons: some View {
        HStack(spacing: 0) {
            if let onMinimize {
                Button(action: onMinimize) {
                    Image(systemName: "chevron.down").font(.title3.weight(.semibold)).foregroundStyle(Focus.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("Minimize"))
            }
            Spacer()
            Button { focusMode.toggle(); finishedOrder = nil; focusId = nil; restView = false } label: {
                Image(systemName: focusMode ? "list.bullet" : "rectangle.portrait")
                    .foregroundStyle(Focus.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(focusMode ? tr("Show as checklist") : tr("Show one set at a time"))
            // Requests to join (while friends can see you train).
            if friends.mine != nil {
                let waiting = friends.pendingRequests.count
                Button { friends.showRequests = true } label: {
                    Image(systemName: waiting > 0 ? "bell.badge" : "bell")
                        .foregroundStyle(Focus.text)
                        .frame(width: 44, height: 44)
                    }
                .accessibilityLabel(waiting > 0 ? tr("Requests, {0} waiting", waiting) : tr("Requests"))
            }
            Menu {
                if model.account != nil {
                    Button { inviting = true } label: { Label(tr("Invite to train together"), systemImage: "person.2") }
                }
                Button { showSafety = true } label: { Label(tr("When to stop: safety info"), systemImage: "cross.case") }
                Button { model.toggleUnits() } label: { Label(model.useLbs ? tr("Show weights in kg") : tr("Show weights in lb"), systemImage: "scalemass") }
                Button { openAccount() } label: { Label(tr("Account and settings"), systemImage: "person.crop.circle") }
                Button(role: .destructive) { confirmDiscard = true } label: { Label(tr("Discard workout"), systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Focus.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(tr("More"))
        }
    }

    @ViewBuilder
    private var focusArea: some View {
        if let f = focused {
            let block = sets.filter { $0.order == f.order }
            let partner: String? = f.supersetGroup.flatMap { g in
                sets.first { $0.supersetGroup == g && $0.exerciseId != f.exerciseId }.flatMap { model.exercise($0.exerciseId)?.name }
            }
            let next = nextSet(after: f)
            if let note = model.adjustNote, note.order == f.order {
                Text("💡 " + note.text).font(Typo.body).foregroundStyle(Focus.accent)
            }
            if bigRest {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let end = model.restEndsAt, end > context.date {
                        let kg = f.targetWeightKg ?? f.weightKg
                        RestView(left: end.timeIntervalSince(context.date), total: model.restTotal, block: block, saved: lastLogged,
                                 next: tr("Next: set {0} of {1}", (block.firstIndex { $0.id == f.id } ?? 0) + 1, block.count),
                                 nextSub: [model.exercise(f.exerciseId)?.name, kg > 0 ? "\(Units.w(kg)) × \(f.targetReps ?? f.reps)" : nil].compactMap { $0 }.joined(separator: " · "),
                                 onChange: { model.extendRest($0) }, onSkip: { model.skipRest(); restView = false }, onEdit: { restView = false })
                    } else { Color.clear.frame(height: 1).onAppear { restView = false } }
                }
            } else { FocusCard(
                set: f,
                finding: !f.completed && !block.contains { $0.completed } && (f.targetWeightKg ?? 0) > 0 && model.isFindingWeight(f.exerciseId),
                exercise: model.exercise(f.exerciseId),
                setNumber: (block.firstIndex { $0.id == f.id } ?? 0) + 1,
                setCount: block.count,
                blockDone: block.map(\.completed),
                partner: partner,
                note: workout.notes[f.exerciseId],
                nextLabel: next.map { n in
                    let name = model.exercise(n.exerciseId)?.name ?? tr("Next exercise")
                    let load = (n.targetWeightKg ?? 0) > 0 ? " · \(Units.w(n.targetWeightKg!))" : ""
                    return tr("Next: {0}{1} × {2}", name, load, n.targetReps ?? n.reps)
                },
                onSwap: { swapRef = f },
                onLog: { logged in
                    let wasDone = f.completed
                    if wasDone { model.updateSet(logged) } else { model.logSet(logged) }
                    if !wasDone {
                        let n = (block.firstIndex { $0.id == f.id } ?? 0) + 1
                        let text = tr("Set {0} of {1} logged · {2}", n, block.count, setText(logged, model.exercise(f.exerciseId)))
                        lastLogged = text
                        var b = UndoBar(message: text, undo: { model.undoSet(f); focusId = f.id; finishedOrder = nil; lastLogged = nil })
                        b.logged = true
                        bar = b
                    }
                    // Stay on this exercise (or its superset partner). Never jump to a different exercise.
                    let stay = sets.filter { !$0.completed && $0.id != f.id }.first { s in
                        s.order == f.order || (f.supersetGroup != nil && s.supersetGroup == f.supersetGroup)
                    }
                    if let st = (next.flatMap { n in n.order == f.order || (f.supersetGroup != nil && n.supersetGroup == f.supersetGroup) ? n : nil } ?? stay) {
                        focusId = st.id; finishedOrder = nil
                        if !wasDone { restView = true }
                    } else {
                        focusId = nil; finishedOrder = f.order
                    }
                },
                onUndo: { model.undoSet(f) },
                warmups: warmupsFor(f, block: block),
                onHowTo: { if let n = model.exercise(f.exerciseId)?.name { howTo = HowToName(name: n) } },
                onPlates: { platesFor = PlateWeight(kg: $0) },
                onTooHeavy: {
                    bar = tooHeavyBar(model, order: f.order, name: model.exercise(f.exerciseId)?.name ?? tr("Exercise"))
                },
                supersetLabel: RestRules.labels(workout.blocks.map { ($0.order, $0.sets.first?.supersetGroup) })[f.order],
                onSuperset: f.supersetGroup == nil && sets.contains { $0.order > f.order } ? { model.supersetWithNext(order: f.order) } : nil,
                onLeaveSuperset: f.supersetGroup != nil ? { model.leaveSuperset(order: f.order) } : nil,
                onAddDrop: model.dropAllowed(f.exerciseId) ? { model.addDrop(after: f) } : nil,
                lastSet: model.lastSet(of: f.exerciseId), bestKg: model.bestKg(of: f.exerciseId),
                showHowTo: showsHowTo(f.exerciseId), onHideHowTo: { howToCards = false }
            )
            // Weights are stored in kg; a new id redraws the card in kg or lb as soon as the switch changes,
            // and with the lighter weight right after "Too heavy today".
            .id("\(f.id)-\(model.useLbs)-\(f.targetWeightKg ?? 0)")
            .padding(16).background(Focus.card, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Focus.border)) }
        } else if let fo = finishedOrder, let doneSets = workout.blocks.first(where: { $0.order == fo })?.sets {
            let name = model.exercise(doneSets[0].exerciseId)?.name ?? ""
            let upcoming = sets.first { !$0.completed }
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("{0} done", name)).font(Typo.number(30)).foregroundStyle(Focus.done)
                if tips { Text(tr("All sets logged. Tap a set below to change it, or move on when you're ready.")).font(Typo.body).foregroundStyle(Focus.muted) }
                if let u = upcoming {
                    PrimaryButton(title: tr("Next: {0}", model.exercise(u.exerciseId)?.name ?? "")) {
                        focusId = u.id; finishedOrder = nil
                    }
                }
                Button(tr("+ Add another set")) {
                    model.addSet(order: fo)
                    finishedOrder = nil
                    focusId = workout.blocks.first(where: { $0.order == fo })?.sets.last?.id
                }
                .font(Typo.label).foregroundStyle(Focus.accent).frame(minHeight: 44)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Focus.card, in: RoundedRectangle(cornerRadius: 22))
        } else if !sets.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("All sets done")).font(Typo.number(34)).foregroundStyle(Focus.done)
                if tips { Text(tr("Tap Finish to save. Your coach will plan the next session from this.")).font(Typo.body).foregroundStyle(Focus.muted) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Focus.card, in: RoundedRectangle(cornerRadius: 22))
        } else {
            Text(tr("Add an exercise to start. I'll fill in the weights from your history.")).font(Typo.body).foregroundStyle(Focus.muted)
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("YOUR WORKOUT")).font(Typo.caps).foregroundStyle(Focus.muted).padding(.top, 4)
            ForEach(blocks) { b in
                let cur = focused.map { f in f.order == b.order || (f.supersetGroup != nil && b.sets.first?.supersetGroup == f.supersetGroup) } ?? false
                OverviewBlock(
                    sets: b.sets,
                    exercise: model.exercise(b.sets[0].exerciseId),
                    focusedId: focused?.id,
                    isCurrent: cur,
                    onTapSet: { focusId = $0.id; finishedOrder = nil; restView = false },
                    onAddSet: { model.addSet(order: b.order) },
                    onRemoveSet: { model.removeLastSet(order: b.order) },
                    onRemoveExercise: { model.removeExercise(order: b.order) }
                )
            }
            footer
        }
        .padding(16).background(Focus.card, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Focus.border))
    }

    private var footer: some View {
        HStack {
            Button { showPicker = true } label: {
                Label(tr("Add exercise"), systemImage: "plus").font(Typo.label)
                    .foregroundStyle(Focus.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Focus.control, in: RoundedRectangle(cornerRadius: 16))
            }
            Spacer()
            let all = !sets.isEmpty && sets.allSatisfy(\.completed)
            Button(action: finish) {
                Text(tr("Finish")).font(Typo.label).foregroundStyle(all ? Focus.onFill : Focus.text).padding(.horizontal, 28).frame(minHeight: 48)
                    .background(all ? Focus.fill : Focus.control, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(.vertical, 8)
    }

    /// Ramp-up sets before the first set of a compound lift.
    private func warmupsFor(_ f: WorkoutSet, block: [WorkoutSet]) -> [WarmupSet] {
        guard !f.completed, block.first?.id == f.id, !block.contains(where: { $0.completed }),
              let ex = model.exercise(f.exerciseId) else { return [] }
        let working: Double? = f.targetWeightKg ?? (f.weightKg > 0 ? f.weightKg : nil)
        return Warmups.forExercise(ex, working)
    }

    private func nextSet(after current: WorkoutSet) -> WorkoutSet? {
        let remaining = sets.filter { !$0.completed && $0.id != current.id }
        // A drop comes straight after its set.
        if let d = remaining.filter({ $0.order == current.order && $0.index > current.index }).min(by: { $0.index < $1.index }),
           d.drop == true { return d }
        if let g = current.supersetGroup {
            let inGroup = remaining.filter { $0.supersetGroup == g && $0.order != current.order && $0.drop != true }
                .sorted { ($0.order, $0.index) < ($1.order, $1.index) }
            if let p = inGroup.first(where: { $0.order > current.order }) ?? inGroup.first { return p }
        }
        if let same = remaining.first(where: { $0.order == current.order }) { return same }
        // Done with this exercise: go on to the next one after it, not back to one you skipped. Skipped ones come last.
        let ordered = remaining.sorted { ($0.order, $0.index) < ($1.order, $1.index) }
        return ordered.first { $0.order > current.order } ?? ordered.first
    }
}

// MARK: - Rest ring

/// A one-line rest timer for the checklist, so the sets stay on screen.
private struct RestBar: View {
    let left: TimeInterval
    let total: TimeInterval
    var logged: String? = nil
    var next: String? = nil
    let onAdd: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Focus.track)
                    Rectangle().fill(Focus.accent).frame(width: g.size.width * min(max(left / max(total, 1), 0), 1))
                }
            }
            .frame(height: 4)
            HStack(spacing: 12) {
                // Rest ring: drains as the rest runs out.
                ZStack {
                    Circle().stroke(Focus.track, lineWidth: 4)
                    Circle().trim(from: 0, to: min(max(left / max(total, 1), 0), 1))
                        .stroke(Focus.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: left)
                }
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
                Text(tr("Rest")).font(Typo.label).foregroundStyle(Focus.muted)
                Text(fmtDuration(Int(left.rounded(.up)))).font(Typo.number(30)).foregroundStyle(Focus.accent).monospacedDigit()
                Spacer()
                Button("+30 s", action: onAdd).font(Typo.label).foregroundStyle(Focus.text).frame(minHeight: 44)
                Button(tr("Skip"), action: onSkip)
                    .font(Typo.label).foregroundStyle(Focus.bg)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Focus.text, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 6)
            // What you just did and what's next, so you don't have to scroll to check.
            if logged != nil || next != nil {
                HStack(spacing: 6) {
                    if let logged {
                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Focus.done)
                        Text(logged).foregroundStyle(Focus.text)
                    }
                    if let next { Text((logged != nil ? "· " : "") + next).foregroundStyle(Focus.muted) }
                    Spacer(minLength: 0)
                }
                .font(Typo.small)
                .lineLimit(1)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .background(Focus.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Rest, {0} left", fmtDuration(Int(left.rounded(.up)))))
    }
}

private struct CompactRest: View {
    let left: TimeInterval
    let onAdd: () -> Void
    let onSkip: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(tr("Rest")).font(Typo.caps).foregroundStyle(Focus.muted)
            Text(fmtDuration(Int(left.rounded(.up)))).font(Typo.number(26)).foregroundStyle(Focus.text)
            Spacer()
            Button("+30 s", action: onAdd).font(Typo.label).foregroundStyle(Focus.text)
                .padding(.horizontal, 12).frame(minHeight: 40)
                .background(Focus.control, in: RoundedRectangle(cornerRadius: 10))
            Button(tr("Skip"), action: onSkip).font(Typo.label).foregroundStyle(Focus.muted)
                .padding(.horizontal, 8).frame(minHeight: 40)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Focus.card, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// One line per set: green when logged, red for the one you're on.
struct SetLine: View {
    let done: [Bool]
    let current: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(done.enumerated()), id: \.offset) { i, d in
                Capsule().fill(d ? Focus.done : i == current ? Focus.fill : Focus.track).frame(height: 10)
            }
        }
        .accessibilityHidden(true)
    }
}

/// After a set (one-set view): what you logged, a big rest ring, and what's next.
private struct RestView: View {
    let left: TimeInterval, total: TimeInterval
    let block: [WorkoutSet]
    let saved: String?
    let next: String, nextSub: String
    let onChange: (TimeInterval) -> Void
    let onSkip: () -> Void, onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "checkmark").font(.system(size: 18, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color(hex: 0x166534), in: Circle())
                Text(saved ?? tr("Set saved")).font(Typo.headline).foregroundStyle(Focus.text)
            }
            SetLine(done: block.map(\.completed), current: block.firstIndex { !$0.completed } ?? -1)
            // The number, with the heat behind it sinking to nothing.
            VStack(spacing: 0) {
                Text(fmtDuration(Int(left.rounded(.up)))).font(Typo.number(132)).foregroundStyle(Focus.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(tr("The heat sinks as you rest")).font(Typo.body).foregroundStyle(Focus.muted)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 26)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Rest, {0} left", fmtDuration(Int(left))))
            HStack(spacing: 8) {
                pill("− 15 s", tr("15 seconds less")) { if left > 15 { onChange(-15) } else { onSkip() } }
                pill(tr("Skip rest"), tr("Skip rest"), onSkip)
                pill("+ 15 s", tr("15 seconds more")) { onChange(15) }
            }
            .padding(10).background(Focus.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Focus.border))
            .frame(maxWidth: .infinity)
            HStack(spacing: 14) {
                IconTile(icon: "dumbbell.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(next).font(Typo.bodyBold).foregroundStyle(Focus.text)
                    Text(nextSub).font(Typo.small).foregroundStyle(Focus.muted)
                }
                Spacer(minLength: 0)
                Button(tr("Edit"), action: onEdit).font(Typo.label).foregroundStyle(Focus.accent).frame(minWidth: 44, minHeight: 44)
            }
            .padding(16)
            .background(Focus.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Focus.border))
        }
    }

    private func pill(_ t: String, _ a11y: String, _ on: @escaping () -> Void) -> some View {
        Button(action: on) {
            Text(t).font(Typo.label).foregroundStyle(Focus.text).padding(.horizontal, 18).frame(height: 46)
                .background(Focus.control, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain).accessibilityLabel(a11y)
    }
}

// MARK: - Focus card

/// Barbell presses and squats: the lifts where getting stuck under the bar is the main risk.
func needsSpotter(_ ex: ExerciseInfo) -> Bool {
    ex.equipType == .barbell && ex.isCompound && [Pattern.horizontalPush, .squat, .triceps, .verticalPush].contains(ex.pattern)
}

private struct FocusCard: View {
    @State private var showOptions = false
    private var options: [SheetOption] {
        var o: [SheetOption] = []
        if let ex = exercise, ExerciseHowTo.forName(ex.name) != nil { o.append(SheetOption("book", tr("How to do it"), go: onHowTo)) }
        o.append(SheetOption("arrow.left.arrow.right", tr("Swap exercise"), tr("Best matches for the same muscles"), go: onSwap))
        if let onTooHeavy, !timed, weight > 0, !set.completed { o.append(SheetOption("heart", tr("Too heavy today"), tr("Lighter for the rest of today"), go: onTooHeavy)) }
        if let onSuperset { o.append(SheetOption("line.3.horizontal", tr("Superset with next"), tr("Back to back, rest after both"), go: onSuperset)) }
        if let onLeaveSuperset { o.append(SheetOption("line.3.horizontal", tr("Leave superset"), go: onLeaveSuperset)) }
        if let onAddDrop, weight > 0 { o.append(SheetOption("minus", tr("Add drop set"), tr("Lighter, no rest before it"), go: onAddDrop)) }
        if exercise?.equipType == .barbell, weight > 0 { o.append(SheetOption("circle.circle", tr("Plate calculator"), go: { onPlates(weight) })) }
        return o
    }
    let set: WorkoutSet
    let finding: Bool
    let exercise: ExerciseInfo?
    let setNumber: Int
    let setCount: Int
    /// Which sets of this exercise are done (dots next to "SET 2 OF 3").
    let blockDone: [Bool]
    let partner: String?
    let note: String?
    let nextLabel: String?
    let onSwap: () -> Void
    let onLog: (WorkoutSet) -> Void
    let onUndo: () -> Void
    let warmups: [WarmupSet]
    let onHowTo: () -> Void
    let onPlates: (Double) -> Void
    var onTooHeavy: (() -> Void)? = nil
    /// "A1", "A2"… in a superset.
    var supersetLabel: String? = nil
    var onSuperset: (() -> Void)? = nil
    var onLeaveSuperset: (() -> Void)? = nil
    var onAddDrop: (() -> Void)? = nil
    /// Last time on this exercise (kg, reps) and the heaviest ever, for the typo check.
    var lastSet: (Double, Int)? = nil
    var bestKg: Double? = nil
    /// Beginners and first-timers see the how-to pictures on the card (HowToCard).
    var showHowTo = false
    var onHideHowTo: () -> Void = {}
    @State private var keepOdd: Double?
    @State private var showSpotter = false
    @State private var showWarmups = false

    @State private var weight: Double
    @State private var reps: Int
    @State private var left: Int?
    @State private var showWhy = false
    @State private var typing: Field?

    enum Field: String, Identifiable { case weight, reps; var id: String { rawValue } }

    init(set: WorkoutSet, finding: Bool = false, exercise: ExerciseInfo?, setNumber: Int, setCount: Int, blockDone: [Bool] = [], partner: String?, note: String?,
         nextLabel: String?, onSwap: @escaping () -> Void, onLog: @escaping (WorkoutSet) -> Void, onUndo: @escaping () -> Void,
         warmups: [WarmupSet] = [], onHowTo: @escaping () -> Void = {}, onPlates: @escaping (Double) -> Void = { _ in },
         onTooHeavy: (() -> Void)? = nil, supersetLabel: String? = nil, onSuperset: (() -> Void)? = nil,
         onLeaveSuperset: (() -> Void)? = nil, onAddDrop: (() -> Void)? = nil, lastSet: (Double, Int)? = nil, bestKg: Double? = nil,
         showHowTo: Bool = false, onHideHowTo: @escaping () -> Void = {}) {
        self.showHowTo = showHowTo
        self.onHideHowTo = onHideHowTo
        self.lastSet = lastSet
        self.bestKg = bestKg
        self.onTooHeavy = onTooHeavy
        self.supersetLabel = supersetLabel
        self.onSuperset = onSuperset
        self.onLeaveSuperset = onLeaveSuperset
        self.onAddDrop = onAddDrop
        self.blockDone = blockDone
        self.warmups = warmups
        self.onHowTo = onHowTo
        self.onPlates = onPlates
        self.set = set
        self.finding = finding
        self.exercise = exercise
        self.setNumber = setNumber
        self.setCount = setCount
        self.partner = partner
        self.note = note
        self.nextLabel = nextLabel
        self.onSwap = onSwap
        self.onLog = onLog
        self.onUndo = onUndo
        let timed = exercise?.timed == true || exercise?.repsOnly == true
        _weight = State(initialValue: timed ? 0 : (set.weightKg > 0 ? set.weightKg : (set.targetWeightKg ?? 0)))
        _reps = State(initialValue: set.reps > 0 ? set.reps : (set.targetReps ?? (exercise?.timed == true ? 30 : 8)))
        _left = State(initialValue: exercise?.timed == true ? nil : (set.rir ?? set.targetRir))
    }

    /// Holds and carries are logged in seconds (kept in the reps field) with no weight.
    private var timed: Bool { exercise?.timed == true }
    /// Dead Bug, crunches, band work: reps only, no weight box.
    private var repsOnly: Bool { exercise?.repsOnly == true }

    private var step: Double { exercise.map(ProgressionEngine.stepOf) ?? 2.5 }
    private var perHand: Bool { exercise?.equipType == .dumbbell }
    private var bodyweight: Bool { exercise?.equipType == .bodyweight }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                // The exercise's picture: tap it for the full how-to.
                if let ex = exercise {
                    Button(action: onHowTo) { ExerciseThumb(name: ex.name, size: 60) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("How to do {0}", ex.name))
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text([supersetLabel, exercise?.name ?? tr("Exercise")].compactMap { $0 }.joined(separator: " · "))
                            .font(Typo.jakarta(22, .heavy, relativeTo: .title)).foregroundStyle(Focus.text)
                        // Heavy barbell lifts: a small warning; tap it for the safety note.
                        if let ex = exercise, needsSpotter(ex) {
                            Button { showSpotter.toggle() } label: {
                                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 15)).foregroundStyle(Focus.warn)
                            }
                            .buttonStyle(.plain)
                            .frame(minWidth: 28, minHeight: 28)
                            .accessibilityLabel(tr("Safety note"))
                        }
                    }
                    Text(set.completed ? tr("Editing set {0} of {1}", setNumber, setCount) : tr("Set {0} of {1}", setNumber, setCount))
                        .font(Typo.body).foregroundStyle(Focus.muted)
                    if set.drop == true {
                        Text(tr("Drop set: lighter, no rest before it.")).font(Typo.small).foregroundStyle(Focus.accent)
                    }
                    if let partner {
                        Text(tr("Back to back with {0}. Rest after both.", partner)).font(Typo.small).foregroundStyle(Focus.muted)
                    }
                    if showSpotter {
                        Text(LegalText.spotter).font(Typo.small).foregroundStyle(Focus.warn).padding(.top, 2)
                    }
                }
                Spacer()
                // Everything you can do with this exercise, behind one ⋯ button.
                Button { showOptions = true } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Focus.text).frame(width: 48, height: 48).background(Focus.control, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain).accessibilityLabel(tr("Exercise options"))
                .sheet(isPresented: $showOptions) { OptionsSheet(title: exercise?.name ?? tr("Exercise options"), options: options) }
            }

            SetLine(done: blockDone, current: setNumber - 1)
            if finding {
                Text(tr("First time: this set finds your weight. It's set light on purpose. Do the reps, tell me how many more you could have done, and I'll set the rest."))
                    .font(Typo.small).foregroundStyle(Focus.muted)
            }
            if showHowTo, let ex = exercise {
                HowToStrip(name: ex.name, onFull: onHowTo, onHide: onHideHowTo)
            }
            // Warm-ups: one line; open it to tick them off.
            if !warmups.isEmpty {
                Button { withAnimation(.easeOut(duration: 0.2)) { showWarmups.toggle() } } label: {
                    HStack {
                        (Text(tr("Warm-up")).bold() + Text(" · " + tr("{0} sets, not counted", warmups.count)))
                            .font(Typo.small).foregroundStyle(Focus.text)
                        Spacer()
                        Image(systemName: showWarmups ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Focus.muted)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(Focus.control, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityHint(showWarmups ? tr("Hides the warm-up sets") : tr("Shows the warm-up sets"))
                if showWarmups { WarmupStrip(warmups: warmups).id(set.id) }
            }

            if timed {
                NumberStepper(
                    label: tr("SECONDS"), value: "\(reps)",
                    onMinus: { reps = max(0, reps - 5) },
                    onPlus: { reps = min(3600, reps + 5) },
                    onTapValue: { typing = .reps },
                    minusLabel: tr("5 seconds less"), plusLabel: tr("5 seconds more")
                )
            } else if repsOnly {
                NumberStepper(
                    label: tr("REPS"), value: "\(reps)",
                    onMinus: { reps = max(0, reps - 1) },
                    onPlus: { reps += 1 },
                    onTapValue: { typing = .reps },
                    minusLabel: tr("Fewer reps"), plusLabel: tr("More reps")
                )
            } else { VStack(spacing: 12) {
                NumberStepper(
                    label: bodyweight && weight == 0 ? tr("ADDED {0}", Units.label.uppercased()) : (perHand ? tr("{0} EACH", Units.label.uppercased()) : tr("WEIGHT")),
                    value: bodyweight && weight == 0 ? "BW" : Units.num(weight), unit: bodyweight && weight == 0 ? "" : Units.label,
                    onMinus: { weight = max(0, weight - step) },
                    onPlus: { weight += step },
                    onTapValue: { typing = .weight },
                    minusLabel: tr("Less weight"), plusLabel: bodyweight && weight == 0 ? tr("Add weight") : tr("More weight")
                )
                NumberStepper(
                    label: tr("REPS"), value: "\(reps)",
                    onMinus: { reps = max(0, reps - 1) },
                    onPlus: { reps += 1 },
                    onTapValue: { typing = .reps },
                    minusLabel: tr("Fewer reps"), plusLabel: tr("More reps")
                )
            } }

            if !timed { VStack(alignment: .leading, spacing: 6) {
                Text(tr("Reps left in the tank?")).font(Typo.bodyBold).foregroundStyle(Focus.text)
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { v in
                        let label = v == 3 ? "3+" : "\(v)"
                        let selected = left == v || (v == 3 && (left ?? 0) >= 3)
                        Button { left = v } label: {
                            Text(label).font(Typo.headline)
                                .foregroundStyle(selected ? Focus.text : Focus.muted)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(selected ? Focus.soft : .clear, in: RoundedRectangle(cornerRadius: 12))
                                // The whole button takes the tap, not just the digit (a clear fill is not hit-testable).
                                .contentShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(Focus.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Focus.border))
            } }

            // Typo check: an extra zero, a missing digit or kg/lb mixed up. Hard limits can't be saved.
            let check: TypoCheck.Result = timed ? .ok : TypoCheck.check(weightKg: repsOnly ? 0 : weight, reps: reps, lastKg: lastSet?.0, bestKg: bestKg, lbs: Units.lbs)
            let odd: Double? = { if case .suspicious(let s) = check, keepOdd != weight { return s }; return nil }()
            let blocked: (String, Double?)? = { if case .blocked(let r, let s) = check { return (r, s) }; return nil }()
            if odd != nil || blocked != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text(blocked?.0 ?? (Units.w(weight) + "? " + (lastSet.map { tr("Last time: {0} × {1}.", Units.w($0.0), $0.1) } ?? "")))
                        .font(Typo.bodyBold).foregroundStyle(Focus.warn)
                    HStack(spacing: 8) {
                        if let fix = odd ?? blocked?.1 {
                            let rounded = (fix / step).rounded() * step
                            Button(tr("Use {0}", Units.w(rounded))) { weight = rounded; keepOdd = nil }.buttonStyle(.borderedProminent)
                        }
                        if odd != nil { Button(tr("Keep {0}", Units.w(weight))) { keepOdd = weight }.buttonStyle(.bordered) }
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(light: 0xFEF3C7, dark: 0x3A2912), in: RoundedRectangle(cornerRadius: 12))
            }
            Button {
                var s = set
                s.weightKg = timed || repsOnly ? 0 : weight
                s.reps = timed ? min(max(reps, 0), 3600) : reps
                s.rir = timed ? nil : left
                s.completed = true
                onLog(s)
            } label: {
                // Set done: the check bounces when the set is logged.
                Label { Text(set.completed ? tr("Save changes") : tr("Log set")) } icon: {
                    Image(systemName: "checkmark").symbolEffect(.bounce, value: set.completed)
                }
                    .font(Typo.jakarta(19, .heavy, relativeTo: .headline))
                    .foregroundStyle(Focus.onFill)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(Focus.fill, in: RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(SquishStyle())
            .disabled(odd != nil || blocked != nil)
            .sensoryFeedback(.success, trigger: set.completed)

            if set.completed {
                Button(tr("Mark as not done"), action: onUndo)
                    .font(Typo.label).foregroundStyle(Focus.muted).frame(maxWidth: .infinity)
            }
            // One line under the button: the coach's target, and why this weight.
            if (!timed && set.targetRir != nil) || note != nil {
                HStack(spacing: 4) {
                    if !timed, let t = set.targetRir {
                        Text(tr("Coach: stop with about {0} left", t)).font(Typo.small).foregroundStyle(Focus.muted)
                    }
                    if note != nil {
                        if !timed && set.targetRir != nil { Text("·").font(Typo.small).foregroundStyle(Focus.muted) }
                        Button(showWhy ? tr("Hide why") : tr("Why this weight?")) { showWhy.toggle() }
                            .font(Typo.small.weight(.semibold)).foregroundStyle(Focus.accent)
                    }
                }
                .frame(maxWidth: .infinity)
                if showWhy, let note { Text(plainLanguage(note)).font(Typo.small).foregroundStyle(Focus.muted) }
            }
            if let nextLabel { Text(nextLabel).font(Typo.small).foregroundStyle(Focus.muted) }
        }
        .sheet(item: $typing) { field in
            NumberEntry(
                title: field == .weight ? tr("Weight ({0})", Units.label) : (timed ? tr("Seconds") : tr("Reps")),
                initial: field == .weight ? Units.num(weight) : "\(reps)",
                decimal: field == .weight
            ) { text in
                let v = Double(text.replacingOccurrences(of: ",", with: "."))
                if field == .weight { if let v, v >= 0 { weight = Units.fromDisplay(v) } }
                else if let v, v >= 0 { reps = Int(v) }
                typing = nil
            }
            .presentationDetents([.height(220)])
        }
    }
}

struct NumberStepper: View {
    let label: String
    let value: String
    var unit = ""
    let onMinus: () -> Void
    let onPlus: () -> Void
    let onTapValue: () -> Void
    let minusLabel: String
    let plusLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Typo.caps).foregroundStyle(Focus.muted)
            HStack(spacing: 6) {
                round("minus", minusLabel, onMinus)
                Button(action: onTapValue) {
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text(value).font(Typo.number(60)).foregroundStyle(Focus.text)
                        if !unit.isEmpty { Text(unit).font(Typo.body).foregroundStyle(Focus.muted) }
                    }
                        .minimumScaleFactor(0.6).lineLimit(1)
                        // Weight changed: the old number rolls to the new one.
                        .contentTransition(.numericText()).animation(.snappy(duration: 0.35), value: value)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .accessibilityLabel(tr("{0} {1}. Tap to type", label, value))
                round("plus", plusLabel, onPlus)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Focus.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Focus.border))
    }

    private func round(_ icon: String, _ a11y: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.headline).foregroundStyle(Focus.text)
                .frame(width: 52, height: 52)
                .background(Focus.control, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y)
    }
}

struct NumberEntry: View {
    let title: String
    let initial: String
    let decimal: Bool
    let onDone: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            Text(title).font(Typo.headline)
            TextField(title, text: $text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .font(Typo.number(36))
                .multilineTextAlignment(.center)
                .focused($focused)
            PrimaryButton(title: tr("Done")) { onDone(text) }
        }
        .padding(24)
        .onAppear { text = initial; focused = true }
    }
}

// MARK: - Overview

/// One exercise in "Your workout". The current one is open and highlighted; finished ones ("Edit") and upcoming
/// ones ("Do this next") are a single row, so nothing else can be changed by accident.
private struct OverviewBlock: View {
    let sets: [WorkoutSet]
    let exercise: ExerciseInfo?
    let focusedId: Int64?
    let isCurrent: Bool
    let onTapSet: (WorkoutSet) -> Void
    let onAddSet: () -> Void
    let onRemoveSet: () -> Void
    let onRemoveExercise: () -> Void

    var body: some View {
        if isCurrent { full } else { line }
    }

    private var line: some View {
        let allDone = sets.allSatisfy(\.completed)
        return HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                ExerciseThumb(name: exercise?.name ?? "?", size: 40).opacity(allDone ? 0.6 : 1)
                if allDone {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(Focus.done)
                        .background(Circle().fill(Focus.card)).offset(x: 4, y: 4)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise?.name ?? tr("Exercise")).font(Typo.label).foregroundStyle(allDone ? Focus.muted : Focus.text)
                Text(allDone ? sets.map(chip).joined(separator: "  ") : tr("{0} sets", sets.count))
                    .font(Typo.small).foregroundStyle(Focus.muted).lineLimit(1)
            }
            Spacer()
            Button(allDone ? tr("Edit") : tr("Next")) { onTapSet(sets.first { !$0.completed } ?? sets[0]) }
                .font(Typo.label).foregroundStyle(allDone ? Focus.muted : Focus.accent)
        }
        .frame(minHeight: 56)
        .padding(.horizontal, 12)
        .background(Focus.card.opacity(allDone ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 16))
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("NOW")).font(Typo.caps).foregroundStyle(Focus.accent)
                    if let g = sets.first?.supersetGroup {
                        Text(tr("BACK TO BACK · PAIR {0}", String(UnicodeScalar(UInt8(64 + g))))).font(Typo.caps).foregroundStyle(Focus.accent)
                    }
                    Text(exercise?.name ?? tr("Exercise")).font(Typo.label).foregroundStyle(Focus.text)
                }
                Spacer()
                Menu {
                    Button(tr("Add a set"), action: onAddSet)
                    if sets.count > 1 { Button(tr("Remove last set"), action: onRemoveSet) }
                    Button(tr("Remove exercise"), role: .destructive, action: onRemoveExercise)
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Focus.muted).frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("Exercise options"))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(sets.enumerated()), id: \.element.id) { i, s in
                        Button { onTapSet(s) } label: {
                            VStack(spacing: 0) {
                                Text("\(i + 1)").font(Typo.caps)
                                Text(chip(s)).font(Typo.number(18))
                            }
                            .foregroundStyle(s.completed ? Focus.bg : Focus.text)
                            .padding(.horizontal, 10)
                            .frame(minWidth: 64, minHeight: 48)
                            .background(s.completed ? Focus.done : Focus.control, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(s.id == focusedId ? Focus.accent : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Set {0}, {1}{2}", i + 1, chip(s), s.completed ? tr(", done") : ""))
                    }
                }
            }
        }
        .padding(12)
        .background(Focus.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Focus.fill, lineWidth: 1))
    }

    private func chip(_ s: WorkoutSet) -> String {
        let w = s.completed ? s.weightKg : (s.targetWeightKg ?? s.weightKg)
        let r = s.completed ? s.reps : (s.targetReps ?? s.reps)
        return w > 0 ? "\(Units.num(w))×\(r)" : "\(r)"
    }
}

// MARK: - Exercise picker

/// A filter chip for the exercise picker.
struct PickerChip: View {
    let label: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(Typo.small)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .foregroundStyle(on ? Color.white : Brand.ink)
                .background(on ? Brand.blue : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct HowToName: Identifiable { let name: String; var id: String { name } }
struct PlateWeight: Identifiable { let kg: Double; var id: Double { kg } }

struct DarkChip: View {
    let label: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(Typo.label)
                .foregroundStyle(Focus.text)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(Focus.control, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}


/// New record during the workout: the old number breaks and the new one drops in, about 3 s. Tap to close it sooner.
struct RecordBurst: View {
    let trigger: Int
    let name: String
    let from: Double, to: Double, reps: Int
    @State private var shown = false
    var body: some View {
        ZStack {
            if shown {
                ZStack {
                    Color(hex: 0x14060A).opacity(0.94).ignoresSafeArea()
                    VStack(spacing: 10) {
                        Text(tr("New record!")).font(Typo.jakarta(26, .heavy)).foregroundStyle(.white)
                        if !name.isEmpty { Text("\(name) · " + tr("{0} reps", reps)).font(Typo.body).foregroundStyle(Color(hex: 0xF0CDD3)).multilineTextAlignment(.center) }
                        BreakNumber(old: Units.num(from), new: Units.num(to), size: 170).id(trigger)
                        Text(tr("{0} more than your best", Units.w(to - from))).font(Typo.bodyBold).foregroundStyle(.white)
                    }
                    .padding(24)
                }
                .transition(.opacity)
                .onTapGesture { withAnimation(.easeIn(duration: 0.2)) { shown = false } }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isModal)
            }
        }
        .allowsHitTesting(shown)
        .onChange(of: trigger) { _, n in
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            UIAccessibility.post(notification: .announcement, argument: tr("New record!") + " " + name)
            withAnimation(.easeOut(duration: 0.2)) { shown = true }
            Task { try? await Task.sleep(for: .seconds(3.2)); if n == trigger { withAnimation(.easeIn(duration: 0.25)) { shown = false } } }
        }
    }
}

/// Wipe between weeks (approved Dec 13): a band sweeps across when the week changes.
struct WeekWipe: View {
    let trigger: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var x: CGFloat = -1.2
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [Brand.blue.opacity(0), Brand.blue.opacity(0.18), Brand.blue.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.5)
                .offset(x: x * g.size.width)
        }
        .allowsHitTesting(false)
        .clipped()
        .onChange(of: trigger) { _, _ in
            guard !reduceMotion else { return }
            x = -0.5
            withAnimation(.easeInOut(duration: 0.45)) { x = 1.1 }
        }
    }
}
