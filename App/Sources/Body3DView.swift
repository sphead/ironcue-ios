import SwiftUI
import SceneKit
import CoreMotion
import RepWiseCore

/// One body in a `Body3DView`: the man or the woman, from the front or the back, with its own colours if given.
struct BodySlot: Hashable {
    var female: Bool
    var back = false
    /// This body's own depths (e.g. a crew member's week). Nil = the view's `heat`.
    var heat: [String: Double]? = nil
}

/// The 3D muscle bodies (Meshy man and woman, faces smoothed; approved Dec 13). Drag left or right to turn them; up
/// and down still scrolls the page. Worked muscles take your colour in three shades by sets; `fixed` colours a group
/// outright (recovery, "behind"). Each group has a thin line cut along its border. Bodies and
/// muscle map are Ironcue's own (Meshy bodies Dec 19, map from body landmarks). Same as Android (Body3D.kt).
///
/// Motions: groups fill in one by one when shown (and on `replay`); big groups with nothing yet pulse gently; a tap
/// names the muscle; tilting the phone turns the bodies a little. Reduce Motion keeps it still.
struct Body3DView: UIViewRepresentable {
    var slots: [BodySlot]
    var heat: [String: Double] = [:]
    var fixed: [String: UIColor] = [:]
    var pulse: Set<String> = []
    var replay: Int = 0
    /// Colours show at once when the view opens; only a change of `replay` fills them in one by one.
    /// The screen after a workout passes true to fill in as it opens.
    var fillOnOpen = false
    /// Tap zoom (approved Dec 19): the camera eases in on this group and the others dim. nil = whole bodies.
    var focus: String? = nil
    /// Bumped to turn to the front (even) or back (odd).
    var facing: Int = 0
    var highlight: String? = nil
    var accent: UIColor
    var reduceMotion = false
    var label = tr("Muscles this week")
    /// The muscle group tapped (nil = tapped beside the bodies).
    var onTap: (String?) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class LaidOutView: SCNView {
        var onLayout: (CGSize) -> Void = { _ in }
        override func layoutSubviews() { super.layoutSubviews(); onLayout(bounds.size) }
    }

    func makeUIView(context: Context) -> SCNView {
        let v = LaidOutView()
        v.onLayout = { [weak c = context.coordinator] size in c?.body.fit(size) }
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.isPlaying = true
        v.preferredFramesPerSecond = 60
        v.allowsCameraControl = false
        v.scene = context.coordinator.scene
        v.pointOfView = context.coordinator.camera
        v.delegate = context.coordinator
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        v.isAccessibilityElement = true
        v.accessibilityTraits = .image
        context.coordinator.view = v
        return v
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) { coordinator.stop() }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.onTap = onTap
        c.reduceMotion = reduceMotion
        c.setSlots(slots)
        c.update(heat: heat, fixed: fixed.mapValues(BodyScene.rgb), pulse: pulse, replay: replay, fillOnOpen: fillOnOpen, highlight: highlight, accent: BodyScene.rgb(accent))
        if c.facing != facing { c.facing = facing; c.turn(toBack: facing % 2 == 1) }
        c.setFocus(focus)
        v.accessibilityLabel = label
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        weak var view: SCNView?
        let body = BodyScene()
        var scene: SCNScene { body.scene }
        var camera: SCNNode { body.camera }
        var facing = 0
        var onTap: (String?) -> Void = { _ in }
        var reduceMotion = false
        // Turning: angle, velocity (radians per frame), and where to settle when turned with the buttons.
        private var angle: Float = 0, velocity: Float = 0, target: Float? = nil, dragging = false
        private var slots: [BodySlot] = []
        private var heat: [String: Double] = [:], fixed: [String: BodyMaps.RGB] = [:], pulse: Set<String> = [], replay = -1
        private var highlight: String?, accent = BodyMaps.RGB(0.23, 0.51, 0.96)
        private var revealed = BodyMaps.groups.count, revealStart: CFTimeInterval = 0
        private var link: CADisplayLink?
        private let motion = CMMotionManager()
        private var tilt: Float = 0
        private var focus: String?, zoom: Float = 0
        static let backGroups: Set<String> = ["upperback", "back", "glutes", "legsback", "armsback", "calves"]

        func setFocus(_ g: String?) {
            guard g != focus else { return }
            let was = focus
            focus = g
            if slots.count == 1 {
                if let g { turn(toBack: Self.backGroups.contains(g)) } else if was != nil { turn(toBack: facing % 2 == 1) }
            }
            if reduceMotion { zoom = g == nil ? 0 : 1 }
            paint(phase: 0)
        }

