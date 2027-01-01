import CoreGraphics
import Foundation
import QuartzCore
import SceneKit
import simd

/// The draft's booster packs in real 3D, ported from the web's draft/Pack3D.ts: a sealed foil pouch, puffed in the middle
/// and pinched where it meets the heat seals, with its painted faces (PackPaint.swift) under physically based light from a
/// dark studio with warm panels. Choose mode stands the offered packs side by side: the pack under your finger turns toward
/// it and lifts, a tap chooses (the chosen pack comes forward, the others sink). Tear mode is one sealed pack: drag across
/// its top and the strip peels after your finger with light along the seam, sparks fly from the tear; a tap rips it on its
/// own. Once open, the strip flies off, warm light pours up out of the opening, the cards slide up out of the pack as it
/// drops away, and the stack comes forward square to the screen for the screen to deal them out (`opened` gives the front
/// card's box; web 2daf981f). Nothing moves on its own: the scene asks for frames only while something moves (`step`),
/// apart from the tear hint, which runs twice.
/// Platform-neutral (no UIKit): the iOS view (BoosterPack.swift) owns the SCNView, the frames and the touches.
struct PackSceneEvents {
    var choose: ((Int) -> Void)?
    /// The pack is open: the front card's box in view points, for the screen to deal the cards from (nil without a stack).
    var opened: ((CGRect?) -> Void)?
    var rip: (() -> Void)?
}

final class PackScene {
    /// `fan` is packs to look at (the draft's first page, a prize): they turn with the finger and catch the light now and then.
    enum Mode { case choose, tear, fan }

    /// What a frame needs next: more frames, or none until `wake` seconds from now (nil: until a touch).
    struct Step {
        let busy: Bool
        let wake: Double?
    }

    /// Where the packs stand for a view size, and each pack's box on screen in points.
    struct Layout {
        let positions: [SIMD2<Float>]
        let distance: Float
        let rects: [CGRect]
    }

    static let fieldOfView: Float = 26
    /// How far apart the packs of a fan stand.
    private static let fanStep: Float = 0.74
    /// The exposure the camera adds; the card stack takes it off again, so its colours are the card back's.
    private static let exposure: CGFloat = 0.1
    private static let pw = PackPouch.width
    private static let ph = PackPouch.height
    /// The cards inside: a real card's shape, as wide as fits the pouch with room to spare; `stackCount` of them are drawn.
    private static let cardWidth: Float = 0.8
    private static let cardHeight: Float = cardWidth * 680 / 488
    private static let stackCount = 5

    let scene = SCNScene()
    let camera = SCNNode()
    let mode: Mode
    let still: Bool
    var events: PackSceneEvents
    private(set) var packs: [PackModel] = []
    private let key = SCNNode()
    private let rim = SCNNode()
    /// Light along the seam as it tears, anchored at the seam's left end.
    private let slit = SCNNode()
    /// The hot point at the tear's front.
    private let front: SCNNode
    /// Light pouring up out of the opening, behind the cards.
    private let spill = SCNNode()
    /// The opened pack's cards, front card first, in the pack's `turn`.
    private var stack: [SCNNode] = []
    private let sparkNode = SCNNode()
    private let sparks: SCNParticleSystem
    private let burst: SCNParticleSystem
    private var size = CGSize(width: 1, height: 1)
    private var layout = Layout(positions: [], distance: 5, rects: [])
    /// The finger, -1…1 across the view (y up), and where it is on the packs' plane.
    private var pointer: SIMD2<Float>?
    private var world = SIMD2<Float>(0, 0)
    private var hover: Int?
    private var chosen: Int?
    private var chosenAt: Double = 0
    private var chooseSent = false
    private struct Drag {
        var x: Float
        var start: CGPoint
        var rip: Bool
        var moved: Bool
    }
    private var drag: Drag?
    private var auto = false
    private var ripStarted = false
    private var openedAt: Double?
    private var openedSent = false
    /// Seconds of scene time (frames only); `last` is the previous frame's wall time.
    private var clock: Double = 0
    private var last: Double?
    private var shownAt: Double?
    /// The tear hint: a light runs along the line, twice, while nobody touches the pack.
    private var hintAt: Double?
    private var hints = 2
    /// A fan: when the light next crosses the foil, and how often it still does.
    private var sweepAt: Double?
    private var sweeps = 3
    private var sparkUntil: Double = 0

