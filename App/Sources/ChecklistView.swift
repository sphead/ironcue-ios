import SwiftUI
import RepWiseCore

/// A short message with an Undo button at the bottom of the workout screen.
struct UndoBar: Identifiable {
    let message: String
    let undo: () -> Void
    var showUndo = true
    /// A set was just logged: shows a green check and goes away a bit sooner.
    var logged = false
    let id = UUID()
}

/// "20 × 12", "12 reps", "45 s" or "BW × 10" for a logged set.
func setText(_ s: WorkoutSet, _ ex: ExerciseInfo?) -> String {
    if ex?.timed == true { return tr("{0} s", s.reps) }
    if ex?.repsOnly == true || (s.weightKg <= 0 && ex?.equipType != .bodyweight) { return tr("{0} reps", s.reps) }
    if s.weightKg <= 0 { return "BW × \(s.reps)" }
    return "\(Units.num(s.weightKg)) × \(s.reps)"
}

/// "Too heavy today": lowers the rest of today's sets for this exercise; the coach learns from it. Undo puts them back.
@MainActor func tooHeavyBar(_ model: AppModel, order: Int, name: String) -> UndoBar {
    guard let r = model.tooHeavyToday(order: order) else {
        return UndoBar(message: tr("Already at the lightest step for {0}.", name), undo: {}, showUndo: false)
    }
    return UndoBar(message: tr("{0}: {1} for the rest of today. I'll remember this.", name, Units.w(r.weightKg)),
                   undo: { model.undoTooHeavy(r) })
}

private func effortLabel(_ rir: Int?) -> String {
    guard let r = rir else { return "" }
    return r == 0 ? tr("0 left") : (r >= 3 ? tr("3+ left") : tr("{0} left", r))
}

private func repsOf(_ s: WorkoutSet) -> Int { s.completed || s.reps > 0 ? s.reps : (s.targetReps ?? 8) }

private func weightText(_ s: WorkoutSet, _ ex: ExerciseInfo?) -> String {
    if ex?.timed == true || ex?.repsOnly == true { return "" }
    let w = s.completed || s.weightKg > 0 ? s.weightKg : (s.targetWeightKg ?? 0)
    return ex?.equipType == .bodyweight && w == 0 ? "BW" : Units.num(w)
}

/// The set as it would be logged if ticked now (the coach's numbers unless you changed them).
private func asLogged(_ s: WorkoutSet, timed: Bool, repsOnly: Bool = false) -> WorkoutSet {
    var t = s
    if timed || repsOnly { t.weightKg = 0 } else if t.weightKg <= 0 { t.weightKg = t.targetWeightKg ?? 0 }
    t.reps = repsOf(s)
    t.rir = timed ? nil : (s.rir ?? s.targetRir)
    t.completed = true
    return t
}

/// The checklist: every exercise and set on one page. Tick a set when you've done it; nothing moves
/// on by itself. Tap a set to change it, swipe left to delete, press and hold for more.
struct ChecklistBody: View {
    @State private var optionsFor: Int?
    private func options(_ name: String, _ ex: ExerciseInfo?, _ sets: [WorkoutSet], _ first: WorkoutSet, _ target: Double?) -> [SheetOption] {
        var o = [SheetOption("book", tr("How to do it"), go: { onHowTo(name) }),
                 SheetOption("arrow.left.arrow.right", tr("Swap exercise"), tr("Best matches for the same muscles"), go: { onSwap(sets.first { !$0.completed } ?? first) })]
        if ex?.timed != true, sets.contains(where: { !$0.completed && (($0.targetWeightKg ?? 0) > 0 || $0.weightKg > 0) }) {
            o.append(SheetOption("heart", tr("Too heavy today"), tr("Lighter for the rest of today"), go: { onBar(tooHeavyBar(model, order: first.order, name: name)) }))
        }
        if ex?.equipType == .barbell, let t = target, t > 0 { o.append(SheetOption("circle.circle", tr("Plate calculator"), go: { onPlates(t) })) }
        o.append(SheetOption("trash", tr("Remove exercise"), go: { model.removeExercise(order: first.order) }))
        return o
    }
    @Environment(AppModel.self) private var model
    let workout: Workout
    let onSwap: (WorkoutSet) -> Void
    let onHowTo: (String) -> Void
    let onPlates: (Double) -> Void
    let onBar: (UndoBar) -> Void

