import SwiftUI
import RepWiseCore

/// The user's bar and plates, kept on the phone.
enum PlatePrefs {
    private static let key = "plateSetup"

    static func load() -> PlateSetup {
        guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(PlateSetup.self, from: d) else { return PlateSetup() }
        return s
    }

    static func save(_ s: PlateSetup) {
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: key)
        Plates.setup = s
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        Plates.setup = PlateSetup()
    }
}

