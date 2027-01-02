import Foundation
import CryptoKit
import UIKit
import RepWiseCore

/// gzip (RFC 1952) around the system's raw DEFLATE, so backups are the same files Android reads and writes.
enum Gzip {
    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in data { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }

    static func compress(_ data: Data) -> Data? {
        guard let deflated = try? (data as NSData).compressed(using: .zlib) as Data else { return nil }
        var out = Data([0x1F, 0x8B, 0x08, 0, 0, 0, 0, 0, 0, 0xFF])
        out.append(deflated)
        var crc = crc32(data).littleEndian, size = UInt32(truncatingIfNeeded: data.count).littleEndian
        out.append(Data(bytes: &crc, count: 4))
        out.append(Data(bytes: &size, count: 4))
        return out
    }

    /// nil when it isn't a gzip file we can read, or it's larger than `limit` once unpacked.
    static func decompress(_ gz: Data, limit: Int = 30_000_000) -> Data? {
        let b = [UInt8](gz)
        guard b.count >= 18, b[0] == 0x1F, b[1] == 0x8B, b[2] == 8 else { return nil }
        let flags = b[3]
        var i = 10
        if flags & 0x04 != 0 { guard i + 2 <= b.count else { return nil }; i += 2 + (Int(b[i]) | (Int(b[i + 1]) << 8)) }
        if flags & 0x08 != 0 { while i < b.count && b[i] != 0 { i += 1 }; i += 1 }
        if flags & 0x10 != 0 { while i < b.count && b[i] != 0 { i += 1 }; i += 1 }
        if flags & 0x02 != 0 { i += 2 }
        guard i < b.count - 8 else { return nil }
        let size = Int(b[b.count - 4]) | Int(b[b.count - 3]) << 8 | Int(b[b.count - 2]) << 16 | Int(b[b.count - 1]) << 24
        guard size <= limit else { return nil }
        guard let out = try? (Data(b[i..<(b.count - 8)]) as NSData).decompressed(using: .zlib) as Data, out.count <= limit else { return nil }
        return out
    }
}

/// Automatic backup of this iPhone's Ironcue data to the user's account (api.ironcue.app), and restore
/// on a new or reinstalled phone. Same flow as Android's BackupManager: the phone is the main copy;
/// a sync merges in anything newer from the backup (another phone or an earlier install) and uploads the result.
@MainActor
@Observable
final class BackupManager {
    private let defaults = UserDefaults.standard
    weak var model: AppModel?

    private(set) var enabled: Bool
    /// Signed in, and this account hasn't been asked "Back up your workouts?" on this phone yet.
    private(set) var needsChoice: Bool

    private static func needsChoiceNow() -> Bool {
        guard SessionKeychain.token != nil else { return false }
        guard let asked = UserDefaults.standard.string(forKey: "backupAskedFor") else { return true }
        guard !asked.isEmpty, let me = SessionKeychain.userId else { return false }
        return asked != me
    }
    private(set) var running = false
    /// While a backup comes in: how many workouts are in, of how many. nil = not that far yet.
    private(set) var coming: (done: Int, of: Int)?
    /// The last look for a backup failed for lack of a connection.
    private(set) var noConnection = false
    private(set) var lastSyncAt: Date?
    /// Shown in Account when something needs the user (offline, sign in again…).
    private(set) var problem: String?
    /// After a sync that brought workouts in from the backup.
    private(set) var restoredWorkouts = 0
    /// False right after signing in until the first sync has looked for a backup (to restore setup answers).
    private(set) var checked: Bool
    private var pending: Task<Void, Never>?
    private var pendingAt: Date?
    /// A change arrived while a sync was running: run once more when it finishes (never cancel a running sync).
    private var again = false

    init() {
        let last = defaults.double(forKey: "backupLastSyncAt")
        // Never on by itself: only if the user said yes, or was already backing up before this was asked.
        enabled = defaults.object(forKey: "backupEnabled") as? Bool ?? (last > 0)
        needsChoice = Self.needsChoiceNow()
        lastSyncAt = last > 0 ? Date(timeIntervalSince1970: last) : nil
        checked = last > 0
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        defaults.set(on, forKey: "backupEnabled")
        defaults.set(SessionKeychain.userId ?? "", forKey: "backupAskedFor")
        needsChoice = false
        problem = nil
        if on { syncSoon() }
    }

    /// Something changed: back up in a little while (changes in a burst go up together).
    func changed() { syncSoon(after: 20) }

    func syncSoon(after seconds: Double = 0) {
        guard SessionKeychain.token != nil, enabled, model?.account != nil else { return }
        // A sync is uploading right now: let it finish, then go again. Cancelling it here used to abort the
        // upload half-way ("Waiting for a connection") and the next one was skipped, so nothing got backed up.
        if running { again = true; return }
        let at = Date().addingTimeInterval(seconds)
        if let p = pendingAt, p <= at { return }   // an earlier sync is already on its way
        if pendingAt != nil { pending?.cancel() }  // only ever cancel one that is still waiting to start
        pendingAt = at
        pending = Task { [weak self] in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled else { return }
            self?.pendingAt = nil
            // Its own task, so nothing that cancels the wait can cancel the upload.
            await Task { [weak self] in _ = await self?.sync() }.value
        }
    }

