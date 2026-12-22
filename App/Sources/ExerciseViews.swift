import SwiftUI
import Charts
import UIKit
import RepWiseCore

// MARK: - Pictures

/// Decoded exercise pictures (thumbnails are drawn small once and kept).
@MainActor
private enum PoseCache {
    static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String, _ pose: String, small: Bool) -> UIImage? {
        let base = exerciseClipName(I18n.english(name))
        let key = "\(base)/\(pose)/\(small)" as NSString
        if let img = cache.object(forKey: key) { return img }
        guard let full = Bundle.main.path(forResource: "\(base)_\(pose)", ofType: "webp").flatMap(UIImage.init(contentsOfFile:)) else { return nil }
        let img = small ? (full.preparingThumbnail(of: CGSize(width: 132, height: 132)) ?? full) : full
        cache.setObject(img, forKey: key)
        return img
    }
}

/// Small start-position picture; your own exercises get their first letter instead.
struct ExerciseThumb: View {
    let name: String
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Brand.page
            if let img = PoseCache.image(name, "start", small: true) {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                Text(String(name.prefix(1)).uppercased()).font(Typo.headline).foregroundStyle(Brand.muted)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

/// The how-to on the workout card, for beginners and first-timers (see HowToCard): start and end pictures, the key
/// tip, "Full steps" and "Hide". Colours follow the workout screen (light or dark).
struct HowToStrip: View {
    let name: String
    let onFull: () -> Void
    let onHide: () -> Void

    var body: some View {
        let start = PoseCache.image(name, "start", small: false)
        let end = PoseCache.image(name, "peak", small: false)
        let tip = ExerciseHowTo.forName(name).map { $0.cues.first ?? $0.setup }
        if start != nil || end != nil || tip != nil {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(tr("FIRST TIME? HERE'S HOW")).font(Typo.caps).foregroundStyle(Focus.muted)
                    Spacer()
                    Button(tr("Full steps ›"), action: onFull).font(Typo.caps).foregroundStyle(Focus.accent)
                }
                if start != nil || end != nil {
                    HStack(spacing: 8) {
                        ForEach(Array([(tr("Start"), start), (tr("End"), end)].enumerated()), id: \.offset) { _, pair in
                            if let img = pair.1 {
                                VStack(spacing: 2) {
                                    Image(uiImage: img).resizable().scaledToFit()
                                        .frame(maxHeight: 130)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .accessibilityLabel(tr("{0}: {1} position", name, pair.0))
                                    Text(pair.0).font(Typo.caps).foregroundStyle(Focus.muted)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                HStack(alignment: .top) {
                    if let tip { Text(tip).font(Typo.small).foregroundStyle(Focus.text) }
                    Spacer()
                    Button(tr("Hide"), action: onHide).font(Typo.small).foregroundStyle(Focus.muted)
                        .accessibilityLabel(tr("Hide how-to pictures"))
                }
                Text(tr("Illustration: RepDB (repdb.co)")).font(.caption2).foregroundStyle(Focus.muted)
            }
            .padding(10)
            .background(Focus.control, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

/// Start and end position side by side.
struct ExercisePoses: View {
    let name: String
    var body: some View {
        let start = PoseCache.image(name, "start", small: false)
        let end = PoseCache.image(name, "peak", small: false)
        // Holds (plank, carries) have a single picture: shown smaller and without a Start/End label.
        let single = start == nil || end == nil
        if start != nil || end != nil {
            VStack(spacing: 4) {
                HStack(spacing: 10) {
                    ForEach(Array([(tr("Start"), start), (tr("End"), end)].enumerated()), id: \.offset) { _, pair in
                        if let img = pair.1 {
                            VStack(spacing: 4) {
                                Image(uiImage: img).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .accessibilityLabel(single ? tr("Demonstration of {0}", name) : tr("{0}: {1} position", name, pair.0))
                                if !single { Text(pair.0).font(Typo.small).foregroundStyle(Brand.muted) }
                            }
                            .frame(maxWidth: single ? 220 : .infinity)
                        }
                    }
                }
                Text(tr("Illustration: RepDB (repdb.co)")).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
    }
}

// MARK: - Stepper

/// Sets or reps: label, value, and well-spaced − / + buttons.
struct StepperRow: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 0) {
            Text(label).font(Typo.body).foregroundStyle(Brand.muted)
            Spacer()
            stepButton("minus", tr("Less"), enabled: value > range.lowerBound) { value -= 1 }
            Text("\(value)").font(Typo.headline).monospacedDigit().frame(minWidth: 44)
            stepButton("plus", tr("More"), enabled: value < range.upperBound) { value += 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: if value < range.upperBound { value += 1 }
            case .decrement: if value > range.lowerBound { value -= 1 }
            @unknown default: break
            }
        }
    }

    private func stepButton(_ icon: String, _ label: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Brand.ink : Brand.muted)
                .frame(width: 40, height: 40)
                .background(Brand.page, in: Circle())
                .overlay(Circle().stroke(Brand.line))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

// MARK: - Exercise page

/// A colour per muscle group, so cards are easy to scan (same in light and dark).
func tabColor(_ t: MuscleTab) -> Color {
    switch t {
    case .chest: return Color(hex: 0x60A5FA)
    case .shoulders: return Color(hex: 0xA78BFA)
    case .back: return Color(hex: 0x38BDF8)
    case .arms: return Color(hex: 0xF472B6)
    case .legs: return Color(hex: 0x34D399)
    case .core: return Color(hex: 0xFBBF24)
    case .all: return Color(hex: 0x9CA3AF)
    }
}

/// Everything about one exercise on one scrolling page, with jump buttons: the coach's next weight and why, progress
/// (heaviest, estimated max or volume), records, every workout you did it, and how to do it. `onAdd` shows "Add to
/// workout" (from the exercise picker).
struct ExercisePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let exercise: ExerciseInfo
    var onAdd: (() -> Void)? = nil
    var added = false
    @State private var range = 1   // 0 = 1M, 1 = 3M, 2 = 1Y, 3 = All
    @State private var metric: ProgressMetric?
    @State private var next: PlannedExercise?

    private enum Jump: String, CaseIterable { case howto, next, progress, records, history
        var label: String {
            switch self { case .next: return tr("Next"); case .progress: return tr("Progress"); case .records: return tr("Records"); case .history: return tr("History"); case .howto: return tr("How to") }
        }
    }

    private var perHand: Bool { exercise.equipType == .dumbbell }

    var body: some View {
        let st = model.exerciseStats(exercise.id)
        let weighted = !st.bodyweightOnly && !exercise.repsOnly && !exercise.timed
        let m = metric ?? (weighted ? .estMax : .reps)
        let tab = MuscleTab.of(exercise.muscle)
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.headline).foregroundStyle(Brand.ink)
                            .frame(width: 44, height: 44).background(Brand.card, in: Circle())
                    }
                    .accessibilityLabel(tr("Back"))
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.top, 8)
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text((exercise.muscle.label + " · " + exercise.gear.label + (exercise.timed ? " · " + tr("Logged in seconds") : "")).uppercased())
                            .font(Typo.caps).foregroundStyle(tabColor(tab))
                        Text(exercise.name).font(Typo.jakarta(26, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // What it works, at a glance.
                    RadarChart(series: [RadarSeries(values: Radar.exercise(muscle: exercise.muscle, pattern: exercise.pattern), color: tabColor(tab))],
                               size: 84, labels: false, description: tr("Works mostly: {0}", MuscleGroup.of(exercise.muscle).label))
                }
                .padding(.leading, 18).padding(.trailing, 12).padding(.bottom, 6)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Jump.allCases.filter { $0 != .next || next != nil }, id: \.self) { j in
                            Button { withAnimation { proxy.scrollTo(j.rawValue, anchor: .top) } } label: {
                                Text(j.label).font(Typo.label).foregroundStyle(Brand.ink)
                                    .padding(.horizontal, 14).frame(minHeight: 36)
                                    .overlay(Capsule().stroke(Brand.line))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // How to comes first: it's what people open this page for.
                        howTo.id(Jump.howto.rawValue)
                        if let n = next { nextCard(n).id(Jump.next.rawValue) }
                        // Free: one line (estimated max, or reps) over 3 months. Other measures and ranges are Pro.
                        progress(st, weighted: weighted, metric: model.pro ? m : (weighted ? .estMax : .reps)).id(Jump.progress.rawValue)
                        records(st, weighted: weighted).id(Jump.records.rawValue)
                        history(st).id(Jump.history.rawValue)
                    }
                    .padding(16)
                }
                if let onAdd {
                    Divider()
                    Button(action: onAdd) {
                        Text(added ? tr("Remove from workout") : tr("Add to workout")).font(Typo.bodyBold)
                            .foregroundStyle(added ? Brand.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(added ? Brand.card : Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(16)
                }
            }
            .background(Brand.page)
        }
        .task { next = model.coachNext(exercise.id) }
    }

    // MARK: coach's next
    private func nextCard(_ n: PlannedExercise) -> some View {
        let first = n.sets.first
        let reps = Array(Set(n.sets.map(\.reps))).sorted()
        let repText = reps.count == 1 ? "\(reps[0])" : "\(reps.first ?? 0)–\(reps.last ?? 0)"
        let w = first?.weightKg
        let big: String = exercise.timed ? tr("{0} s", first?.reps ?? 0)
            : (exercise.repsOnly || w == 0) ? tr("{0} reps", repText)
            : w.map { Units.w($0) } ?? tr("Your pick")
        let sub: String = (exercise.timed || exercise.repsOnly || w == 0) ? tr("{0} sets", n.sets.count)
            : (perHand ? tr("each") + " · " : "") + "\(n.sets.count) × \(repText)"
        return VStack(alignment: .leading, spacing: 4) {
            Text(tr("COACH'S NEXT")).font(Typo.caps).foregroundStyle(Color(hex: 0xDBE6FF))
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(big).font(Typo.number(42)).foregroundStyle(.white)
                Text(sub).font(Typo.body).foregroundStyle(Color(hex: 0xDBE6FF))
            }
            Text(plainLanguage(n.reason)).font(Typo.body).foregroundStyle(Color(hex: 0xDBE6FF))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                Color.black
                LinearGradient(colors: [Brand.blue.opacity(0.65), Brand.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
        )
    }

    // MARK: progress
    private func fmt(_ v: Double, _ m: ProgressMetric) -> String {
        switch m {
        case .reps: return exercise.timed ? tr("{0} s", Int(v)) : tr("{0} reps", Int(v))
        case .volume: return Units.whole(v)
        default: return Units.w(v)
        }
    }

    @ViewBuilder
    private func progress(_ st: ExerciseStats, weighted: Bool, metric m: ProgressMetric) -> some View {
        let days: Int? = ([30, 90, 365, nil] as [Int?])[model.pro ? range : 1]
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let pts = ExerciseProgress.series(st.sessions, m).filter { p in days.map { p.timestamp >= now - Int64($0) * 86_400_000 } ?? true }
        VStack(alignment: .leading, spacing: 8) {
            caps(tr("Progress"))
            if pts.count >= 2, let first = pts.first, let last = pts.last {
                let diff = last.value - first.value
                let month = Date(timeIntervalSince1970: Double(first.timestamp) / 1000)
                    .formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).month(.abbreviated))
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(fmt(last.value, m)).font(Typo.number(30)).foregroundStyle(Brand.ink)
                    Text((diff >= 0 ? "+" : "−") + fmt(abs(diff), m) + " " + tr("since {0}", month))
                        .font(Typo.label).foregroundStyle(diff >= 0 ? Brand.up : Brand.muted)
                }
                Chart {
                    ForEach(pts, id: \.timestamp) { p in
                        AreaMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(p.timestamp) / 1000)), y: .value("v", p.value))
                            .foregroundStyle(LinearGradient(colors: [Brand.blue.opacity(0.35), Brand.blue.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(p.timestamp) / 1000)), y: .value("v", p.value), series: .value("s", "main"))
                            .foregroundStyle(Brand.link).lineStyle(StrokeStyle(lineWidth: 2.5)).interpolationMethod(.monotone)
                    }
                    if let l = pts.last {
                        PointMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(l.timestamp) / 1000)), y: .value("v", l.value))
                            .foregroundStyle(Brand.link).symbolSize(70)
                    }
                    // Where you're heading: dashed, 8 weeks on at today's pace (Pro).
                    if let ah = ahead(pts, m) {
                        ForEach([ah.0, ah.1], id: \.timestamp) { p in
                            LineMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(p.timestamp) / 1000)), y: .value("v", p.value), series: .value("s", "ahead"))
                                .foregroundStyle(Brand.link).lineStyle(StrokeStyle(lineWidth: 2.5, dash: [5, 5]))
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis(.hidden)
                .frame(height: 130)
                .accessibilityLabel(tr("Progress chart, from {0} to {1}", fmt(first.value, m), fmt(last.value, m)))
                if m == .estMax {
                    if let b = ahead(pts, m)?.1 {
                        Text(tr("Dashed: where you're heading if you keep this up · about {0} by {1}", Units.w(b.value),
                                Date(timeIntervalSince1970: Double(b.timestamp) / 1000).formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).month(.wide))))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    } else if !model.pro, StatsCalculator.forecast(st.maxSeries) != nil {
                        Text(tr("Pro shows where you're heading at this pace.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
            } else {
                Text(st.totalSets == 0 ? tr("You haven't done this exercise yet. Your progress shows here after a couple of workouts.")
                     : tr("Not enough workouts in this period."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
            }
            if !model.pro && st.totalSets > 0 {
                Label(weighted ? tr("Heaviest, volume and longer time ranges are part of Pro.") : tr("Longer time ranges are part of Pro."), systemImage: "lock.fill")
                    .font(Typo.small).foregroundStyle(Brand.muted)
            } else if model.pro {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if weighted {
                        ForEach([ProgressMetric.heaviest, .estMax, .volume], id: \.self) { x in
                            PickerChip(label: x == .heaviest ? tr("Heaviest") : x == .estMax ? tr("Estimated max") : tr("Volume"), on: m == x) { metric = x }
                        }
                    }
                    ForEach(0..<4, id: \.self) { i in
                        PickerChip(label: [tr("1M"), tr("3M"), tr("1Y"), tr("All")][i], on: range == i) { range = i }
                    }
                }
            }
            }
        }
    }

