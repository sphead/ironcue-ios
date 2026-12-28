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

/// Where a photo is on its way to the profile (approved Dec 27). Same as Android (Photos.kt).
enum PhotoStep {
    case idle, checking(UIImage), up(UIImage)
    /// The check found nudity. Kept on the phone only, for "ask us to look".
    case refused(Data)
    case waiting(UIImage?)
    case noCheck(Data)
    /// A person looked and said no.
    case declined

    var isIdle: Bool { if case .idle = self { true } else { false } }
    var isChecking: Bool { if case .checking = self { true } else { false } }
    var image: UIImage? { switch self { case .checking(let i), .up(let i): i; case .waiting(let i): i; default: nil } }

    init(_ a: SocialAPI.PhotoAnswer, _ jpeg: Data, _ img: UIImage) {
        self = switch a { case .up: .up(img); case .review: .waiting(img); case .nudity: .refused(jpeg); case .noCheck: .noCheck(jpeg) }
    }
}

/// Edit profile: nothing is uploaded until a photo is chosen, and nobody else sees it before it's checked. The system
/// picker hands over that one picture only, so no access to the photo library is asked for.
struct PhotoEditor: View {
    @Environment(AppModel.self) private var model
    @State private var pick: PhotosPickerItem?
    @State private var busy = false
    @State private var note: String?
    @State private var step = PhotoStep.idle

    var body: some View {
        let me = model.socialProfile
        PhotoSteps(step: step, busy: busy, note: note, name: me?.displayName ?? "?", username: me?.username, isPublic: me?.isPublic == true, pick: $pick,
                   onRemove: remove, onAsk: { if case .refused(let d) = step { Task { await send(d, ask: true) } } }, onRetry: { if case .noCheck(let d) = step { Task { await send(d) } } })
            .task(id: me?.username) {
                // One that was still waiting when you left (or that a person said no to).
                guard me?.username != nil, step.isIdle, case .ok(let s) = await SocialAPI.photoState(), step.isIdle else { return }
                if s.state == "declined" { step = .declined }
                else if s.state == "waiting" {
                    var img: UIImage?
                    if let k = s.key, let d = await SocialAPI.photo(k) { img = UIImage(data: d) }
                    if step.isIdle { step = .waiting(img) }
                }
            }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                pick = nil
                guard !busy else { return }
                busy = true; note = nil
                Task {
                    let raw = try? await item.loadTransferable(type: Data.self)
                    let jpeg = await Task.detached { raw.flatMap(Photos.small) }.value
                    busy = false
                    if let jpeg { await send(jpeg) } else { note = tr("That picture couldn't be used. Try another one.") }
                }
            }
    }

    private func send(_ jpeg: Data, ask: Bool = false) async {
        guard !busy, let img = UIImage(data: jpeg) else { return }
        busy = true; note = nil
        let before = step
        step = .checking(img)
        switch await SocialAPI.setPhoto(jpeg, ask: ask) {
        case .ok(let a):
            step = PhotoStep(a, jpeg, img)
            if a == .up { Photos.shared.changed(model.socialProfile?.username) }
        case .failed(let m, _): step = before; note = m   // couldn't be sent: "ask us to look" stays where it was
        }
        busy = false
    }

    private func remove() {
        busy = true; note = nil
        Task {
            if case .failed(let m, _) = await SocialAPI.removePhoto() { note = m } else { Photos.shared.changed(model.socialProfile?.username); step = .idle }
            busy = false
        }
    }
}

/// The photo, what's happening to it, and what you can do.
struct PhotoSteps: View {
    let step: PhotoStep
    let busy: Bool
    let note: String?
    let name: String
    let username: String?
    let isPublic: Bool
    @Binding var pick: PhotosPickerItem?
    let onRemove: () -> Void, onAsk: () -> Void, onRetry: () -> Void