    /// `back` is the card back as the screen draws it: given, a torn pack's cards slide up out of it.
    init(specs: [PackSpec], arts: [PackArt], mode: Mode, still: Bool, back: CGImage? = nil, events: PackSceneEvents) {
        self.mode = mode
        self.still = still
        self.events = events
        front = Self.sprite(PackPaint.glow(), tint: PackPaint.color("#fff4d6"))
        let spark = PackPaint.glow(PackPaint.rgba(255, 226, 160, 0.9), PackPaint.rgba(255, 190, 110, 0))
        sparks = Self.sparks(spark, burst: false)
        burst = Self.sparks(spark, burst: true)
        // The seam's line sits a quarter up its image; it draws over the pack.
        let slitPlane = Self.sprite(PackPaint.slit(), tint: PackPaint.color("#ffe6bc"))
        slitPlane.opacity = 1
        slitPlane.simdPosition = SIMD3(0.5, 0.25, 0)
        slitPlane.geometry?.firstMaterial?.readsFromDepthBuffer = false
        slitPlane.renderingOrder = 12
        slit.addChildNode(slitPlane)
        // Anchored at the lip. Depth-tested, so the cards stand dark against it with light around their edges.
        let spillPlane = Self.sprite(PackPaint.spill(), tint: PackPaint.color("#ffe2b0"))
        spillPlane.opacity = 1
        spillPlane.simdPosition = SIMD3(0, 0.5, 0)
        spill.addChildNode(spillPlane)

        let lens = SCNCamera()
        lens.fieldOfView = CGFloat(Self.fieldOfView)
        lens.projectionDirection = .vertical
        lens.zNear = 0.1
        lens.zFar = 50
        lens.wantsHDR = true
        lens.wantsExposureAdaptation = false
        lens.exposureOffset = Self.exposure
        lens.minimumExposure = -1
        lens.maximumExposure = 1
        lens.bloomIntensity = 0
        camera.camera = lens
        scene.rootNode.addChildNode(camera)

        scene.lightingEnvironment.contents = PackPaint.studio()
        scene.lightingEnvironment.intensity = 1.5
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = PackPaint.color("#ffffff")
        ambient.light?.intensity = 120
        scene.rootNode.addChildNode(ambient)
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.color = PackPaint.color("#fff1dc")
        key.light?.intensity = 1900
        key.simdPosition = SIMD3(-1.2, 1.6, 4)
        key.simdLook(at: .zero)
        scene.rootNode.addChildNode(key)
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.color = PackPaint.color("#ff9a4a")
        rim.light?.intensity = 2600
        rim.light?.attenuationStartDistance = 0
        rim.light?.attenuationEndDistance = 6
        rim.light?.attenuationFalloffExponent = 2
        rim.simdPosition = SIMD3(-1.6, 1.2, -1.2)
        scene.rootNode.addChildNode(rim)

        packs = zip(specs, arts).enumerated().map { index, pair in PackModel(spec: pair.0, art: pair.1, index: index) }
        for pack in packs { scene.rootNode.addChildNode(pack.group) }
        for node in [slit, front, spill] {
            node.opacity = 0
            scene.rootNode.addChildNode(node)
        }
        if mode == .tear, !still, let back, let pack = packs.first {
            let plane = SCNPlane(width: CGFloat(Self.cardWidth), height: CGFloat(Self.cardHeight))
            plane.materials = [Self.cardMaterial(back)]
            stack = (0..<Self.stackCount).map { _ in
                let card = SCNNode(geometry: plane)
                card.isHidden = true
                pack.turn.addChildNode(card)
                return card
            }
        }
        sparkNode.addParticleSystem(sparks)
        scene.rootNode.addChildNode(sparkNode)

        if mode == .tear && still, let pack = packs.first {
            pack.tear = 1
            pack.torn = true
            pack.group.isHidden = true
            openedSent = true
            DispatchQueue.main.async { [weak self] in self?.events.opened?(nil) }
        }
    }

    // MARK: Layout

    /// Upright, up to three packs to choose from stand down the page with their names beside them.
    static func isList(count n: Int, mode: Mode, size: CGSize) -> Bool { mode == .choose && (1...3).contains(n) && size.height > size.width }

