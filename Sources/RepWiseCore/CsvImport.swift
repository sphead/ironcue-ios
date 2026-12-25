import Foundation

/// Imports workout history from a CSV file exported by another workout app (the common formats with one
/// row per set), or from Ironcue's own CSV export. The result is a `Backup` that goes through the normal
/// backup merge, so importing the same file twice adds nothing and nothing is overwritten.
/// Same rules as Android engine/CsvImport.kt.
public enum CsvImport {
    public enum Source: Sendable { case appA, appB, ironcue }

    public enum ImportError: Error, Equatable { case notAWorkoutCsv, empty, tooBig }

    public struct ImportedSet: Equatable, Sendable {
        public var exercise: String, weight: Double, reps: Int, rir: Int?
    }

    public struct ImportedWorkout: Equatable, Sendable {
        public var startedAt: Int64, finishedAt: Int64?, title: String, sets: [ImportedSet]
    }

    public struct Parsed: Sendable {
        public var source: Source
        public var workouts: [ImportedWorkout]
        /// Every exercise name in the file, most used first.
        public var exercises: [String]
        /// true = weights are in lb, false = kg, nil = the file doesn't say (ask).
        public var lbs: Bool?
        public var skippedRows: Int
        public var setCount: Int { workouts.reduce(0) { $0 + $1.sets.count } }
    }

    public static let maxBytes = 8_000_000
    static let maxRows = 200_000

    // MARK: CSV

