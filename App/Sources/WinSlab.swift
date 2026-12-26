import SwiftUI
import UIKit
import RepWiseCore

// The slab of iron a win is written on, drawn once as pictures, then only moved and masked. Same on Android (WinSlab.kt).

/// What a slab shows: the win itself, your badges, or your records.
enum SlabPage: Hashable { case win, badges, records }

struct SlabContent: Hashable, Sendable {
    let win: Win, page: SlabPage, hide: Bool
    let badges: [SlabBadge], records: [WinRecord]
}

struct SlabBadge: Hashable, Sendable { let tier: Int, text: String }

/// The still pictures of one slab.
final class SlabArt: @unchecked Sendable {
    let size: CGSize, cold: Image, after: Image, hot: Image, glow: Image, top: CGFloat, bottom: CGFloat
    init(size: CGSize, cold: UIImage, after: UIImage, hot: UIImage, glow: UIImage, top: CGFloat, bottom: CGFloat) {
        self.size = size; self.cold = Image(uiImage: cold); self.after = Image(uiImage: after); self.hot = Image(uiImage: hot); self.glow = Image(uiImage: glow)
        self.top = top; self.bottom = bottom
    }
    var box: CGRect { CGRect(origin: .zero, size: size) }
}

enum Slab {
    private struct Line { let text: String, y: CGFloat, size: CGFloat, big: Bool }
    private struct Medal { let tier: Int, text: String, x: CGFloat, y: CGFloat, side: CGFloat }