    static func layout(count n: Int, mode: Mode, size: CGSize) -> Layout {
        guard n > 0 else { return Layout(positions: [], distance: 5, rects: []) }
        let w = max(1, size.width), h = max(1, size.height)
        if mode == .fan {
            let middle = Float(n - 1) / 2, tanHalf = tan(fieldOfView / 2 * .pi / 180)
            let positions: [SIMD2<Float>] = (0..<n).map { SIMD2((Float($0) - middle) * fanStep, -abs(Float($0) - middle) * 0.1) }
            // The outer packs lean out, so their corners reach further than their middles.
            let wide = middle > 0 ? 2 * fanStep * middle + 1.4 : pw + 0.16, tall = ph + (middle > 0 ? 0.34 : 0.16)
            let distance = max(tall / 2 / tanHalf, wide / 2 / (tanHalf * Float(w / h)))
            return Layout(positions: positions, distance: distance + 0.1, rects: positions.map { _ in CGRect(origin: .zero, size: size) })
        }
        if isList(count: n, mode: mode, size: size) {
            let gap: Float = 0.22, tall = Float(n) * ph + Float(n - 1) * gap + 0.3, tanHalf = tan(fieldOfView / 2 * .pi / 180)
            // As tall as fits, but never wider than two fifths of the page: the names need the rest.
            let unit = min(h / CGFloat(tall), w * 0.4 / CGFloat(pw))
            let distance = Float(h / unit) / (2 * tanHalf)
            let x = Float((22 + CGFloat(pw) * unit / 2 - w / 2) / unit)
            let positions: [SIMD2<Float>] = (0..<n).map { SIMD2(x, (Float(n - 1) / 2 - Float($0)) * (ph + gap)) }
            return Layout(positions: positions, distance: distance, rects: positions.map { p in
                CGRect(x: w / 2 + CGFloat(p.x - pw / 2) * unit, y: h / 2 - CGFloat(p.y + ph / 2) * unit, width: CGFloat(pw) * unit, height: CGFloat(ph) * unit)
            })
        }
        let aspect = Float(w / h)
        let cols = mode == .tear ? 1 : aspect >= 1.25 || n <= 2 ? n : 2
        let rows = (n + cols - 1) / cols
        let gap: Float = 0.3
        let positions: [SIMD2<Float>] = (0..<n).map { i in
            let c = i % cols, r = i / cols
            let inRow = min(cols, n - r * cols)
            return SIMD2((Float(c) - Float(inRow - 1) / 2) * (pw + gap), (Float(rows - 1) / 2 - Float(r)) * (ph + gap))
        }
        let cw = Float(cols) * pw + Float(cols - 1) * gap + 0.25, ch = Float(rows) * ph + Float(rows - 1) * gap + 0.35
        let tanHalf = tan(fieldOfView / 2 * .pi / 180)
        let distance = max(ch / 2 / tanHalf, cw / 2 / (tanHalf * aspect)) * (mode == .tear ? 0.98 : 1.04)
        let unit = h / CGFloat(2 * distance * tanHalf)
        let rects = positions.map { p in
            CGRect(x: w / 2 + CGFloat(p.x - pw / 2) * unit, y: h / 2 - CGFloat(p.y + ph / 2) * unit, width: CGFloat(pw) * unit, height: CGFloat(ph) * unit)
        }
        return Layout(positions: positions, distance: distance, rects: rects)
    }

    func layout(size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        self.size = size
        layout = Self.layout(count: packs.count, mode: mode, size: size)
        for (pack, position) in zip(packs, layout.positions) {
            pack.home = position
            pack.group.simdPosition = SIMD3(position.x, position.y, 0)
            if mode == .fan {
                // The middle one stands in front; the others lean out behind it and turn a little away.
                let side = position.x / Self.fanStep
                pack.group.simdPosition.z = -abs(side) * 0.2
                pack.group.simdEulerAngles = SIMD3(0, side * 0.2, -side * 0.21)
            }
        }
        camera.simdPosition = SIMD3(0, 0, layout.distance)
    }

    // MARK: Touch (view points, origin top left)

    /// Puts the pointer at a view point; answers the pack under it.
    @discardableResult private func point(at location: CGPoint) -> Int? {
        let ndc = SIMD2(Float(location.x / size.width) * 2 - 1, 1 - Float(location.y / size.height) * 2)
        pointer = ndc
        let tanHalf = tan(Self.fieldOfView / 2 * .pi / 180)
        world = SIMD2(ndc.x * tanHalf * Float(size.width / size.height) * layout.distance, ndc.y * tanHalf * layout.distance)
        return layout.positions.firstIndex { abs(world.x - $0.x) <= Self.pw / 2 && abs(world.y - $0.y) <= Self.ph / 2 }
    }

    func touchBegan(_ location: CGPoint) {
        let hit = point(at: location)
        if mode == .choose { hover = chosen == nil ? hit : nil }
        var rip = false
        if mode == .tear, hit != nil, let home = layout.positions.first {
            rip = (world.y - home.y) / Self.ph + 0.5 > 0.68
        }
        drag = Drag(x: world.x, start: location, rip: rip, moved: false)
    }

    func touchMoved(_ location: CGPoint) {
        let hit = point(at: location)
        if mode == .choose { hover = chosen == nil ? hit : nil }
        guard var d = drag else { return }
        if hypot(location.x - d.start.x, location.y - d.start.y) > 6 { d.moved = true }
        drag = d
        guard d.rip, d.moved, !auto, let pack = packs.first, !pack.torn else { return }
        let progress = PackPouch.clamp(abs(world.x - d.x) / (Self.pw * 0.8), 0, 1)
        if !ripStarted && progress > 0.04 { startRip() }
        pack.tear = max(pack.tear, progress)
        if pack.tear >= 0.6 { auto = true }
    }

    func touchEnded(_ location: CGPoint) {
        let d = drag
        drag = nil
        let hit = point(at: location)
        if let d, !d.moved {
            if mode == .choose, let hit { pick(hit) }
            if mode == .tear { rip() }
        }
        pointer = nil
        hover = nil
    }

    func touchCancelled() {
        drag = nil
        pointer = nil
        hover = nil
    }

    /// Opens the sealed pack as if torn (a tap, or VoiceOver).
    func rip() {
        guard mode == .tear, let pack = packs.first, !pack.torn, !auto else { return }
        auto = true
        startRip()
    }