    /// The dashed "where you're heading" segment: last point → 8 weeks on, at the trend's pace. Pro, estimated max,
    /// and only when the trend is going up. A suggestion, never a promise.
    private func ahead(_ pts: [E1rmPoint], _ m: ProgressMetric) -> (E1rmPoint, E1rmPoint)? {
        guard m == .estMax, model.pro, let last = pts.last,
              let f = StatsCalculator.forecast(model.exerciseStats(exercise.id).maxSeries), !f.flat, f.kgPerWeek > 0 else { return nil }
        let weeks: Int64 = 8
        return (last, E1rmPoint(last.timestamp + weeks * 7 * 86_400_000, last.value + f.kgPerWeek * Double(weeks)))
    }

    /// "Your best for each number of reps": up to 4 tiles, preferring 1, 5, 8 and 12 reps.
    @ViewBuilder
    private func repBests(_ st: ExerciseStats) -> some View {
        let recs = st.repRecords.filter { $0.weightKg > 0 }
        let preferred = [1, 5, 8, 12].compactMap { r in recs.first { $0.reps == r } }
        let shown = Array((preferred.count >= 3 ? preferred : recs).prefix(4))
        if !shown.isEmpty && !model.pro {
            // Rep maxes are part of Pro: show that they exist, not the numbers.
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(Brand.muted)
                Text(tr("Your best for each number of reps")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Spacer()
                Text(tr("Pro")).font(Typo.caps).foregroundStyle(Brand.link)
            }
            .padding(12)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(tr("Your best for each number of reps") + ", " + tr("Part of Pro"))
        } else if !shown.isEmpty {
            Text(tr("Your best for each number of reps")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            HStack(spacing: 8) {
                ForEach(shown, id: \.reps) { r in
                    VStack(spacing: 2) {
                        Text(Units.num(r.weightKg)).font(Typo.number(22)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
                        Text(r.reps == 1 ? tr("1 rep") : tr("{0} reps", r.reps)).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: records
    @ViewBuilder
    private func records(_ st: ExerciseStats, weighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if weighted { repBests(st) }
            caps(perHand && weighted ? tr("Records · per dumbbell") : tr("Records"))
            if st.totalSets == 0 {
                Text(tr("Your records show here once you've done it.")).font(Typo.body).foregroundStyle(Brand.muted)
            } else if weighted {
                HStack(spacing: 8) {
                    stat(tr("Heaviest"), st.heaviest.map { Units.w($0.weightKg) } ?? "–", st.heaviest.map { "× \($0.reps) · \(day($0.startedAt))" } ?? "")
                    stat(tr("Est. max"), Units.w(st.bestMaxKg), "")
                    stat(tr("Most reps"), st.mostReps.map { "\($0.reps)" } ?? "–", st.mostReps.flatMap { $0.weightKg > 0 ? tr("at {0}", Units.w($0.weightKg)) : nil } ?? "")
                }
            } else {
                HStack(spacing: 8) {
                    stat(exercise.timed ? tr("Longest") : tr("Most reps"), st.mostReps.map { exercise.timed ? tr("{0} s", $0.reps) : "\($0.reps)" } ?? "–", st.mostReps.map { day($0.startedAt) } ?? "")
                    stat(tr("Workouts"), "\(st.sessions.count)", "")
                    stat(tr("Sets"), "\(st.totalSets)", "")
                }
            }
        }
    }

    // MARK: history
    @ViewBuilder
    private func history(_ st: ExerciseStats) -> some View {
        let recs = ExerciseProgress.recordWorkouts(st.sessions)
        VStack(alignment: .leading, spacing: 8) {
            caps(st.sessions.isEmpty ? tr("History") : tr("History · {0} workouts", st.sessions.count))
            if st.sessions.isEmpty {
                Text(tr("Every workout you do it in shows here.")).font(Typo.body).foregroundStyle(Brand.muted)
            }
            ForEach(st.sessions.sorted { $0.at > $1.at }.prefix(50)) { d in
                let date = Date(timeIntervalSince1970: Double(d.at) / 1000)
                HStack(spacing: 10) {
                    VStack(spacing: 0) {
                        Text(date.formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).month(.abbreviated)).uppercased())
                            .font(Typo.caps).foregroundStyle(Brand.muted)
                        Text(date.formatted(.dateTime.day())).font(Typo.number(24)).foregroundStyle(Brand.ink)
                    }
                    .frame(width: 44)
                    Text(d.sets.map { exercise.timed ? tr("{0} s", $0.reps) : $0.weightKg > 0 ? "\(Units.num($0.weightKg))×\($0.reps)" : tr("{0} reps", $0.reps) }.joined(separator: " · "))
                        .font(Typo.label).foregroundStyle(Brand.ink)
                    Spacer(minLength: 4)
                    if recs.contains(d.workoutId) {
                        Text(tr("RECORD")).font(Typo.caps).foregroundStyle(Color(hex: 0x0E0F11))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color(hex: 0x4ADE80), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding(12)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
            }
        }
    }

    // MARK: how to
    private var howTo: some View {
        VStack(alignment: .leading, spacing: 12) {
            ExerciseMusclesCard(exercise: exercise)
            caps(tr("How to"))
            ExercisePoses(name: exercise.name)
            if let h = ExerciseHowTo.forName(exercise.name) {
                ForEach(Array(([h.setup] + h.cues).enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(i + 1)").font(Typo.number(24)).foregroundStyle(Brand.link).frame(width: 22)
                        Text(step).font(Typo.body).foregroundStyle(Brand.ink).padding(.top, 2)
                    }
                }
                Text(tr("Avoid: {0}", h.mistake)).font(Typo.body).foregroundStyle(Brand.muted)
            } else {
                Text(tr("This is your own exercise, so there are no instructions. Move with control and stop if anything hurts.")).font(Typo.body)
            }
            if perHand {
                Text(tr("Log it: the weight of one dumbbell. Two 35s = 35.")).font(Typo.body).foregroundStyle(Brand.blueInk)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
            }
            Text(tr("General guidance only, not a substitute for in-person coaching. Stop if you feel pain."))
                .font(Typo.small).foregroundStyle(Brand.muted)
        }
    }

    private func day(_ ms: Int64) -> String {
        Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
    }

    private func caps(_ t: String) -> some View {
        Text(t.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted)
    }

    private func stat(_ label: String, _ value: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(1)
            Text(value).font(Typo.number(26)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
            if !sub.isEmpty { Text(sub).font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(2) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
    }
}
