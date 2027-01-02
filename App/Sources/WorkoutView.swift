import SwiftUI
import RepWiseCore

struct WorkoutView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(WorkoutLook.key) private var alwaysDark = false
    let goToCoach: () -> Void
    var onFinished: () -> Void = {}
    /// Set when the workout is shown full screen: hides it and keeps it running.
    var onMinimize: (() -> Void)? = nil

    var body: some View { looks.boxed() }
    @ViewBuilder private var looks: some View {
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
    var sets: [WorkoutSet]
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

    /// "How-to in workouts" in Look and units.
    @AppStorage(HowToCardPref.key) private var howToCards = true
    @AppStorage("workoutsSeen") private var workoutsSeen = 0

    /// The exercise that's open. It never changes by itself (only to its superset partner).
    @State private var openOrder: Int?
    @State private var pickedId: Int64?     // a set you tapped that isn't done yet
    @State private var fixingId: Int64?     // a done set you're correcting
    /// Weights and reps you changed but haven't logged. Dropped when the coach's number changes ("Too heavy today").
    @State private var drafts: [String: SetDraft] = [:]
    @State private var keepOdd: Double?
    @State private var resting = false
    /// The superset partner to open once the plate has landed.
    @State private var afterPlate: Int?
    @State private var logged = 0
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
    @State private var optionsFor: PlateWeight?
    @State private var restSheet = false
    @State private var why: HowToName?
    @State private var showWarmups = false
    @State private var moving: WorkoutSet?
    @State private var movingToNew: WorkoutSet?
    @State private var bar: UndoBar?
    /// What's in the air: the plate after "Set done", or the last orange when the rest ends. The card waits for it.
    @State private var flight: Flight?
    @State private var flightAt = Date.distantPast
    /// "Let's go" is showing, for a few seconds after the rest.
    @State private var go = false
    /// When the orange started to rise.
    @State private var floodAt = Date.distantPast
    @Environment(\.scenePhase) private var phase
    @Namespace private var fluid
    @Environment(\.accessibilityReduceMotion) private var still

    /// All sets in display order (block, then set index).
    private var sets: [WorkoutSet] { workout.blocks.flatMap(\.sets) }
    private var blocks: [Block] { workout.blocks.map { Block(order: $0.order, sets: $0.sets) } }
    private var order: Int? {
        if let o = openOrder, blocks.contains(where: { $0.order == o }) { return o }
        return CurrentExercise.pick(open: sets.filter { !$0.completed }.map(\.order), on: nil) ?? blocks.last?.order
    }

    private func open(_ o: Int) { withAnimation(still ? nil : .snappy(duration: 0.35)) { openOrder = o; pickedId = nil; fixingId = nil; go = false; showWarmups = false } }
    private var landingOn: Int64? { if case .plate(let id) = flight { return id }; return nil }
    /// The rest as the page shows it: it starts once the plate has landed.
    private var restOn: Bool { resting && landingOn == nil && model.restEndsAt != nil }
    private func land(_ f: Flight) {
        guard flight == f else { return }
        UIImpactFeedbackGenerator(style: f == .drop ? .heavy : .medium).impactOccurred()
        if f == .drop { go = true; flight = nil } else {
            floodAt = Date()
            withAnimation(.snappy(duration: 0.28)) { flight = nil }
            if let o = afterPlate { afterPlate = nil; open(o) }
        }
    }
    private func key(_ s: WorkoutSet) -> String { "\(s.id):\(s.targetWeightKg ?? -1)" }
    private func draft(_ s: WorkoutSet, _ kind: SetKind) -> SetDraft { drafts[key(s)] ?? SetDraft(kg: startKg(s, kind), reps: kind.startReps(s)) }
    /// No number from the coach yet (first time): the weight you just used.
    private func startKg(_ s: WorkoutSet, _ kind: SetKind) -> Double {
        let kg = kind.startWeight(s)
        if kg > 0 || s.completed || kind.timed || kind.repsOnly { return kg }
        return sets.last { $0.order == s.order && $0.completed && $0.drop != true && $0.index < s.index }?.weightKg ?? 0
    }

    /// What the open card is about.
    private struct Now {
        var block: [WorkoutSet], ex: ExerciseInfo?, kind: SetKind, name: String
        var fixing: WorkoutSet?, current: WorkoutSet?, at: Int
        var target: Double? { let s = current ?? block[0]; return s.targetWeightKg ?? (s.weightKg > 0 ? s.weightKg : nil) }
        var done: Int { block.filter(\.completed).count }
    }
    private func now(_ b: Block) -> Now {
        let ex = model.exercise(b.sets[0].exerciseId)
        // While the plate is in the air, the set it lands on still looks open. It's already saved.
        var b = b
        if case .plate(let id) = flight, let i = b.sets.firstIndex(where: { $0.id == id }) { b.sets[i].completed = false }
        let fixing = b.sets.first { $0.id == fixingId && $0.completed }
        let current = fixing ?? b.sets.first { $0.id == landingOn } ?? b.sets.first { $0.id == pickedId && !$0.completed } ?? b.sets.first { !$0.completed }
        return Now(block: b.sets, ex: ex, kind: SetKind(ex), name: ex?.name ?? tr("Exercise"), fixing: fixing, current: current,
                   at: current.flatMap { c in b.sets.firstIndex { $0.id == c.id } } ?? b.sets.count - 1)
    }

    var body: some View {
        let labels = RestRules.labels(workout.blocks.map { ($0.order, $0.sets.first?.supersetGroup) })
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(spacing: 8) { FriendRequestBanner(dark: scheme == .dark); LivePromptBanner(); LiveStripView() }
                        if sets.isEmpty {
                            Text(tr("Add an exercise to start. I'll fill in the weights from your history.")).font(Typo.body).foregroundStyle(Focus.muted).padding(.vertical, 16)
                        }
                        ForEach(blocks) { b in
                            if b.order == order { card(b, now(b), labels[b.order]).padding(.vertical, 4).id(b.order).transition(.opacity) } else { row(b, labels[b.order]).id(b.order).transition(.opacity) }
                        }
                        Button { showPicker = true } label: {
                            HStack(spacing: 12) { Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44); Text(tr("Add exercise")).font(Typo.jakarta(15, .semibold)); Spacer() }
                                .foregroundStyle(restOn ? Focus.text : Focus.accent).padding(.horizontal, 10).frame(minHeight: 60).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 18).padding(.bottom, 24)
                }
                // Keep the open card in view: with a long workout the finished ones above would push it down.
                .onChange(of: order, initial: true) { _, o in
                    guard let o else { return }
                    let list = blocks.map(\.order), i = list.firstIndex(of: o) ?? 0
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(list[max(0, i - 1)], anchor: .top) } }
                }
            }
            if let b = bar { undoBar(b) }
        }
        .background {
            // The colour stays at the top of the screen while the list moves over it.
            ZStack(alignment: .top) {
                Focus.bg
                LinearGradient(stops: [.init(color: Wk.top, location: 0), .init(color: Wk.mid, location: 0.55), .init(color: Focus.bg, location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 290)
                if restOn, let end = model.restEndsAt { RestFlood(endsAt: end, total: model.restTotal, since: floodAt).transition(.opacity) }
            }
            .ignoresSafeArea()
        }
        .overlayPreferenceValue(Spots.self) { spots in
            GeometryReader { g in
                if let f = flight, let key = spots["key"].map({ g[$0] }) {
                    FlightView(flight: f, since: flightAt, key: key, box: landingOn.flatMap { spots["set-\($0)"] }.map { g[$0] }, floor: g.size.height + g.safeAreaInsets.bottom)
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .task(id: flight) { if let f = flight { try? await Task.sleep(for: .seconds(f.length)); if !Task.isCancelled { land(f) } } }
        .task(id: go) { if go { try? await Task.sleep(for: .seconds(3.8)); if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { go = false } } } }
        .modifier(RestWatch(endsAt: model.restEndsAt, resting: $resting) {
            guard phase == .active, flight == nil, let b = blocks.first(where: { $0.order == order }) else { return }
            let n = now(b)
            guard n.fixing == nil, n.current != nil else { return }
            if still { go = true; UIImpactFeedbackGenerator(style: .heavy).impactOccurred() } else { flightAt = Date(); flight = .drop }
        })
        .sensoryFeedback(.success, trigger: logged)
        .onChange(of: model.useLbs) { _, _ in drafts = [:] }
        .modifier(Sheets(host: self))
        .sheet(isPresented: $showPicker) {
            ExercisePicker(exercises: model.exercises, onPick: { model.addExercise($0.id); showPicker = false },
                           onCreate: { showPicker = false; showCustom = true }, equipment: model.profile?.equipment,
                           onPickMany: { list in model.addExercises(list.map(\.id)); showPicker = false })
        }
        .sheet(item: $swapRef) { ref in
            SwapSheet(title: tr("Swap {0}", model.exercise(ref.exerciseId)?.name ?? tr("exercise")),
                      options: model.swapOptions(inWorkout: ref.exerciseId, refWeight: ref.targetWeightKg ?? (ref.weightKg > 0 ? ref.weightKg : nil))) { choice in
                model.swapInWorkout(order: ref.order, to: choice.exercise.id)
                pickedId = nil; fixingId = nil
                swapRef = nil
            }
        }
        .sheet(isPresented: $showSafety) { SafetySheet() }
        .sheet(isPresented: $inviting) { TrainTogetherSheet(onStarted: {}) }
        .sheet(item: $howTo) { h in
            Group { if let ex = model.exercises.first(where: { $0.name == h.name }) { ExercisePage(exercise: ex) } else { HowToSheet(name: h.name) } }.fluidPage(h.name, fluid)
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
            FinishSheet(done: sets.filter(\.completed).count, total: sets.count,
                        left: blocks.compactMap { b in let n = b.sets.filter { !$0.completed }.count; return n > 0 ? (model.exercise(b.sets[0].exerciseId)?.name ?? tr("Exercise"), n) : nil }, finish: { workoutsSeen += 1; model.finishWorkout(); onFinished() }, discard: { confirmDiscard = true })
        }
        // Hold to delete; it can be restored for 24 hours.
        .sheet(isPresented: $confirmDiscard) { DeleteWorkoutSheet(logged: sets.filter(\.completed).count) { model.discardWorkout() } }
    }

    /// The sheets of the open card (kept apart so the compiler can follow).
    private struct Sheets: ViewModifier {
        let host: FocusWorkout
        func body(content: Content) -> some View {
            content
                .sheet(item: host.$optionsFor) { o in if let b = host.blocks.first(where: { $0.order == Int(o.kg) }) { OptionsSheet(title: host.now(b).name, options: host.options(b)) } }
                .sheet(isPresented: host.$restSheet) {
                    OptionsSheet(title: tr("Rest"), options: [
                        SheetOption("plus", tr("15 seconds more"), tr("Remembered for this exercise"), go: { host.model.extendRest(15) }),
                        SheetOption("minus", tr("15 seconds less"), tr("Remembered for this exercise"), go: {
                            if (host.model.restEndsAt?.timeIntervalSinceNow ?? 0) > 15 { host.model.extendRest(-15) } else { host.model.skipRest() }
                        }),
                        SheetOption("forward.end", tr("Skip rest"), go: { host.skipRest() }),
                    ])
                }
                .sheet(item: host.$why) { w in BottomSheet(tr("Why this weight?")) { Text(plainLanguage(w.name)).font(Typo.body).foregroundStyle(Brand.ink) } }
                .confirmationDialog(tr("Move to which exercise?"), isPresented: Binding(get: { host.moving != nil }, set: { if !$0 { host.moving = nil } }), titleVisibility: .visible) {
                    if let s = host.moving {
                        ForEach(host.blocks.filter { $0.order != s.order }) { b in
                            let target = host.model.exercise(b.sets[0].exerciseId)?.name ?? tr("Exercise")
                            Button(target) {
                                host.model.moveSet(workoutId: host.workout.id, s, toOrder: b.order)
                                host.fixingId = nil
                                host.bar = UndoBar(message: tr("Set moved to {0}", target), undo: { host.model.restoreExactly(workoutId: host.workout.id, s) })
                            }
                        }
                        Button(tr("Another exercise…")) { host.movingToNew = s }
                        Button(tr("Cancel"), role: .cancel) {}
                    }
                }
                .sheet(item: host.$movingToNew) { s in
                    ExercisePicker(exercises: host.model.exercises, onPick: { ex in
                        host.model.moveSetToNewExercise(workoutId: host.workout.id, s, exerciseId: ex.id)
                        host.fixingId = nil
                        host.bar = UndoBar(message: tr("Set moved to {0}", ex.name), undo: { host.model.restoreExactly(workoutId: host.workout.id, s) })
                        host.movingToNew = nil
                    }, equipment: host.model.profile?.equipment, title: tr("Move set to…"))
                }
        }
    }

    private func finish() {
        // Nothing logged: offer to keep it as a routine instead of an empty workout.
        if !sets.isEmpty && !sets.contains(where: \.completed) { routineName = workout.title; saveRoutine = true } else { confirmFinish = true }
    }

    // MARK: top row

    private var header: some View {
        HStack(spacing: 0) {
            if let onMinimize {
                Button(action: onMinimize) { Image(systemName: "chevron.down").font(.title3.weight(.semibold)).foregroundStyle(Focus.text).frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Minimize"))
            } else { Spacer().frame(width: 8) }
            if restOn, let end = model.restEndsAt {
                // One clock at a time: the workout's own comes back after the rest.
                RestClock(endsAt: end) { restSheet = true }
            } else if model.clockStarted {
                // The system counts this up; nothing here is redrawn each second.
                Text(Date(timeIntervalSince1970: Double(workout.startedAt) / 1000), style: .timer)
                    .font(Typo.number(20)).monospacedDigit().foregroundStyle(Focus.muted).padding(.leading, 4)
            }
            Spacer()
            // Requests to join (only when someone is waiting).
            let waiting = friends.mine != nil ? friends.pendingRequests.count : 0
            if waiting > 0 {
                Button { friends.showRequests = true } label: { Image(systemName: "bell.badge").foregroundStyle(Focus.text).frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Requests, {0} waiting", waiting))
            }
            Menu {
                if !model.clockStarted { Button { model.startClock() } label: { Label(tr("Start the clock now"), systemImage: "stopwatch") } }
                if model.account != nil { Button { inviting = true } label: { Label(tr("Invite to train together"), systemImage: "person.2") } }
                Button { showSafety = true } label: { Label(tr("When to stop: safety info"), systemImage: "cross.case") }
                Button { model.toggleUnits() } label: { Label(model.useLbs ? tr("Show weights in kg") : tr("Show weights in lb"), systemImage: "scalemass") }
                Button { openAccount() } label: { Label(tr("Account and settings"), systemImage: "person.crop.circle") }
                Button(role: .destructive) { confirmDiscard = true } label: { Label(tr("Discard workout"), systemImage: "trash") }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Focus.text).frame(width: 44, height: 44) }
                .accessibilityLabel(tr("More"))
            Button(action: finish) { Text(tr("Finish")).font(Typo.jakarta(15, .bold)).foregroundStyle(restOn ? Focus.text : Focus.accent).padding(.horizontal, 8).frame(minHeight: 44) }
        }
        .padding(.horizontal, 10).padding(.vertical, 4).frame(minHeight: 60)
    }

    // MARK: the other exercises: one calm row each

    private func row(_ b: Block, _ label: String?) -> some View {
        let done = b.sets.filter(\.completed).count, all = done == b.sets.count
        let name = model.exercise(b.sets[0].exerciseId)?.name ?? tr("Exercise")
        let state = all ? tr("Done") : done > 0 ? tr("{0} of {1} sets", done, b.sets.count) : b.sets.count == 1 ? tr("1 set") : tr("{0} sets", b.sets.count)
        return Button { open(b.order) } label: {
            HStack(spacing: 12) {
                ExerciseThumb(name: name, size: 44)
                Text(name).font(Typo.jakarta(15, .semibold)).foregroundStyle(Focus.text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Text([label, state].compactMap { $0 }.joined(separator: " · ")).font(Typo.jakarta(14, .semibold)).foregroundStyle(restOn ? Focus.text : all ? Focus.accent : Focus.muted)
            }
            .padding(.horizontal, 10).padding(.vertical, 6).frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: the one you're on

    private func card(_ b: Block, _ n: Now, _ label: String?) -> some View {
        let id = b.sets[0].exerciseId, last = model.lastSet(of: id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { howTo = HowToName(name: n.name) } label: { TurnsOver(name: n.name) { ExerciseThumb(name: $0, size: 48) }.fluidSource(n.name, fluid) }.buttonStyle(.plain).accessibilityLabel(tr("How to do {0}", n.name))
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.name).font(Typo.jakarta(19, .bold)).foregroundStyle(Focus.text).fixedSize(horizontal: false, vertical: true)
                    overline(n, label)
                }
                Spacer(minLength: 0)
                Button { optionsFor = PlateWeight(kg: Double(b.order)) } label: { Image(systemName: "ellipsis").foregroundStyle(Wk.soft).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(tr("More for {0}", n.name))
            }
            if n.done == 0, n.current != nil { before(b, n) }
            SetBoxes(block: n.block, kind: n.kind, currentId: n.current?.id, draft: { draft($0, n.kind) }) { s in
                keepOdd = nil
                if s.completed { fixingId = fixingId == s.id ? nil : s.id; pickedId = nil } else { pickedId = s.id; fixingId = nil }
            }
            .padding(.top, n.done == 0 && n.current != nil ? 10 : 12)
            // While you rest, the question gets the whole card. The weight and reps come back once it's answered.
            if let q = asked, n.fixing == nil, landingOn == nil, restOn || n.current == nil {
                BigAsk(about: n.block.contains { $0.id == q.id } ? nil : model.exercise(q.exerciseId)?.name) { r in
                    if let r { model.rateSet(q.id, r) }
                    withAnimation(still ? nil : .snappy(duration: 0.28)) { model.askFor = nil }
                }
                .id(q.id).transition(.opacity).padding(.bottom, 8)
                if n.current != nil { SkipRestKey(action: skipRest).spot("key") }
            } else {
            middle(n, last)
            if let t = tip(b, n) { Text(t).font(Typo.small).foregroundStyle(Wk.soft).padding(.horizontal, 4).padding(.bottom, 10).fixedSize(horizontal: false, vertical: true) }
            if let c = n.current { numbers(b, n, c, last) }
            }
            if n.current == nil { MainKey(nextTitle(b)) { goNext(b) }.spot("key") }
        }
        .padding(10)
        .background(Wk.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Wk.cardLine))
    }

    private func skipRest() { withAnimation(still ? nil : .easeOut(duration: 0.3)) { model.skipRest(); resting = false } }

    /// "SET 2 OF 3".
    private func overline(_ n: Now, _ label: String?) -> some View {
        let state: String? = n.fixing != nil ? tr("EDITING") : n.current == nil ? tr("ALL SETS DONE")
            : n.current?.drop == true ? tr("DROP SET") : tr("SET {0} OF {1}", n.at + 1, n.block.count)
        let parts = [label, state, n.kind.perHand ? tr("PER DUMBBELL") : nil].compactMap { $0 }.joined(separator: " · ")
        return Text(parts)
        .font(Typo.jakarta(13, .bold)).monospacedDigit().kerning(0.5).foregroundStyle(Focus.accent)
    }

    /// Before the first set only: what's worth knowing, one line each.
    private func before(_ b: Block, _ n: Now) -> some View {
        let warmups = n.ex.map { Warmups.forExercise($0, n.target) } ?? []
        let times = HowToCard.counts(model.completedSets, excludingWorkout: workout.id)[b.sets[0].exerciseId] ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            if let ex = n.ex, needsSpotter(ex) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 13, weight: .semibold))
                    Text(LegalText.spotter).font(Typo.small)
                }
                .foregroundStyle(Focus.warn).padding(.horizontal, 4)
            }
            if howToCards && HowToCard.show(experience: model.profile?.experience, timesDone: times) { quiet(tr("New to this one? See how to do it")) { howTo = HowToName(name: n.name) } }
            if !warmups.isEmpty {
                quiet(tr("Warm-up") + " · " + tr("{0} sets, not counted", warmups.count), open: showWarmups) { withAnimation(.easeOut(duration: 0.2)) { showWarmups.toggle() } }
                if showWarmups { WarmupStrip(warmups: warmups).id(b.sets[0].id) }
            }
        }
        .padding(.top, 10)
    }

    private func quiet(_ text: String, open: Bool? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(text).font(Typo.jakarta(14, .semibold)).foregroundStyle(Focus.text).multilineTextAlignment(.leading)
                Spacer()
                if let open { Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Focus.muted) }
            }
            .padding(.horizontal, 12).frame(minHeight: 44).background(Focus.control, in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The set you just logged, until you answer "How many more?" or log the next one.
    private var asked: WorkoutSet? { model.askFor.flatMap { id in sets.first { $0.id == id && $0.completed } } }

    /// "How many more?" with 0 to 3+.
    private func howMany(_ s: WorkoutSet, _ question: String) -> some View {
        HStack(spacing: 0) {
            Text(question).font(Typo.jakarta(14, .semibold)).foregroundStyle(Focus.text).lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            ForEach(0..<4, id: \.self) { r in
                Button { model.rateSet(s.id, r); model.askFor = nil } label: {
                    Text(r == 3 ? "3+" : "\(r)").font(Typo.number(18)).foregroundStyle(Focus.text).frame(width: 38, height: 38).background(Wk.pill, in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(tr("{0} more", r == 3 ? "3+" : "\(r)"))
            }
        }
        .padding(.leading, 4).frame(minHeight: 46)
    }

    /// One line: where you are, or "How many more?" about the set you just did. After the last set of an exercise you may
    /// already be on the next one: the question comes along, with the name of the exercise it is about.
    @ViewBuilder private func middle(_ n: Now, _ last: (Double, Int)?) -> some View {
        let q = n.fixing == nil && landingOn == nil ? asked : nil, here = q.map { x in n.block.contains { $0.id == x.id } } ?? false
        if let q, !here { howMany(q, tr("{0}: how many more?", model.exercise(q.exerciseId)?.name ?? tr("Last set"))) }
        if let q, here { howMany(q, tr("How many more?")) } else {
            HStack(spacing: 0) {
                Text(n.fixing != nil ? tr("Fix set {0}", n.at + 1) : n.current == nil ? tr("Nice work") : n.current?.drop == true ? tr("Now: drop set") : tr("Now: set {0}", n.at + 1))
                    .font(Typo.jakarta(16, .bold)).foregroundStyle(Focus.text)
                Spacer(minLength: 8)
                Text(last.map { tr("Last time {0}", n.kind.text($0.0, $0.1)) } ?? tr("First time")).font(Typo.jakarta(14)).foregroundStyle(Wk.soft).padding(.trailing, 4)
            }
            .padding(.leading, 4).frame(minHeight: 46)
        }
    }

    private func tip(_ b: Block, _ n: Now) -> String? {
        guard n.fixing == nil, let c = n.current else { return nil }
        if restOn, let a = model.adjustNote, a.order == b.order { return a.text }
        if n.done == 0, (c.targetWeightKg ?? 0) > 0, model.isFindingWeight(b.sets[0].exerciseId) { return tr("Set light on purpose. This set finds your weight.") }
        if let g = b.sets[0].supersetGroup, let p = sets.first(where: { $0.supersetGroup == g && $0.order != b.order }).flatMap({ model.exercise($0.exerciseId)?.name }) { return tr("Back to back with {0}. Rest after both.", p) }
        return nil
    }

    @ViewBuilder private func numbers(_ b: Block, _ n: Now, _ c: WorkoutSet, _ last: (Double, Int)?) -> some View {
        let v = draft(c, n.kind)
        let check: TypoCheck.Result = n.kind.timed ? .ok
            : TypoCheck.check(weightKg: n.kind.repsOnly ? 0 : v.kg, reps: v.reps, lastKg: last?.0, bestKg: model.bestKg(of: c.exerciseId), lbs: Units.lbs)
        let found = typo(check, v)
        VStack(spacing: 10) {
            SetNumbers(kind: n.kind, v: v) { drafts[key(c)] = $0 }
            // Typo check: an extra zero, a missing digit or kg/lb mixed up. Hard limits can't be saved.
            if let found {
                VStack(alignment: .leading, spacing: 8) {
                    Text(found.reason ?? (Units.w(v.kg) + "? " + (last.map { tr("Last time: {0} × {1}.", Units.w($0.0), $0.1) } ?? ""))).font(Typo.bodyBold).foregroundStyle(Focus.warn)
                    HStack(spacing: 8) {
                        if let fix = found.fix {
                            let rounded = (fix / n.kind.step).rounded() * n.kind.step
                            Button(tr("Use {0}", Units.w(rounded))) { drafts[key(c)] = SetDraft(kg: rounded, reps: v.reps); keepOdd = nil }.buttonStyle(.borderedProminent)
                        }
                        if found.reason == nil { Button(tr("Keep {0}", Units.w(v.kg))) { keepOdd = v.kg }.buttonStyle(.bordered) }
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(light: 0xFEF3C7, dark: 0x3A2912), in: RoundedRectangle(cornerRadius: 12))
            }
            if let f = n.fixing {
                HStack(spacing: 8) {
                    Button { drafts[key(f)] = nil; model.undoSet(f); model.skipRest(); fixingId = nil; model.askFor = nil } label: {
                        Text(tr("Not done")).font(Typo.jakarta(16, .semibold)).foregroundStyle(Focus.text).frame(maxWidth: .infinity, minHeight: 54).overlay(RoundedRectangle(cornerRadius: 17).stroke(Wk.box)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    MainKey(tr("Save"), enabled: found == nil) {
                        var t = f; t.weightKg = v.kg; t.reps = v.reps
                        model.updateSet(t); drafts[key(f)] = nil; fixingId = nil
                    }
                }
            } else {
                Group {
                    if flight != nil { Color.clear.frame(height: 54) }
                    else if restOn { SkipRestKey(action: skipRest) }
                    else if go { GoKey { withAnimation(.easeOut(duration: 0.2)) { go = false } } }
                    else { MainKey(c.drop == true ? tr("Drop set done") : tr("Set {0} done", n.at + 1), enabled: found == nil) { log(b, n, c, v) } }
                }
                .spot("key")
            }
        }
    }

    private func typo(_ r: TypoCheck.Result, _ v: SetDraft) -> (reason: String?, fix: Double?)? {
        switch r {
        case .ok: return nil
        case .suspicious(let s): return keepOdd == v.kg ? nil : (nil, s)
        case .blocked(let why, let s): return (why, s)
        }
    }

    private func log(_ b: Block, _ n: Now, _ c: WorkoutSet, _ v: SetDraft) {
        let after = nextSet(after: c)
        var t = c
        t.weightKg = v.kg; t.reps = v.reps; t.rir = nil; t.completed = true
        model.logSet(t)
        drafts[key(c)] = nil; keepOdd = nil; pickedId = nil; openOrder = b.order
        model.askFor = n.kind.timed ? nil : c.id
        logged += 1; go = false; floodAt = Date()
        if let end = model.restEndsAt, end > Date() { resting = true }
        if !still { flightAt = Date(); flight = .plate(c.id) }
        // Back to back: go straight to the partner. Otherwise you stay here until you tap Next.
        if let after, after.order != b.order, let g = c.supersetGroup, after.supersetGroup == g { if still { open(after.order) } else { afterPlate = after.order } }
    }

    private func nextBlock(_ b: Block) -> Block? {
        let left = blocks.filter { $0.sets.contains { !$0.completed } }
        return left.first { $0.order > b.order } ?? left.first
    }
    private func nextTitle(_ b: Block) -> String { nextBlock(b).map { tr("Next: {0}", model.exercise($0.sets[0].exerciseId)?.name ?? tr("Next exercise")) } ?? tr("Finish workout") }
    private func goNext(_ b: Block) { if let n = nextBlock(b) { open(n.order) } else { confirmFinish = true } }

    /// Everything you can do with this exercise, behind one ⋯ button.
    private func options(_ b: Block) -> [SheetOption] {
        let n = now(b), first = b.sets[0], o = b.order
        var list = [SheetOption("book", tr("How to do it"), go: { howTo = HowToName(name: n.name) })]
        if let note = workout.notes[first.exerciseId] { list.append(SheetOption("text.bubble", tr("Why this weight?"), go: { why = HowToName(name: note) })) }
        list.append(SheetOption("arrow.left.arrow.right", tr("Swap exercise"), tr("Best matches for the same muscles"), go: { swapRef = b.sets.first { !$0.completed } ?? first }))
        list.append(SheetOption("plus", tr("Add a set"), go: { model.addSet(order: o) }))
        if let c = n.current {
            if b.sets.count > 1 { list.append(SheetOption("minus", tr("Delete set {0}", n.at + 1), go: { fixingId = nil; bar = UndoBar(message: tr("Set deleted"), undo: model.deleteActiveSet(c)) })) }
            if c.completed || n.kind.startWeight(c) > 0 { list.append(SheetOption("arrow.turn.down.right", tr("Move set {0} to another exercise", n.at + 1), go: { moving = c })) }
        }
        if !n.kind.timed, b.sets.contains(where: { !$0.completed && (($0.targetWeightKg ?? 0) > 0 || $0.weightKg > 0) }) {
            list.append(SheetOption("heart", tr("Too heavy today"), tr("Lighter for the rest of today"), go: { bar = tooHeavyBar(model, order: o, name: n.name) }))
        }
        if first.supersetGroup != nil { list.append(SheetOption("link", tr("Leave superset"), go: { model.leaveSuperset(order: o) })) }
        else if blocks.contains(where: { $0.order > o }) { list.append(SheetOption("link", tr("Superset with next"), tr("Back to back, rest after both"), go: { model.supersetWithNext(order: o) })) }
        if let c = n.current, model.dropAllowed(first.exerciseId), (n.target ?? 0) > 0 { list.append(SheetOption("arrow.down", tr("Add drop set"), tr("Lighter, no rest before it"), go: { model.addDrop(after: c) })) }
        let kg = n.current.map { draft($0, n.kind).kg } ?? n.target ?? 0
        if n.ex?.equipType == .barbell, kg > 0 { list.append(SheetOption("circle.circle", tr("Plate calculator"), go: { platesFor = PlateWeight(kg: kg) })) }
        list.append(SheetOption("trash", tr("Remove exercise"), go: { model.removeExercise(order: o) }))
        return list
    }

    private func undoBar(_ b: UndoBar) -> some View {
        HStack(spacing: 8) {
            Text(b.message).font(Typo.label).foregroundStyle(Focus.text).lineLimit(2)
            Spacer()
            Button(b.showUndo ? tr("Undo") : tr("OK")) { if b.showUndo { b.undo() }; bar = nil }.font(Typo.label).foregroundStyle(Focus.accent).frame(minHeight: 44)
        }
        .padding(.horizontal, 16).background(Focus.control)
        .task(id: b.id) {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if bar?.id == b.id { bar = nil }
        }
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

/// The one big button of the workout screen.
struct MainKey: View {
    let title: String
    var enabled = true
    let action: () -> Void
    init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) { self.title = title; self.enabled = enabled; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.jakarta(17, .bold)).multilineTextAlignment(.center).foregroundStyle(Focus.onFill).padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 54).background(Focus.fill.opacity(enabled ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(SquishStyle()).disabled(!enabled)
    }
}


/// Barbell presses and squats: the lifts where getting stuck under the bar is the main risk.
func needsSpotter(_ ex: ExerciseInfo) -> Bool {
    ex.equipType == .barbell && ex.isCompound && [Pattern.horizontalPush, .squat, .triceps, .verticalPush].contains(ex.pattern)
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