    private static func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
    }
    private static func file(_ name: String) -> UIImage? {
        Bundle.main.url(forResource: name, withExtension: "webp").flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0) }
    }
    private static func number(_ s: CGFloat) -> UIFont { UIFont(name: "BarlowCondensed-Bold", size: s) ?? .systemFont(ofSize: s, weight: .bold) }
    private static func heavy(_ s: CGFloat) -> UIFont { UIFont(name: "PlusJakartaSans-ExtraBold", size: s) ?? .systemFont(ofSize: s, weight: .heavy) }
    private static func width(_ t: String, _ f: UIFont) -> CGFloat { (t as NSString).size(withAttributes: [.font: f]).width }

    private static func metal(_ kind: WinKind) -> ([UIColor], [CGFloat]) {
        switch kind {
        case .week: return ([rgb(0xFFF3C0), rgb(0xFFD766), rgb(0xFFB02E), rgb(0xFF8420), rgb(0xFFC04A)], [0, 0.16, 0.5, 0.8, 1])
        case .strength: return ([rgb(0xFFE0A0), rgb(0xFF9A3E), rgb(0xFF5328), rgb(0xD42A3C)], [0, 0.38, 0.78, 1])
        case .badge: return ([rgb(0xFFFFFF), rgb(0xCFD3DA), rgb(0x8E939D), rgb(0xF4F5F7), rgb(0xA9ADB6)], [0, 0.42, 0.5, 0.56, 1])
        }
    }

    /// Text centred on `x`, standing on the line `y`.
    private static func put(_ t: String, _ font: UIFont, x: CGFloat, y: CGFloat, _ extra: [NSAttributedString.Key: Any]) {
        var a = extra; a[.font] = font
        (t as NSString).draw(at: CGPoint(x: x - width(t, font) / 2, y: y - font.ascender), withAttributes: a)
    }

    /// `insetTop` and `insetBottom`: space kept free for the clock at the top and the buttons at the bottom.
    static func build(_ c: SlabContent, size: CGSize, scale: CGFloat, insetTop: CGFloat, insetBottom: CGFloat) -> SlabArt {
        let kind = c.win.kind, w = size.width, h = size.height, pad: CGFloat = 22, room = w - pad * 2
        let top = insetTop + 60, bottom = h - insetBottom
        var lines: [Line] = [], medals: [Medal] = []
        func fit(_ t: String, _ f: (CGFloat) -> UIFont, _ s: CGFloat, _ room: CGFloat) -> CGFloat { let m = width(t, f(s)); return m > room ? s * room / m : s }
        func words(_ t: String, _ y: CGFloat, _ s: CGFloat) { lines.append(Line(text: t, y: y, size: fit(t, heavy, s, room), big: false)) }

        switch c.page {
        case .win where kind == .badge:
            let side = min(w - 90, bottom - top - 130), cy = top + 44 + (bottom - top - 84) / 2
            medals.append(Medal(tier: c.win.tier, text: c.win.medal ?? "", x: w / 2, y: cy, side: side))
            words(c.win.top, top + 20, 17); words(c.win.sub, cy + side / 2 + 36, 28)
        case .win:
            let text = c.hide ? c.win.hiddenLines : c.win.lines
            let sizes = text.map { 100 * room / max(1, width($0, number(100))) }
            let gap: CGFloat = 16, cap: CGFloat = 0.7
            // Capitals with an accent (TERMINÉE) need room above them.
            let above = text.enumerated().map { i, t in i > 0 && t != t.folding(options: .diacriticInsensitive, locale: nil) ? sizes[i] * 0.2 : CGFloat(0) }
            let tall = sizes.reduce(0, +) * cap + gap * CGFloat(text.count - 1) + above.reduce(0, +), space = bottom - top - 84, q = min(1, space / tall)
            var y = top + 44 + (space - tall * q) / 2
            for (i, t) in text.enumerated() { y += (sizes[i] * cap + above[i]) * q; lines.append(Line(text: t, y: y, size: sizes[i] * q, big: true)); y += gap * q }
            words(c.win.top, top + 20, 17); words(c.hide ? c.win.hiddenSub : c.win.sub, y - gap * q + 32, 21)
        case .badges:
            words(tr("My badges"), top + 28, 30)
            let rows = CGFloat((c.badges.count + 1) / 2), side = min(148, room / 2.15, (bottom - top - 60) / 3.05)
            let start = top + 66 + max(0, (bottom - top - 66 - side * 1.05 * rows) / 2)
            for (i, b) in c.badges.enumerated() {
                let alone = i == c.badges.count - 1 && i % 2 == 0
                medals.append(Medal(tier: b.tier, text: b.text, x: w / 2 + (alone ? 0 : i % 2 == 1 ? 0.57 : -0.57) * side, y: start + side * (0.5 + CGFloat(i / 2) * 1.05), side: side))
            }
        case .records:
            words(tr("My records"), top + 28, 30)
            let n = CGFloat(max(1, c.records.count)), step = min(170, (bottom - top - 50) / n), start = top + 60 + max(0, (bottom - top - 50 - step * n) / 2)
            for (i, r) in c.records.enumerated() {
                let y = start + step * CGFloat(i) + step * 0.72, t = c.hide ? r.hidden : r.shown
                lines.append(Line(text: t, y: y, size: fit(t, number, min(120, step * 0.8), room), big: true)); words(r.name, y + 24, 17)
            }
        }

        let format = UIGraphicsImageRendererFormat(); format.scale = scale; format.opaque = false
        let solid = UIGraphicsImageRendererFormat(); solid.scale = scale; solid.opaque = true
        let sheet = file("bar_med")?.cgImage
        let hot = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            for m in medals {
                if let sheet {
                    let s = sheet.width / 5, i = min(4, max(0, m.tier))
                    if let one = sheet.cropping(to: CGRect(x: i * s, y: 0, width: s, height: sheet.height)) {
                        UIImage(cgImage: one).draw(in: CGRect(x: m.x - m.side / 2, y: m.y - m.side / 2, width: m.side, height: m.side))
                    }
                }
                let s = fit(m.text, number, m.side * 0.3, m.side * 0.42)
                g.saveGState(); g.setShadow(offset: .zero, blur: m.side * 0.05, color: rgb(0, 0.7).cgColor)
                put(m.text, number(s), x: m.x - m.side * 0.025, y: m.y + s * 0.33, [.foregroundColor: UIColor.white]); g.restoreGState()
            }
            for l in lines where !l.big { put(l.text, heavy(l.size), x: w / 2, y: l.y, [.foregroundColor: kind == .badge ? UIColor.white : rgb(0xFFE3CF)]) }
            let (colors, stops) = metal(kind)
            let shine = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: stops)
            for l in lines where l.big {
                // Each line on its own layer: white letters, then the metal and its edges only where the letters are.
                let f = number(l.size), edge: UIColor = kind == .week ? rgb(0xA13000, 0.6) : kind == .strength ? rgb(0x5A0A14, 0.6) : rgb(0x30343C, 0.6)
                g.beginTransparencyLayer(auxiliaryInfo: nil)
                put(l.text, f, x: w / 2, y: l.y, [.foregroundColor: UIColor.white])
                g.setBlendMode(.sourceAtop)
                if let shine { g.drawLinearGradient(shine, start: CGPoint(x: 0, y: l.y - l.size * 0.72), end: CGPoint(x: 0, y: l.y), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
                // Stroke width is a share of the font size here, so the edge is the same few points on every size.
                put(l.text, f, x: w / 2, y: l.y + 3, [.strokeColor: edge, .strokeWidth: 700 / l.size, .foregroundColor: UIColor.clear])
                put(l.text, f, x: w / 2, y: l.y - 1, [.strokeColor: kind == .badge ? rgb(0xFFB27A, 0.8) : rgb(0xFFF0C0, 0.4), .strokeWidth: 200 / l.size, .foregroundColor: UIColor.clear])
                g.endTransparencyLayer()
            }
        }

        let dark = file("slab_iron"), base = kind == .week ? file("slab_red") : kind == .strength ? dark : file("slab_steel")
        func ground(_ i: UIImage?) {
            rgb(0x1B1417).setFill(); UIRectFill(CGRect(origin: .zero, size: size))
            if let i { let k = max(w / i.size.width, h / i.size.height); i.draw(in: CGRect(x: 0, y: 0, width: i.size.width * k, height: i.size.height * k)) }
        }
        func logo(_ g: CGContext) {
            let f = heavy(17), name = width("Ironcue", f), x = w / 2 - (34 + name) / 2, y = insetTop + 8
            tile(g, CGRect(x: x, y: y, width: 26, height: 26))
            put("Ironcue", f, x: x + 34 + name / 2, y: y + 19, [.foregroundColor: rgb(0xF3E6E8)])
        }
        let after = UIGraphicsImageRenderer(size: size, format: solid).image { ground(base); logo($0.cgContext) }
        let cold = UIGraphicsImageRenderer(size: size, format: solid).image { ctx in
            ground(kind == .badge ? dark : base)
            // The week's letters are an empty mould you can see before the metal runs in.
            if kind == .week {
                for l in lines where l.big {
                    put(l.text, number(l.size), x: w / 2, y: l.y + 2, [.foregroundColor: rgb(0xFF9AA8, 0.3)])
                    put(l.text, number(l.size), x: w / 2, y: l.y, [.foregroundColor: rgb(0x1C0208, 0.85)])
                }
            }
            logo(ctx.cgContext)
        }
        // The glow: the letters' shadow in the metal's colour, on a small picture.
        let third = CGSize(width: max(1, w / 3), height: max(1, h / 3)), low = UIGraphicsImageRendererFormat(); low.scale = 1; low.opaque = false
        let glow = UIGraphicsImageRenderer(size: third, format: low).image { ctx in
            let g = ctx.cgContext, far: CGFloat = third.width * 2
            g.setShadow(offset: CGSize(width: far, height: 0), blur: 22, color: (kind == .week ? rgb(0xFF9A28) : kind == .strength ? rgb(0xFF5A2C) : rgb(0x8A7466)).cgColor)
            hot.draw(in: CGRect(x: -far, y: 0, width: third.width, height: third.height))
        }
        return SlabArt(size: size, cold: cold, after: after, hot: hot, glow: glow, top: top - 10, bottom: bottom)
    }

    /// The app's mark: a red tile with the white hexagon and two chevrons.
    private static func tile(_ g: CGContext, _ r: CGRect) {
        g.saveGState()
        UIBezierPath(roundedRect: r, cornerRadius: r.width * 0.26).addClip()
        if let s = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(0xE5405A).cgColor, rgb(0x9A1A30).cgColor] as CFArray, locations: nil) { g.drawLinearGradient(s, start: r.origin, end: CGPoint(x: r.maxX, y: r.maxY), options: []) }
        let k = r.width / 108
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + (54 + (x - 54) * 0.8) * k, y: r.minY + (54 + (y - 54) * 0.8) * k) }
        let hex = UIBezierPath()
        for i in 0..<6 { let a = CGFloat(i) * .pi / 3, p = pt(54 + 29 * sin(a), 54 - 29 * cos(a)); if i == 0 { hex.move(to: p) } else { hex.addLine(to: p) } }
        hex.close(); UIColor.white.setFill(); UIColor.white.setStroke(); hex.lineWidth = 4.8 * k; hex.lineJoinStyle = .round; hex.fill(); hex.stroke()
        for (y, color) in [(CGFloat(40), rgb(0xF3A5B2)), (54, rgb(0x9A1A30))] { color.setStroke(); let c = UIBezierPath(); c.move(to: pt(42, y + 12)); c.addLine(to: pt(54, y)); c.addLine(to: pt(66, y + 12)); c.lineWidth = 5.6 * k; c.lineCapStyle = .round; c.lineJoinStyle = .round; c.stroke() }
        g.restoreGState()
    }

    /// The finished slab as a picture for Stories, 1080 × 1920.
    @MainActor static func picture(_ c: SlabContent) -> UIImage? {
        let size = CGSize(width: 360, height: 640), art = build(c, size: size, scale: 3, insetTop: 24, insetBottom: 48), fx = SlabFx(c.win.kind, still: true)
        fx.finish(); fx.t = 9
        let r = ImageRenderer(content: Canvas { g, _ in fx.draw(&g, art) }.frame(width: size.width, height: size.height)); r.scale = 3
        return r.uiImage
    }
}