    public static func rows(_ text: String) throws -> [[String]] {
        var t = Substring(text)
        if t.hasPrefix("\u{FEFF}") { t = t.dropFirst() }
        let firstLine = t.prefix { $0 != "\n" && $0 != "\r\n" }
        let sep: Character = firstLine.filter { $0 == ";" }.count > firstLine.filter { $0 == "," }.count ? ";" : ","
        var out: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        var it = t.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = nil
        func next() -> Unicode.Scalar? {
            if let p = pending { pending = nil; return p }
            return it.next()
        }
        while let c = next() {
            if quoted {
                if c == "\"" {
                    if let n = it.next() {
                        if n == "\"" { cell.unicodeScalars.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else { cell.unicodeScalars.append(c) }
                continue
            }
            switch c {
            case "\"": quoted = true
            case "\r": break
            case "\n":
                row.append(cell); cell = ""
                if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { out.append(row) }
                row = []
                if out.count > maxRows { throw ImportError.tooBig }
            default:
                if Character(c) == sep { row.append(cell); cell = "" } else { cell.unicodeScalars.append(c) }
            }
        }
        row.append(cell)
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { out.append(row) }
        return out
    }

    // MARK: parse

    public static func parse(_ text: String, timeZone: TimeZone = .current) throws -> Parsed {
        if text.utf8.count > maxBytes { throw ImportError.tooBig }
        let all = try rows(text)
        if all.count < 2 { throw all.isEmpty ? ImportError.empty : ImportError.notAWorkoutCsv }
        let head = all[0].map { norm($0).replacingOccurrences(of: " ", with: "_") }
        func col(_ names: String...) -> Int? { names.lazy.compactMap { head.firstIndex(of: $0) }.first }

        guard let exercise = col("exercise_title", "exercise_name", "exercise"), let reps = col("reps"),
              let start = col("start_time", "started_at", "date") else { throw ImportError.notAWorkoutCsv }
        let dateOnly = col("date"), end = col("end_time"), title = col("title", "workout_name", "workout")
        let kg = col("weight_kg"), lb = col("weight_lbs", "weight_lb"), plain = col("weight")
        let rpe = col("rpe"), rirCol = col("reps_left", "rir"), setType = col("set_type"), setOrder = col("set_order")
        let duration = col("duration")
        let source: Source = head.contains("exercise_title") ? .appA : head.contains("exercise_name") ? .appB : .ironcue
        let lbs: Bool? = kg != nil ? false : lb != nil ? true : nil

        struct Row { var key: String; var start: Int64; var end: Int64?; var title: String; var set: ImportedSet }
        var skipped = 0
        var parsed: [Row] = []
        for r in all.dropFirst() {
            func at(_ i: Int?) -> String {
                guard let i, i < r.count else { return "" }
                return r[i].trimmingCharacters(in: .whitespaces)
            }
            var name = at(exercise)
            if name.hasPrefix("'") { name.removeFirst() }
            let repCount = Int(min(10_000, num(at(reps)) ?? 0).rounded())
            let type = at(setType).lowercased()
            let order = at(setOrder).uppercased()
            if name.isEmpty || repCount <= 0 || repCount > 1000 || type == "warmup" || order == "W" { skipped += 1; continue }
            var startText = at(start)
            if source == .ironcue && startText.isEmpty { startText = at(dateOnly) }
            guard let startMs = time(startText, timeZone) else { skipped += 1; continue }
            let weight = num(at(kg)) ?? num(at(lb)) ?? num(at(plain)) ?? 0
            let rir = Int(at(rirCol)).map { min(10, max(0, $0)) } ?? num(at(rpe)).map { min(5, max(0, Int((10 - $0).rounded()))) }
            let endMs = time(at(end), timeZone) ?? durationMs(at(duration)).map { startMs + $0 }
            var wTitle = at(title)
            if wTitle.hasPrefix("'") { wTitle.removeFirst() }
            if wTitle.isEmpty { wTitle = tr("Workout") }
            parsed.append(Row(key: "\(startText)|\(wTitle)", start: startMs, end: endMs, title: wTitle,
                              set: ImportedSet(exercise: String(name.prefix(80)), weight: min(1000, max(0, weight)), reps: min(500, repCount), rir: rir)))
        }
        if parsed.isEmpty { throw ImportError.notAWorkoutCsv }

        // Workouts on the same start time + title are one session. Files with only a date get distinct times.
        var groups: [(String, [Row])] = []
        var index: [String: Int] = [:]
        for row in parsed {
            if let i = index[row.key] { groups[i].1.append(row) } else { index[row.key] = groups.count; groups.append((row.key, [row])) }
        }
        var used = Set<Int64>()
        let workouts = groups.map { _, rows -> ImportedWorkout in
            var s = rows[0].start
            while !used.insert(s).inserted { s += 60_000 }
            return ImportedWorkout(startedAt: s, finishedAt: rows[0].end.flatMap { $0 > s ? $0 : nil }, title: rows[0].title, sets: rows.map(\.set))
        }.sorted { $0.startedAt < $1.startedAt }
        var counts: [String: Int] = [:]
        var firstSeen: [String: Int] = [:]
        for (i, r) in parsed.enumerated() {
            counts[r.set.exercise, default: 0] += 1
            if firstSeen[r.set.exercise] == nil { firstSeen[r.set.exercise] = i }
        }
        let names = counts.keys.sorted { (counts[$0]!, -firstSeen[$0]!) > (counts[$1]!, -firstSeen[$1]!) }
        return Parsed(source: source, workouts: workouts, exercises: names, lbs: lbs, skippedRows: skipped)
    }

    private static func num(_ s: String) -> Double? {
        guard let v = Double(s.replacingOccurrences(of: ",", with: ".")), v.isFinite, v >= 0, v <= 1_000_000 else { return nil }
        return v
    }

    private static let formats = [
        "d MMM yyyy, HH:mm", "d MMM yyyy HH:mm", "MMM d, yyyy, HH:mm", "MMM d, yyyy HH:mm",
        "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm",
        "dd/MM/yyyy HH:mm", "MM/dd/yyyy HH:mm",
    ]

    /// Epoch ms of a date/time as written in export files; a date alone counts as midday.
    public static func time(_ raw: String, _ tz: TimeZone) -> Int64? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        for p in formats {
            f.dateFormat = p
            if let d = f.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        }
        f.dateFormat = "yyyy-MM-dd"
        if let d = f.date(from: String(s.prefix(10))) { return Int64(d.timeIntervalSince1970 * 1000) + 12 * 3_600_000 }
        return nil
    }

    /// "1h 5m", "45m", "3600" (seconds).
    private static func durationMs(_ raw: String) -> Int64? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return nil }
        // Longer than a day isn't a workout: a broken file, so no length.
        func ok(_ secs: Double) -> Int64? { secs > 0 && secs <= 86_400 ? Int64(secs * 1000) : nil }
        if let secs = Double(s) { return ok(secs) }
        func grab(_ pattern: String) -> Double {
            guard let r = s.range(of: pattern, options: .regularExpression) else { return 0 }
            return Double(s[r].filter { $0.isASCII && $0.isNumber }) ?? 0
        }
        return ok(grab("[0-9]+ *h") * 3600 + grab("[0-9]+ *m(?!s)") * 60 + grab("[0-9]+ *s"))
    }

