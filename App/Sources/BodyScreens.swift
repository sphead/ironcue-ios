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
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

// MARK: - 3D-2 · Tap a muscle to find exercises

struct MusclesExplorerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var start: String? = nil
    @State private var group: String?
    @State private var back = false
    @State private var added: Set<Int64> = []

    var body: some View {
        let s = model.stats
        let heat = MuscleWeek.bodyHeat(s.weeklySets, target: s.weeklyTarget)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker(tr("Side"), selection: $back) { Text(tr("Front")).tag(false); Text(tr("Back")).tag(true) }.pickerStyle(.segmented)
                Body3DView(slots: [BodySlot(female: model.bodyFemale)], heat: heat, facing: back ? 1 : 0, highlight: group,
                           accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Tap a muscle"),
                           onTap: { g in if let g { withAnimation { group = g; added = [] } } })
                    .frame(height: 420)
                if let g = group {
                    sheet(g, s.weeklySets)
                } else {
                    Text(tr("Tap a muscle to see the best exercises for it.")).font(Typo.body).foregroundStyle(Brand.muted)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Muscles"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if group == nil, let st = start { group = st; back = ["upperback", "back", "glutes", "legsback", "armsback", "calves"].contains(st) }
        }
    }

    private func sheet(_ g: String, _ week: [(Muscle, Int)]) -> some View {
        let sets = week.filter { MuscleWeek.bodyGroups($0.0).contains(g) }.map(\.1).max() ?? 0
        let list = BodyMaps.exercises(for: g, in: model.exercises, timesDone: model.timesDone)
        let live = model.active != nil
        return VStack(alignment: .leading, spacing: 8) {
            Text(BodyMaps.label(g)).font(Typo.title).foregroundStyle(Brand.ink)
            Text(sets == 1 ? tr("1 set this week") : tr("{0} sets this week", sets)).font(Typo.small).foregroundStyle(Brand.muted)
            ForEach(list) { e in
                let queued = added.contains(e.id) || model.upNext.contains(e.id)
                HStack(spacing: 12) {
                    ExerciseThumb(name: e.name).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text(e.equipType.label).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    Button {
                        if queued { model.unqueueNext(e.id); added.remove(e.id) } else if model.queueNext(e.id) { added.insert(e.id) }
                    } label: {
                        Image(systemName: queued ? "checkmark" : "plus").font(.body.weight(.bold))
                            .frame(width: 36, height: 36).foregroundStyle(queued ? Brand.blue : .white)
                            .background(queued ? Brand.blueSoft : Brand.blue, in: Circle())
                    }
                    .buttonStyle(SquishStyle())
                    .accessibilityLabel(queued ? tr("Added") : (live ? tr("Add to this workout") : tr("Add to next workout")))
                }
                .padding(.vertical, 4)
            }
            Text(live ? tr("+ adds it to the workout you're doing now.") : tr("+ adds it to your next workout."))
                .font(Typo.caps).foregroundStyle(Brand.muted)
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

// MARK: - 3D-3 · Recovery map (Pro)

struct RecoveryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var openMuscle: (String) -> Void
    @State private var showPro = false

    var body: some View {
        let now = model.nowMs, muscleOf = model.muscleOf, sets = model.completedSets
        let r = BodyMaps.recovery(sets, muscleOf: muscleOf, now: now)
        var fixed: [String: UIColor] = [:]
        for g in BodyMaps.groups {
            let c: BodyMaps.RGB = r[g] == .resting ? BodyMaps.resting : r[g] == .almost ? BodyMaps.almost : BodyMaps.ready
            fixed[g] = UIColor(Color(rgb: c))
        }
        let best = BodyMaps.bestToday(r)
        let tired = BodyMaps.groups.filter { r[$0] == .resting }
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !model.pro {
                    LockedCard(title: tr("Recovery map"), blurb: tr("See which muscles are rested and ready, and which need another day.")) { showPro = true }
                }
                VStack(spacing: 8) {
                    Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)],
                               fixed: model.pro ? fixed : [:], accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Recovery map"))
                        .frame(height: 340)
                        .blur(radius: model.pro ? 0 : 6)
                    HStack(spacing: 14) {
                        dotLabel(Color(rgb: BodyMaps.ready), tr("Ready"))
                        dotLabel(Color(rgb: BodyMaps.almost), tr("Almost"))
                        dotLabel(Color(rgb: BodyMaps.resting), tr("Resting"))
                    }
                }
                .padding(14).background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                if model.pro {
                    Card {
                        if let t = tired.first {
                            let h = BodyMaps.hoursToReady(t, sets, muscleOf: muscleOf, now: now)
                            Text(tr("{0} needs about {1} more hours.", BodyMaps.label(t), h)).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Text(best.isEmpty ? tr("Everything is still recovering. A rest day or light cardio is a good choice.")
                                          : tr("Best today: {0}", best.prefix(2).map(BodyMaps.label).joined(separator: " " + tr("and") + " ")))
                            .font(Typo.headline).foregroundStyle(Brand.ink)
                        Text(tr("A guide from your logged sets, not medical advice. Go by how you feel.")).font(Typo.caps).foregroundStyle(Brand.muted)
                    }
                    if let g = best.first {
                        PrimaryButton(title: tr("Find exercises for {0}", BodyMaps.label(g).lowercased())) { openMuscle(g) }
                    }
                }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Recovery"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }
}

// MARK: - 3D-5 · Month heat map (Pro)

struct MonthHeatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var monthsBack = 0
    /// nil = whole month, otherwise the week number (0-based).
    @State private var week: Int? = nil
    @State private var showPro = false

    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }

    var body: some View {
        let start = cal.date(byAdding: .month, value: -monthsBack, to: cal.dateInterval(of: .month, for: Date())!.start)!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        let ms = { (d: Date) in Int64(d.timeIntervalSince1970 * 1000) }
        let weeks = stride(from: 0, to: 6, by: 1).compactMap { i -> (Date, Date)? in
            let a = cal.date(byAdding: .day, value: 7 * i, to: start)!
            return a < end ? (a, min(end, cal.date(byAdding: .day, value: 7, to: a)!)) : nil
        }
        let span = week.flatMap { $0 < weeks.count ? weeks[$0] : nil } ?? (start, end)
        let per = BodyMaps.setsPerGroup(model.completedSets, muscleOf: model.muscleOf, from: ms(span.0), to: ms(span.1))
        let target = max(1, model.stats.weeklyTarget) * (week == nil ? 4 : 1)
        let heat = BodyMaps.heat(per, target: target)
        let top = per.filter { $0.key != "upperback" }.sorted { $0.value > $1.value }.prefix(3)
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !model.pro {
                    LockedCard(title: tr("Month heat map"), blurb: tr("Your whole month on the body, week by week.")) { showPro = true }
                } else {
                    HStack {
                        Button { monthsBack += 1; week = nil } label: { Image(systemName: "chevron.left") }.accessibilityLabel(tr("Earlier"))
                        Spacer()
                        Text(f.string(from: start)).font(Typo.headline).foregroundStyle(Brand.ink)
                        Spacer()
                        Button { monthsBack = max(0, monthsBack - 1); week = nil } label: { Image(systemName: "chevron.right") }
                            .disabled(monthsBack == 0).accessibilityLabel(tr("Later"))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(0..<weeks.count, id: \.self) { i in
                                QuickReply(label: tr("Wk {0}", i + 1), selected: week == i) { withAnimation { week = i } }
                            }
                            QuickReply(label: tr("Month"), selected: week == nil) { withAnimation { week = nil } }
                        }
                    }
                }
                VStack(spacing: 8) {
                    Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)],
                               heat: model.pro ? heat : [:], replay: (week ?? 9) + monthsBack * 10, accent: UIColor(Brand.blue),
                               reduceMotion: reduceMotion, label: tr("Month heat map"))
                        .frame(height: 320)
                        .blur(radius: model.pro ? 0 : 6)
                    depthLegend(Brand.blue)
                }
                .padding(14).background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                if model.pro && !top.isEmpty {
                    Card {
                        Text(tr("Most trained")).font(Typo.headline).foregroundStyle(Brand.ink)
                        let most = Double(top.first?.value ?? 1)
                        ForEach(Array(top), id: \.key) { g, n in
                            HStack(spacing: 10) {
                                Text(BodyMaps.label(g)).font(Typo.small).foregroundStyle(Brand.ink).frame(width: 110, alignment: .leading)
                                GeometryReader { geo in
                                    Capsule().fill(Brand.line)
                                        .overlay(alignment: .leading) { Capsule().fill(Brand.blue).frame(width: geo.size.width * Double(n) / max(1, most)) }
                                }
                                .frame(height: 8)
                                Text(n == 1 ? tr("1 set") : tr("{0} sets", n)).font(Typo.caps).foregroundStyle(Brand.muted).frame(width: 60, alignment: .trailing)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Month heat map"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }
}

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

struct FullBodyBadgeCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let now = model.nowMs, muscleOf = model.muscleOf, sets = model.completedSets
        let monday = WeekGoal.weekStart(now)
        let hit = BodyMaps.groupsHit(BodyMaps.setsPerGroup(sets, muscleOf: muscleOf, from: monday, to: now + 1))
        let earned = BodyMaps.fullBodyWeeks(sets, muscleOf: muscleOf, now: now)
        let missing = BodyMaps.groups.filter { !hit.contains($0) && $0 != "upperback" }
        var heat: [String: Double] = [:]
        for g in hit { heat[g] = 0.55 }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Body3DView(slots: [BodySlot(female: model.bodyFemale)], heat: heat, pulse: Set(missing), accent: UIColor(Brand.blue),
                           reduceMotion: reduceMotion, label: tr("Full body week"))
                    .frame(width: 130, height: 240)
                VStack(alignment: .leading, spacing: 8) {
                    HexMedal(text: "\(BodyMaps.groups.count)", tier: 3, earned: earned > 0, size: 56)
                    Text(tr("Full body week")).font(Typo.headline).foregroundStyle(Brand.ink)
                    Text(earned == 0 ? tr("Train every muscle group in one week to earn it.")
                         : (earned == 1 ? tr("Earned once.") : tr("Earned {0} times.", earned)))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            Text(tr("This week: {0} of {1}", hit.count, BodyMaps.groups.count)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            ProgressView(value: Double(hit.count), total: Double(BodyMaps.groups.count)).tint(Brand.blue)
            if missing.isEmpty {
                Text(tr("Every muscle group trained this week. Nice work.")).font(Typo.small).foregroundStyle(Brand.up)
            } else {
                Text(tr("Left: {0}", missing.prefix(4).map { BodyMaps.label($0).lowercased() }.joined(separator: ", "))).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

// MARK: - 3D-8 · Share your week

struct ShareWeekView: View {
    @Environment(AppModel.self) private var model
    enum Style: Hashable { case body, bodyLifts, numbers }
    @State private var style: Style = .body
    @State private var bodyImage: UIImage?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                card.frame(width: 270, height: 480).clipShape(RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                HStack(spacing: 6) {
                    QuickReply(label: tr("Body"), selected: style == .body) { style = .body }
                    QuickReply(label: tr("Body + lifts"), selected: style == .bodyLifts) { style = .bodyLifts }
                    QuickReply(label: tr("Just numbers"), selected: style == .numbers) { style = .numbers }
                }
                PrimaryButton(title: tr("Share or save")) {
                    let r = ImageRenderer(content: card.frame(width: 270, height: 480))
                    r.scale = 4
                    if let img = r.uiImage { ImageShare.present(img, caption: tr("My week on Ironcue")) }
                }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Share your week"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let s = model.stats
            bodyImage = BodyScene.picture(slots: [BodySlot(female: model.bodyFemale)], heat: MuscleWeek.bodyHeat(s.weeklySets, target: s.weeklyTarget),
                                          accent: UIColor(Brand.blue), size: CGSize(width: 600, height: 1100))
        }
    }

    private var card: some View {
        let now = model.nowMs
        let w = ProgressWeek.compute(model.history.map { ($0.workout.startedAt, $0.volumeKg) }, now: now)
        let monday = Date(timeIntervalSince1970: Double(WeekGoal.weekStart(now)) / 1000)
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("MMM d")
        // The week's heaviest sets, one per exercise, best three.
        let names = Dictionary(model.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var bestSet: [Int64: LoggedSet] = [:]
        for s in model.completedSets where s.startedAt >= WeekGoal.weekStart(now) && s.weightKg > 0 {
            if (bestSet[s.exerciseId]?.weightKg ?? -1) < s.weightKg { bestSet[s.exerciseId] = s }
        }
        let lifts = bestSet.values.sorted { $0.weightKg > $1.weightKg }.prefix(3)
            .map { "\(names[$0.exerciseId] ?? "") · \(Units.w($0.weightKg)) × \($0.reps)" }
        return ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.11, green: 0.125, blue: 0.15), Color(red: 0.055, green: 0.06, blue: 0.067)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("MY WEEK · {0}", f.string(from: monday).uppercased())).font(Typo.caps).foregroundStyle(Color(white: 0.64))
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(w.workouts)").font(Typo.number(style == .numbers ? 64 : 34)).foregroundStyle(.white)
                        Text(w.workouts == 1 ? tr("workout") : tr("workouts")).font(Typo.caps).foregroundStyle(Color(white: 0.64))
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Units.whole(w.liftedKg)).font(Typo.number(style == .numbers ? 44 : 34)).foregroundStyle(.white)
                        Text(tr("{0} lifted", Units.label)).font(Typo.caps).foregroundStyle(Color(white: 0.64))
                    }
                }
                if style == .bodyLifts || style == .numbers {
                    ForEach(Array(lifts), id: \.self) { r in Text("★ " + r).font(Typo.small).foregroundStyle(.white).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            if style != .numbers, let img = bodyImage {
                Image(uiImage: img).resizable().scaledToFit().frame(height: style == .bodyLifts ? 280 : 330).padding(.top, style == .bodyLifts ? 170 : 110)
            }
            VStack { Spacer(); Text("⬢ Ironcue").font(Typo.caps).foregroundStyle(Color(white: 0.64)).padding(.bottom, 12) }
        }
    }
}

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

struct BodyBalanceCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onOpenPro: () -> Void
    var openMuscle: (String) -> Void = { _ in }
    @State private var days = 7
    @State private var queued = false

    var body: some View {
        let now = model.nowMs
        let per = MuscleWeek.setsPerMuscle(model.completedSets, muscleOf: model.muscleOf, from: now - Int64(days) * 86_400_000, to: now + 1)
        let map = Dictionary(per, uniquingKeysWith: +)
        let b = BodyMaps.balance(map)
        let heat = MuscleWeek.bodyHeat(per, target: max(1, model.stats.weeklyTarget) * max(1, days / 7))
        var fixed: [String: UIColor] = [:]
        for g in b.behind { fixed[g] = UIColor(Color(rgb: BodyMaps.behindBlue)) }
        let total = per.map(\.1).reduce(0, +)
        return Card {
            Text(tr("Muscle balance")).font(Typo.headline).foregroundStyle(Brand.ink)
            HStack(spacing: 8) {
                ForEach([(7, tr("7 days")), (30, tr("30 days")), (90, tr("90 days"))], id: \.0) { d, label in
                    let locked = d != 7 && !model.pro
                    QuickReply(label: locked ? "\(label) · Pro" : label, selected: days == d) {
                        if locked { onOpenPro() } else { days = d }
                    }
                }
            }
            if total == 0 {
                Text(tr("Log a workout to see how your sets are spread across muscles.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: heat, fixed: fixed,
                           replay: days, accent: UIColor(Brand.blue), reduceMotion: reduceMotion, label: tr("Muscle balance"),
                           onTap: { g in if let g { openMuscle(g) } })
                    .frame(height: 280)
                HStack(spacing: 14) {
                    dotLabel(Brand.blue, tr("Trained"))
                    if !b.behind.isEmpty { dotLabel(Color(rgb: BodyMaps.behindBlue), tr("Behind")) }
                }
                .frame(maxWidth: .infinity)
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        Rectangle().fill(Brand.blue).frame(width: geo.size.width * b.push)
                        Rectangle().fill(b.behind.contains("back") ? Color(rgb: BodyMaps.behindBlue) : Brand.blue.opacity(0.6)).frame(width: geo.size.width * b.pull)
                        Rectangle().fill(b.behind.contains("legs") ? Color(rgb: BodyMaps.behindBlue) : Brand.blue.opacity(0.35))
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 12)
                HStack {
                    Text(tr("Push {0}%", Int((b.push * 100).rounded())))
                    Spacer()
                    Text(tr("Pull {0}%", Int((b.pull * 100).rounded())))
                    Spacer()
                    Text(tr("Legs {0}%", Int((b.legs * 100).rounded())))
                }
                .font(Typo.caps).foregroundStyle(Brand.muted)
                .accessibilityElement(children: .combine)
                if let h = b.headline {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(h).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        if let d = b.detail { Text(d).font(Typo.small).foregroundStyle(Brand.muted) }
                    }
                    if let m = b.fix, let ex = BodyMaps.exercises(for: MuscleWeek.bodyGroups(m)[0], in: model.exercises, timesDone: model.timesDone, limit: 1).first {
                        PrimaryButton(title: queued ? tr("Added: {0}", ex.name)
                                      : (model.active != nil ? tr("Add {0} to this workout", ex.name) : tr("Add {0} to my next workout", ex.name)),
                                      enabled: !queued) {
                            queued = model.queueNext(ex.id) || model.upNext.contains(ex.id)
                        }
                    }
                } else {
                    Text(tr("Nicely balanced. Keep it up.")).font(Typo.small).foregroundStyle(Brand.up)
                }
            }
        }
    }
}