    func choose(_ index: Int) {
        guard mode == .choose, chosen == nil, packs.indices.contains(index) else { return }
        pick(index)
    }

    private func pick(_ index: Int) {
        guard chosen == nil else { return }
        chosen = index
        chosenAt = clock
        hover = nil
        if still {
            chooseSent = true
            events.choose?(index)
        }
    }

    private func startRip() {
        guard !ripStarted else { return }
        ripStarted = true
        events.rip?()
    }

    // MARK: Frames

    /// Moves everything to wall time `now` (seconds).
    func step(now: Double) -> Step {
        let dt = last.map { now - $0 }.map { $0 > 0.25 ? 0 : min(0.05, max(0, $0)) } ?? 0
        last = now
        clock += dt
        if shownAt == nil { shownAt = clock }
        if hintAt == nil { hintAt = now + 0.9 }
        var busy = false
        let k = Float(1 - exp(-dt * 8))

        // The key light follows the finger, so the foil flashes as you move.
        var target = pointer.map { SIMD3($0.x * 3, $0.y * 2.5 + 1, 4) } ?? SIMD3(-1.2, 1.6, 4)
        var sway: Float = 0
        if mode == .fan, !still, pointer == nil, sweeps > 0 {
            let at = sweepAt ?? now + 0.5
            sweepAt = at
            let t = Float((now - at) / 1.7)
            if t >= 1 { sweeps -= 1; sweepAt = now + 5 }
            else if t >= 0 { target = SIMD3(-3.4 + 6.8 * t, 1.3, 3.4); sway = sin(t * .pi * 2) * 0.13; busy = true }
        }
        let light = key.simdPosition + (target - key.simdPosition) * Float(1 - exp(-dt * 6))
        key.simdPosition = light
        key.simdLook(at: .zero)
        if simd_distance(light, target) > 0.01 { busy = true }

        for (i, pack) in packs.enumerated() {
            var tx: Float = 0, ty: Float = 0, lift: Float = 0
            // Once torn the pack settles square to the screen, so the card stack ends flat where the screen's cards take over.
            if pointer != nil && chosen == nil && !still && !pack.torn {
                if mode == .tear || hover == i {
                    tx = PackPouch.clamp(-(world.y - pack.home.y) * 0.28, -0.3, 0.3)
                    ty = PackPouch.clamp((world.x - pack.home.x) * 0.5, -0.42, 0.42)
                }
                if mode == .choose && hover == i { lift = 1 }
                if mode == .fan, let pointer { tx = -pointer.y * 0.26; ty = pointer.x * 0.5 }
            }
            if mode == .fan { ty += sway }
            let moving = abs(tx - pack.rx) + abs(ty - pack.ry) + abs(lift - pack.lift) > 0.001
            pack.rx += (tx - pack.rx) * k
            pack.ry += (ty - pack.ry) * k
            pack.lift += (lift - pack.lift) * k
            if moving { busy = true }
            var y = pack.lift * 0.1, z = pack.lift * 0.18, scale = 1 + pack.lift * 0.03
            var opacity: Float = 1
            // Choosing: the chosen pack comes forward, the others sink and fade.
            if let chosen {
                let c = Float(PackPouch.ease((clock - chosenAt) / 0.42))
                if i == chosen { z += c * 0.9; scale += c * 0.06 } else { y -= c * 0.6; opacity = 1 - c }
                if c < 1 { busy = true }
            }
            // Coming in: each pack rises into place, one after another.
            if !still, let shownAt {
                let e = Float(PackPouch.ease((clock - shownAt - Double(i) * 0.08) / 0.5))
                y -= (1 - e) * 0.35
                opacity *= e
                if e < 1 { busy = true }
            }
            pack.turn.simdPosition = SIMD3(0, y, z)
            pack.turn.simdScale = SIMD3(repeating: scale)
            pack.turn.simdEulerAngles = SIMD3(pack.rx, pack.ry, 0)
            pack.group.opacity = CGFloat(opacity)
        }

        if let chosen, !chooseSent {
            if clock - chosenAt >= 0.42 {
                chooseSent = true
                events.choose?(chosen)
            } else {
                busy = true
            }
        }
        var wake: Double?
        if mode == .fan, !still, sweeps > 0, let sweepAt { wake = max(0, sweepAt - now) }
        if mode == .tear {
            let (tearing, hint) = tearFrame(now: now, dt: dt)
            busy = busy || tearing
            wake = hint
        }
        if clock < sparkUntil || pointer != nil || drag != nil { busy = true }
        return Step(busy: busy, wake: wake)
    }

