import Foundation

/// Logic behind the 3D body screens (Meshy bodies, approved Dec 13). Pure and shared with Android (BodyMaps.kt).
/// Group names are the 3D bodies' muscle groups: chest, shoulders, arms, armsback, core, upperback, back,
/// glutes, legs, legsback, calves.
public enum BodyMaps {
    /// All 11 muscle groups of the bodies.
    public static let groups = ["chest", "shoulders", "arms", "armsback", "core", "upperback", "back", "glutes", "legs", "legsback", "calves"]

    /// Which body to show: the woman for "F", the man otherwise.
    public static func female(_ sex: String?) -> Bool { sex == "F" }

    /// The group's name for people.
    public static func label(_ g: String) -> String {
        switch g {
        case "chest": return tr("Chest")
        case "shoulders": return tr("Shoulders")
        case "arms": return tr("Biceps and forearms")
        case "armsback": return tr("Triceps")
        case "core": return tr("Core")
        case "upperback": return tr("Upper back")
        case "back": return tr("Lats and lower back")
        case "glutes": return tr("Glutes")
        case "legs": return tr("Quads")
        case "legsback": return tr("Hamstrings")
        case "calves": return tr("Calves")
        default: return g
        }
    }

    /// The app's muscles that colour a group (the reverse of `MuscleWeek.bodyGroups`).
    public static func muscles(of g: String) -> [Muscle] { Muscle.allCases.filter { MuscleWeek.bodyGroups($0).contains(g) } }

    // MARK: 3D-1 · what an exercise works

    /// Main groups (its muscle) and helpers (from the movement), helpers never repeating a main one.
    public static func works(_ ex: ExerciseInfo) -> (main: [String], helps: [String]) {
        let main = MuscleWeek.bodyGroups(ex.muscle)
        let helps: [String]
        switch ex.pattern {
        case .horizontalPush: helps = ["shoulders", "armsback"]
        case .verticalPush: helps = ["armsback", "upperback"]
        case .fly: helps = ["shoulders"]
        case .horizontalPull: helps = ["arms", "shoulders", "upperback"]
        case .verticalPull: helps = ["arms", "upperback"]
        case .squat: helps = ["glutes", "core", "legsback"]
        case .lunge: helps = ["glutes", "legsback", "calves"]
        case .hinge: helps = ["glutes", "legsback", "back"]
        case .hipThrust: helps = ["legsback", "legs"]
        case .gluteIso: helps = ["legsback"]
        case .kneeExtension, .kneeFlexion, .calfRaise, .adduction: helps = []
        case .lateralRaise, .frontRaise: helps = ["upperback"]
        case .rearDelt: helps = ["upperback"]
        case .curl: helps = []
        case .triceps: helps = []
        case .coreFlexion: helps = []
        case .coreStability: helps = ["shoulders", "glutes"]
        case .shrug: helps = ["arms"]
        }
        return (main, helps.filter { !main.contains($0) })
    }

    // MARK: 3D-2 · tap a muscle to find exercises

    /// Exercises for a group, best first: ones you've done most, then big compound lifts, then the rest by name.
    public static func exercises(for g: String, in all: [ExerciseInfo], timesDone: [Int64: Int], limit: Int = 6) -> [ExerciseInfo] {
        let ms = Set(muscles(of: g))
        return all.filter { ms.contains($0.muscle) }
            .sorted {
                let a = timesDone[$0.id] ?? 0, b = timesDone[$1.id] ?? 0
                if a != b { return a > b }
                if $0.isCompound != $1.isCompound { return $0.isCompound }
                return $0.name < $1.name
            }
            .prefix(max(0, limit)).map { $0 }
    }

    // MARK: 3D-3 · recovery

    public enum Recovery: Int, Sendable { case ready = 0, almost = 1, resting = 2 }