        func setSlots(_ s: [BodySlot]) {
            guard s.map({ [$0.female, $0.back] }) != slots.map({ [$0.female, $0.back] }) else { slots = s; return }
            slots = s; body.build(s); body.fit(view?.bounds.size ?? CGSize(width: 1, height: 1))
            paint(phase: 0)
        }

        func update(heat: [String: Double], fixed: [String: BodyMaps.RGB], pulse: Set<String>, replay: Int, fillOnOpen: Bool, highlight: String?, accent: BodyMaps.RGB) {
            let changed = heat != self.heat || fixed != self.fixed || pulse != self.pulse || replay != self.replay || highlight != self.highlight || accent != self.accent
            guard changed else { paint(phase: 0); return }
            let playFill = replay != self.replay && (self.replay != -1 || fillOnOpen)
            self.heat = heat; self.fixed = fixed; self.pulse = pulse; self.highlight = highlight; self.accent = accent; self.replay = replay
            if playFill && !reduceMotion { revealed = 0; revealStart = CACurrentMediaTime() }
            startLinkIfNeeded()
            paint(phase: 0)
            startTilt()
        }

        func stop() { link?.invalidate(); link = nil; motion.stopDeviceMotionUpdates() }

        private func startLinkIfNeeded() {
            guard link == nil, revealed < BodyMaps.groups.count || (!pulse.isEmpty && !reduceMotion) else { return }
            let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            l.add(to: .main, forMode: .common)
            link = l
        }

        @objc private func tick(_ l: CADisplayLink) {
            if revealed < BodyMaps.groups.count {
                revealed = min(BodyMaps.groups.count, Int((CACurrentMediaTime() - revealStart) / 0.11))
            }
            let pulsing = !pulse.isEmpty && !reduceMotion
            paint(phase: pulsing ? (sin(CACurrentMediaTime() * 2 * .pi / 1.8) + 1) / 2 : 0)
            if revealed >= BodyMaps.groups.count && !pulsing { l.invalidate(); link = nil }
        }

        private func startTilt() {
            guard !reduceMotion, motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
            motion.deviceMotionUpdateInterval = 1.0 / 30
            motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
                guard let self, let g = m?.gravity else { return }
                // Tilt for depth: up to about 7 degrees, eased.
                let want = Float(max(-1, min(1, g.x))) * 0.12
                self.tilt += (want - self.tilt) * 0.15
            }
        }

        private func paint(phase: Double) {
            let shown = revealed >= BodyMaps.groups.count ? nil : Set(BodyScene.order.prefix(revealed))
            for (i, s) in slots.enumerated() where i < body.materials.count {
                var p = BodyMaps.palette(heat: s.heat ?? heat, fixed: fixed, accent: accent, shown: shown, pulse: pulse, phase: phase, highlight: highlight)
                if let f = focus {
                    // The others dim while one muscle is zoomed.
                    let dim = BodyMaps.RGB(0.12, 0.13, 0.16)
                    for row in [0, 2] { for j in 3..<min(16, BodyMaps.slots.count) where BodyMaps.slots[j] != f { p[row][j] = p[row][j].mix(dim, 0.6) } }
                }
                body.materials[i].diffuse.contents = BodyScene.image(p)
            }
        }

        /// Tap a muscle: the group of the triangle under the finger.
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let hit = v.hitTest(g.location(in: v), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue, .categoryBitMask: 1]).first
            onTap(hit.flatMap { body.group(node: $0.node, face: $0.faceIndex) })
        }

        func turn(toBack: Bool) {
            let full = Float.pi * 2
            target = toBack ? (((angle - .pi) / full).rounded() * full + .pi) : (angle / full).rounded() * full
            velocity = 0
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let v = view else { return }
            switch g.state {
            case .began: dragging = true; target = nil; velocity = 0
            case .changed:
                let dx = Float(g.translation(in: v).x); g.setTranslation(.zero, in: v)
                velocity = dx * 0.012; angle += velocity
            default:
                dragging = false
                velocity = Float(g.velocity(in: v).x) * 0.012 / 60
            }
        }

        /// Only horizontal drags turn the bodies; vertical ones scroll the page.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer, let v = view else { return true }
            let vel = p.velocity(in: v)
            return abs(vel.x) > abs(vel.y)
        }

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            if !dragging {
                if let t = target {
                    angle += (t - angle) * 0.12
                    if abs(t - angle) < 0.001 { angle = t; target = nil }
                } else if abs(velocity) > 0.0005 {
                    angle += velocity; velocity *= 0.94
                }
            }
            body.turn(angle + tilt)
            let want: Float = focus == nil ? 0 : 1
            zoom = reduceMotion ? want : zoom + (want - zoom) * 0.14
            body.aim(focus: focus, zoom: zoom)
        }
    }
}