    /// The tear and the opening; answers whether it is moving, and when the next hint is due.
    private func tearFrame(now: Double, dt: Double) -> (Bool, Double?) {
        guard let pack = packs.first else { return (false, nil) }
        let shell = pack.shell
        let pw = Self.pw, ph = Self.ph
        let lip = (PackPouch.tear - 0.5) * ph
        if !pack.torn {
            var busy = false
            if auto {
                pack.tear = min(1, pack.tear + Float(dt) * 2.4)
                busy = true
            } else if drag == nil && pack.tear > 0 {
                pack.tear = max(0, pack.tear - Float(dt) * 2.5)
                busy = true
            }
            pack.peel(pack.tear)
            let u = min(1, pack.tear * 1.3)
            var wake: Double?
            if pack.tear > 0.01 {
                let at = shell.simdConvertPosition(SIMD3((u - 0.5) * pw, (PackPouch.tearV(u) - 0.5) * ph, 0.06), to: nil)
                front.simdPosition = at
                front.simdScale = SIMD3(repeating: 0.2 + Float.random(in: 0..<0.05))
                front.opacity = 0.9
                sparkNode.simdPosition = at
                sparks.birthRate = 54
                sparkUntil = clock + 1.2
                // Light leaks out of the seam as far as it has torn.
                slit.simdPosition = shell.simdConvertPosition(SIMD3(-pw / 2, lip, 0.04), to: nil)
                slit.simdScale = SIMD3(max(0.02, u * pw), 0.1, 1)
                slit.opacity = CGFloat(min(0.9, pack.tear * 3))
                hintAt = now + 3.5
                busy = true
            } else {
                sparks.birthRate = 0
                slit.opacity = 0
                front.opacity = 0
                if hints > 0, !still, let due = hintAt {
                    if now >= due {
                        // A light runs along the tear line.
                        let h = (now - due) / 1.1
                        if h > 1 {
                            hints -= 1
                            hintAt = now + 2.2
                        } else {
                            let along = Float(PackPouch.ease(h))
                            front.simdPosition = shell.simdConvertPosition(SIMD3((along - 0.5) * pw, (PackPouch.tearV(along) - 0.5) * ph, 0.07), to: nil)
                            front.simdScale = SIMD3(repeating: 0.18)
                            front.opacity = CGFloat(sin(Double.pi * min(1, max(0, h))) * 0.8)
                        }
                        busy = true
                    } else {
                        wake = due - now
                    }
                }
            }
            if pack.tear >= 1 {
                pack.torn = true
                openedAt = clock
                sparks.birthRate = 0
                let at = shell.simdConvertPosition(SIMD3(0, lip, 0.05), to: nil)
                var place = matrix_identity_float4x4
                place.columns.3 = SIMD4(at.x, at.y, at.z, 1)
                scene.addParticleSystem(burst, transform: SCNMatrix4(place))
                sparkUntil = clock + 1.6
                busy = true
            }
            return (busy, wake)
        }
        guard let openedAt else { return (false, nil) }
        let s = clock - openedAt
        // The strip flies off.
        let f = Float(PackPouch.ease(s / 0.7))
        pack.strip.simdPosition = SIMD3(f * 0.9, f * 1.3, f * 0.5)
        pack.strip.simdEulerAngles = SIMD3(0, 0, -f * 1.1)
        pack.strip.isHidden = s >= 0.75
        front.opacity = CGFloat(max(0, 0.9 - s * 6))
        // The seam flashes its whole length and fades; light pours up out of the opening and goes with the pack.
        slit.simdPosition = shell.simdConvertPosition(SIMD3(-pw / 2, lip, 0.04), to: nil)
        slit.simdScale = SIMD3(pw, 0.1 + Float(PackPouch.ease(s / 0.2)) * 0.04, 1)
        slit.opacity = CGFloat(max(0, 1 - s / 0.4))
        // The pouch slides down and away (slow, then quicker) and fades.
        let drop = PackPouch.smooth(0.22, 1.05, Float(s))
        shell.simdPosition = SIMD3(0, -drop * 2.7, 0)
        shell.simdEulerAngles = SIMD3(drop * 0.4, 0, 0)
        shell.opacity = CGFloat(s > 0.65 ? max(0, 1 - (s - 0.65) / 0.4) : 1)
        var handoff = 1.0
        if !stack.isEmpty {
            handoff = 1.15
            // The cards slide up out of it, the back ones a beat behind, then the stack comes forward, squared up.
            let start = lip - 0.035 - Self.cardHeight / 2
            let present = PackPouch.smooth(0.55, 1.1, Float(s))
            let loose = 1 - present, count = Float(stack.count)
            for (k, card) in stack.enumerated() {
                let kf = Float(k), side: Float = k % 2 == 1 ? -1 : 1
                card.isHidden = false
                let rise = Float(PackPouch.ease((s - 0.06 - Double(k) * 0.035) / 0.5))
                let y = start + rise * 0.22
                card.simdPosition = SIMD3(loose * side * kf * 0.006, y + (0.03 - y) * present - kf * 0.004 * loose,
                                          (count / 2 - kf) * 0.004 + present * 0.4 - kf * present * 0.002)
                card.simdEulerAngles = SIMD3(0, 0, -loose * side * kf * 0.012)
            }
        }
        // Behind the back card, whatever the falling pouch's tilt, so the cards stand against the light (web lesson: placed
        // from the tilting pouch alone, it swung in front of them).
        let r = Float(PackPouch.ease(s / 0.35))
        var spillAt = shell.simdConvertPosition(SIMD3(0, lip - 0.01, -0.012), to: nil)
        if let back = stack.last { spillAt.z = min(spillAt.z, back.simdWorldPosition.z - 0.03) }
        spill.simdPosition = spillAt
        spill.simdScale = SIMD3(pw * (1.1 + r * 0.3), ph * (0.15 + r * 0.7), 1)
        spill.opacity = CGFloat(r * (1 - PackPouch.smooth(0.35, 0.8, Float(s))))
        if s > handoff && !openedSent {
            openedSent = true
            events.opened?(stack.isEmpty ? nil : stackRect())
        }
        if s > handoff + 0.4 {
            shell.isHidden = true
            if stack.isEmpty { pack.group.isHidden = true }
            self.openedAt = nil
            return (false, nil)
        }
        return (true, nil)
    }

