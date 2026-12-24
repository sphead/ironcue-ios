import Foundation
import CryptoKit

/// Your own profile page, kept on this phone so the You tab opens at once (and offline), then refreshed quietly.
/// Only ever your own page. The file is protected by iOS, left out of phone backups, belongs to one sign-in, and is
/// deleted when you sign out or delete your account.
@MainActor
enum MyPage {
    private static var page: SocialAPI.UserPage?
    private static var profile: SocialAPI.Profile?
    private static var raw: [String: Any] = [:]
    private static var loadedFor: String?
    private static let maxBytes = 2_000_000

    private static var file: URL? {
        guard let dir = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
        return dir.appendingPathComponent("my_page.json")
    }

    /// Ties the file to this sign-in without keeping the token itself.
    private static var owner: String? {
        SessionKeychain.token.map { SHA256.hash(data: Data($0.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() }
    }

    private static func load() {
        guard let me = owner else { page = nil; profile = nil; raw = [:]; loadedFor = nil; return }
        if loadedFor == me { return }
        page = nil; profile = nil; raw = [:]; loadedFor = me
        guard let file, let d = try? Data(contentsOf: file), d.count <= maxBytes,
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return }
        guard o["owner"] as? String == me else { try? FileManager.default.removeItem(at: file); return }
        raw = o
        profile = (o["profile"] as? [String: Any]).flatMap(SocialAPI.profile)
        page = (o["page"] as? [String: Any]).flatMap(SocialAPI.userPage)
        if page?.mine != true { page = nil }
    }

    /// The last page you saw, when it's yours.
    static func saved(_ username: String) -> SocialAPI.UserPage? { load(); return page?.username == username ? page : nil }
    static func savedProfile() -> SocialAPI.Profile? { load(); return profile }

    static func keep(page o: [String: Any], token: String?) {
        guard token == SessionKeychain.token, let p = SocialAPI.userPage(o), p.mine else { return }
        load(); page = p; raw["page"] = o; write()
    }

    static func keep(profile o: [String: Any]?, token: String?) {
        guard token == SessionKeychain.token else { return }
        load()
        profile = o.flatMap(SocialAPI.profile)
        raw["profile"] = o
        if profile == nil || profile?.username != page?.username { page = nil; raw["page"] = nil }
        write()
    }

    private static func write() {
        guard let me = owner, var f = file else { return }
        raw["owner"] = me
        guard JSONSerialization.isValidJSONObject(raw), let d = try? JSONSerialization.data(withJSONObject: raw), d.count <= maxBytes else { return }
        try? d.write(to: f, options: [.atomic, .completeFileProtection])
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? f.setResourceValues(v)
    }

    /// Signing out or deleting the account.
    static func clear() {
        page = nil; profile = nil; raw = [:]; loadedFor = nil
        if let file { try? FileManager.default.removeItem(at: file) }
    }
}
