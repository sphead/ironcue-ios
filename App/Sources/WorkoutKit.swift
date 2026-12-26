import SwiftUI
import RepWiseCore

// The pieces of the workout screen (approved Dec 24): set boxes, and two number steppers
// (the rest is in RestOrange.swift). Also used to fix past workouts. Same as Android ui/WorkoutKit.kt.

/// The workout screen's own shades, light and dark.
enum Wk {
    static let top = Color(light: 0xF6D9DE, dark: 0x3F1721)
    static let mid = Color(light: 0xF9EDEF, dark: 0x1C1217)
    static let card = Color(light: 0xFFFFFF, dark: 0x241519)
    static let cardLine = Color(light: 0xD9A0AB, dark: 0x8E2A3E)
    static let nowBox = Color(light: 0xFBE3E7, dark: 0x4A1D2A)
    static let box = Color(light: 0xD2D5DB, dark: 0x3A3C45)
    static let well = Color(light: 0xF1F0F3, dark: 0x111216)
    static let soft = Color(light: 0x5B616B, dark: 0xB4B8BF)
    static let pill = Color(light: 0xECEBEF, dark: 0x33343D)
}

/// How an exercise is logged.
struct SetKind: Equatable {
    var timed = false, repsOnly = false, bodyweight = false, perHand = false, step = 2.5

    init(_ ex: ExerciseInfo?) {
        guard let ex else { return }
        timed = ex.timed; repsOnly = ex.repsOnly; bodyweight = ex.equipType == .bodyweight
        perHand = ExerciseCatalog.perHand(ex.name, ex.equipType); step = ProgressionEngine.stepOf(ex)
    }

    func startWeight(_ s: WorkoutSet) -> Double { timed || repsOnly ? 0 : s.completed || s.weightKg > 0 ? s.weightKg : s.targetWeightKg ?? 0 }
    func startReps(_ s: WorkoutSet) -> Int { s.completed || s.reps > 0 ? s.reps : s.targetReps ?? (timed ? 30 : 8) }

    /// "125 × 6", "BW × 10", "45 s", "12".
    func text(_ kg: Double, _ reps: Int) -> String {
        if timed { return tr("{0} s", reps) }
        if repsOnly { return "\(reps)" }
        if kg <= 0 { return bodyweight ? "BW × \(reps)" : "– × \(reps)" }
        return "\(Units.num(kg)) × \(reps)"
    }
    func spoken(_ kg: Double, _ reps: Int) -> String {
        if timed { return tr("{0} s", reps) }
        return repsOnly || kg <= 0 ? tr("{0} reps", reps) : Units.w(kg) + ", " + tr("{0} reps", reps)
    }
}

/// What a set shows before it's logged: your changes, or the coach's numbers.
struct SetDraft: Equatable { var kg: Double, reps: Int }

/// Every set of the exercise at a glance: done, the one you're on, and what's left. Tap one to work on it.
struct SetBoxes: View {
    let block: [WorkoutSet], kind: SetKind, currentId: Int64?
    let draft: (WorkoutSet) -> SetDraft
    let onPick: (WorkoutSet) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let cols = type >= .xxxLarge ? 2 : block.count <= 4 ? max(1, block.count) : block.count <= 6 ? 3 : 4
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: cols), spacing: 6) {
            ForEach(Array(block.enumerated()), id: \.element.id) { i, s in
                let now = s.id == currentId, v = draft(s), ink = now || s.completed ? Focus.text : Wk.soft
                // Drops belong to the set before them and don't count as a set of their own.
                let name = s.drop == true ? tr("Drop") : tr("Set {0}", block.prefix(i + 1).filter { $0.drop != true }.count)
                Button { onPick(s) } label: {
                    VStack(spacing: 2) {
                        HStack(spacing: 4) {
                            Text(name).font(Typo.jakarta(13, .semibold, relativeTo: .footnote)).lineLimit(1)
                            if s.completed { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Focus.accent) }
                        }
                        Text(kind.text(v.kg, v.reps)).font(Typo.number(cols >= 4 ? 19 : 22)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(ink).padding(.horizontal, 3).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(now ? Wk.nowBox : .clear, in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(now ? Focus.fill : Wk.box))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name + ", " + kind.spoken(v.kg, v.reps) + (s.completed ? ", " + tr("Done") : ""))
                .accessibilityAddTraits(now ? .isSelected : [])
                .spot("set-\(s.id)")
            }
        }
    }
}

/// Weight and reps side by side (one above the other with large text). Tap a number to type it.
struct SetNumbers: View {
    let kind: SetKind, v: SetDraft
    let onChange: (SetDraft) -> Void
    @State private var typing: HowToName?
    @Environment(\.dynamicTypeSize) private var type

    private func set(kg: Double? = nil, reps: Int? = nil) {
        onChange(SetDraft(kg: max(0, kg ?? v.kg), reps: min(kind.timed ? 3600 : 999, max(0, reps ?? v.reps))))
    }

    var body: some View {
        let layout = type >= .xxxLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            if !kind.timed && !kind.repsOnly {
                let none = kind.bodyweight && v.kg <= 0
                NumberWell(value: none ? "BW" : Units.num(v.kg), unit: none ? "" : Units.label, less: tr("Less weight"), more: tr("More weight"),
                           onLess: { set(kg: v.kg - kind.step) }, onMore: { set(kg: v.kg + kind.step) }, onType: { typing = HowToName(name: "kg") })
            }
            NumberWell(value: "\(v.reps)", unit: kind.timed ? tr("s") : I18n.shortReps, less: kind.timed ? tr("5 seconds less") : tr("Fewer reps"), more: kind.timed ? tr("5 seconds more") : tr("More reps"),
                       onLess: { set(reps: v.reps - (kind.timed ? 5 : 1)) }, onMore: { set(reps: v.reps + (kind.timed ? 5 : 1)) }, onType: { typing = HowToName(name: "reps") })
        }
        .sheet(item: $typing) { f in
            NumberEntry(title: f.name == "kg" ? tr("Weight ({0})", Units.label) : (kind.timed ? tr("Seconds") : tr("Reps")),
                        initial: f.name == "kg" ? Units.num(v.kg) : "\(v.reps)", decimal: f.name == "kg") { text in
                if let n = Double(text.replacingOccurrences(of: ",", with: ".")), n.isFinite, n >= 0, n < 100_000 {
                    if f.name == "kg" { set(kg: Units.fromDisplay(n)) } else { set(reps: Int(n)) }
                }
                typing = nil
            }
            .presentationDetents([.height(240)])
        }
    }
}

private struct NumberWell: View {
    let value: String, unit: String, less: String, more: String
    let onLess: () -> Void, onMore: () -> Void, onType: () -> Void

    private func key(_ t: String, _ label: String, _ on: @escaping () -> Void) -> some View {
        Button(action: on) { Text(t).font(.system(size: 26, weight: .semibold)).foregroundStyle(Focus.accent).frame(width: 44).frame(minHeight: 58).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    var body: some View {
        HStack(spacing: 0) {
            key("−", less, onLess)
            Button(action: onType) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(Typo.number(32)).monospacedDigit().foregroundStyle(Focus.text).rolling(Double(value) ?? 0)
                    if !unit.isEmpty { Text(unit).font(Typo.number(16)).foregroundStyle(Wk.soft) }
                }
                .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, minHeight: 58).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("\(value) \(unit)").accessibilityHint(tr("Edit"))
            key("+", more, onMore)
        }
        .background(Wk.well, in: RoundedRectangle(cornerRadius: 16))
    }
}