    /// Forget the link to the server backup (sign out / account deleted). Data on the phone is kept.
    func reset(forget: Bool = false) {
        pending?.cancel()
        pendingAt = nil
        for k in ["backupLastVersion", "backupLastHash", "backupLastSyncAt"] { defaults.removeObject(forKey: k) }
        lastSyncAt = nil; problem = nil; restoredWorkouts = 0; checked = false
        if forget { defaults.removeObject(forKey: "backupAskedFor") }
        // Another account (or a first sign-in): off until the user answers.
        needsChoice = Self.needsChoiceNow()
        if needsChoice || forget { defaults.removeObject(forKey: "backupEnabled") }
        enabled = !needsChoice && defaults.bool(forKey: "backupEnabled")
    }

    /// "Try again" when there was no connection while looking for a backup on a new phone.
    func lookAgain() { checked = false; noConnection = false; problem = nil; syncSoon() }

    func clearRestoredNotice() { restoredWorkouts = 0 }

    /// Runs one full sync. Returns how many workouts came in from the backup.
    @discardableResult
    func sync() async -> Int {
        guard let token = SessionKeychain.token, enabled, !running, let model, model.account != nil else { return 0 }
        running = true
        again = false
        noConnection = false; coming = nil
        // Keep going for a moment if the app is sent to the background mid-upload.
        let bg = UIApplication.shared.beginBackgroundTask(withName: "ironcue-backup")
        defer {
            if bg != .invalid { UIApplication.shared.endBackgroundTask(bg) }
        }
        var restored = 0
        var issue: String?
        attempts: for _ in 1...3 {
            let lastVersion = defaults.integer(forKey: "backupLastVersion")
            var base = 0
            switch await IroncueAPI.backupMeta(token) {
            case .ok(let meta):
                base = meta?.version ?? 0
                if let meta, meta.version != lastVersion {
                    // A newer backup exists (another phone, or this is a fresh install): merge it in first.
                    switch await IroncueAPI.downloadBackup(token) {
                    case .ok(let (version, gz)):
                        guard let json = Gzip.decompress(gz) else { issue = Self.failed; break attempts }
                        do {
                            let found = try BackupCodec.decodeJSON(json)
                            coming = (0, found.workouts.count)
                            restored += model.mergeBackup(found)
                            coming = (found.workouts.count, found.workouts.count)
                        } catch BackupError.newerVersion {
                            issue = tr("Your backup was made by a newer version of Ironcue. Update the app to restore it.")
                            break attempts
                        } catch {
                            issue = Self.failed; break attempts
                        }
                        base = version
                    case .rejected(let code): issue = Self.rejected(code); break attempts
                    case .offline: issue = Self.offline; break attempts
                    }
                }
            case .rejected(let code): issue = Self.rejected(code); break attempts
            case .offline: issue = Self.offline; break attempts
            }

            var snapshot = model.backupSnapshot()
            let created = snapshot.createdAt
            snapshot.createdAt = 0
            let hash = SHA256.hash(data: BackupCodec.encodeJSON(snapshot, appVersion: "")).map { String(format: "%02x", $0) }.joined()
            if base > 0 && hash == defaults.string(forKey: "backupLastHash") {
                done(base, hash); issue = nil; break attempts   // nothing new to upload
            }
            snapshot.createdAt = created
            guard let gz = Gzip.compress(BackupCodec.encodeJSON(snapshot, appVersion: Self.appVersion)) else { issue = Self.failed; break attempts }
            switch await IroncueAPI.uploadBackup(token, base: base, gz: gz, device: UIDevice.current.model) {
            case .ok(.saved(let v)): done(v, hash); issue = nil; break attempts
            case .ok(.conflict):
                // Another phone uploaded in between: go round again (download, merge, upload).
                defaults.set(-1, forKey: "backupLastVersion"); issue = Self.failed
            case .rejected(let code): issue = Self.rejected(code); break attempts
            case .offline: issue = Self.offline; break attempts
            }
        }
        running = false
        problem = issue
        restoredWorkouts += restored
        checked = true
        if again { again = false; syncSoon(after: 2) }
        return restored
    }

    private func done(_ version: Int, _ hash: String) {
        defaults.set(version, forKey: "backupLastVersion")
        defaults.set(hash, forKey: "backupLastHash")
        let now = Date()
        defaults.set(now.timeIntervalSince1970, forKey: "backupLastSyncAt")
        lastSyncAt = now
    }

    private static var failed: String { tr("Backup didn't finish. It will try again later.") }
    private static var offline: String { tr("Waiting for a connection to back up.") }
    private static func rejected(_ code: Int) -> String { code == 401 ? tr("Sign in again to keep backing up.") : failed }
    private static var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}
