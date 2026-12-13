import SwiftUI
import SceneKit
import CoreMotion
import RepWiseCore

/// The approved 3D muscle bodies (man and woman side by side). Drag left or right to turn them; up and down
/// still scrolls the page. Each muscle group is coloured by this week: done = your colour, started = pale,
/// not yet = grey. Bodies: MakeHuman (CC0). Muscle outlines: BodyParts3D (CC BY 4.0, credited in About).
///
/// Motions (approved Dec 13): the groups fill in one by one when shown (and on `replay`); colours deepen with
/// more sets (`heat`); big groups with nothing yet pulse gently; a tap names the muscle; tilting the phone
/// turns the bodies a little. Reduce Motion keeps it still.
struct Body3DView: UIViewRepresentable {
    /// 3D group name ("chest", "back"...) → how deep its colour is (sets against the weekly target, 0...1).
    var heat: [String: Double]
    /// Groups that pulse as a nudge.
    var pulse: Set<String> = []
    /// Bumped to play the fill-in again (e.g. switching to last week).
    var replay: Int = 0
    /// Bumped to turn to the front (even) or back (odd).
    var facing: Int
    var accent: UIColor
    var dark: Bool
    var reduceMotion = false
    /// The muscle group tapped (nil = tapped beside the bodies).
    var onTap: (String?) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.isPlaying = true
        v.preferredFramesPerSecond = 60
        v.allowsCameraControl = false
        v.scene = context.coordinator.buildScene()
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
        c.update(heat: heat, pulse: pulse, replay: replay, accent: accent, dark: dark)
        if c.facing != facing { c.facing = facing; c.turn(toBack: facing % 2 == 1) }
        v.accessibilityLabel = tr("Muscles this week")
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        weak var view: SCNView?
        let pivot = SCNNode()
        var facing = 0
        private var bodies: [(material: SCNMaterial, regions: [UInt8], lines: [UInt8], size: Int)] = []
        // Turning: angle, velocity (radians per frame), and where to settle when turned with the buttons.
        private var angle: Float = 0, velocity: Float = 0, target: Float? = nil, dragging = false

        func buildScene() -> SCNScene {
            let scene = SCNScene()
            scene.rootNode.addChildNode(pivot)
            for (name, x) in [("male", Float(-0.36)), ("female", Float(0.36))] {
                guard let node = Self.body(name) else { continue }
                node.mesh.position = SCNVector3(x, 0, 0)
                pivot.addChildNode(node.mesh)
                bodies.append((node.material, node.regions, node.lines, node.size))
            }
            let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.fieldOfView = 24
            cam.position = SCNVector3(0, 0.86, 4.4); cam.look(at: SCNVector3(0, 0.84, 0))
            scene.rootNode.addChildNode(cam)
            let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 650
            let key = SCNNode(); key.light = SCNLight(); key.light?.type = .directional; key.light?.intensity = 750
            key.eulerAngles = SCNVector3(-0.6, 0.35, 0)
            let back = SCNNode(); back.light = SCNLight(); back.light?.type = .directional; back.light?.intensity = 350
            back.eulerAngles = SCNVector3(-0.4, .pi - 0.5, 0)
            [amb, key, back].forEach(scene.rootNode.addChildNode)
            return scene
        }

