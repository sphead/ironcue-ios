import MetalKit
import SwiftUI

/// One thing to paint this frame. Sizes and places are in points from the view's top left.
enum IronDraw {
    /// The model between raw iron (0) and finished (12). Heat 1 is cold, 2 is glowing.
    case solid(key: String, shape: Double, angle: Double, heat: Double, al: Double, x: Double, y: Double, size: Double)
    case glow(key: String, shape: Double, angle: Double, al: Double, x: Double, y: Double, size: Double)
    /// The thin outline of the finished piece.
    case outline(key: String, al: Double, x: Double, y: Double, size: Double)
}

/// The angle each finished piece looks best from.
func ironPose(_ key: String) -> Double { key == "kb" ? 3.99 : key == "db" ? 5.782 : key == "pl" ? 1.82 : 6.65 }

private struct IronIn { var f: Float = 0, ang: Float = 0, H: Float = 1, V: Float = 0, X: Float = 0, al: Float = 1; var K: Int32 = 0, pad: Int32 = 0 }
private struct QuadIn { var box = SIMD4<Float>(0, 0, 1, 1), col = SIMD4<Float>(repeating: 0), d = SIMD2<Float>(0, 0), pad = SIMD2<Float>(0, 0) }

/// The four iron models and the shaders, loaded once and shared by every view. Same as Android IronGL.kt.
final class IronKitMetal: @unchecked Sendable {
    static let shared = IronKitMetal()
    static let shapes = 13

    struct Model { let shapes: [MTLBuffer], index: MTLBuffer, count: Int }

