import AVFoundation
import SwiftUI
import UIKit
import RepWiseCore

/// A short moving card for Stories and Reels: your plate turns into place, or the old number breaks for a record.
/// Made on the phone from the same pictures the app shows; nothing is uploaded. No sound.
enum ShareVideo {
    static let size = CGSize(width: 1080, height: 1920)
    private static let fps: Int32 = 24

    struct Card { let title: String, big: String, unit: String, line: String, user: String? }

    /// The parts that move. Drawn once on the main thread, then used for every frame.
    private struct Parts: @unchecked Sendable { let back: CGImage, face: CGImage?, top: CGImage?, old: CGImage?, new: CGImage? }
    private static let frames = 132

    @MainActor static func make(_ card: Card, plate: PlateInfo, record: PersonalRecord?) async -> URL? {
        func pic<V: View>(_ v: V, _ scale: CGFloat) -> CGImage? { let r = ImageRenderer(content: v); r.scale = scale; return r.cgImage }
        guard let back = pic(Backdrop(card: card), 3) else { return nil }
        let parts: Parts
        if let r = record {
            func num(_ t: String, _ s: some ShapeStyle) -> some View {
                Text(t).font(.custom("BarlowCondensed-Bold", fixedSize: 190)).foregroundStyle(s).lineLimit(1).minimumScaleFactor(0.4).frame(width: 300, height: 260)
            }
            parts = Parts(back: back, face: nil, top: nil, old: pic(num(Units.num(r.previous), IronArt.steel), 3), new: pic(num(Units.num(r.value), IronArt.ember), 3))
        } else {
            parts = Parts(back: back, face: pic(PlateLayer(grooves: plate.grooves, face: true, big: "", small: ""), 3), top: pic(PlateLayer(grooves: [], face: false, big: plate.big, small: plate.unit), 3), old: nil, new: nil)
        }
        return await Task.detached(priority: .userInitiated) {
            await write(frames, picture: { _ in nil }) { c, _, i in
                c.draw(parts.back, in: CGRect(origin: .zero, size: size))
                draw(c, parts, i)
            }
        }.value
    }

    /// The slab of iron playing by itself: the metal runs in, the crust breaks, or the steel is polished.
    @MainActor static func slab(_ content: SlabContent) async -> URL? {
        let art = Slab.build(content, size: CGSize(width: 360, height: 640), scale: 3, insetTop: 24, insetBottom: 48), fx = SlabFx(content.win.kind, still: false)
        fx.play(art)
        let picture: @MainActor (Int) -> CGImage? = { _ in
            fx.step(1 / CGFloat(fps), art)
            let r = ImageRenderer(content: Canvas(opaque: true) { g, _ in fx.draw(&g, art) }.frame(width: 360, height: 640)); r.scale = 3
            return r.cgImage
        }
        return await write(frames, picture: picture) { c, i, _ in if let i { c.draw(i, in: CGRect(origin: .zero, size: size)) } }
    }

    private struct PlateLayer: View {
        let grooves: [Int], face: Bool, big: String, small: String
        var body: some View {
            ZStack {
                Canvas { c, s in if face { PlateView.face(&c, s, grooves, nil) } else { PlateView.rim(&c, s) } }
                if !face { PlateView.Centre(big: big, small: small, side: 290) }
            }
            .frame(width: 290, height: 290)
        }
    }

    /// One frame of the moving part. The page's y goes up here.
    private static func draw(_ c: CGContext, _ p: Parts, _ i: Int) {
        let t = Double(i) / Double(fps), W = size.width, H = size.height
        if let face = p.face, let top = p.top {
            let box = CGRect(x: -435, y: -435, width: 870, height: 870), u = min(1, t / 3), left = pow(1 - u, 3)
            c.saveGState()
            c.translateBy(x: W / 2, y: H - 850)
            c.saveGState(); c.rotate(by: CGFloat(left * 5 * .pi)); c.draw(face, in: box); c.restoreGState()
            c.draw(top, in: box)
            c.restoreGState()
            return
        }
        guard let old = p.old, let new = p.new else { return }
        let box = CGRect(x: W / 2 - 450, y: H - 1240, width: 900, height: 780), hit = 1.1
        if t < hit { c.draw(old, in: t > hit - 0.2 ? box.offsetBy(dx: CGFloat(sin(t * 90)) * 10, dy: 0) : box); return }
        let drop = min(1, (t - hit - 0.4) / 0.5)
        if drop > 0 { c.draw(new, in: box.offsetBy(dx: 0, dy: CGFloat(1 - drop * drop) * 1100)) }
        guard t < hit + 1.6 else { return }
        var dice = Dice(77)
        for y in 0..<4 { for x in 0..<7 { for half in 0..<2 {
            let w = box.width / 7, h = box.height / 4, a = CGPoint(x: box.minX + w * CGFloat(x), y: box.minY + h * CGFloat(y))
            let dx = (dice.next() - 0.5) * 520, spin = (dice.next() - 0.5) * 3.4, u = max(0, t - hit - dice.next() * 0.12)
            c.saveGState()
            c.translateBy(x: a.x + w / 2 + CGFloat(dx * u), y: a.y + h / 2 + CGFloat(180 * u - 1900 * u * u))
            c.rotate(by: CGFloat(spin * u))
            c.translateBy(x: -a.x - w / 2, y: -a.y - h / 2)
            c.beginPath()
            c.addLines(between: half == 0 ? [a, CGPoint(x: a.x + w, y: a.y), CGPoint(x: a.x, y: a.y + h)] : [CGPoint(x: a.x + w, y: a.y), CGPoint(x: a.x + w, y: a.y + h), CGPoint(x: a.x, y: a.y + h)])
            c.closePath(); c.clip()
            c.draw(old, in: box)
            c.restoreGState()
        } } }
    }