    /// Per group, from the last day it was trained: rest needed is 24 h plus 4 h for every set over 3 that day
    /// (at most 72 h). Under 60% of that: resting; under 100%: almost; then ready. Never trained = ready.
    public static func recovery(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], now: Int64) -> [String: Recovery] {
        let day: Int64 = 86_400_000
        var last: [String: Int64] = [:]
        for s in sets where s.startedAt <= now {
            guard let m = muscleOf[s.exerciseId] else { continue }
            for g in MuscleWeek.bodyGroups(m) where s.startedAt > (last[g] ?? .min) { last[g] = s.startedAt }
        }
        var out: [String: Recovery] = [:]
        for g in groups {
            guard let t = last[g], now - t < 3 * day else { out[g] = .ready; continue }
            // Sets on that same day (within 12 h of the last session) for this group.
            let n = sets.filter { s in s.startedAt <= now && s.startedAt > t - day / 2 && (muscleOf[s.exerciseId].map { MuscleWeek.bodyGroups($0).contains(g) } ?? false) }.count
            let need = Double(min(72, 24 + 4 * max(0, n - 3))) * 3_600_000
            let gone = Double(now - t)
            out[g] = gone < need * 0.6 ? .resting : gone < need ? .almost : .ready
        }
        return out
    }

    /// Hours until a group is ready (0 when ready).
    public static func hoursToReady(_ g: String, _ sets: [LoggedSet], muscleOf: [Int64: Muscle], now: Int64) -> Int {
        let hits = sets.filter { $0.startedAt <= now && (muscleOf[$0.exerciseId].map { MuscleWeek.bodyGroups($0).contains(g) } ?? false) }
        guard let t = hits.map(\.startedAt).max() else { return 0 }
        let n = hits.filter { $0.startedAt > t - 43_200_000 }.count
        let need = Int64(min(72, 24 + 4 * max(0, n - 3))) * 3_600_000
        return Int(max(0, (t + need - now + 3_599_999) / 3_600_000))
    }

    /// What the data card shows for a tapped muscle: % recovered (100 = ready), days since last trained, and the
    /// heaviest set on an exercise for it in the last 30 days (exercise id, kg, reps). Same as Android.
    public struct Focus: Equatable, Sendable {
        public let recovered: Int; public let daysAgo: Int?; public let top: (id: Int64, kg: Double, reps: Int)?
        public static func == (a: Focus, b: Focus) -> Bool {
            a.recovered == b.recovered && a.daysAgo == b.daysAgo && a.top?.id == b.top?.id && a.top?.kg == b.top?.kg && a.top?.reps == b.top?.reps
        }
    }

    public static func focus(_ g: String, _ sets: [LoggedSet], muscleOf: [Int64: Muscle], now: Int64) -> Focus {
        let hits = sets.filter { $0.startedAt <= now && (muscleOf[$0.exerciseId].map { MuscleWeek.bodyGroups($0).contains(g) } ?? false) }
        guard let t = hits.map(\.startedAt).max() else { return Focus(recovered: 100, daysAgo: nil, top: nil) }
        let n = hits.filter { $0.startedAt > t - 43_200_000 }.count
        let need = Double(min(72, 24 + 4 * max(0, n - 3))) * 3_600_000
        let pct = Int(min(100, max(0, Double(now - t) / need * 100)).rounded(.down))
        let recent = hits.filter { $0.startedAt > now - 30 * 86_400_000 && $0.weightKg > 0 }
        let best = recent.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }
        return Focus(recovered: pct, daysAgo: Int((now - t) / 86_400_000), top: best.map { ($0.exerciseId, $0.weightKg, $0.reps) })
    }

    /// The groups to suggest today: big ones that are ready, in this order.
    public static func bestToday(_ r: [String: Recovery]) -> [String] {
        ["back", "legs", "chest", "shoulders", "glutes", "legsback"].filter { r[$0] == .ready }
    }

    // MARK: 3D-5 · month heat map

    /// Sets per group between two times.
    public static func setsPerGroup(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], from: Int64, to: Int64) -> [String: Int] {
        var out: [String: Int] = [:]
        for s in sets where s.startedAt >= from && s.startedAt < to {
            guard let m = muscleOf[s.exerciseId] else { continue }
            for g in MuscleWeek.bodyGroups(m) { out[g, default: 0] += 1 }
        }
        return out
    }

    /// Colour depth (0...1) for a span: a week is measured against the weekly target, a month against 4 weeks of it.
    /// Shades: up to a third = light, up to two thirds = middle, more = deep.
    public static func heat(_ perGroup: [String: Int], target: Int) -> [String: Double] {
        var out: [String: Double] = [:]
        for (g, n) in perGroup where n > 0 { out[g] = min(1, Double(n) / Double(max(1, target))) }
        return out
    }

    // MARK: 3D-7 · full-body week

    /// Groups trained (at least one set) in a span.
    public static func groupsHit(_ perGroup: [String: Int]) -> Set<String> { Set(groups.filter { (perGroup[$0] ?? 0) > 0 }) }

    /// Finished weeks (Monday to Sunday) where every group got a set, up to now.
    public static func fullBodyWeeks(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], now: Int64, timeZone: TimeZone = .current) -> Int {
        guard let first = sets.map(\.startedAt).min() else { return 0 }
        let week: Int64 = 7 * 86_400_000
        var start = WeekGoal.weekStart(first, timeZone: timeZone)
        let current = WeekGoal.weekStart(now, timeZone: timeZone)
        var n = 0, guardCount = 0
        while start <= current && guardCount < 1000 {
            // Day-light saving can make a week 1 h shorter or longer: find the real next Monday.
            let next = WeekGoal.weekStart(start + week + 3_600_000 * 3, timeZone: timeZone)
            if groupsHit(setsPerGroup(sets, muscleOf: muscleOf, from: start, to: next)).count == groups.count { n += 1 }
            start = next; guardCount += 1
        }
        return n
    }

    // MARK: MB1 · muscle balance

    public struct Balance: Equatable, Sendable {
        /// Shares of push, pull and legs (sum 1, or all 0 with no sets).
        public var push: Double, pull: Double, legs: Double
        /// Groups well behind the most-trained side ("Behind", blue on the body).
        public var behind: [String]
        /// The headline, e.g. "Back is behind" with its numbers, or nil when balanced.
        public var headline: String?
        public var detail: String?
        /// The muscle to add an exercise for (one tap), or nil.
        public var fix: Muscle?
    }

    /// Push = chest, shoulders, triceps. Pull = back, biceps. Legs = quads, hamstrings, glutes, calves (core counts in none).
    /// A side is "behind" when it has less than half the sets of the biggest side; back vs chest and
    /// hamstrings vs quads are checked as pairs too.
    public static func balance(_ setsPerMuscle: [Muscle: Int]) -> Balance {
        func n(_ m: Muscle) -> Int { setsPerMuscle[m] ?? 0 }
        let push = n(.chest) + n(.shoulders) + n(.triceps)
        let pull = n(.back) + n(.biceps)
        let legs = n(.quads) + n(.hamstrings) + n(.glutes) + n(.calves)
        let total = push + pull + legs
        guard total > 0 else { return Balance(push: 0, pull: 0, legs: 0, behind: [], headline: nil, detail: nil, fix: nil) }
        var behind: [String] = []
        var headline: String?, detail: String?, fix: Muscle?
        // Pairs first: they give the clearest advice.
        if n(.chest) >= 4 && n(.back) * 2 < n(.chest) {
            behind += ["back", "upperback"]
            headline = tr("Back is behind")
            detail = tr("{0} back sets vs {1} chest sets. Aim for about the same.", String(n(.back)), String(n(.chest)))
            fix = .back
        }
        if n(.quads) >= 4 && n(.hamstrings) * 2 < n(.quads) {
            behind.append("legsback")
            if headline == nil {
                headline = tr("Hamstrings are behind")
                detail = tr("{0} hamstring sets vs {1} quad sets. Aim for at least half as many.", String(n(.hamstrings)), String(n(.quads)))
                fix = .hamstrings
            }
        }
        let biggest = max(push, pull, legs)
        if headline == nil && biggest >= 6 {
            if legs * 2 < biggest {
                behind += ["legs", "glutes"]; headline = tr("Legs are behind")
                detail = tr("{0} leg sets this week vs {1} for your upper body.", String(legs), String(push + pull)); fix = .quads
            } else if pull * 2 < biggest {
                behind += ["back", "upperback"]; headline = tr("Back is behind")
                detail = tr("{0} back sets vs {1} chest sets. Aim for about the same.", String(n(.back)), String(n(.chest))); fix = .back
            } else if push * 2 < biggest {
                behind += ["chest"]; headline = tr("Chest is behind")
                detail = tr("{0} pushing sets vs {1} pulling sets.", String(push), String(pull)); fix = .chest
            }
        }
        var seen = Set<String>()
        behind = behind.filter { seen.insert($0).inserted }
        let t = Double(total)
        return Balance(push: Double(push) / t, pull: Double(pull) / t, legs: Double(legs) / t, behind: behind, headline: headline, detail: detail, fix: fix)
    }

    // MARK: Colours

    /// sRGB colour, 0...1.
    public struct RGB: Equatable, Sendable {
        public var r: Double, g: Double, b: Double
        public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
        public func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }
        public func times(_ k: Double) -> RGB { RGB(r * k, g * k, b * k) }
        public static let white = RGB(1, 1, 1)
    }

    /// Slot of each group in the bodies' palette (u = (slot + 0.5) / 16). 1 = plain skin.
    public static let slots = ["empty", "skin", "other", "chest", "core", "shoulders", "upperback", "back", "arms", "armsback", "legs", "legsback", "glutes", "calves"]

    public static let clay = RGB(0.89, 0.86, 0.83)
    public static let muscleRest = RGB(0.81, 0.785, 0.77)
    public static let lineRest = RGB(0.60, 0.565, 0.55)
    /// Untrained muscles: a faint line only.
    public static let lineFaint = RGB(0.72, 0.695, 0.68)
    /// The shorts and top (graphite, chosen Dec 19).
    public static let graphite = RGB(0.33, 0.35, 0.42)
    /// Recovery colours (no green, approved Dec 13): blue ready, amber almost, red resting.
    public static let ready = RGB(0.376, 0.647, 0.98), almost = RGB(0.984, 0.749, 0.141), resting = RGB(0.882, 0.114, 0.282)
    /// "Behind" on the balance body.
    public static let behindBlue = RGB(0.376, 0.647, 0.98)

    /// Accent shade for a depth (0...1): light up to a third, middle up to two thirds, deep after.
    public static func shade(_ accent: RGB, _ h: Double) -> RGB {
        let light = RGB.white.mix(accent, 0.35), mid = RGB.white.mix(accent, 0.68), deep = accent.times(0.92)
        let x = min(1, max(0, h))
        return x < 0.5 ? light.mix(mid, x / 0.5) : mid.mix(deep, (x - 0.5) / 0.5)
    }

    /// The 16 × 2 palette: row 0 = fill, row 1 = outline, per slot.
    /// `heat` colours with the accent; `fixed` sets a group's colour outright (recovery, behind) and wins;
    /// `shown` limits colour to groups already revealed (nil = all); `pulse` glows gently with `phase` (0...1);
    /// `highlight` brightens one group (just tapped).
    public static func palette(heat: [String: Double], fixed: [String: RGB] = [:], accent: RGB, shown: Set<String>? = nil,
                               pulse: Set<String> = [], phase: Double = 0, highlight: String? = nil) -> [[RGB]] {
        // Rows: 0 skin, 1 line on skin, 2 clothing (shorts, top), 3 line on clothing. Untrained clothing stays graphite
        // and its lines vanish; untrained skin gets only a faint line.
        var fill = [RGB](repeating: clay, count: 16), line = [RGB](repeating: clay, count: 16)
        var cloth = [RGB](repeating: graphite, count: 16), clothLine = [RGB](repeating: graphite, count: 16)
        for (i, g) in slots.enumerated() where i >= 3 {
            let visible = shown?.contains(g) ?? true
            var c = muscleRest, l = lineFaint, on = true
            if visible, let f = fixed[g] {
                c = muscleRest.mix(f, 0.85); l = f.times(0.55)
            } else if visible, let h = heat[g], h > 0 {
                c = shade(accent, h); l = accent.times(0.55)
            } else if pulse.contains(g) {
                c = muscleRest.mix(shade(accent, 0), min(1, max(0, phase)) * 0.7)
            } else { on = false }
            if highlight == g { c = c.mix(.white, 0.45); on = true }
            fill[i] = c; line[i] = l
            cloth[i] = on ? c : graphite; clothLine[i] = on ? l : graphite
        }
        return [fill, line, cloth, clothLine]
    }
}