    let device: MTLDevice, queue: MTLCommandQueue
    let lit, depthOnly, tint, flat, blur, edge, soft: MTLRenderPipelineState
    let depth, noDepth: MTLDepthStencilState
    private let lock = NSLock()
    private var models: [String: Model] = [:]
    private var loading: Set<String> = []
    private var outlines: [String: MTLTexture] = [:]
    private let work = DispatchQueue(label: "iron3d", qos: .userInitiated)

    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let lib = d.makeDefaultLibrary() else { return nil }
        device = d; queue = q
        let v = MTLVertexDescriptor()
        for i in 0..<3 {
            v.attributes[i].format = .short4Normalized; v.attributes[i].offset = 0; v.attributes[i].bufferIndex = i
            v.layouts[i].stride = 8
        }
        func pipe(_ vs: String, _ fs: String, screen: Bool, mesh: Bool, write: Bool = true) throws -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: vs); p.fragmentFunction = lib.makeFunction(name: fs)
            if mesh { p.vertexDescriptor = v }
            let c = p.colorAttachments[0]!
            c.pixelFormat = screen ? .bgra8Unorm : .r8Unorm
            if !write { c.writeMask = [] }
            if screen {
                p.rasterSampleCount = 4; p.depthAttachmentPixelFormat = .depth32Float
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try d.makeRenderPipelineState(descriptor: p)
        }
        let on = MTLDepthStencilDescriptor(); on.depthCompareFunction = .lessEqual; on.isDepthWriteEnabled = true
        do {
            lit = try pipe("ironVertex", "ironLit", screen: true, mesh: true)
            depthOnly = try pipe("ironVertex", "ironFlat", screen: true, mesh: true, write: false)
            tint = try pipe("quadVertex", "quadTint", screen: true, mesh: false)
            flat = try pipe("ironVertex", "ironFlat", screen: false, mesh: true)
            blur = try pipe("quadVertex", "quadBlur", screen: false, mesh: false)
            edge = try pipe("quadVertex", "quadEdge", screen: false, mesh: false)
            soft = try pipe("quadVertex", "quadSoft", screen: false, mesh: false)
        } catch { return nil }
        guard let a = d.makeDepthStencilState(descriptor: on), let b = d.makeDepthStencilState(descriptor: MTLDepthStencilDescriptor()) else { return nil }
        depth = a; noDepth = b
    }

    /// The model if it's ready; otherwise it's read in the background and `then` is called on the main thread.
    func model(_ k: String, then: @escaping @MainActor () -> Void) -> Model? {
        lock.lock(); defer { lock.unlock() }
        if let m = models[k] { return m }
        guard !loading.contains(k) else {
            // Someone else is loading it: look again in a moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { then() }
            return nil
        }
        loading.insert(k)
        work.async { [self] in
            let m = load(k)
            lock.lock(); models[k] = m; if m != nil { loading.remove(k) }; lock.unlock()
            if m != nil { DispatchQueue.main.async { then() } }
        }
        return nil
    }

    private func load(_ k: String) -> Model? {
        guard let u = Bundle.main.url(forResource: "iron3d_" + k, withExtension: "bin"), let b = try? Data(contentsOf: u), b.count > 12, b.prefix(4) == Data("IRN1".utf8) else { return nil }
        func u32(_ o: Int) -> Int { (0..<4).reduce(0) { $0 | Int(b[o + $1]) << (8 * $1) } }
        let n = u32(4), f = u32(8), s = Self.shapes
        guard (1...65_535).contains(n), (1...200_000).contains(f), let raw = try? (b.subdata(in: 12..<b.count) as NSData).decompressed(using: .zlib) as Data, raw.count == f * 6 + s * 7 * n else { return nil }
        return raw.withUnsafeBytes { (p: UnsafeRawBufferPointer) -> Model? in
            var index = [UInt16](repeating: 0, count: f * 3)
            for i in 0..<f { for j in 0..<3 { index[i * 3 + j] = p.loadUnaligned(fromByteOffset: (j * f + i) * 2, as: UInt16.self) } }
            let po = f * 6, ao = po + s * 6 * n
            var now = [Int32](repeating: 0, count: 3 * n), out = [Int16](repeating: 0, count: 4 * n), all: [MTLBuffer] = []
            for k in 0..<s {
                for j in 0..<3 {
                    for i in 0..<n {
                        let c = j * n + i
                        now[c] += Int32(p.loadUnaligned(fromByteOffset: po + (k * 3 * n + c) * 2, as: Int16.self))
                        out[i * 4 + j] = Int16(truncatingIfNeeded: now[c])
                    }
                }
                for i in 0..<n { out[i * 4 + 3] = Int16(p[ao + k * n + i]) * 128 }
                guard let m = device.makeBuffer(bytes: out, length: n * 8) else { return nil }
                all.append(m)
            }
            guard let ix = device.makeBuffer(bytes: index, length: f * 6) else { return nil }
            return Model(shapes: all, index: ix, count: f * 3)
        }
    }

    func texture(_ n: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: n, height: n, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
        return device.makeTexture(descriptor: d)
    }

    func pass(_ c: MTLCommandBuffer, into t: MTLTexture) -> MTLRenderCommandEncoder? {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
        p.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return c.makeRenderCommandEncoder(descriptor: p)
    }

    func mesh(_ e: MTLRenderCommandEncoder, _ m: Model, _ k: String, _ shape: Double, _ angle: Double, heat: Double = 1, al: Double = 1) {
        let s = min(12, max(0, shape)), i = min(11, Int(s))
        var u = IronIn(f: Float(s - Double(i)), ang: Float(angle), H: Float(heat), V: Float(k == "kb" ? 0.02 + 0.98 * s / 12 : s / 12), X: Float(s / 12), al: Float(al),
                       K: k == "kb" ? 0 : k == "db" ? 1 : k == "pl" ? 2 : 3)
        e.setVertexBuffer(m.shapes[i], offset: 0, index: 0); e.setVertexBuffer(m.shapes[i + 1], offset: 0, index: 1); e.setVertexBuffer(m.shapes[12], offset: 0, index: 2)
        e.setVertexBytes(&u, length: MemoryLayout<IronIn>.stride, index: 3); e.setFragmentBytes(&u, length: MemoryLayout<IronIn>.stride, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint16, indexBuffer: m.index, indexBufferOffset: 0)
    }

    fileprivate func quad(_ e: MTLRenderCommandEncoder, _ p: MTLRenderPipelineState, _ t: MTLTexture, _ q: QuadIn) {
        var q = q
        e.setRenderPipelineState(p); e.setFragmentTexture(t, index: 0)
        e.setVertexBytes(&q, length: MemoryLayout<QuadIn>.stride, index: 0); e.setFragmentBytes(&q, length: MemoryLayout<QuadIn>.stride, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    private func shadow(_ c: MTLCommandBuffer, _ t: MTLTexture, _ m: Model, _ k: String, _ shape: Double, _ angle: Double, _ size: Double) {
        guard let e = pass(c, into: t) else { return }
        let n = Double(t.width), s = n * size
        e.setViewport(MTLViewport(originX: (n - s) / 2, originY: (n - s) / 2, width: s, height: s, znear: 0, zfar: 1))
        e.setRenderPipelineState(flat); mesh(e, m, k, shape, angle); e.endEncoding()
    }

    fileprivate func glow(_ c: MTLCommandBuffer, _ a: MTLTexture, _ b: MTLTexture, _ m: Model, _ k: String, _ shape: Double, _ angle: Double) {
        shadow(c, a, m, k, shape, angle, 1 / 1.6)
        let d = 1 / Float(a.width)
        if let e = pass(c, into: b) { quad(e, blur, a, QuadIn(d: SIMD2(d, 0))); e.endEncoding() }
        if let e = pass(c, into: a) { quad(e, blur, b, QuadIn(d: SIMD2(0, d))); e.endEncoding() }
    }

    /// Made once per piece, then it's just a picture.
    fileprivate func outline(_ c: MTLCommandBuffer, _ m: Model, _ k: String) -> MTLTexture? {
        lock.lock(); let have = outlines[k]; lock.unlock()
        if let have { return have }
        guard let a = texture(640), let b = texture(640) else { return nil }
        shadow(c, a, m, k, 12, ironPose(k), 1)
        let d = SIMD2<Float>(repeating: 1 / 640)
        if let e = pass(c, into: b) { quad(e, edge, a, QuadIn(d: d)); e.endEncoding() }
        if let e = pass(c, into: a) { quad(e, soft, b, QuadIn(d: d)); e.endEncoding() }
        lock.lock(); outlines[k] = a; lock.unlock()
        return a
    }
}

/// Paints what the iron does. It draws only when it's told to.
final class IronMetalView: MTKView {
    private let kit = IronKitMetal.shared
    private var list: [IronDraw] = []
    private var pool: [(MTLTexture, MTLTexture)] = []

    init() {
        super.init(frame: .zero, device: IronKitMetal.shared?.device)
        isPaused = true; enableSetNeedsDisplay = false; framebufferOnly = true
        isOpaque = false; layer.isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false
        colorPixelFormat = .bgra8Unorm; depthStencilPixelFormat = .depth32Float; sampleCount = 4
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        // Sharp enough, and lighter than the phone's full 3 pixels a point.
        contentScaleFactor = min(2.5, UIScreen.main.scale)
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() { super.didMoveToWindow(); contentScaleFactor = min(2.5, UIScreen.main.scale); paint() }
    override func layoutSubviews() { super.layoutSubviews(); paint() }

    func show(_ l: [IronDraw]) { list = l; paint() }

    private func paint() {
        guard window != nil, bounds.width > 1, !list.isEmpty || currentRenderPassDescriptor != nil, UIApplication.shared.applicationState != .background else { return }
        draw()
    }

    override func draw(_ rect: CGRect) {
        guard let kit, let c = kit.queue.makeCommandBuffer() else { return }
        let px = Double(drawableSize.width) / Double(max(1, bounds.width)), W = Double(bounds.width), H = Double(bounds.height)
        func model(_ k: String) -> IronKitMetal.Model? { kit.model(k) { [weak self] in self?.paint() } }
        // The glows and the outline are made first, each in its own small picture.
        var made: [Int: MTLTexture] = [:], used = 0
        for (i, d) in list.enumerated() {
            switch d {
            case .glow(let k, let shape, let angle, let al, _, _, _) where al > 0.02:
                guard let m = model(k) else { continue }
                if used == pool.count { guard let a = kit.texture(96), let b = kit.texture(96) else { continue }; pool.append((a, b)) }
                kit.glow(c, pool[used].0, pool[used].1, m, k, shape, angle); made[i] = pool[used].0; used += 1
            case .outline(let k, let al, _, _, _) where al > 0.01:
                if let m = model(k) { made[i] = kit.outline(c, m, k) }
            default: break
            }
        }
        guard let pass = currentRenderPassDescriptor, let e = c.makeRenderCommandEncoder(descriptor: pass) else { return }
        func paper(_ t: MTLTexture, _ col: SIMD4<Float>, _ x: Double, _ y: Double, _ s: Double) {
            e.setViewport(MTLViewport(originX: 0, originY: 0, width: W * px, height: H * px, znear: 0, zfar: 1))
            e.setDepthStencilState(kit.noDepth)
            kit.quad(e, kit.tint, t, QuadIn(box: SIMD4(Float(x / W * 2 - 1), Float(1 - y / H * 2), Float(s / W), Float(s / H)), col: col))
        }
        var layer = 0.0
        for (i, d) in list.enumerated() {
            switch d {
            case .glow(_, _, _, let al, let x, let y, let s):
                if let t = made[i] { let a = Float(al * 0.95); paper(t, SIMD4(a, a * 0.27, a * 0.12, a), x, y, s * 1.6) }
            case .outline(_, let al, let x, let y, let s):
                if let t = made[i] { let a = Float(al); paper(t, SIMD4(a, a * 0.36, a * 0.27, a), x, y, s) }
            case .solid(let k, let shape, let angle, let heat, let al, let x, let y, let s):
                guard al > 0.01, let m = model(k) else { continue }
                // Each one has its own slice of the depth, the later ones in front.
                let far = 1 - layer / 4; layer = min(3, layer + 1)
                e.setViewport(MTLViewport(originX: (x - s / 2) * px, originY: (y - s / 2) * px, width: s * px, height: s * px, znear: far - 0.25, zfar: far))
                e.setDepthStencilState(kit.depth)
                // Fading: the depth first, so the back never shows through the front.
                if al < 0.99 { e.setRenderPipelineState(kit.depthOnly); kit.mesh(e, m, k, shape, angle) }
                e.setRenderPipelineState(kit.lit); kit.mesh(e, m, k, shape, angle, heat: heat, al: min(1, al))
            }
        }
        e.endEncoding()
        if let out = currentDrawable { c.present(out) }
        c.commit()
    }
}

struct IronPaper: UIViewRepresentable {
    let made: (IronMetalView) -> Void
    func makeUIView(context: Context) -> IronMetalView { let v = IronMetalView(); made(v); return v }
    func updateUIView(_ v: IronMetalView, context: Context) {}
}