    @State private var editing: WorkoutSet?
    @State private var moving: WorkoutSet?
    @State private var movingToNew: WorkoutSet?
    @State private var justLogged: Int64?
    /// The exercise you picked with "Do this next" (used while it has sets left).
    @Binding var chosenOrder: Int?
    /// A finished exercise reopened with "Edit".
    @State private var editOrder: Int?
    @State private var whyFor: Int?
    @State private var warmupsFor: Int?
    /// "Hide" on a how-to strip turns them off in both workout views.
    @AppStorage(HowToCardPref.key) private var howToCards = true

    /// The exercise you're on: your pick while it has sets left, otherwise the first with sets left.
    private var currentOrder: Int? {
        CurrentExercise.pick(open: workout.blocks.map(\.order).filter { o in setsOf(o).contains { !$0.completed } }, on: chosenOrder)
    }

    private func isCurrent(_ o: Int) -> Bool {
        guard let c = currentOrder else { return false }
        if o == c { return true }
        guard let g = setsOf(c).first?.supersetGroup else { return false }
        return setsOf(o).first?.supersetGroup == g
    }

    var body: some View {
        VStack(spacing: 12) {
            ForEach(workout.blocks.map(\.order), id: \.self) { o in
                if isCurrent(o) || editOrder == o { card(setsOf(o), current: isCurrent(o)) } else { row(setsOf(o)) }
            }
        }
        .sheet(item: $editing) { s in
            SetEditorSheet(set: s, exercise: model.exercise(s.exerciseId)) { updated in
                model.updateSet(updated)
                editing = nil
            }
        }
        .confirmationDialog(tr("Move to which exercise?"), isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let s = moving {
                ForEach(workout.blocks.map(\.order).filter { $0 != s.order }, id: \.self) { o in
                    let target = model.exercise(setsOf(o)[0].exerciseId)?.name ?? tr("Exercise")
                    Button(target) {
                        let original = s
                        model.moveSet(workoutId: workout.id, s, toOrder: o)
                        onBar(UndoBar(message: tr("Set moved to {0}", target),
                                      undo: { model.restoreExactly(workoutId: workout.id, original) }))
                    }
                }
                Button(tr("Another exercise…")) { movingToNew = s }
                Button(tr("Cancel"), role: .cancel) {}
            }
        }
        .sheet(item: $movingToNew) { s in
            ExercisePicker(exercises: model.exercises, onPick: { ex in
                model.moveSetToNewExercise(workoutId: workout.id, s, exerciseId: ex.id)
                onBar(UndoBar(message: tr("Set moved to {0}", ex.name), undo: { model.restoreExactly(workoutId: workout.id, s) }))
                movingToNew = nil
            }, equipment: model.profile?.equipment, title: tr("Move set to…"))
        }
    }

    private func setsOf(_ order: Int) -> [WorkoutSet] {
        workout.sets.filter { $0.order == order }.sorted { $0.index < $1.index }
    }

