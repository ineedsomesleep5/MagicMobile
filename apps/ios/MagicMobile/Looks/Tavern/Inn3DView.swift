import Combine
import Metal
import MetalKit
import SceneKit
import SwiftUI
import UIKit

/// One of Tavern's 3D things in its place on a page (Inn3DProp). Each has a small transparent Metal layer no larger than itself, so a page
/// pays for the candles and not for the wall between them; all of them move on one clock (Inn3DClock).
struct Inn3D: View {
    let kind: Inn3DProp.Kind
    /// The chosen candle; the others burn low.
    var bright = true
    var zoom: CGFloat = 1
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.arenaWorldMotion) private var motion
    @Environment(\.tableCovered) private var covered
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservedObject private var heat = DeviceHeat.shared
    @ObservedObject private var activity: ScreenActivity

    init(_ kind: Inn3DProp.Kind, bright: Bool = true, zoom: CGFloat = 1) {
        self.kind = kind; self.bright = bright; self.zoom = zoom
        _activity = ObservedObject(wrappedValue: kind.onBoard ? .board : .menu)
    }

    var body: some View {
        Inn3DHost(kind: kind, state: .init(kind, bright: bright, reduceMotion: reduceMotion, idle: activity.isIdle || covered, motion: motion, light: heat.isLight || saving))
            .frame(width: kind.size.width * zoom, height: kind.size.height * zoom)
            .allowsHitTesting(kind.swings).accessibilityHidden(true)
            .onReceive(Inn3DState.power) { _ in saving = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }
}

/// The light a flame throws on what is painted behind it, trembling with that flame: add it with `.blendMode(.plusLighter)`.
struct Inn3DGlow: View {
    let kind: Inn3DProp.Kind
    let picture: UIImage?
    var strength: Double = 1
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.arenaWorldMotion) private var motion
    @Environment(\.tableCovered) private var covered
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservedObject private var heat = DeviceHeat.shared
    @ObservedObject private var activity: ScreenActivity

    init(_ kind: Inn3DProp.Kind, picture: UIImage?, strength: Double = 1) {
        self.kind = kind; self.picture = picture; self.strength = strength
        _activity = ObservedObject(wrappedValue: kind.onBoard ? .board : .menu)
    }

    var body: some View {
        Inn3DGlowHost(seed: kind.seed, picture: picture, strength: Float(strength),
                      state: .init(kind, bright: true, reduceMotion: reduceMotion, idle: activity.isIdle || covered, motion: motion, light: heat.isLight || saving))
            .allowsHitTesting(false).accessibilityHidden(true)
            .onReceive(Inn3DState.power) { _ in saving = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }
}

struct Inn3DState: Equatable {
    var bright: Bool
    /// Reduce Motion: one picture, no clock.
    var still: Bool
    /// Nobody has touched the screen for a while, or a scene covers it: it holds its last picture.
    var resting: Bool
    var step: Double
    var moves: Bool { !still && !resting }
    static let power = NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)

    /// Half the steps on a warm phone and in Low Power Mode. The board's candle also follows the setting for the tables' own motion.
    init(_ kind: Inn3DProp.Kind, bright: Bool, reduceMotion: Bool, idle: Bool, motion: WorldMotion, light: Bool) {
        self.bright = bright
        still = reduceMotion || kind.onBoard && motion == .off
        resting = idle
        step = kind.step(light: light || kind.onBoard && motion == .half)
    }
}

/// A full-screen scene or panel lies over the table, so what lives on it may rest.
private struct TableCoveredKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var tableCovered: Bool { get { self[TableCoveredKey.self] } set { self[TableCoveredKey.self] = newValue } }
}

// MARK: The clock

@MainActor
private protocol Inn3DMoving: AnyObject {
    var state: Inn3DState { get }
    func move(to time: Double, step: Double)
}

/// One display link for every flame on the screen. It stops with the last of them, and its time with it, so nothing jumps when it wakes.
@MainActor
private final class Inn3DClock: NSObject {
    static let shared = Inn3DClock()
    private(set) var time = Double.random(in: 0...600)
    private let things = NSHashTable<AnyObject>.weakObjects()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    private(set) var away = UIApplication.shared.applicationState == .background

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(leave), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(enter), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    /// Nothing may be drawn while the app is away.
    @objc private func leave() { away = true; settle() }

    /// Back again: everything once, also what stands still, because the system may have let its picture go.
    @objc private func enter() {
        away = false; settle()
        for case let thing as Inn3DMoving in things.allObjects { thing.move(to: time, step: 0) }
    }

    func add(_ thing: Inn3DMoving) { things.add(thing); settle() }
    func remove(_ thing: Inn3DMoving) { things.remove(thing); settle() }