/// Everything that moves on a slab. `step` moves it on, `draw` paints it. The same code draws the screen and the video.
final class SlabFx {
    private struct Spark { var x, y: CGFloat; let vx: CGFloat; var vy, life: CGFloat; let size: CGFloat }
    private struct Crack { let points: [CGPoint], width, born: CGFloat }
    private struct Piece { let shape: Path, x, y, vx, vy, spin, wait: CGFloat }

    let kind: WinKind, still: Bool
    private(set) var part: CGFloat = 0, done = false, taps = 0
    var t: CGFloat = 0, holding = false, auto = false
    var onDone: () -> Void = {}
    /// A small tap in the hand; true for the big one at the end.
    var onBuzz: (Bool) -> Void = { _ in }
    private var clock: CGFloat = 0, autoAt: CGFloat = 0, shake: CGFloat = 0, at = CGPoint.zero
    private var sparks: [Spark] = [], cracks: [Crack] = [], pieces: [Piece] = []
    private var rubbed = Path(), rubs = 0, cells = Set<Int>()

    init(_ kind: WinKind, still: Bool) { self.kind = kind; self.still = still }
    private func r() -> CGFloat { .random(in: 0..<1) }

    var moving: Bool { holding || auto || !sparks.isEmpty || shake > 0 || (done && t < 3) || (!done && cracks.contains { clock - $0.born < 0.5 }) }