    /// One line for an exercise that isn't current: finished ("Edit") or still to do ("Do this next").
    private func row(_ sets: [WorkoutSet]) -> some View {
        let first = sets[0]
        let name = model.exercise(first.exerciseId)?.name ?? tr("Exercise")
        let allDone = sets.allSatisfy(\.completed)
        return HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                ExerciseThumb(name: name, size: 44).opacity(allDone ? 0.6 : 1)
                if allDone {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Focus.done)
                        .background(Circle().fill(Focus.card)).offset(x: 4, y: 4)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Typo.label).foregroundStyle(allDone ? Focus.muted : Focus.text)
                Text(allDone ? sets.map { $0.weightKg > 0 ? "\(Units.num($0.weightKg))×\($0.reps)" : "\($0.reps)" }.joined(separator: "  ")
                     : tr("{0} of {1} sets", sets.filter(\.completed).count, sets.count))
                    .font(Typo.small).foregroundStyle(Focus.muted).lineLimit(1)
            }
            Spacer()
            if allDone {
                Button(tr("Edit")) { editOrder = first.order }.font(Typo.label).foregroundStyle(Focus.muted)
            } else {
                Button(tr("Next")) { chosenOrder = first.order; editOrder = nil }.font(Typo.label).foregroundStyle(Focus.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(tr("Do {0} next", name))
            }
        }
        .frame(minHeight: 64)
        .padding(.horizontal, 12)
        .background(Focus.card.opacity(allDone ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder
    private func card(_ sets: [WorkoutSet], current: Bool) -> some View {
        let first = sets[0]
        let ex = model.exercise(first.exerciseId)
        let name = ex?.name ?? tr("Exercise")
        let done = sets.filter(\.completed).count
        let partner: String? = first.supersetGroup.flatMap { g in
            workout.sets.first { $0.supersetGroup == g && $0.exerciseId != first.exerciseId }.flatMap { model.exercise($0.exerciseId)?.name }
        }
        let target: Double? = first.targetWeightKg ?? (first.weightKg > 0 ? first.weightKg : nil)
        let warmups = (ex != nil && done == 0) ? Warmups.forExercise(ex!, target) : []

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 12) {
                Button { onHowTo(name) } label: { ExerciseThumb(name: name, size: 52) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("How to do {0}", name))
                VStack(alignment: .leading, spacing: 2) {
                    Text(current ? tr("NOW") : tr("EDITING")).font(Typo.caps).foregroundStyle(current ? Focus.accent : Focus.muted)
                    HStack(spacing: 6) {
                        Text(name).font(Typo.headline).foregroundStyle(Focus.text)
                        if let ex, needsSpotter(ex) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 13)).foregroundStyle(Focus.warn)
                                .accessibilityLabel(LegalText.spotter)
                        }
                    }
                    Text([tr("{0} of {1} sets", done, sets.count),
                          partner.map { tr("Superset with {0}", $0) },
                          ex?.equipType == .dumbbell ? tr("{0} per hand", Units.label) : nil].compactMap { $0 }.joined(separator: " · "))
                        .font(Typo.small).foregroundStyle(done == sets.count ? Focus.done : Focus.muted)
                }
                Spacer()
                Button { optionsFor = first.order } label: { Image(systemName: "ellipsis").foregroundStyle(Focus.muted).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel(tr("More for {0}", name))
                    .sheet(isPresented: Binding(get: { optionsFor == first.order }, set: { if !$0 { optionsFor = nil } })) {
                        OptionsSheet(title: name, options: options(name, ex, sets, first, target))
                    }
            }
            if current && done == 0 && howToCards,
               HowToCard.show(experience: model.profile?.experience,
                              timesDone: HowToCard.counts(model.completedSets, excludingWorkout: workout.id)[first.exerciseId] ?? 0) {
                HowToStrip(name: name, onFull: { onHowTo(name) }, onHide: { howToCards = false }).padding(.trailing, 8).padding(.top, 6)
            }
            // One line: warm-ups (tap to see them) and why this weight.
            if !warmups.isEmpty || workout.notes[first.exerciseId] != nil {
                HStack {
                    if !warmups.isEmpty {
                        Button { warmupsFor = warmupsFor == first.order ? nil : first.order } label: {
                            (Text(tr("Warm-up")).bold() + Text(" · " + tr("{0} sets", warmups.count))).font(Typo.small).foregroundStyle(Focus.text)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if workout.notes[first.exerciseId] != nil {
                        Button(whyFor == first.order ? tr("Hide why") : tr("Why this weight?")) {
                            whyFor = whyFor == first.order ? nil : first.order
                        }
                        .font(Typo.small.weight(.semibold)).foregroundStyle(Focus.accent)
                    }
                }
                .padding(.horizontal, 10).frame(minHeight: 40)
                .background(Focus.control, in: RoundedRectangle(cornerRadius: 10))
                .padding(.trailing, 8).padding(.top, 6)
                if warmupsFor == first.order {
                    WarmupStrip(warmups: warmups)
                }
                if whyFor == first.order, let note = workout.notes[first.exerciseId] {
                    Text(plainLanguage(note)).font(Typo.small).foregroundStyle(Focus.muted)
                }
            }
            HStack {
                Text(tr("SET")).frame(width: 36, alignment: .leading)
                Text(ex?.timed == true || ex?.repsOnly == true ? "" : Units.label.uppercased()).frame(maxWidth: .infinity, alignment: .leading)
                Text(ex?.timed == true ? tr("SECONDS") : tr("REPS")).frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: 56)
            }
            .font(Typo.caps).foregroundStyle(Focus.muted).padding(.top, 4)
            ForEach(Array(sets.enumerated()), id: \.element.id) { i, s in
                SetRow(
                    number: i + 1, set: s, exercise: ex,
                    showEffort: justLogged == s.id && s.completed && ex?.timed != true,
                    onTick: {
                        if s.completed {
                            model.undoSet(s)
                            if justLogged == s.id { justLogged = nil }
                        } else {
                            let done = asLogged(s, timed: ex?.timed == true, repsOnly: ex?.repsOnly == true)
                            model.logSet(done)
                            chosenOrder = s.order
                            justLogged = s.id
                            var b = UndoBar(message: tr("{0} · set {1} of {2} logged · {3}", name, i + 1, sets.count, setText(done, ex)),
                                            undo: { model.undoSet(s); justLogged = nil })
                            b.logged = true
                            onBar(b)
                        }
                    },
                    onEdit: { editing = s },
                    onMove: { moving = s },
                    onEffort: { r in
                        var t = s; t.rir = r; t.completed = true
                        model.updateSet(t)
                    },
                    onDelete: {
                        let undo = model.deleteActiveSet(s)
                        onBar(UndoBar(message: tr("Set deleted"), undo: undo))
                    }
                )
            }
            HStack {
                Button(tr("+ Add set")) { model.addSet(order: first.order) }
                    .font(Typo.label).foregroundStyle(Focus.accent).frame(minHeight: 44)
                if !current {
                    Spacer()
                    Button(tr("Done editing")) { editOrder = nil }.font(Typo.label).foregroundStyle(Focus.muted).padding(.trailing, 8)
                }
            }
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 10)
        .background(Focus.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(current ? Focus.fill : Focus.border, lineWidth: 1))
    }
}