    /// The front card's box on screen, in view points (the camera looks straight down -z from `layout.distance`).
    private func stackRect() -> CGRect {
        guard let card = stack.first, size.width > 0, size.height > 0 else { return .zero }
        let tanHalf = tan(Self.fieldOfView / 2 * .pi / 180), aspect = Float(size.width / size.height)
        let eye = camera.simdWorldPosition
        let corners: [SIMD2<Float>] = [SIMD2(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)]
        let points = corners.map { corner -> CGPoint in
            let p = card.simdConvertPosition(SIMD3(corner.x * Self.cardWidth / 2, corner.y * Self.cardHeight / 2, 0), to: nil) - eye
            let depth = max(0.01, -p.z)
            let x = p.x / depth / (tanHalf * aspect), y = p.y / depth / tanHalf
            return CGPoint(x: CGFloat(x + 1) / 2 * size.width, y: CGFloat(1 - y) / 2 * size.height)
        }
        let xs = points.map(\.x), ys = points.map(\.y)
        let left = xs.min() ?? 0, top = ys.min() ?? 0
        return CGRect(x: left, y: top, width: (xs.max() ?? 0) - left, height: (ys.max() ?? 0) - top)
    }

    // MARK: Parts

    /// A flat glow facing the camera, added on top of what is behind it.
    private static func sprite(_ image: CGImage, tint: CGColor) -> SCNNode {
        let plane = SCNPlane(width: 1, height: 1)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.multiply.contents = tint
        material.blendMode = .add
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.renderingOrder = 10
        node.opacity = 0
        return node
    }

    /// A card back in the stack: unlit, its rounded corners cut by the picture's alpha, and the camera's exposure taken off
    /// so its colours are the picture's and the screen's cards take over without a change.
    private static func cardMaterial(_ back: CGImage) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = back
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 8
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.shaderModifiers = [.fragment: """
        #pragma arguments
        float exposureUndo;
        #pragma body
        if (_output.color.a < 0.5) {
            discard_fragment();
        }
        _output.color = float4(_output.color.rgb * exposureUndo, 1.0);
        """]
        material.setValue(NSNumber(value: Double(pow(2, -exposure))), forKey: "exposureUndo")
        return material
    }

    /// Sparks from the tear front (a stream while it tears), or the burst out of the opening.
    private static func sparks(_ image: CGImage, burst: Bool) -> SCNParticleSystem {
        let system = SCNParticleSystem()
        system.particleImage = image
        system.blendMode = .additive
        system.isLightingEnabled = false
        system.sortingMode = .none
        system.isAffectedByGravity = false
        system.acceleration = SCNVector3(SIMD3<Float>(0, -2.2, 0))
        system.particleLifeSpan = 0.8
        system.particleLifeSpanVariation = 0.6
        // The web's sparks are 0.05 point sprites with size attenuation, which comes to 0.05 × tan(13°) in world units.
        system.particleSize = 0.0115
        system.particleSizeVariation = 0.004
        system.emittingDirection = SCNVector3(SIMD3<Float>(0.2, 1, 0.5))
        system.spreadingAngle = burst ? 55 : 40
        system.particleVelocity = burst ? 1.6 : 0.9
        system.particleVelocityVariation = burst ? 1.4 : 0.8
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]
        system.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        if burst {
            system.birthRate = 920
            system.emissionDuration = 0.05
            system.loops = false
            system.emitterShape = SCNBox(width: CGFloat(PackPouch.width), height: 0.01, length: 0.01, chamferRadius: 0)
            system.birthLocation = .volume
        } else {
            system.birthRate = 0
            system.loops = true
        }
        return system
    }
}