    func press(_ p: CGPoint, _ art: SlabArt) {
        guard !done, !auto else { return }
        at = p
        if still { finish(); return }
        switch kind {
        case .strength: tap(p, art)
        case .badge: holding = true; rub(p, from: p, art)
        case .week: holding = true; onBuzz(false)
        }
    }
    func move(_ p: CGPoint, _ art: SlabArt) { guard holding, !done else { return }; if kind == .badge { rub(p, from: at, art) }; at = p }
    func lift() { holding = false }
    /// Plays by itself: for VoiceOver, and for the video.
    func play(_ art: SlabArt) { guard !done, !auto else { return }; if still { finish() } else { auto = true; at = CGPoint(x: art.size.width / 2, y: art.size.height / 2) } }
    /// Another slab was swiped in: a short flash, no cracks.
    func swap(_ art: SlabArt) { cracks = []; pieces = []; t = still ? 9 : 0.25; burst(26, CGPoint(x: art.size.width / 2, y: art.size.height * 0.4), 340) }

    func finish() { guard !done else { return }; done = true; holding = false; auto = false; t = still ? 9 : 0; onBuzz(true); onDone() }

    private func burst(_ n: Int, _ p: CGPoint, _ force: CGFloat) {
        guard !still else { return }
        for _ in 0..<n where sparks.count < 150 {
            let a = r() * 2 * .pi, f = force * (0.3 + r())
            sparks.append(Spark(x: p.x, y: p.y, vx: cos(a) * f, vy: sin(a) * f - force * 0.4, life: 1, size: 1 + r() * 2))
        }
    }

    private func tap(_ p: CGPoint, _ art: SlabArt) {
        at = p; taps += 1; onBuzz(false); crack(p); burst(26, p, 340); shake = 7
        if taps >= 3 { shatter(art); finish(); celebrate(art) }
    }

