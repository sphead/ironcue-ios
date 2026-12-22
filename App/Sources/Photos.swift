import SwiftUI
import PhotosUI
import ImageIO
import RepWiseCore

/// People's profile photos, by username. Kept in memory only (never written to the phone's storage). Names on screen
/// are asked for together, and a photo that can't be shown is simply the letter circle. Same as Android (Photos.kt).
@MainActor @Observable
final class Photos {
    static let shared = Photos()
    private static let againAfter: TimeInterval = 600
    private static let maxKept = 200
    private var shown: [String: UIImage] = [:]
    @ObservationIgnored private var keys: [String: String] = [:]
    @ObservationIgnored private var askedAt: [String: Date] = [:]
    @ObservationIgnored private var waiting: [String] = []
    @ObservationIgnored private var job: Task<Void, Never>?

    func of(_ username: String?) -> UIImage? { username.flatMap { shown[$0] } }

    func want(_ username: String?) {
        guard let u = username, SessionKeychain.token != nil, !waiting.contains(u) else { return }
        if let at = askedAt[u], Date().timeIntervalSince(at) < Self.againAfter { return }
        waiting.append(u)
        if job == nil {
            job = Task {
                try? await Task.sleep(for: .milliseconds(120))
                while !waiting.isEmpty { await fetch() }
                job = nil
            }
        }
    }

    private func fetch() async {
        let batch = Array(waiting.prefix(50)); waiting.removeFirst(batch.count)
        batch.forEach { askedAt[$0] = Date() }
        guard case .ok(let found) = await SocialAPI.photoKeys(batch) else { batch.forEach { askedAt[$0] = nil }; return }
        for u in batch {
            guard let k = found[u] else { shown[u] = nil; keys[u] = nil; continue }
            if keys[u] == k, shown[u] != nil { continue }
            guard let d = await SocialAPI.photo(k), let img = UIImage(data: d) else { continue }
            if SessionKeychain.token == nil { return }
            if shown.count >= Self.maxKept { shown = [:]; keys = [:]; askedAt = [:] }
            shown[u] = img; keys[u] = k
        }
    }

    /// Your own photo changed: show the new one (or the letter) at once.
    func changed(_ username: String?) {
        guard let u = username else { return }
        askedAt[u] = nil; keys[u] = nil; shown[u] = nil
        want(u)
    }
    func clear() { shown = [:]; keys = [:]; askedAt = [:]; waiting = [] }

    /// Square, 256 px, a JPEG under 55 kB. Drawing it again drops everything but the picture (place, time, phone).
    nonisolated static func small(_ data: Data) -> Data? {
        let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                 kCGImageSourceThumbnailMaxPixelSize: 1024] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, o) else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height), side: CGFloat = 256, k = side / min(w, h)
        if min(w, h) < 32 { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { c in
            UIColor.white.setFill(); c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            UIImage(cgImage: cg).draw(in: CGRect(x: (side - w * k) / 2, y: (side - h * k) / 2, width: w * k, height: h * k))
        }
        for q in [0.85, 0.7, 0.55, 0.4] { if let d = out.jpegData(compressionQuality: q), d.count <= 55_000 { return d } }
        return nil
    }
}

/// Edit profile: nothing is uploaded until a photo is chosen. The system picker hands over that one picture only, so
/// no access to the photo library is asked for. (Apple accounts have no photo to share with apps.)
struct PhotoEditor: View {
    @Environment(AppModel.self) private var model
    @State private var pick: PhotosPickerItem?
    @State private var busy = false
    @State private var note: String?

    var body: some View {
        let me = model.socialProfile
        VStack(spacing: 10) {
            Avatar(name: me?.displayName ?? "?", size: 92, username: me?.username)
            if me?.isPublic == true {
                HStack(spacing: 10) {
                    PhotosPicker(selection: $pick, matching: .images) { Text(tr("Choose a photo")).font(Typo.label) }
                        .buttonStyle(.bordered).tint(Brand.link)
                    if Photos.shared.of(me?.username) != nil {
                        Button(tr("Remove photo")) {
                            busy = true; note = nil
                            Task {
                                if case .failed(let m, _) = await SocialAPI.removePhoto() { note = m } else { Photos.shared.changed(me?.username) }
                                busy = false
                            }
                        }
                        .font(Typo.label).buttonStyle(.borderless).tint(Brand.down)
                    }
                }
                .disabled(busy)
                Text(tr("Everyone who can see your profile sees your photo. Use a picture of yourself, nothing offensive."))
                    .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
            } else {
                Text(tr("Save a public profile first, then you can add a photo.")).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
            }
            if let note { Text(note).font(Typo.small).foregroundStyle(Brand.down).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: pick) { _, item in
            guard let item else { return }
            busy = true; note = nil
            Task {
                let raw = try? await item.loadTransferable(type: Data.self)
                let jpeg = await Task.detached { raw.flatMap(Photos.small) }.value
                if let jpeg {
                    if case .failed(let m, _) = await SocialAPI.setPhoto(jpeg) { note = m } else { Photos.shared.changed(me?.username) }
                } else { note = tr("That picture couldn't be used. Try another one.") }
                pick = nil; busy = false
            }
        }
    }
}