/// One pack: its pouch (body and the strip above the tear, front and back), its two painted materials and its motion.
final class PackModel {
    let group = SCNNode()
    let turn = SCNNode()
    /// The pouch itself, inside `turn`: it drops away on its own while the cards (also in `turn`) rise out of it.
    let shell = SCNNode()
    let strip = SCNNode()
    private let stripNodes: [SCNNode]
    var home = SIMD2<Float>(0, 0)
    var rx: Float = 0
    var ry: Float = 0
    var lift: Float = 0
    var tear: Float = 0
    var torn = false
    private var peeled: Float = 0

    init(spec: PackSpec, art: PackArt, index: Int) {
        let face = Self.material(art.face, spec: spec, normal: 1)
        let back = Self.material(art.back, spec: spec, normal: 1)
        func node(_ mesh: PouchMesh, _ material: SCNMaterial) -> SCNNode {
            let geometry = mesh.rest.copy() as! SCNGeometry
            geometry.materials = [material]
            let made = SCNNode(geometry: geometry)
            made.name = "pack-\(index)"
            return made
        }
        let body = [node(PouchMesh.bodyFront, face), node(PouchMesh.bodyBack, back)]
        stripNodes = [node(PouchMesh.stripFront, face), node(PouchMesh.stripBack, back)]
        for bodyNode in body { shell.addChildNode(bodyNode) }
        for stripNode in stripNodes { strip.addChildNode(stripNode) }
        shell.addChildNode(strip)
        turn.addChildNode(shell)
        group.addChildNode(turn)
    }

    /// Peels the strip back from the left as far as `p` (0–1): the torn part swings up around the tear front and curls
    /// toward you (the web's Pack.peel, vertex for vertex).
    func peel(_ p: Float) {
        guard p != peeled else { return }
        peeled = p
        let front = min(1, p * 1.3)
        let fx = (front - 0.5) * PackPouch.width, fy = (PackPouch.tearV(front) - 0.5) * PackPouch.height
        for (mesh, node) in zip([PouchMesh.stripFront, PouchMesh.stripBack], stripNodes) {
            var out = mesh.base
            for k in out.indices {
                let lead = front - mesh.us[k]
                guard lead > 0 else { continue }
                let x0 = mesh.base[k].x, y0 = mesh.base[k].y, z0 = mesh.base[k].z
                let a = min(1, lead * 2.2)
                // Toward you around the tear line, a little.
                let ry = y0 - mesh.hinge[k]
                let th = a * 0.45 + ry * 0.8 * a
                let y1 = mesh.hinge[k] + ry * cos(th) - z0 * sin(th)
                let z1 = ry * sin(th) + z0 * cos(th)
                // Up and away around the tear front: further from the front, further it has swung.
                let phi = -a * 0.2
                let dx = x0 - fx, dy = y1 - fy
                out[k] = SIMD3(fx + dx * cos(phi) - dy * sin(phi), fy + dx * sin(phi) + dy * cos(phi) + a * 0.06, z1 + a * 0.04)
            }
            let materials = node.geometry?.materials ?? []
            let geometry = mesh.geometry(out)
            geometry.materials = materials
            node.geometry = geometry
        }
    }

    /// The foil: painted colour (its alpha cuts the seals' zigzag), roughness and metalness, a clear coat where the film
    /// is, the pressed relief as normals, and a thin-film tint toward the edges (SceneKit has no iridescence of its own).
    private static func material(_ maps: PackFaceMaps, spec: PackSpec, normal: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = maps.color
        material.roughness.contents = maps.surface
        material.roughness.textureComponents = .green
        material.metalness.contents = maps.surface
        material.metalness.textureComponents = .blue
        material.clearCoat.contents = maps.surface
        material.clearCoat.textureComponents = .red
        material.clearCoat.intensity = 0.55
        material.clearCoatRoughness.contents = NSNumber(value: 0.16)
        material.normal.contents = maps.normal
        material.normal.intensity = normal
        for property in [material.diffuse, material.roughness, material.metalness, material.clearCoat, material.normal] {
            property.mipFilter = .linear
            property.minificationFilter = .linear
            property.magnificationFilter = .linear
            property.maxAnisotropy = 8
            property.wrapS = .clamp
            property.wrapT = .clamp
        }
        material.isDoubleSided = false
        material.shaderModifiers = [.surface: Self.surfaceShader]
        material.setValue(NSNumber(value: spec.prism ? 0.9 : 0.4), forKey: "filmStrength")
        material.setValue(NSNumber(value: spec.prism ? 1.3 : 0.55), forKey: "filmSpread")
        return material
    }

    private static let surfaceShader = """
    #pragma arguments
    float filmStrength;
    float filmSpread;
    #pragma body
    if (_surface.diffuse.a < 0.5) {
        discard_fragment();
    }
    _surface.diffuse.a = 1.0;
    float facing = clamp(dot(_surface.normal, _surface.view), 0.0, 1.0);
    float film = 1.0 - facing;
    float3 hue = 0.5 + 0.5 * cos(6.28318 * (float3(0.0, 0.33, 0.67) + film * filmSpread + 0.1));
    float amount = filmStrength * clamp(_surface.clearCoat / 0.3, 0.0, 1.0) * smoothstep(0.05, 0.85, film);
    _surface.diffuse.rgb = mix(_surface.diffuse.rgb, _surface.diffuse.rgb * (0.55 + 0.9 * hue), amount);
    """
}