    private func crack(_ p: CGPoint) {
        let n = Int.random(in: 6...8)
        for i in 0..<n {
            var a = CGFloat(i) / CGFloat(n) * 6.283 + r() * 0.7, c = p, line = [p]
            for j in 0..<Int.random(in: 9...15) {
                a += (r() - 0.5) * 1.1
                let d = 18 + r() * 26
                c.x += cos(a) * d; c.y += sin(a) * d; line.append(c)
                if r() < 0.22 {
                    var b = a + (r() < 0.5 ? 0.9 : -0.9), e = c, twig = [c]
                    for _ in 0..<4 { b += (r() - 0.5) * 0.9; e.x += cos(b) * 20; e.y += sin(b) * 20; twig.append(e) }
                    cracks.append(Crack(points: twig, width: 2.2, born: clock + CGFloat(j) * 0.014))
                }
            }
            cracks.append(Crack(points: line, width: 4, born: clock))
        }
    }

    private func shatter(_ art: SlabArt) {
        let nx = 5, ny = 8, w = art.size.width, h = art.size.height
        let stepX: CGFloat = w / CGFloat(nx), stepY: CGFloat = h / CGFloat(ny)
        var pts: [[CGPoint]] = []
        for j in 0...ny {
            var row: [CGPoint] = []
            for i in 0...nx {
                // The outer edge stays straight; the rest is uneven.
                let offX: CGFloat = i > 0 && i < nx ? (r() - 0.5) * 0.7 : 0
                let offY: CGFloat = j > 0 && j < ny ? (r() - 0.5) * 0.7 : 0
                row.append(CGPoint(x: (CGFloat(i) + offX) * stepX, y: (CGFloat(j) + offY) * stepY))
            }
            pts.append(row)
        }
        pieces = []
        for j in 0..<ny {
            for i in 0..<nx {
                let q: [CGPoint] = [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
                let cx: CGFloat = (q[0].x + q[1].x + q[2].x + q[3].x) / 4
                let cy: CGFloat = (q[0].y + q[1].y + q[2].y + q[3].y) / 4
                let dx: CGFloat = cx - at.x, dy: CGFloat = cy - at.y
                let d: CGFloat = max(1, hypot(dx, dy))
                var s = Path()
                s.addLines(q.map { CGPoint(x: $0.x - cx, y: $0.y - cy) })
                s.closeSubpath()
                let vx: CGFloat = dx / d * (120 + r() * 200)
                let vy: CGFloat = dy / d * 160 - 160 - r() * 160
                let spin: CGFloat = (r() - 0.5) * 5
                pieces.append(Piece(shape: s, x: cx, y: cy, vx: vx, vy: vy, spin: spin, wait: d / 2600))
            }
        }
    }

    private func rub(_ p: CGPoint, from: CGPoint, _ art: SlabArt) {
        if rubs == 0 || p == from { rubbed.move(to: p); rubbed.addLine(to: CGPoint(x: p.x + 0.1, y: p.y)) } else { rubbed.addLine(to: p) }
        rubs += 1
        let n = max(1, Int((hypot(p.x - from.x, p.y - from.y) / 20).rounded(.up))), tall = art.bottom - art.top, w = art.size.width
        for i in 0...n {
            let u = CGFloat(i) / CGFloat(n), a = from.x + (p.x - from.x) * u, b = from.y + (p.y - from.y) * u
            for cx in 0..<8 {
                for cy in 0..<10 {
                    let mx: CGFloat = (CGFloat(cx) + 0.5) * w / 8, my: CGFloat = art.top + (CGFloat(cy) + 0.5) * tall / 10
                    if hypot(mx - a, my - b) < 46 { cells.insert(cx * 10 + cy) }
                }
            }
        }
        part = min(1, CGFloat(cells.count) / 80 / 0.62)
        let dir = atan2(p.y - from.y, p.x - from.x) + .pi
        for _ in 0..<5 where !still && sparks.count < 150 {
            let a = dir + (r() - 0.5) * 1.1, f = 160 + r() * 330
            sparks.append(Spark(x: p.x, y: p.y, vx: cos(a) * f, vy: sin(a) * f - 60, life: 0.9, size: 1 + r() * 1.6))
        }
        if part >= 1 { finish(); celebrate(art) }
    }

    private func celebrate(_ art: SlabArt) { for i in 0..<9 { burst(kind == .strength ? 6 : 12, CGPoint(x: art.size.width * (0.1 + CGFloat(i) * 0.1), y: art.size.height * 0.4), 430) } }

    func step(_ dt: CGFloat, _ art: SlabArt) {
        let w = art.size.width, h = art.size.height
        clock += dt; if done { t += dt }
        if shake > 0 { shake = shake < 0.5 ? 0 : shake * exp(-7.6 * dt) }
        if !done, auto, kind != .week {
            autoAt += dt
            if kind == .strength {
                if autoAt > 0.3 + CGFloat(taps) * 0.55 { tap(CGPoint(x: w * [0.35, 0.7, 0.5][taps], y: h * [0.35, 0.5, 0.4][taps]), art) }
            } else {
                let q = autoAt * 4.2, i = Int(q), u = q - CGFloat(i)
                let p = CGPoint(x: w * (i % 2 == 1 ? 1 - u : u), y: art.top + (art.bottom - art.top) / 5 * (CGFloat(i) + 0.5))
                if i < 5 { if rubs == 0 { at = p }; rub(p, from: at, art); at = p } else { finish(); celebrate(art) }
            }
        }
        if !done, kind == .week, holding || auto {
            part += dt / 2.3; burst(2, CGPoint(x: at.x, y: level(art)), 200)
            if part >= 1 { finish(); celebrate(art) }
        }
        for i in sparks.indices { sparks[i].x += sparks[i].vx * dt; sparks[i].y += sparks[i].vy * dt; sparks[i].vy += 620 * dt; sparks[i].life -= dt * 1.35 }
        sparks.removeAll { $0.life <= 0 }
    }

    private func level(_ a: SlabArt) -> CGFloat { a.bottom - (a.bottom - a.top) * part }
    private func c(_ hex: UInt32) -> Color { Color(hex: hex) }

    func draw(_ g0: inout GraphicsContext, _ a: SlabArt) {
        var g = g0
        let jolt = done && !still ? max(shake, max(0, 1 - t / 0.35) * 7) : shake
        if jolt > 0 { g.translateBy(x: (r() - 0.5) * jolt, y: (r() - 0.5) * jolt) }
        g.draw(done ? a.after : a.cold, in: a.box)
        if !cracks.isEmpty { paintCracks(g, done ? max(0.15, 1 - t * 1.2) : 1) }
        var add = g; add.blendMode = .plusLighter
        if done {
            let heat: CGFloat = still ? 0.4 : 0.42 + 1.1 * exp(-t * 2.2), much: CGFloat = kind == .week ? 0.8 : kind == .strength ? 1 : 0.5
            var k: CGFloat = heat * much
            while k > 0 { add.opacity = Double(min(1, k)); add.draw(a.glow, in: a.box); k -= 1 }
            g.draw(a.hot, in: a.box)
            if t < 0.5, !still { add.opacity = Double((1 - t * 2) * 0.55); add.fill(Path(a.box), with: .color(kind == .badge ? c(0xCFD6E4) : c(0xFF8A4A))) }
            paintPieces(g, a)
        } else if kind == .week, part > 0 { pour(g, a) } else if kind == .badge, rubs > 0 { polish(g, a) }
        for s in sparks {
            add.opacity = Double(min(1, max(0, s.life)))
            add.stroke(Path { $0.move(to: CGPoint(x: s.x, y: s.y)); $0.addLine(to: CGPoint(x: s.x - s.vx * 0.035, y: s.y - s.vy * 0.035)) },
                       with: .color(s.life > 0.6 ? c(0xFFE9B8) : c(0xFF8A3A)), style: StrokeStyle(lineWidth: s.size, lineCap: .round))
        }
    }

    private func pour(_ g: GraphicsContext, _ a: SlabArt) {
        let w = a.size.width, h = a.size.height, y0 = level(a), k = clock
        func wave(_ x: CGFloat) -> CGFloat {
            let u: CGFloat = x / w, slow: CGFloat = sin(u * 9 + k * 5.9) * 5, fast: CGFloat = sin(u * 17 - k * 4.2) * 3
            return y0 + slow + fast
        }
        var add = g; add.blendMode = .plusLighter
        add.fill(Path(CGRect(x: 0, y: y0 - 70, width: w, height: h - y0 + 70)), with: .linearGradient(
            Gradient(stops: [.init(color: c(0xFF781E).opacity(0), location: 0), .init(color: c(0xFF781E).opacity(0.34), location: 0.25), .init(color: c(0xFF5014).opacity(0.1), location: 1)]),
            startPoint: CGPoint(x: 0, y: y0 - 70), endPoint: CGPoint(x: 0, y: y0 + 240)))
        var top = Path(); top.move(to: CGPoint(x: 0, y: wave(0)))
        for x in stride(from: CGFloat(12), through: w + 12, by: 12) { top.addLine(to: CGPoint(x: x, y: wave(x))) }
        var full = top; full.addLine(to: CGPoint(x: w + 12, y: h)); full.addLine(to: CGPoint(x: 0, y: h)); full.closeSubpath()
        var metal = g; metal.clip(to: full); metal.draw(a.hot, in: a.box)
        var shine = metal; shine.clipToLayer { $0.draw(a.hot, in: a.box) }
        shine.stroke(top, with: .color(c(0xFFFBE0)), lineWidth: 12)
        guard holding || auto else { return }
        let stream = Path { $0.move(to: CGPoint(x: at.x + sin(k * 5) * 4, y: -20)); $0.addQuadCurve(to: CGPoint(x: at.x, y: y0), control: CGPoint(x: at.x + sin(k * 7.7) * 5, y: y0 / 2)) }
        let beat: CGFloat = 1 + sin(k * 16) * 0.08
        let layers: [(CGFloat, Color)] = [(34, c(0xFF6E14).opacity(0.25)), (15, c(0xFF9A2A)), (6, c(0xFFF2B8))]
        for (wide, color) in layers {
            g.stroke(stream, with: .color(color), style: StrokeStyle(lineWidth: wide * beat, lineCap: .round))
        }
    }

    private func polish(_ g: GraphicsContext, _ a: SlabArt) {
        var clean = g
        let path = rubbed
        clean.clipToLayer { m in
            m.stroke(path, with: .color(.black.opacity(0.45)), style: StrokeStyle(lineWidth: 100, lineCap: .round, lineJoin: .round))
            m.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 86, lineCap: .round, lineJoin: .round))
        }
        clean.draw(a.after, in: a.box); clean.draw(a.hot, in: a.box)
        guard holding || auto else { return }
        var add = g; add.blendMode = .plusLighter
        add.fill(Path(ellipseIn: CGRect(x: at.x - 80, y: at.y - 80, width: 160, height: 160)),
                 with: .radialGradient(Gradient(colors: [c(0xFFB060).opacity(0.67), c(0xFFB060).opacity(0)]), center: at, startRadius: 0, endRadius: 80))
    }

    private func paintCracks(_ g0: GraphicsContext, _ strength: CGFloat) {
        var g = g0
        let shown: [(CGFloat, Path)] = cracks.compactMap { k in
            let n = min(k.points.count, 1 + Int(((clock - k.born) / 0.016).rounded(.down)))
            guard n >= 2 else { return nil }
            var p = Path(); p.addLines(Array(k.points[..<n])); return (k.width, p)
        }
        let layers: [(CGFloat, Color, CGFloat)] = [(5, c(0xFF5A1E), 0.22), (1.5, c(0xFF7A2C), 0.95), (0.6, c(0xFFEDB0), 1)]
        for (wide, color, alpha) in layers {
            g.opacity = Double(alpha * strength)
            for (w, p) in shown { g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w * wide, lineCap: .butt, lineJoin: .round)) }
        }
    }

    private func paintPieces(_ g0: GraphicsContext, _ a: SlabArt) {
        guard !pieces.isEmpty else { return }
        if t > 1.5 { pieces = []; return }
        for p in pieces {
            let u = max(0, t - p.wait), fall = p.vy * u + 900 * u * u
            if p.y + fall > a.size.height + 120 { continue }
            var g = g0
            g.translateBy(x: p.x + p.vx * u, y: p.y + fall); g.rotate(by: .radians(Double(p.spin * u))); g.scaleBy(x: 1 + u * 0.25, y: 1 + u * 0.25)
            g.stroke(p.shape, with: .color(c(0xFF8A3A)), lineWidth: 2.5)
            g.clip(to: p.shape)
            g.draw(a.cold, in: CGRect(x: -p.x, y: -p.y, width: a.size.width, height: a.size.height))
        }
    }
}