private struct SetRow: View {
    let number: Int
    let set: WorkoutSet
    let exercise: ExerciseInfo?
    let showEffort: Bool
    let onTick: () -> Void
    let onEdit: () -> Void
    let onMove: () -> Void
    let onEffort: (Int) -> Void
    let onDelete: () -> Void

    @State private var dragX: CGFloat = 0

    var body: some View {
        ZStack(alignment: .trailing) {
            // Revealed behind the row while swiping left.
            RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x7F1D1D))
                .overlay(alignment: .trailing) { Image(systemName: "trash").foregroundStyle(.white).padding(.trailing, 16) }
                .opacity(dragX < 0 ? 1 : 0)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    Button(action: onEdit) {
                        HStack(spacing: 0) {
                            Text("\(number)").font(Typo.label).foregroundStyle(Focus.muted).frame(width: 36, alignment: .leading).padding(.leading, 4)
                            Text(weightText(set, exercise)).font(Typo.number(22)).foregroundStyle(Focus.text.opacity(set.completed ? 1 : 0.8))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text((exercise?.timed == true ? tr("{0} s", repsOf(set)) : "\(repsOf(set))") + (set.completed && set.rir != nil ? "  ·  \(effortLabel(set.rir))" : ""))
                                .font(Typo.number(22)).foregroundStyle(Focus.text.opacity(set.completed ? 1 : 0.8))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(tr("Edit"))
                    Button(action: onTick) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12).fill(set.completed ? Focus.done : Focus.control)
                            if !set.completed { RoundedRectangle(cornerRadius: 12).stroke(Focus.border) }
                            if set.completed { Image(systemName: "checkmark").font(.headline.weight(.bold)).foregroundStyle(Focus.onAccent) }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 6)
                    .accessibilityLabel(tr("Set {0}", number))
                    .accessibilityValue(set.completed ? tr("Logged") : tr("Not logged"))
                }
                if showEffort {
                    Text(tr("How many more reps could you have done?")).font(Typo.small).foregroundStyle(Focus.muted)
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { r in
                            let selected = set.rir == r
                            Button { onEffort(r) } label: {
                                Text(r == 3 ? "3+" : "\(r)").font(Typo.label)
                                    .foregroundStyle(selected ? Focus.onAccent : Focus.text)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(selected ? Focus.accent : Focus.control, in: RoundedRectangle(cornerRadius: 10))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8).padding(.bottom, 8)
                }
            }
            .background(set.completed ? Color(light: 0xDCFCE7, dark: 0x14261A) : Focus.card, in: RoundedRectangle(cornerRadius: 10))
            .offset(x: dragX)
        }
        .contextMenu {
            Button { onEdit() } label: { Label(tr("Edit weight and reps"), systemImage: "pencil") }
            Button { onMove() } label: { Label(tr("Move to another exercise"), systemImage: "arrow.right.arrow.left") }
            Button(role: .destructive) { onDelete() } label: { Label(tr("Delete set"), systemImage: "trash") }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onChanged { v in
                    if abs(v.translation.width) > abs(v.translation.height) { dragX = min(0, v.translation.width) }
                }
                .onEnded { v in
                    if v.translation.width < -110 && abs(v.translation.width) > abs(v.translation.height) { onDelete() }
                    withAnimation(.easeOut(duration: 0.2)) { dragX = 0 }
                }
        )
        .accessibilityAction(named: tr("Delete set"), onDelete)
        .accessibilityAction(named: tr("Move to another exercise"), onMove)
    }
}