/// One side of the pouch between two lines across it (u, v from 0 at the bottom left), as SceneKit geometry: puffed by
/// `bulge`, pinched by `pinch`, with normals and tangents worked out from the surface.
final class PouchMesh {
    static let bodyFront = PouchMesh(from: { _ in 0 }, to: PackPouch.tearV, rows: PackPouch.bodyRows, side: 1)
    static let bodyBack = PouchMesh(from: { _ in 0 }, to: PackPouch.tearV, rows: PackPouch.bodyRows, side: -1)
    static let stripFront = PouchMesh(from: PackPouch.tearV, to: { _ in 1 }, rows: PackPouch.stripRows, side: 1)
    static let stripBack = PouchMesh(from: PackPouch.tearV, to: { _ in 1 }, rows: PackPouch.stripRows, side: -1)

    let side: Float
    let columns: Int
    let base: [SIMD3<Float>]
    let us: [Float]
    let hinge: [Float]
    private let indices: [UInt16]
    private let texcoords: SCNGeometrySource
    private let element: SCNGeometryElement
    private(set) lazy var rest: SCNGeometry = geometry(base)

    init(from: (Float) -> Float, to: (Float) -> Float, rows: Int, side: Float) {
        let columns = PackPouch.columns
        self.side = side
        self.columns = columns
        var base: [SIMD3<Float>] = [], us: [Float] = [], hinge: [Float] = [], uv: [Float] = []
        for j in 0...rows {
            for i in 0...columns {
                let u = Float(i) / Float(columns)
                let a = from(u), b = to(u), v = a + (b - a) * Float(j) / Float(rows)
                base.append(SIMD3((u - 0.5) * PackPouch.width * PackPouch.pinch(v), (v - 0.5) * PackPouch.height, side * PackPouch.bulge(u, v)))
                us.append(u)
                hinge.append((PackPouch.tearV(u) - 0.5) * PackPouch.height)
                // Image rows run down from the top: the texture's v is 1 at the bottom of the pack.
                uv.append(side > 0 ? u : 1 - u)
                uv.append(1 - v)
            }
        }
        var indices: [UInt16] = []
        for j in 0..<rows {
            for i in 0..<columns {
                let a = UInt16(j * (columns + 1) + i), b = a + 1, c = a + UInt16(columns + 1), d = c + 1
                if side > 0 { indices += [a, b, d, a, d, c] } else { indices += [a, d, b, a, c, d] }
            }
        }
        self.base = base
        self.us = us
        self.hinge = hinge
        self.indices = indices
        texcoords = Self.source(uv, .texcoord, components: 2)
        element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
    }

    /// The mesh with these vertex positions; normals from the faces around each vertex, tangents along the image's width.
    func geometry(_ positions: [SIMD3<Float>]) -> SCNGeometry {
        var normals = [SIMD3<Float>](repeating: .zero, count: positions.count)
        var t = 0
        while t < indices.count {
            let a = Int(indices[t]), b = Int(indices[t + 1]), c = Int(indices[t + 2])
            let n = simd_cross(positions[b] - positions[a], positions[c] - positions[a])
            normals[a] += n
            normals[b] += n
            normals[c] += n
            t += 3
        }
        var normalData: [Float] = [], tangentData: [Float] = [], vertexData: [Float] = []
        normalData.reserveCapacity(positions.count * 3)
        tangentData.reserveCapacity(positions.count * 4)
        vertexData.reserveCapacity(positions.count * 3)
        let width = columns + 1
        for k in positions.indices {
            let n = simd_length(normals[k]) > 0 ? simd_normalize(normals[k]) : SIMD3<Float>(0, 0, side)
            let i = k % width, row = k - i
            let along = (positions[row + min(columns, i + 1)] - positions[row + max(0, i - 1)]) * side
            var tangent = along - n * simd_dot(n, along)
            tangent = simd_length(tangent) > 0 ? simd_normalize(tangent) : SIMD3<Float>(side, 0, 0)
            vertexData += [positions[k].x, positions[k].y, positions[k].z]
            normalData += [n.x, n.y, n.z]
            tangentData += [tangent.x, tangent.y, tangent.z, 1]
        }
        return SCNGeometry(sources: [Self.source(vertexData, .vertex, components: 3), Self.source(normalData, .normal, components: 3),
                                     Self.source(tangentData, .tangent, components: 4), texcoords],
                           elements: [element])
    }

    private static func source(_ values: [Float], _ semantic: SCNGeometrySource.Semantic, components: Int) -> SCNGeometrySource {
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        return SCNGeometrySource(data: data, semantic: semantic, vectorCount: values.count / components, usesFloatComponents: true,
                                 componentsPerVector: components, bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                 dataStride: MemoryLayout<Float>.size * components)
    }
}