    /// `picture` is made first (on the main thread), then `paint` puts it on the frame.
    private static func write(_ frames: Int, picture: @MainActor (Int) -> CGImage?, paint: (CGContext, CGImage?, Int) -> Void) async -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ironcue.mp4")
        try? FileManager.default.removeItem(at: url)
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let W = Int(size.width), H = Int(size.height)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA), kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
        ])
        guard w.canAdd(input) else { return nil }
        w.add(input)
        guard w.startWriting() else { return nil }
        w.startSession(atSourceTime: .zero)
        for i in 0..<frames {
            var tries = 0
            while !input.isReadyForMoreMediaData {
                tries += 1
                if tries > 600 || w.status != .writing { w.cancelWriting(); return nil }
                try? await Task.sleep(for: .milliseconds(10))
            }
            let made = await picture(i)
            let ok: Bool = autoreleasepool {
                guard let pool = adaptor.pixelBufferPool else { return false }
                var buffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                guard let b = buffer else { return false }
                CVPixelBufferLockBaseAddress(b, [])
                defer { CVPixelBufferUnlockBaseAddress(b, []) }
                guard let c = CGContext(data: CVPixelBufferGetBaseAddress(b), width: W, height: H, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b),
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
                c.interpolationQuality = .high
                paint(c, made, i)
                return adaptor.append(b, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
            }
            if !ok { w.cancelWriting(); return nil }
        }
        input.markAsFinished()
        await w.finishWriting()
        return w.status == .completed ? url : nil
    }

    /// Everything that doesn't move, at 360 × 640 (drawn three times as big).
    private struct Backdrop: View {
        let card: Card
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Ironcue").font(Typo.jakarta(19, .heavy))
                    Spacer()
                    if let u = card.user { Text("@" + u).font(Typo.jakarta(14, .bold)).lineLimit(1) }
                }
                .padding(.top, 60)
                Spacer()
                Text(card.title).font(Typo.jakarta(20, .bold)).lineLimit(2)
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(card.big).font(Typo.number(80)).lineLimit(1).minimumScaleFactor(0.5)
                    Text(card.unit).font(Typo.number(30))
                }
                Text(card.line).font(Typo.jakarta(14, .bold)).lineLimit(2).padding(.top, 14)
                Text("ironcue.app").font(Typo.jakarta(13)).foregroundStyle(Color(hex: 0xF0CDD3)).padding(.top, 2).padding(.bottom, 56)
            }
            .foregroundStyle(.white).padding(.horizontal, 28)
            .frame(width: 360, height: 640, alignment: .leading)
            .background {
                ZStack {
                    Color(hex: 0x1D090E)
                    RadialGradient(colors: [Color(hex: 0x8C2435), Color(hex: 0x3A0F1A).opacity(0.75), .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 330)
                }
            }
            .environment(\.colorScheme, .light)
        }
    }
}

/// "Share video": makes the clip, then opens the share sheet.
struct ShareVideoButton: View {
    let celebration: Celebration
    let plate: PlateInfo
    let user: String?
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        Button {
            guard !busy else { return }
            busy = true
            Task {
                let url = await ShareVideo.make(card, plate: plate, record: record)
                busy = false
                if let url { ImageShare.present(video: url) } else { failed = true }
            }
        } label: {
            HStack(spacing: 8) {
                if busy { ProgressView() }
                Text(busy ? tr("Making your video…") : tr("Share video")).font(Typo.bodyBold)
            }
            .foregroundStyle(Brand.ink).frame(maxWidth: .infinity, minHeight: 48)
            .background(Brand.line, in: RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(busy)
        .alert(tr("Couldn't make the video. Try again, or share the image."), isPresented: $failed) { Button(tr("OK"), role: .cancel) {} }
    }

    private var record: PersonalRecord? { celebration.records.first { $0.kind == .heaviest } }
    private var card: ShareVideo.Card {
        ShareVideo.Card(title: record?.name ?? celebration.share.title,
                        big: record.map { Units.num($0.value) } ?? plate.big, unit: record == nil ? plate.unit : Units.label,
                        line: record.map { tr("{0} more than your best", Units.w($0.value - $0.previous)) } ?? [plate.thing, celebration.share.subtitle].compactMap { $0 }.joined(separator: " · "), user: user)
    }
}
