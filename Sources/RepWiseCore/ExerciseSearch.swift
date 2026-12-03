// Search and filters for the exercise picker (pure, so it's unit-tested). Mirrors ExerciseSearch.kt.

import Foundation

public enum ExerciseSearch {

    /// Lower case, no accents, punctuation as spaces: "Développé-couché" → "developpe couche".
    public static func fold(_ s: String) -> String {
        let plain = s.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        var space = false
        for ch in plain.unicodeScalars {
            if ("a"..."z").contains(ch) || ("0"..."9").contains(ch) {
                out.unicodeScalars.append(ch)
                space = false
            } else if !space && !out.isEmpty {
                out.append(" ")
                space = true
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Exercises matching every filter, sorted by name. Query words must all appear (in any order) in the name
    /// (shown or English), the muscle or the equipment. `myGym` hides equipment your setup doesn't have.
    public static func filter(
        _ exercises: [ExerciseInfo], query: String, muscle: Muscle?, gear: Gear?, myGym: Equipment?
    ) -> [ExerciseInfo] {
        let words = fold(query).split(separator: " ").prefix(6).map(String.init)
        let hits = exercises.filter { e in
            if let muscle, e.muscle != muscle { return false }
            if let gear, e.gear != gear { return false }
            if let myGym, !(myGym.allows(e.equipType) && myGym.allowsGear(e.gear)) { return false }
            if words.isEmpty { return true }
            let hay = fold(e.name + " " + I18n.english(e.name)) + " " + fold(e.muscle.label) + " " + fold(e.gear.label)
            return words.allSatisfy { hay.contains($0) }
        }
        return hits.sorted { fold($0.name) < fold($1.name) }
    }
}
