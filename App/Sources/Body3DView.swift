import SwiftUI
import SceneKit
import RepWiseCore

/// The approved 3D muscle bodies (man and woman side by side). Drag left or right to turn them; up and down
/// still scrolls the page. Each muscle group is coloured by this week: done = your colour, started = pale,
/// not yet = grey. Bodies: MakeHuman (CC0). Muscle outlines: BodyParts3D (CC BY 4.0, credited in About).
struct Body3DView: UIViewRepresentable {
    /// 3D group name ("chest", "back"...) → level this week.
    var levels: [String: MuscleWeek.Level]
    /// Bumped to turn to the front (even) or back (odd).
    var facing: Int
    var accent: UIColor
    var dark: Bool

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
        v.isAccessibilityElement = true
        v.accessibilityTraits = .image
        context.coordinator.view = v
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.paint(levels: levels, accent: accent, dark: dark)
        if c.facing != facing { c.facing = facing; c.turn(toBack: facing % 2 == 1) }
        v.accessibilityLabel = tr("Muscles this week")
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        weak var view: SCNView?
        let pivot = SCNNode()
        var facing = 0
        private var bodies: [(material: SCNMaterial, regions: [UInt8], lines: [UInt8], size: Int)] = []
        private var lastKey = ""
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
            let node = SCNNode(geometry: geo); node.addChildNode(SCNNode(geometry: shell))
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

        func paint(levels: [String: MuscleWeek.Level], accent: UIColor, dark: Bool) {
            let key = levels.sorted { $0.key < $1.key }.map { "\($0.key)\($0.value.rawValue)" }.joined() + "\(accent.hashValue)\(dark)"
            guard key != lastKey else { return }
            lastKey = key
            func rgb(_ c: UIColor) -> (UInt8, UInt8, UInt8) {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                c.getRed(&r, green: &g, blue: &b, alpha: &a)
                return (UInt8(max(0, min(255, r * 255))), UInt8(max(0, min(255, g * 255))), UInt8(max(0, min(255, b * 255))))
            }
            let grey = rgb(dark ? UIColor(white: 0.42, alpha: 1) : UIColor(red: 0.54, green: 0.56, blue: 0.60, alpha: 1))
            let skin = rgb(dark ? UIColor(white: 0.30, alpha: 1) : UIColor(red: 0.38, green: 0.40, blue: 0.43, alpha: 1))
            let done = rgb(accent)
            func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(min(255, (Int(a) * 45 + Int(b) * 55) / 100 + 40)) }
            let some = (mix(done.0, grey.0), mix(done.1, grey.1), mix(done.2, grey.2))
            let line: (UInt8, UInt8, UInt8) = (32, 34, 38)
            var table = [(UInt8, UInt8, UInt8)](repeating: skin, count: Self.names.count)
            for (i, n) in Self.names.enumerated() where i >= 3 {
                switch levels[n] ?? MuscleWeek.Level.none { case .done: table[i] = done; case .some: table[i] = some; case .none: table[i] = grey }
            }
            for b in bodies {
                let px = b.size * b.size
                var out = [UInt8](repeating: 255, count: px * 4)
                for i in 0..<px {
                    let c = b.lines[i] == 1 ? line : table[Int(b.regions[i])]
                    out[i * 4] = c.0; out[i * 4 + 1] = c.1; out[i * 4 + 2] = c.2
                }
                let provider = CGDataProvider(data: Data(out) as CFData)
                if let provider, let img = CGImage(width: b.size, height: b.size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: b.size * 4,
                                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
                    b.material.diffuse.contents = img
                    b.material.diffuse.mipFilter = .linear
                }
            }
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
            pivot.eulerAngles.y = angle
        }
    }
}