    // MARK: exercise matching

    /// Lowercase words only: "Bench Press (Barbell)" → "bench press barbell".
    public static func norm(_ s: String) -> String {
        let lowered = s.lowercased()
        var out = ""
        var space = false
        for ch in lowered.unicodeScalars {
            if ("a"..."z").contains(ch) || ("0"..."9").contains(ch) {
                if space && !out.isEmpty { out.append(" ") }
                space = false
                out.unicodeScalars.append(ch)
            } else { space = true }
        }
        return out
    }

    private static let ours: [String: String] = {
        var m: [String: String] = [:]
        for k in ExerciseCatalog.byName.keys { m[norm(k)] = k }
        return m
    }()

    private static let oursByKey: [String: String] = {
        var m: [String: String] = [:]
        for k in ExerciseCatalog.byName.keys { m[key(k)] = k }
        return m
    }()

    /// The words of a name in any order, without plurals: "Bench Press (Barbell)" and "Barbell Bench Press" are the same.
    static func key(_ s: String) -> String {
        var n = " " + norm(s.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")) + " "
        for (a, b) in ExerciseAliases.join { n = n.replacingOccurrences(of: " \(a) ", with: " \(b) ") }
        let words = n.split(separator: " ").map { w in w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : String(w) }
        return Set(words).subtracting(ExerciseAliases.drop).sorted().joined(separator: " ")
    }

    /// Our English exercise name for a name from another app, or nil (keep it as your own exercise).
    public static func match(_ name: String) -> String? {
        let english = I18n.english(name)
        if let o = ours[norm(english)] { return o }
        let k = key(english)
        if let o = oursByKey[k] { return o }
        if let a = ExerciseAliases.byKey[k] { return a.isEmpty ? nil : a }
        if let r = rules(norm(english)), fits(english, r) { return r }
        // "Something (Barbell)": the name without the equipment, when the equipment agrees.
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasSuffix(")"), let open = trimmed.lastIndex(of: "(") else { return nil }
        let base = key(String(trimmed[..<open]))
        guard let r = oursByKey[base] ?? ExerciseAliases.byKey[base], !r.isEmpty, fits(name, r) else { return nil }
        return r
    }

    /// Words that make it a different exercise: a guess must have them too.
    private static let differs: Set<String> = ["assisted", "band", "belt", "box", "close", "concentration", "decline", "drag", "ez", "front", "hack", "hex", "high", "incline", "iso", "jump", "kettlebell", "landmine", "low", "meadow", "neutral", "overhead", "pause", "paused", "pendlay", "pendulum", "pistol", "preacher", "rear", "renegade", "reverse", "seated", "single", "sissy", "smith", "spider", "stiff", "straight", "sumo", "trap", "underhand", "weighted", "wide", "wrist", "zercher", "zottman"]
    private static let equipWords = ["smith", "kettlebell", "dumbbell", "barbell", "cable", "machine", "band"]

    /// Whether a guess has the same grip, angle and equipment as the name asked for.
    private static func fits(_ name: String, _ guess: String) -> Bool {
        let a = Set(key(name).split(separator: " ").map(String.init))
        let b = Set(key(guess).split(separator: " ").map(String.init))
        if !a.intersection(differs).isSubset(of: b) { return false }
        guard let wanted = equipWords.first(where: { a.contains($0) }) else { return true }
        var has = equipWords.first { b.contains($0) }
        if has == nil {
            switch ExerciseCatalogMore.all.first(where: { $0.name == guess })?.gear {
            case .barbell?, .ezBar?: has = "barbell"
            case .dumbbell?: has = "dumbbell"
            case .kettlebell?: has = "kettlebell"
            case .machine?: has = "machine"
            case .smith?: has = "smith"
            case .cable?: has = "cable"
            case .band?: has = "band"
            default: break
            }
        }
        guard let has else { return !["smith", "kettlebell", "band"].contains(wanted) }
        return wanted == has || (["machine", "cable"].contains(wanted) && ["machine", "cable"].contains(has))
    }

    private static func rules(_ n: String) -> String? {
        let w = " \(n) "
        func has(_ k: String...) -> Bool { k.contains { w.contains(" \($0) ") || ($0.contains(" ") && n.contains($0)) } }
        let db = has("dumbbell", "dumbbells", "db")
        let cable = has("cable")
        if has("pushdown", "push down") { return "Cable Pushdown" }
        if has("pulldown", "pull down") { return "Lat Pulldown" }
        if has("chin up", "chinup", "chin ups") { return "Chin-Up" }
        if has("pull up", "pullup", "pull ups") && !has("assisted") { return "Pull-Up" }
        if has("pike") && has("push up", "pushup") { return "Pike Push-Up" }
        if has("diamond") && has("push up", "pushup") { return "Diamond Push-Up" }
        if has("push up", "pushup", "push ups") { return "Push-Up" }
        if has("face pull") { return "Face Pull" }
        if has("hip thrust") { return db ? "Dumbbell Hip Thrust" : "Barbell Hip Thrust" }
        if has("glute bridge") { return "Glute Bridge" }
        if has("kickback") && !has("triceps", "tricep") { return "Cable Kickback" }
        if has("romanian deadlift", "rdl", "stiff leg deadlift") { return db ? "Dumbbell Romanian Deadlift" : "Romanian Deadlift" }
        if has("leg press") { return "Leg Press" }
        if has("leg extension") { return "Leg Extension" }
        if has("leg curl") { return has("seated") ? "Seated Leg Curl" : has("sliding", "slider") ? "Sliding Leg Curl" : "Lying Leg Curl" }
        if has("hanging leg raise", "hanging knee raise") { return "Hanging Leg Raise" }
        if has("ab wheel", "rollout") { return "Ab Wheel Rollout" }
        if has("dead bug") { return "Dead Bug" }
        if has("crunch") && cable { return "Cable Crunch" }
        if has("lateral raise", "side raise") { return cable ? "Cable Lateral Raise" : "Dumbbell Lateral Raise" }
        if has("hammer curl") { return "Hammer Curl" }
        if has("goblet squat") { return "Goblet Squat" }
        if has("bulgarian", "split squat") { return "Bulgarian Split Squat" }
        if has("reverse lunge") { return "Reverse Lunge" }
        if has("air squat", "bodyweight squat") { return "Bodyweight Squat" }
        if has("squat") && !has("front", "hack", "smith", "overhead", "box", "zercher", "sumo") { return db ? "Goblet Squat" : "Back Squat" }
        if has("close grip bench", "close grip press") { return "Close-Grip Bench Press" }
        if has("incline") && has("press", "bench") && db { return "Incline Dumbbell Press" }
        if has("chest press") { return "Machine Chest Press" }
        if has("bench press") && !has("incline", "decline", "smith") { return db ? "Dumbbell Bench Press" : "Barbell Bench Press" }
        if has("overhead press", "military press", "ohp", "strict press") && !db { return "Overhead Press" }
        if has("shoulder press", "overhead press") { return db ? "Seated Dumbbell Shoulder Press" : "Overhead Press" }
        if has("inverted row") { return "Inverted Row" }
        if has("one arm row", "single arm row", "dumbbell row") || (has("row") && db) { return "One-Arm Dumbbell Row" }
        if has("seated row", "cable row") { return "Seated Cable Row" }
        if has("bent over row", "barbell row", "pendlay row") { return "Barbell Row" }
        if has("fly", "flye", "flyes", "flys", "crossover") { return cable || has("crossover") ? "Cable Fly" : db ? "Dumbbell Fly" : nil }
        if has("dip", "dips") && !has("bench dip") { return "Dips" }
        if has("skull crusher", "overhead triceps extension", "overhead tricep extension", "triceps extension") && db { return "Overhead Dumbbell Extension" }
        if has("curl") && !has("leg", "wrist") { return cable ? "Cable Curl" : db ? "Dumbbell Curl" : has("barbell", "ez") ? "Barbell Curl" : nil }
        return nil
    }

    /// Best guess for an exercise we don't have, so it shows up in the right place.
    public static func guessMuscle(_ name: String) -> Muscle {
        let n = " \(norm(name)) "
        func has(_ k: String...) -> Bool { k.contains { n.contains(" \($0)") } }
        if has("calf", "calves") { return .calves }
        if has("leg curl", "rdl", "romanian", "good morning", "hamstring", "nordic") { return .hamstrings }
        if has("hip thrust", "glute", "kickback", "abduct") { return .glutes }
        if has("squat", "lunge", "leg press", "leg extension", "step up", "quad") { return .quads }
        if has("crunch", "plank", "ab ", "abs", "sit up", "leg raise", "oblique", "core", "russian twist") { return .core }
        if has("tricep", "pushdown", "skull", "dip") { return .triceps }
        if has("curl") { return .biceps }
        if has("shoulder", "lateral", "overhead press", "military", "raise", "shrug", "upright row", "arnold") { return .shoulders }
        if has("bench", "chest", "fly", "push up", "pec") { return .chest }
        if has("row", "pull", "deadlift", "lat ", "back") { return .back }
        return .core
    }

    public static func guessEquip(_ name: String) -> EquipType {
        let n = " \(norm(name)) "
        if n.contains(" dumbbell") || n.contains(" db ") { return .dumbbell }
        if n.contains(" cable") { return .cable }
        if n.contains(" machine") || n.contains(" smith") || n.contains(" leg press") { return .machine }
        if n.contains(" barbell") || n.contains(" ez bar") || n.contains(" trap bar") { return .barbell }
        if n.contains(" bodyweight") || n.contains(" push up") || n.contains(" pull up") || n.contains(" chin up") { return .bodyweight }
        return .barbell
    }

    // MARK: to a backup

    /// `mapping`: each name in the file → one of our exercise names, or nil to keep it as your own exercise.
    /// `lbs`: whether the weights are in lb (used when the file doesn't say).
    public static func toBackup(_ p: Parsed, mapping: [String: String?], lbs: Bool, now: Int64) -> Backup {
        let inLbs = p.lbs ?? lbs
        func mapped(_ orig: String) -> String? { mapping[orig] ?? nil }
        var seen = Set<String>()
        let custom = p.exercises.filter { mapped($0) == nil && seen.insert($0.trimmingCharacters(in: .whitespaces).lowercased()).inserted }.map {
            BExercise(name: $0.trimmingCharacters(in: .whitespaces), muscle: guessMuscle($0).rawValue, equip: guessEquip($0).rawValue,
                      compound: false, incrementKg: 2.5, custom: true)
        }
        let workouts = p.workouts.map { w -> BWorkout in
            var order: [String: Int] = [:]
            var count: [String: Int] = [:]
            let sets = w.sets.map { s -> BSet in
                let ex = mapped(s.exercise) ?? s.exercise.trimmingCharacters(in: .whitespaces)
                if order[ex] == nil { order[ex] = order.count }
                let i = count[ex, default: 0]
                count[ex] = i + 1
                let kg = inLbs ? s.weight / Units.lbPerKg : s.weight
                return BSet(exercise: ex, order: order[ex]!, index: i, weightKg: (kg * 100).rounded() / 100, reps: s.reps, rir: s.rir,
                            completed: true, targetWeightKg: nil, targetReps: nil, targetRir: nil, superset: nil)
            }
            return BWorkout(startedAt: w.startedAt, finishedAt: w.finishedAt ?? (w.startedAt + 3_600_000), title: w.title, sets: sets, notes: [])
        }
        return Backup(createdAt: now, platform: "import", profile: nil, exercises: custom, workouts: workouts, body: [], feedback: [],
                      routines: [], deleted: [])
    }
}
