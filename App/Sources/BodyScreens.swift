import SwiftUI
import RepWiseCore

// The 3D body screens (approved Dec 13; design canvas 3D-1 to 3D-8 and MB1). Same as Android (BodyScreens.kt).

private func depthLegend(_ accent: Color) -> some View {
    HStack(spacing: 12) {
        ForEach([(0.0, tr("Some sets")), (0.5, tr("Good week")), (1.0, tr("Lots"))], id: \.0) { h, label in
            HStack(spacing: 5) {
                Circle().fill(Color(rgb: BodyMaps.shade(BodyScene.rgb(UIColor(accent)), h))).frame(width: 10, height: 10)
                Text(label).font(Typo.caps).foregroundStyle(Brand.muted)
            }
        }
    }
}

extension Color {
    init(rgb c: BodyMaps.RGB) { self.init(red: c.r, green: c.g, blue: c.b) }
}

private func dotLabel(_ c: Color, _ t: String) -> some View {
    HStack(spacing: 5) { Circle().fill(c).frame(width: 10, height: 10); Text(t).font(Typo.caps).foregroundStyle(Brand.muted) }
}

// MARK: - 3D-1 · Exercise page: the muscles it works

struct ExerciseMusclesCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let exercise: ExerciseInfo
    @State private var tapped: String?

    var body: some View {
        let w = BodyMaps.works(exercise)
        var heat: [String: Double] = [:]
        for g in w.helps { heat[g] = 0.05 }
        for g in w.main { heat[g] = 1 }
        return VStack(alignment: .leading, spacing: 10) {
            Text(tr("Muscles it works")).font(Typo.headline).foregroundStyle(Brand.ink)
            ZStack(alignment: .top) {
                Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: heat,
                           replay: 1, highlight: tapped, accent: UIColor(Brand.blue), reduceMotion: reduceMotion,
                           label: tr("Muscles it works"), onTap: { g in withAnimation { tapped = g } })
                    .frame(height: 300)
                if let g = tapped {
                    Text(BodyMaps.label(g)).font(Typo.label).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6).background(Brand.ink.opacity(0.85), in: Capsule())
                        .task(id: g) { try? await Task.sleep(for: .seconds(2)); withAnimation { tapped = nil } }
                }
            }
            Text(tr("Drag to turn · tap a muscle")).font(Typo.caps).foregroundStyle(Brand.muted).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Circle().fill(Color(rgb: BodyMaps.shade(BodyScene.rgb(UIColor(Brand.blue)), 1))).frame(width: 10, height: 10)
                    Text(tr("Main:")).font(Typo.bodyBold) + Text(" " + w.main.map(BodyMaps.label).joined(separator: ", ")).font(Typo.body)
                }
                if !w.helps.isEmpty {
                    HStack(spacing: 8) {
                        Circle().fill(Color(rgb: BodyMaps.shade(BodyScene.rgb(UIColor(Brand.blue)), 0))).frame(width: 10, height: 10)
                        Text(tr("Helps:")).font(Typo.bodyBold) + Text(" " + w.helps.map(BodyMaps.label).joined(separator: ", ")).font(Typo.body)
                    }
                }
            }
            .foregroundStyle(Brand.ink)
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

// MARK: - 3D-2 · Tap a muscle to find exercises

// MARK: - 3D-3 · Recovery map (Pro)

// MARK: - 3D-5 · Month heat map (Pro)

// MARK: - 3D-6 · Crew side by side

/// You and a crew member this week on two bodies (from the compare data: muscle groups, and their body).
struct CrewBodies: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let compare: SocialAPI.Compare

    /// Coarse groups (chest, back, shoulders, arms, legs, core) spread onto the body's groups.
    static func heat(_ m: [String: Int]) -> [String: Double] {
        let spread: [String: [String]] = ["chest": ["chest"], "back": ["back", "upperback"], "shoulders": ["shoulders"],
                                          "arms": ["arms", "armsback"], "legs": ["legs", "legsback", "glutes", "calves"], "core": ["core"]]
        var out: [String: Double] = [:]
        for (k, gs) in spread { if let n = m[k], n > 0 { for g in gs { out[g] = min(1, Double(n) / 12) } } }
        return out
    }

    var body: some View {
        let youSets = compare.you.filter { $0.key != "female" }.values.reduce(0, +)
        let themSets = compare.them.filter { $0.key != "female" }.values.reduce(0, +)
        VStack(spacing: 6) {
            Body3DView(slots: [BodySlot(female: model.bodyFemale, heat: Self.heat(compare.you)),
                               BodySlot(female: compare.them["female"] == 1, heat: Self.heat(compare.them))],
                       replay: 1, accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("You vs {0}", compare.displayName))
                .frame(height: 300)
            HStack {
                Text(tr("You · {0} sets", youSets)).font(Typo.label).frame(maxWidth: .infinity)
                Text("\(compare.displayName) · " + tr("{0} sets", themSets)).font(Typo.label).frame(maxWidth: .infinity)
            }
            .foregroundStyle(Brand.ink)
            if let line = Self.nudge(compare) {
                Text(line).font(Typo.small).foregroundStyle(Brand.blueInk)
            }
        }
    }

    /// "You both skipped legs. Leg day together?"
    static func nudge(_ c: SocialAPI.Compare) -> String? {
        let you = c.you, them = c.them
        guard you.values.reduce(0, +) > 0 || them.values.reduce(0, +) > 0 else { return nil }
        for (k, label) in [("legs", tr("legs")), ("back", tr("back")), ("chest", tr("chest"))] where (you[k] ?? 0) == 0 && (them[k] ?? 0) == 0 {
            return tr("You both skipped {0} this week. Train it together?", label)
        }
        return nil
    }
}

// MARK: - 3D-7 · Full-body week badge

// MARK: - 3D-8 · Share your week

// MARK: - After-workout reveal (3D-4)

/// The body turns once and today's muscles fill in one by one, with the set count for the top three.
struct WorkoutReveal: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let muscleSets: [(Muscle, Int)]

    var body: some View {
        var per: [String: Int] = [:]
        for (m, n) in muscleSets { for g in MuscleWeek.bodyGroups(m) { per[g, default: 0] += n } }
        let heat = BodyMaps.heat(per, target: 8)
        let top = muscleSets.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(3)
        return VStack(spacing: 10) {
            Body3DView(slots: [BodySlot(female: model.bodyFemale)], heat: heat, replay: 1, fillOnOpen: true, accent: UIColor(Brand.blue),
                       reduceMotion: reduceMotion, label: tr("Muscles you trained"))
                .frame(height: 320)
            HStack(spacing: 8) {
                ForEach(Array(top.enumerated()), id: \.offset) { i, p in
                    Text(i == 0 ? tr("{0} · {1} sets", p.0.label, p.1) : "\(p.0.label) · \(p.1)")
                        .font(Typo.caps).foregroundStyle(i == 0 ? .white : Brand.blueInk)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(i == 0 ? Brand.blue : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 10))
                        .modifier(DropIn())
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - MB1 · Muscle balance