/// The bodies' scene: shared by the live view and still pictures (share image).
final class BodyScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private(set) var materials: [SCNMaterial] = []
    private var nodes: [(node: SCNNode, model: Model, back: Bool)] = []
    private var fitted = CGSize.zero, count = 0
    /// The order the groups fill in.
    static let order = ["chest", "shoulders", "arms", "core", "legs", "calves", "armsback", "upperback", "back", "glutes", "legsback"]

    init() {
        camera.camera = SCNCamera(); camera.camera?.fieldOfView = 22; camera.camera?.zNear = 0.1; camera.camera?.zFar = 50
        scene.rootNode.addChildNode(camera)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 520
        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .directional; key.light?.intensity = 700
        key.eulerAngles = SCNVector3(-0.55, 0.45, 0)
        let fill = SCNNode(); fill.light = SCNLight(); fill.light?.type = .directional; fill.light?.intensity = 260
        fill.eulerAngles = SCNVector3(-0.3, -0.7, 0)
        let back = SCNNode(); back.light = SCNLight(); back.light?.type = .directional; back.light?.intensity = 380
        back.light?.color = UIColor(red: 0.8, green: 0.86, blue: 1, alpha: 1)
        back.eulerAngles = SCNVector3(-0.4, .pi - 0.5, 0)
        [amb, key, fill, back].forEach(scene.rootNode.addChildNode)
    }

    func build(_ slots: [BodySlot]) {
        nodes.forEach { $0.node.removeFromParentNode() }
        nodes = []; materials = []
        let gap: Float = 0.95
        for (i, s) in slots.enumerated() {
            guard let m = Model.load(female: s.female) else { continue }
            let geo = m.geometry.copy() as! SCNGeometry
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.magnificationFilter = .nearest; mat.diffuse.minificationFilter = .nearest; mat.diffuse.mipFilter = .none
            mat.diffuse.wrapS = .clamp; mat.diffuse.wrapT = .clamp
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.categoryBitMask = 1
            let x = (Float(i) - Float(slots.count - 1) / 2) * gap
            n.position = SCNVector3(x, 0, 0)
            scene.rootNode.addChildNode(n)
            nodes.append((n, m, s.back)); materials.append(mat)
        }
        count = slots.count; fitted = .zero
        turn(0)
    }

    /// Each body turns on its own spot (back views start half a turn round).
    func turn(_ a: Float) { for n in nodes { n.node.eulerAngles.y = a + (n.back ? .pi : 0) } }

    /// Frame all bodies for the view's shape.
    func fit(_ size: CGSize) {
        guard size != fitted, size.width > 0, size.height > 0 else { return }
        fitted = size
        let aspect = Float(size.width / size.height)
        let t = tanf(11 * .pi / 180)
        let width = Float(max(1, count)) * 0.95, height: Float = 1.9
        let d = max(height / 2 / t, width / 2 / (t * aspect))
        camera.position = SCNVector3(0, 0.9, d)
        camera.look(at: SCNVector3(0, 0.88, 0))
        base = SCNVector3(0, 0.9, d)
    }

    private var base = SCNVector3(0, 0.9, 4)
    private var focusPt = SCNVector3(0, 0.88, 0)

    /// The camera: whole bodies, or eased in on a group's centre (the body that shows it).
    func aim(focus: String?, zoom: Float) {
        if let g = focus, let slot = BodyMaps.slots.firstIndex(of: g) {
            let wantBack = Body3DView.Coordinator.backGroups.contains(g)
            if let n = nodes.first(where: { $0.back == wantBack }) ?? nodes.first, slot < n.model.centre.count, let c = n.model.centre[slot] {
                focusPt = n.node.convertPosition(SCNVector3(c.x, c.y, c.z), to: nil)
            }
        }
        let z = zoom * zoom * (3 - 2 * zoom)
        let cx = focusPt.x * z, cy = 0.88 + (focusPt.y - 0.88) * z
        let ez = base.z + (focusPt.z + base.z * 0.34 - base.z) * z
        camera.position = SCNVector3(cx, cy + 0.02 * (1 - z), ez)
        camera.look(at: SCNVector3(cx, cy, focusPt.z * z))
    }

    func group(node: SCNNode, face: Int) -> String? {
        guard let m = nodes.first(where: { $0.node === node })?.model, face >= 0, face * 3 + 2 < m.index.count else { return nil }
        let r = Int(m.region[Int(m.index[face * 3])])
        guard r >= 3, r < BodyMaps.slots.count else { return nil }
        return BodyMaps.slots[r]
    }

    /// A still picture (share image): transparent background.
    static func picture(slots: [BodySlot], heat: [String: Double], fixed: [String: UIColor] = [:], accent: UIColor, size: CGSize, angle: Float = 0.3) -> UIImage? {
        let s = BodyScene()
        s.build(slots); s.turn(angle); s.fit(size)
        for (i, sl) in slots.enumerated() where i < s.materials.count {
            s.materials[i].diffuse.contents = image(BodyMaps.palette(heat: sl.heat ?? heat, fixed: fixed.mapValues(rgb), accent: rgb(accent)))
        }
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = s.scene; r.pointOfView = s.camera
        s.scene.background.contents = UIColor.clear
        return r.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }

    static func rgb(_ c: UIColor) -> BodyMaps.RGB {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return BodyMaps.RGB(Double(r), Double(g), Double(b))
    }

    /// The 16 × 4 palette as a picture (rows: skin, line on skin, clothing, line on clothing).
    static func image(_ p: [[BodyMaps.RGB]]) -> CGImage? {
        var px = [UInt8](repeating: 255, count: 16 * 4 * 4)
        for (row, colours) in p.prefix(4).enumerated() {
            for (i, c) in colours.prefix(16).enumerated() {
                let o = (row * 16 + i) * 4
                px[o] = UInt8(max(0, min(255, (c.r * 255).rounded())))
                px[o + 1] = UInt8(max(0, min(255, (c.g * 255).rounded())))
                px[o + 2] = UInt8(max(0, min(255, (c.b * 255).rounded())))
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: 16, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }

    /// A body file (ICB3): vertex count, index count, positions, normals, palette coordinates (u = group slot,
    /// v = fill or outline), 32-bit indices. Loaded once and shared.
    final class Model {
        let geometry: SCNGeometry
        let region: [UInt8]
        let index: [UInt32]
        /// Centre of each muscle group (by slot), where the camera goes when it is tapped.
        var centre: [SIMD3<Float>?] = []
        private init(geometry: SCNGeometry, region: [UInt8], index: [UInt32]) { self.geometry = geometry; self.region = region; self.index = index }
        private static var cache: [Bool: Model] = [:]

        static func load(female: Bool) -> Model? {
            if let m = cache[female] { return m }
            let name = female ? "female" : "male"
            guard let url = Bundle.main.url(forResource: name, withExtension: "bin", subdirectory: "Body3D") ?? Bundle.main.url(forResource: name, withExtension: "bin"),
                  let data = try? Data(contentsOf: url), data.count > 12, data.prefix(4) == Data("ICB3".utf8) else { return nil }
            let n = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })
            let m = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 8, as: UInt32.self) })
            let need = 12 + n * 32 + m * 4
            guard n > 0, n <= 400_000, m > 0, m % 3 == 0, data.count >= need else { return nil }
            let posD = data.subdata(in: 12..<(12 + n * 12))
            let nrmD = data.subdata(in: (12 + n * 12)..<(12 + n * 24))
            let uvD = data.subdata(in: (12 + n * 24)..<(12 + n * 32))
            let idxD = data.subdata(in: (12 + n * 32)..<need)
            func src(_ d: Data, _ sem: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
                SCNGeometrySource(data: d, semantic: sem, vectorCount: n, usesFloatComponents: true, componentsPerVector: comps,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
            }
            let element = SCNGeometryElement(data: idxD, primitiveType: .triangles, primitiveCount: m / 3, bytesPerIndex: 4)
            let geo = SCNGeometry(sources: [src(posD, .vertex, 3), src(nrmD, .normal, 3), src(uvD, .texcoord, 2)], elements: [element])
            var region = [UInt8](repeating: 1, count: n)
            uvD.withUnsafeBytes { p in
                let f = p.bindMemory(to: Float.self)
                for i in 0..<n { region[i] = UInt8(max(0, min(15, Int(f[i * 2] * 16)))) }
            }
            let index: [UInt32] = idxD.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
            let model = Model(geometry: geo, region: region, index: index)
            var sum = [SIMD4<Float>](repeating: .zero, count: 16)
            posD.withUnsafeBytes { p in
                let f = p.bindMemory(to: Float.self)
                for i in 0..<n { sum[Int(region[i])] += SIMD4(f[i * 3], f[i * 3 + 1], f[i * 3 + 2], 1) }
            }
            model.centre = sum.map { $0.w > 0 ? SIMD3($0.x / $0.w, $0.y / $0.w, $0.z / $0.w) : nil }
            cache[female] = model
            return model
        }
    }
}
