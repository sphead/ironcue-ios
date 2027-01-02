import SwiftUI
import AVFoundation
import UIKit
import RepWiseCore

// Our own exercise pictures and videos (App/Resources/Exercise, one dark and one light version of each):
// ex_barbell_bench_press_d.mp4 / _l.mp4 (one rep, loops, no sound) and _d.webp / _l.webp (small still for lists).

@MainActor
enum ExerciseMedia {
    private static let thumbs: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 160; return c }()

    private static func file(_ name: String, _ dark: Bool) -> String { exerciseClipName(I18n.english(name)) + (dark ? "_d" : "_l") }

    static func thumb(_ name: String, dark: Bool) -> UIImage? {
        let f = file(name, dark)
        if let i = thumbs.object(forKey: f as NSString) { return i }
        guard let i = Bundle.main.path(forResource: f, ofType: "webp").flatMap(UIImage.init(contentsOfFile:)) else { return nil }
        let ready = i.preparingForDisplay() ?? i
        thumbs.setObject(ready, forKey: f as NSString)
        return ready
    }

    /// The video in the app, or nil for exercises people added themselves.
    static func video(_ name: String, dark: Bool) -> URL? { Bundle.main.url(forResource: file(name, dark), withExtension: "mp4") }
}

/// Small picture of the exercise; your own exercises get their first letter instead.
struct ExerciseThumb: View {
    let name: String
    var size: CGFloat = 44
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            scheme == .dark ? Color(red: 32 / 255, green: 33 / 255, blue: 38 / 255) : Color(red: 238 / 255, green: 238 / 255, blue: 241 / 255)
            if let img = ExerciseMedia.thumb(name, dark: scheme == .dark) {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                Text(String(name.prefix(1)).uppercased()).font(Typo.headline).foregroundStyle(Brand.muted)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .accessibilityHidden(true)
    }
}

/// The exercise's video: one rep that loops, no sound. It plays only while it is on screen and the app is open;
/// with Reduce Motion or Low Power Mode it is a still picture of the movement. Shows nothing for your own exercises.
struct ExerciseVideo: View {
    let name: String
    var corner: CGFloat = 16
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var seen = false

    var body: some View {
        let dark = scheme == .dark
        if let url = ExerciseMedia.video(name, dark: dark) {
            let still = IronArt.still(reduceMotion)
            LoopVideo(url: url, still: still, playing: seen && phase == .active)
                .id("\(url.lastPathComponent)-\(still)")
                .aspectRatio(1, contentMode: .fit)
                .background(dark ? Color(red: 16 / 255, green: 18 / 255, blue: 22 / 255) : Color(red: 243 / 255, green: 244 / 255, blue: 246 / 255))
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .background(GeometryReader { g in
                    let f = g.frame(in: .global)
                    let on = f.maxY > f.height * 0.15 && f.minY < UIScreen.main.bounds.height - f.height * 0.15
                    Color.clear.onAppear { seen = on }.onChange(of: on) { _, v in seen = v }
                })
                .onDisappear { seen = false }
                .accessibilityElement().accessibilityLabel(tr("Demonstration of {0}", name)).accessibilityAddTraits(.isImage)
        }
    }
}

private struct LoopVideo: UIViewRepresentable {
    let url: URL
    let still: Bool
    let playing: Bool

    func makeUIView(context: Context) -> LoopVideoView { LoopVideoView(url: url, still: still) }
    func updateUIView(_ v: LoopVideoView, context: Context) { v.set(playing: playing) }
    static func dismantleUIView(_ v: LoopVideoView, coordinator: ()) { v.stop() }
}

private final class LoopVideoView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private let still: Bool

    init(url: URL, still: Bool) {
        self.still = still
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        let item = AVPlayerItem(url: url)
        if still {
            player.insert(item, after: nil)
            // The middle of the clip is the far end of the movement.
            player.seek(to: CMTime(seconds: 1.95, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        } else {
            looper = AVPlayerLooper(player: player, templateItem: item)
        }
        let l = layer as? AVPlayerLayer
        l?.player = player
        l?.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { nil }

    func set(playing: Bool) {
        guard !still else { return }
        if playing { if player.rate == 0 { player.play() } } else { player.pause() }
    }

    func stop() {
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        (layer as? AVPlayerLayer)?.player = nil
    }
}