    private var words: (String, String)? {
        switch step {
        case .idle: nil
        case .checking: (tr("Checking your photo"), tr("This takes a few seconds. Only you can see it for now."))
        case .up: (tr("Your photo is up"), tr("Everyone who can see your profile sees it."))
        case .refused: (tr("We can't use this photo"), tr("It looks like it shows nudity. It wasn't saved, and nobody else saw it.") + "\n" + tr("Shirtless is fine for men. Women need a top, like a sports bra."))
        case .waiting: (tr("We'll take a look"), tr("Someone on our side checks it. Until then, only you and the person checking can see it."))
        case .noCheck: (tr("We couldn't check your photo"), tr("Your profile hasn't changed. Please try again in a moment."))
        case .declined: (tr("We looked at your photo"), tr("It can't be used on Ironcue. Please choose another one."))
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            picture
            if isPublic {
                if let words {
                    VStack(spacing: 6) {
                        Text(words.0).font(Typo.jakarta(20, .heavy, relativeTo: .title3)).foregroundStyle(Brand.ink)
                        Text(words.1).font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
                }
                buttons.disabled(busy)
            } else {
                Text(tr("Save a public profile first, then you can add a photo.")).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
            }
            if let note { Text(note).font(Typo.small).foregroundStyle(Brand.down).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: words?.0) { _, w in if let w { AccessibilityNotification.Announcement(w).post() } }
    }

    private var picture: some View {
        let side: CGFloat = step.isIdle ? 92 : 148
        return ZStack {
            if step.isChecking { Turning() }
            if let img = step.image {
                Image(uiImage: img).resizable().scaledToFill().frame(width: side, height: side).clipShape(Circle())
                    .opacity({ if case .waiting = step { 0.55 } else { 1 } }()).accessibilityLabel(tr("Your photo"))
            } else { Avatar(name: name, size: side, username: username) }
        }
        .frame(width: step.isIdle ? 92 : 168, height: step.isIdle ? 92 : 168)
        .overlay(alignment: .bottomTrailing) {
            if case .up = step { badge("checkmark", 0x1F7A4D) } else if case .waiting = step { badge("clock", 0x8A5A12) }
        }
    }

    private func badge(_ icon: String, _ color: UInt32) -> some View {
        Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(.white).frame(width: 36, height: 36)
            .background(Color(light: color, dark: color), in: Circle()).padding(4).background(Brand.page, in: Circle()).padding(8).accessibilityHidden(true)
    }

    @ViewBuilder private var buttons: some View {
        switch step {
        case .idle:
            HStack(spacing: 10) {
                PhotosPicker(selection: $pick, matching: .images) { Text(tr("Choose a photo")).font(Typo.label) }.buttonStyle(.bordered).tint(Brand.link)
                if Photos.shared.of(username) != nil { Button(tr("Remove photo"), action: onRemove).font(Typo.label).buttonStyle(.borderless).tint(Brand.down) }
            }
            Text(tr("Everyone who can see your profile sees your photo. Use a picture of yourself, nothing offensive."))
                .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
        case .checking: EmptyView()
        case .up, .waiting:
            choose(main: false)
            link(tr("Remove photo"), Brand.down, onRemove)
        case .refused:
            choose(main: true)
            link(tr("Think we got it wrong? Ask us to look"), Brand.link, onAsk)
        case .noCheck:
            BigButton(tr("Try again"), action: onRetry)
            PhotosPicker(selection: $pick, matching: .images) { Text(tr("Choose another photo")).font(Typo.bodyBold).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Brand.link)
        case .declined: choose(main: true)
        }
    }

    private func choose(main: Bool) -> some View {
        PhotosPicker(selection: $pick, matching: .images) {
            Text(tr("Choose another photo")).font(Typo.jakarta(16, .heavy)).foregroundStyle(main ? Color.white : Brand.ink).frame(maxWidth: .infinity, minHeight: 54)
                .background(main ? Brand.blue : .clear, in: RoundedRectangle(cornerRadius: 17))
                .overlay { if !main { RoundedRectangle(cornerRadius: 17).stroke(Brand.edge) } }.contentShape(Rectangle())
        }
        .buttonStyle(SquishStyle())
    }

    private func link(_ t: String, _ c: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Text(t).font(Typo.bodyBold).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(c)
    }
}

/// The ring around a photo while it's being checked. Stands still with Reduce Motion.
private struct Turning: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        // Worked out from the clock, so nothing else on the page can join the animation.
        TimelineView(.animation(paused: still)) { t in
            let turn = still ? 0 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360
            ZStack {
                Circle().stroke(Brand.line, lineWidth: 5)
                Circle().trim(from: 0, to: 0.3).stroke(Brand.link, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(turn - 90))
            }
        }
        .padding(3).accessibilityHidden(true)
    }
}
