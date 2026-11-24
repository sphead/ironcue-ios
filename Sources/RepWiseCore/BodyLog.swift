import Foundation

/// What can be logged on the Body screen. Stored in kg, cm or %; shown in the user's units. Same as Android BodyLog.kt.
public enum BodyMetric: String, Codable, CaseIterable, Sendable {
    case weight = "WEIGHT", bodyFat = "BODY_FAT", waist = "WAIST", chest = "CHEST", hips = "HIPS", arms = "ARMS", thighs = "THIGHS"

    public enum Kind: Sendable { case mass, length, percent }

    public var kind: Kind {
        switch self {
        case .weight: return .mass
        case .bodyFat: return .percent
        default: return .length
        }
    }

    public var label: String {
        switch self {
        case .weight: return tr("Bodyweight")
        case .bodyFat: return tr("Body fat")
        case .waist: return tr("Waist")
        case .chest: return tr("Chest")
        case .hips: return tr("Hips")
        case .arms: return tr("Arms")
        case .thighs: return tr("Thighs")
        }
    }

    /// Unit shown next to values: kg/lb, cm/in or %. Pound users get inches.
    public func unit(lbs: Bool = Units.lbs) -> String {
        switch kind {
        case .mass: return lbs ? "lb" : "kg"
        case .length: return lbs ? "in" : "cm"
        case .percent: return "%"
        }
    }

    public func toDisplay(_ stored: Double, lbs: Bool = Units.lbs) -> Double {
        switch kind {
        case .mass: return lbs ? stored * Units.lbPerKg : stored
        case .length: return lbs ? stored / BodyLog.cmPerIn : stored
        case .percent: return stored
        }
    }

    public func fromDisplay(_ shown: Double, lbs: Bool = Units.lbs) -> Double {
        switch kind {
        case .mass: return lbs ? shown * Units.kgPerLb : shown
        case .length: return lbs ? shown * BodyLog.cmPerIn : shown
        case .percent: return shown
        }
    }

    /// Sensible range for what someone types (stored units), to catch typos.
    public var validStored: ClosedRange<Double> {
        switch self {
        case .weight: return 25...350
        case .bodyFat: return 2...70
        default: return 10...250
        }
    }
}

public struct BodyEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: Int64
    public var metric: BodyMetric
    public var value: Double
    public var takenAt: Int64
    public init(id: Int64, metric: BodyMetric, value: Double, takenAt: Int64) {
        self.id = id; self.metric = metric; self.value = value; self.takenAt = takenAt
    }
}

public enum BodyLog {
    public static let cmPerIn = 2.54
    static let day: Int64 = 86_400_000

    public static func format(_ metric: BodyMetric, _ stored: Double, lbs: Bool = Units.lbs) -> String {
        let v = (metric.toDisplay(stored, lbs: lbs) * 10).rounded() / 10
        let n = v == v.rounded(.down) ? String(Int64(v)) : String(v)
        return metric.kind == .percent ? "\(n)%" : "\(n) \(metric.unit(lbs: lbs))"
    }

    public static func series(_ entries: [BodyEntry], _ metric: BodyMetric) -> [BodyEntry] {
        entries.filter { $0.metric == metric }.sorted { $0.takenAt < $1.takenAt }
    }

    public static func latest(_ entries: [BodyEntry], _ metric: BodyMetric) -> BodyEntry? {
        entries.filter { $0.metric == metric }.max { $0.takenAt < $1.takenAt }
    }

    /// Change from the entry closest to `days` ago up to the latest one (stored units), or nil with too little data.
    public static func change(_ entries: [BodyEntry], _ metric: BodyMetric, days: Int, now: Int64) -> Double? {
        let s = series(entries, metric)
        guard s.count >= 2, let last = s.last else { return nil }
        let target = now - Int64(days) * day
        guard let past = s.dropLast().min(by: { abs($0.takenAt - target) < abs($1.takenAt - target) }),
              last.takenAt - past.takenAt >= day else { return nil }
        return last.value - past.value
    }
}
