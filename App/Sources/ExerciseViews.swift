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

/// Everything about one exercise: how to do it and your history with it.
struct ExercisePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let exercise: ExerciseInfo
    @State private var range = 1   // 0 = 1M, 1 = 3M, 2 = 1Y, 3 = All

    private func day(_ ms: Int64) -> String {
        Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
    }

    var body: some View {
        let st = model.exerciseStats(exercise.id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(exercise.muscle.label) · \(exercise.gear.label)" + (exercise.timed ? " · " + tr("Logged in seconds") : ""))
                        .font(Typo.body).foregroundStyle(Brand.muted)
                    ExercisePoses(name: exercise.name)
                    card {
                        if let h = ExerciseHowTo.forName(exercise.name) {
                            caps(tr("How to do it"))
                            Text(h.setup).font(Typo.body)
                            ForEach(h.cues, id: \.self) { Text("• \($0)").font(Typo.body) }
                            Text(tr("Avoid: {0}", h.mistake)).font(Typo.body).foregroundStyle(Brand.muted)
                        } else {
                            Text(tr("This is your own exercise, so there are no instructions. Move with control and stop if anything hurts.")).font(Typo.body)
                        }
                    }
                    if st.totalSets == 0 {
                        card {
                            caps(tr("Your history"))
                            Text(tr("You haven't done this exercise yet. Your records and charts will show here.")).font(Typo.body).foregroundStyle(Brand.muted)
                        }
                    } else {
                        history(st)
                    }
                    Text(tr("General guidance only, not a substitute for in-person coaching. Stop if you feel pain."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
    }

    @ViewBuilder
    private func history(_ st: ExerciseStats) -> some View {
        HStack(spacing: 10) {
            if !st.bodyweightOnly {
                tile(tr("Best estimated max"), Units.w(st.bestMaxKg))
                tile(tr("Heaviest set"), st.heaviest.map { "\(Units.w($0.weightKg)) × \($0.reps)" } ?? "–")
            } else {
                tile(exercise.timed ? tr("Longest") : tr("Most reps"), st.mostReps.map { exercise.timed ? tr("{0} s", $0.reps) : "\($0.reps)" } ?? "–")
                tile(tr("Sets done"), "\(st.totalSets)")
            }
        }
        HStack(spacing: 10) {
            tile(tr("Workouts"), "\(st.sessions.count)")
            if !st.bodyweightOnly { tile(tr("Total lifted"), Units.whole(st.totalVolumeKg)) }
            else { tile(tr("Last done"), st.sessions.first.map { day($0.at) } ?? "–") }
        }
        if st.maxSeries.count >= 2 {
            let pts = ExerciseDetail.window(st.maxSeries, now: Int64(Date().timeIntervalSince1970 * 1000), days: ([30, 90, 365, nil] as [Int?])[range])
            card {
                caps(tr("Estimated max over time"))
                Picker("", selection: $range) {
                    Text(tr("1M")).tag(0)
                    Text(tr("3M")).tag(1)
                    Text(tr("1Y")).tag(2)
                    Text(tr("All")).tag(3)
                }
                .pickerStyle(.segmented)
                if pts.count >= 2 {
                    Chart {
                        ForEach(pts, id: \.timestamp) { p in
                            LineMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(p.timestamp) / 1000)),
                                     y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                                .foregroundStyle(Brand.blue)
                            PointMark(x: .value(tr("Date"), Date(timeIntervalSince1970: Double(p.timestamp) / 1000)),
                                      y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                                .foregroundStyle(Brand.blue)
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 170)
                    let diff = pts.last!.value - pts.first!.value
                    Text(tr("{0} → {1} ({2})", Units.w(pts.first!.value), Units.w(pts.last!.value), (diff >= 0 ? "+" : "−") + Units.w(abs(diff))))
                        .font(Typo.label).foregroundStyle(Brand.blue)
                } else {
                    Text(tr("Not enough sessions in this period.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
        if !st.repRecords.isEmpty {
            card {
                caps(tr("Your records"))
                ForEach(st.repRecords, id: \.reps) { r in
                    HStack {
                        Text(tr("{0} reps", r.reps)).font(Typo.body)
                        Spacer()
                        Text(Units.w(r.weightKg)).font(Typo.label)
                        Text(day(r.startedAt)).font(Typo.small).foregroundStyle(Brand.muted).frame(minWidth: 90, alignment: .trailing)
                    }
                }
            }
        }
        caps(tr("Past workouts")).padding(.top, 4)
        ForEach(st.sessions.prefix(50)) { d in
            card {
                HStack {
                    Text(day(d.at)).font(Typo.label)
                    Spacer()
                    if d.bestMaxKg > 0 { Text(tr("est. max {0}", Units.w(d.bestMaxKg))).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                Text(d.sets.map { exercise.timed ? tr("{0} s", $0.reps) : $0.weightKg > 0 ? "\(Units.w($0.weightKg)) × \($0.reps)" : tr("{0} reps", $0.reps) }.joined(separator: "   "))
                    .font(Typo.body)
            }
        }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
    }

    private func caps(_ t: String) -> some View {
        Text(t.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted)
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Typo.small).foregroundStyle(Brand.muted)
            Text(value).font(Typo.title).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
    }
}