        /// One body: mesh with the colour texture, plus a slightly larger dark shell drawn inside-out as the outline.
        private static func body(_ name: String) -> (mesh: SCNNode, material: SCNMaterial, regions: [UInt8], lines: [UInt8], size: Int)? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "bin", subdirectory: "Body3D") ?? Bundle.main.url(forResource: name, withExtension: "bin"),
                  let data = try? Data(contentsOf: url), data.count > 12, data.prefix(4) == Data("ICB1".utf8),
                  let pngURL = Bundle.main.url(forResource: "\(name)_regions", withExtension: "png", subdirectory: "Body3D") ?? Bundle.main.url(forResource: "\(name)_regions", withExtension: "png"),
                  let png = UIImage(contentsOfFile: pngURL.path)?.cgImage else { return nil }
            let n = Int(data.withUnsafeBytes { $0.load(fromByteOffset: 4, as: UInt32.self) })
            let m = Int(data.withUnsafeBytes { $0.load(fromByteOffset: 8, as: UInt32.self) })
            let need = 12 + n * 32 + m * 2
            guard n > 0, m > 0, m % 3 == 0, data.count >= need else { return nil }
            let posD = data.subdata(in: 12..<(12 + n * 12))
            let nrmD = data.subdata(in: (12 + n * 12)..<(12 + n * 24))
            let uvD = data.subdata(in: (12 + n * 24)..<(12 + n * 32))
            let idxD = data.subdata(in: (12 + n * 32)..<need)
            func src(_ d: Data, _ sem: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
                SCNGeometrySource(data: d, semantic: sem, vectorCount: n, usesFloatComponents: true, componentsPerVector: comps,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
            }
            let element = SCNGeometryElement(data: idxD, primitiveType: .triangles, primitiveCount: m / 3, bytesPerIndex: 2)
            let geo = SCNGeometry(sources: [src(posD, .vertex, 3), src(nrmD, .normal, 3), src(uvD, .texcoord, 2)], elements: [element])
            let mat = SCNMaterial(); mat.lightingModel = .lambert; mat.isDoubleSided = false
            geo.materials = [mat]
            // Outline: the same surface pushed out along the normals, black, back faces only.
            var grown = [Float](repeating: 0, count: n * 3)
            posD.withUnsafeBytes { p in nrmD.withUnsafeBytes { q in
                let pp = p.bindMemory(to: Float.self), qq = q.bindMemory(to: Float.self)
                for i in 0..<(n * 3) { grown[i] = pp[i] + qq[i] * 0.0055 }
            } }
            let shell = SCNGeometry(sources: [src(Data(bytes: grown, count: n * 12), .vertex, 3)], elements: [element])
            let ink = SCNMaterial(); ink.lightingModel = .constant; ink.diffuse.contents = UIColor(white: 0.13, alpha: 1); ink.cullMode = .front
            shell.materials = [ink]
            let node = SCNNode(geometry: geo)
            let outline = SCNNode(geometry: shell); outline.categoryBitMask = 2   // not hit by taps
            node.addChildNode(outline)
            // Region map: R = group index × 18, G = 255 on muscle outlines.
            let w = png.width, h = png.height
            guard w == h, w > 0 else { return nil }
            var rgba = [UInt8](repeating: 0, count: w * h * 4)
            guard let ctx = CGContext(data: &rgba, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(png, in: CGRect(x: 0, y: 0, width: w, height: h))
            var regions = [UInt8](repeating: 1, count: w * h), lines = [UInt8](repeating: 0, count: w * h)
            for i in 0..<(w * h) {
                regions[i] = UInt8(min(13, (Int(rgba[i * 4]) + 9) / 18))
                lines[i] = rgba[i * 4 + 1] > 127 ? 1 : 0
            }
            return (node, mat, regions, lines, w)
        }

        private static let names = ["empty", "skin", "other", "chest", "core", "shoulders", "upperback", "back", "arms", "armsback", "legs", "legsback", "glutes", "calves"]

        var onTap: (String?) -> Void = { _ in }
        var reduceMotion = false
        private var heat: [String: Double] = [:], pulse: Set<String> = [], replay = -1
        private var accent = UIColor.systemBlue, dark = false
        private var revealed = Coordinator.order.count, revealStart: CFTimeInterval = 0
        private var link: CADisplayLink?
        private let motion = CMMotionManager()
        private var tilt: Float = 0
        /// The order the groups fill in.
        private static let order = ["chest", "shoulders", "arms", "core", "legs", "calves", "armsback", "upperback", "back", "glutes", "legsback"]

        func update(heat: [String: Double], pulse: Set<String>, replay: Int, accent: UIColor, dark: Bool) {
            let changed = heat != self.heat || pulse != self.pulse || accent != self.accent || dark != self.dark || replay != self.replay
            guard changed else { return }
            let playFill = replay != self.replay
            self.heat = heat; self.pulse = pulse; self.accent = accent; self.dark = dark; self.replay = replay
            if playFill && !reduceMotion { revealed = 0; revealStart = CACurrentMediaTime() }
            startLinkIfNeeded()
            paint(phase: 0)
            startTilt()
        }

        func stop() { link?.invalidate(); link = nil; motion.stopDeviceMotionUpdates() }

        private func startLinkIfNeeded() {
            guard link == nil, revealed < Self.order.count || (!pulse.isEmpty && !reduceMotion) else { return }
            let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
            l.add(to: .main, forMode: .common)
            link = l
        }

        @objc private func tick(_ l: CADisplayLink) {
            if revealed < Self.order.count {
                revealed = min(Self.order.count, Int((CACurrentMediaTime() - revealStart) / 0.11))
            }
            let pulsing = !pulse.isEmpty && !reduceMotion
            paint(phase: pulsing ? (sin(CACurrentMediaTime() * 2 * .pi / 1.8) + 1) / 2 : 0)
            if revealed >= Self.order.count && !pulsing { l.invalidate(); link = nil }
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
            func rgb(_ c: UIColor) -> (Double, Double, Double) {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                c.getRed(&r, green: &g, blue: &b, alpha: &a)
                return (Double(r), Double(g), Double(b))
            }
            func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> (Double, Double, Double) {
                (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
            }
            func px(_ c: (Double, Double, Double)) -> (UInt8, UInt8, UInt8) {
                (UInt8(max(0, min(255, c.0 * 255))), UInt8(max(0, min(255, c.1 * 255))), UInt8(max(0, min(255, c.2 * 255))))
            }
            let grey = dark ? (0.42, 0.42, 0.42) : (0.54, 0.56, 0.60)
            let skin = dark ? (0.30, 0.30, 0.30) : (0.38, 0.40, 0.43)
            let full = rgb(accent)
            let pale = mix(grey, full, 0.45)
            let shown = Set(Self.order.prefix(revealed))
            var table = [(UInt8, UInt8, UInt8)](repeating: px(skin), count: Self.names.count)
            for (i, n) in Self.names.enumerated() where i >= 3 {
                let h = shown.contains(n) ? (heat[n] ?? 0) : 0
                if h > 0 {
                    // Heat build-up: pale for a set or two, full colour at the weekly target.
                    table[i] = px(mix(pale, full, min(1, max(0, (h - 0.1) / 0.9))))
                } else if pulse.contains(n) {
                    table[i] = px(mix(grey, pale, phase * 0.7))
                } else { table[i] = px(grey) }
            }
            let line: (UInt8, UInt8, UInt8) = (32, 34, 38)
            for b in bodies {
                let count = b.size * b.size
                var out = [UInt8](repeating: 255, count: count * 4)
                out.withUnsafeMutableBufferPointer { o in
                    b.regions.withUnsafeBufferPointer { r in
                        b.lines.withUnsafeBufferPointer { l in
                            for i in 0..<count {
                                let c = l[i] == 1 ? line : table[Int(r[i])]
                                o[i * 4] = c.0; o[i * 4 + 1] = c.1; o[i * 4 + 2] = c.2
                            }
                        }
                    }
                }
                guard let provider = CGDataProvider(data: Data(out) as CFData),
                      let img = CGImage(width: b.size, height: b.size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: b.size * 4,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { continue }
                b.material.diffuse.contents = img
                b.material.diffuse.mipFilter = .linear
            }
        }

        /// Tap a muscle: find the group under the finger from the texture.
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = view else { return }
            let hit = v.hitTest(g.location(in: v), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue, .categoryBitMask: 1]).first
            guard let hit, let b = bodies.first(where: { $0.material === hit.node.geometry?.firstMaterial }) else { onTap(nil); return }
            let t = hit.textureCoordinates(withMappingChannel: 0)
            let x = min(b.size - 1, max(0, Int(t.x * CGFloat(b.size)))), y = min(b.size - 1, max(0, Int(t.y * CGFloat(b.size))))
            let n = Self.names[Int(b.regions[y * b.size + x])]
            onTap(Self.names.firstIndex(of: n).map { $0 >= 3 } == true ? n : nil)
        }

        func turn(toBack: Bool) {
            let full = Float.pi * 2
            let base = (angle / full).rounded() * full
            target = toBack ? (((angle - .pi) / full).rounded() * full + .pi) : base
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
            guard let p = g as? UIPanGestureRecognizer, let v = view else { return false }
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
            pivot.eulerAngles.y = angle + tilt
        }
    }
}