    /// Runs while anything moves, at the quickest step one of them asks for.
    func settle() {
        let moving = things.allObjects.compactMap { ($0 as? Inn3DMoving)?.state }.filter(\.moves)
        guard !away, let step = moving.map(\.step).min() else { link?.invalidate(); link = nil; return }
        if link == nil {
            let fresh = CADisplayLink(target: self, selector: #selector(tick)); fresh.add(to: .main, forMode: .common)
            link = fresh; last = 0
        }
        let rate = Float(1 / step)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: min(10, rate), maximum: rate, preferred: rate)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let step = last == 0 ? 1.0 / 30 : min(0.1, link.timestamp - last)
        last = link.timestamp; time += step
        for case let thing as Inn3DMoving in things.allObjects where thing.state.moves { thing.move(to: time, step: step) }
    }
}

// MARK: Drawing

/// Draws on a line of its own, never the main one: the first picture builds its shaders, which takes a fraction of a second.
private final class Inn3DStudio: @unchecked Sendable {
    static let shared = Inn3DStudio()
    let line = DispatchQueue(label: "magicmobile.inn3d", qos: .userInitiated)
    let device = MTLCreateSystemDefaultDevice()
    private lazy var queue = device?.makeCommandQueue()
    private lazy var library = device?.makeDefaultLibrary()
    private final class Made { weak var easel: Inn3DEasel? }
    private var made: [Inn3DProp.Kind: Made] = [:]

    private lazy var shelf = Inn3DShelf(mesh: { NSDataAsset(name: $0)?.data }, picture: { [device] name, colour in
        guard let device, let picture = UIImage(named: name)?.cgImage else { return nil }
        return try? MTKTextureLoader(device: device).newTexture(cgImage: picture, options: [.SRGB: colour, .generateMipmaps: true, .textureUsage: MTLTextureUsage.shaderRead.rawValue, .textureStorageMode: MTLStorageMode.private.rawValue])
    })

    /// Kept only as long as a view shows it. On `line`.
    func easel(_ kind: Inn3DProp.Kind) -> Inn3DEasel? {
        if let ready = made[kind]?.easel { return ready }
        guard let device, let queue, let library, let prop = Inn3DProp(kind, shelf: shelf, library: library) else { return nil }
        let easel = Inn3DEasel(prop: prop, device: device, queue: queue), entry = Made()
        entry.easel = easel; made[kind] = entry
        return easel
    }
}

/// A thing with what it is drawn with.
final class Inn3DEasel {
    let prop: Inn3DProp
    private let renderer: SCNRenderer
    private let device: MTLDevice, queue: MTLCommandQueue
    private var smooth: MTLTexture?, depth: MTLTexture?

    init(prop: Inn3DProp, device: MTLDevice, queue: MTLCommandQueue) {
        self.prop = prop; self.device = device; self.queue = queue
        renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = prop.scene
        renderer.pointOfView = prop.camera
        renderer.autoenablesDefaultLighting = false
    }

    /// Paints one moment into `target`, four samples a pixel; the samples live and die on the GPU's own tiles.
    func draw(_ pose: Inn3DProp.Pose, into target: MTLTexture, finish: (MTLCommandBuffer) -> Void) {
        prop.take(pose)
        if smooth?.width != target.width || smooth?.height != target.height {
            func tile(_ format: MTLPixelFormat) -> MTLTexture? {
                let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: target.width, height: target.height, mipmapped: false)
                plan.textureType = .type2DMultisample; plan.sampleCount = 4; plan.usage = .renderTarget; plan.storageMode = .memoryless
                return device.makeTexture(descriptor: plan)
            }
            smooth = tile(target.pixelFormat); depth = tile(.depth32Float)
        }
        guard let smooth, let depth, let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = smooth; pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = depth; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
        renderer.render(atTime: 0, viewport: CGRect(x: 0, y: 0, width: target.width, height: target.height), commandBuffer: buffer, passDescriptor: pass)
        finish(buffer)
        buffer.commit()
    }
}

// MARK: The views

private struct Inn3DHost: UIViewRepresentable {
    let kind: Inn3DProp.Kind
    let state: Inn3DState
    func makeUIView(context: Context) -> Inn3DThingView { Inn3DThingView(kind: kind, state: state) }
    func updateUIView(_ view: Inn3DThingView, context: Context) { view.state = state }
}

private final class Inn3DThingView: UIView, Inn3DMoving {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private let kind: Inn3DProp.Kind
    private var pose: Inn3DProp.Pose
    private var speed: Float = 0
    private var busy = false, shown = false
    private var tilt: DeviceTilt?
    /// Owned here, used on the studio's line only.
    private nonisolated(unsafe) var easel: Inn3DEasel?
    private var sheet: CAMetalLayer { layer as! CAMetalLayer }

    var state: Inn3DState {
        didSet {
            guard state != oldValue else { return }
            settle()
            if !state.moves, state.bright != oldValue.bright || state.still != oldValue.still { pose.glow = state.bright ? 1 : 0; draw() }
        }
    }