/// Edit one set: weight and reps with − / + (tap the number to type), plus effort for logged sets.
struct SetEditorSheet: View {
    let set: WorkoutSet
    let exercise: ExerciseInfo?
    let onSave: (WorkoutSet) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weight: Double
    @State private var reps: Int
    @State private var rir: Int?
    @State private var typing: String?

    init(set: WorkoutSet, exercise: ExerciseInfo?, onSave: @escaping (WorkoutSet) -> Void) {
        self.set = set; self.exercise = exercise; self.onSave = onSave
        _weight = State(initialValue: exercise?.timed == true || exercise?.repsOnly == true ? 0 : (set.completed || set.weightKg > 0 ? set.weightKg : (set.targetWeightKg ?? 0)))
        _reps = State(initialValue: repsOf(set))
        _rir = State(initialValue: exercise?.timed == true ? nil : (set.rir ?? set.targetRir))
    }

    private var timed: Bool { exercise?.timed == true }
    private var repsOnly: Bool { exercise?.repsOnly == true }

    private var step: Double { exercise.map(ProgressionEngine.stepOf) ?? 2.5 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if timed {
                    NumberStepper(label: tr("SECONDS"), value: "\(reps)",
                                  onMinus: { reps = max(0, reps - 5) }, onPlus: { reps = min(3600, reps + 5) },
                                  onTapValue: { typing = "reps" }, minusLabel: tr("5 seconds less"), plusLabel: tr("5 seconds more"))
                } else if repsOnly {
                    NumberStepper(label: tr("REPS"), value: "\(reps)",
                                  onMinus: { reps = max(0, reps - 1) }, onPlus: { reps += 1 },
                                  onTapValue: { typing = "reps" }, minusLabel: tr("Fewer reps"), plusLabel: tr("More reps"))
                } else { VStack(spacing: 10) {
                    let bw = exercise?.equipType == .bodyweight && weight == 0
                    NumberStepper(label: bw ? tr("ADDED {0}", Units.label.uppercased()) : Units.label.uppercased(),
                                  value: bw ? "BW" : Units.num(weight),
                                  onMinus: { weight = max(0, weight - step) }, onPlus: { weight += step },
                                  onTapValue: { typing = "kg" }, minusLabel: tr("Less weight"), plusLabel: tr("More weight"))
                    NumberStepper(label: tr("REPS"), value: "\(reps)",
                                  onMinus: { reps = max(0, reps - 1) }, onPlus: { reps += 1 },
                                  onTapValue: { typing = "reps" }, minusLabel: tr("Fewer reps"), plusLabel: tr("More reps"))
                } }
                if set.completed && !timed {
                    Text(tr("How many more reps could you have done?")).font(Typo.small).foregroundStyle(Focus.muted)
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { r in
                            Button { rir = r } label: {
                                Text(r == 3 ? "3+" : "\(r)").font(Typo.label)
                                    .foregroundStyle(rir == r ? Focus.onAccent : Focus.text)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(rir == r ? Focus.accent : Focus.control, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer()
            }
            .padding(20)
            .background(Focus.card.ignoresSafeArea())
            .navigationTitle(exercise?.name ?? tr("Edit set"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        var t = set
                        if timed { t.weightKg = 0; t.reps = min(max(reps, 0), 3600); t.rir = nil }
                        else { t.weightKg = repsOnly ? 0 : weight; t.reps = reps; if set.completed { t.rir = rir } }
                        onSave(t)
                    }
                }
            }
            .sheet(item: Binding(get: { typing.map { HowToName(name: $0) } }, set: { typing = $0?.name })) { f in
                NumberEntry(title: f.name == "kg" ? tr("Weight ({0})", Units.label) : (timed ? tr("Seconds") : tr("Reps")),
                            initial: f.name == "kg" ? Units.num(weight) : "\(reps)", decimal: f.name == "kg") { text in
                    if f.name == "kg" { weight = Units.fromDisplay(Double(text.replacingOccurrences(of: ",", with: ".")) ?? Units.toDisplay(weight)) }
                    else { reps = Int(text) ?? reps }
                    typing = nil
                }
                .presentationDetents([.height(260)])
            }
        }
        .environment(\.colorScheme, .dark)
        .presentationDetents([.medium])
    }
}