    init(kind: Inn3DProp.Kind, state: Inn3DState) {
        self.kind = kind; self.state = state
        pose = .init(time: Inn3DClock.shared.time, glow: state.bright ? 1 : 0)
        super.init(frame: .zero)
        isOpaque = false; alpha = 0
        sheet.device = Inn3DStudio.shared.device
        sheet.pixelFormat = .bgra8Unorm_srgb
        sheet.isOpaque = false
        sheet.framebufferOnly = true
        if kind.swings { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(push))) }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:)") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { Inn3DClock.shared.remove(self); tilt?.stop() } else { Inn3DClock.shared.add(self); settle(); draw() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = min(3, window?.screen.scale ?? traitCollection.displayScale)
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard size.width > 0, size.height > 0, size != sheet.drawableSize else { return }
        sheet.contentsScale = scale; sheet.drawableSize = size
        draw()
    }

    private func settle() {
        Inn3DClock.shared.settle()
        guard kind.swings else { return }
        if state.moves, window != nil {
            let tilt = tilt ?? DeviceTilt(); self.tilt = tilt
            tilt.start(interval: state.step)
        } else { tilt?.hold() }
    }

    /// A push with the finger, away from where it touched.
    @objc private func push(_ touch: UITapGestureRecognizer) {
        guard state.moves else { return }
        speed += touch.location(in: self).x < bounds.midX ? 0.75 : -0.75
    }

    func move(to time: Double, step: Double) {
        pose.time = time
        pose.glow += ((state.bright ? 1 : 0) - pose.glow) * Float(1 - exp(-step * 7))
        if kind.swings {
            // A pendulum on a short chain: it hangs to the phone's own down, and takes a while to come to rest.
            let rest = Float((tilt?.offset.width ?? 0) / DeviceTilt.reach) * 0.13 + 0.006 * Float(sin(time * 0.7)), step = Float(min(step, 0.05))
            speed += ((rest - pose.swing) * 21 - speed * 0.9) * step
            pose.swing = max(-0.3, min(0.3, pose.swing + speed * step))
        }
        draw()
    }

    private func draw() {
        guard !busy, !Inn3DClock.shared.away, window != nil, sheet.drawableSize.width > 1 else { return }
        busy = true
        let studio = Inn3DStudio.shared, sheet = sheet, pose = pose, kind = kind
        studio.line.async { [weak self] in
            guard let self else { return }
            if easel == nil { easel = studio.easel(kind) }
            if let easel, let page = sheet.nextDrawable() { easel.draw(pose, into: page.texture) { $0.present(page) } }
            DispatchQueue.main.async { [weak self] in self?.drawn() }
        }
    }

    private func drawn() {
        busy = false
        guard !shown else { return }
        shown = true
        UIView.animate(withDuration: state.still ? 0 : 0.22) { self.alpha = 1 }
    }
}

private struct Inn3DGlowHost: UIViewRepresentable {
    let seed: Float
    let picture: UIImage?
    let strength: Float
    let state: Inn3DState
    func makeUIView(context: Context) -> Inn3DGlowView { Inn3DGlowView(seed: seed, state: state) }
    func updateUIView(_ view: Inn3DGlowView, context: Context) {
        if view.image !== picture { view.image = picture }
        view.strength = strength; view.state = state
    }

    /// An image view asks for its picture's own size, and SwiftUI would grant it over the frame; the light lies where the frame says.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Inn3DGlowView, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }
}

private final class Inn3DGlowView: UIImageView, Inn3DMoving {
    private let seed: Float
    var strength: Float = 1 { didSet { if strength != oldValue { move(to: Inn3DClock.shared.time, step: 0) } } }
    var state: Inn3DState { didSet { if state != oldValue { Inn3DClock.shared.settle() } } }

    init(seed: Float, state: Inn3DState) {
        self.seed = seed; self.state = state
        super.init(image: nil)
        contentMode = .scaleToFill
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:)") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { Inn3DClock.shared.remove(self) } else { Inn3DClock.shared.add(self); move(to: Inn3DClock.shared.time, step: 0) }
    }

    func move(to time: Double, step: Double) {
        let now = state.still ? 1 : Inn3DProp.flicker(time, seed: seed)
        layer.opacity = strength * max(0, 1 - (1 - now) * 1.6) * 0.86
    }
}

/// What a flame's light looks like where it falls.
@MainActor
enum Inn3DLight {
    /// What the old paintings had of it, on the same boards, stones and cloth (the old picture less the repainted one).
    static let lantern = UIImage(named: "inn3d-light-lantern"), hearth = UIImage(named: "inn3d-light-hearth"), board = UIImage(named: "inn3d-light-board")
    /// On an even wall: bright close by, a long soft end.
    static let halo: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 190, height: 190), format: { let plain = UIGraphicsImageRendererFormat(); plain.scale = 1; return plain }()).image { page in
        let stops: [(CGFloat, CGFloat)] = [(0, 0.60), (0.14, 0.44), (0.34, 0.22), (0.6, 0.07), (0.82, 0.014), (1, 0)]
        let colours = stops.map { UIColor(red: 1, green: 0.56, blue: 0.19, alpha: $0.1).cgColor } as CFArray
        guard let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: stops.map(\.0)) else { return }
        page.cgContext.drawRadialGradient(glow, startCenter: CGPoint(x: 95, y: 95), startRadius: 0, endCenter: CGPoint(x: 95, y: 95), endRadius: 95, options: [])
    }
}
