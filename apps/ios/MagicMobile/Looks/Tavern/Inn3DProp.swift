import CoreGraphics
import Foundation
import Metal
import SceneKit
import simd

/// Where the app's 3D things come from: the asset catalog, or a folder while they are being made.
struct Inn3DShelf {
    var mesh: (String) -> Data?
    /// A texture; the flag tells a colour from a measure.
    var picture: (String, Bool) -> MTLTexture?
}

/// One thing of Tavern's in real 3D with its living flames: its scene, its light and its place before the painting. Platform neutral; the
/// view that shows it and the clock that moves it are in Inn3DView.swift.
final class Inn3DProp {
    /// `pair`: the two candles on the far table of the room; `board`: the one on the table while you play.
    enum Kind: String, CaseIterable { case candle1, candle2, candle3, lantern, mug, hearth, pair, board

        /// The size it is drawn in, in the pages' points at 390 wide.
        var size: CGSize {
            switch self {
            case .candle1, .candle2: CGSize(width: 96, height: 108)
            case .candle3: CGSize(width: 96, height: 112)
            case .lantern: CGSize(width: 84, height: 150)
            case .mug: CGSize(width: 88, height: 88)
            case .hearth: CGSize(width: 114, height: 82)
            case .pair: CGSize(width: 84, height: 40)
            case .board: CGSize(width: 84, height: 104)
            }
        }
        var onBoard: Bool { self == .board }
        var swings: Bool { self == .lantern }
        /// Its own place on the flames' clock. The mug stands in the hearth's light.
        var seed: Float { self == .mug ? Kind.hearth.seed : Float((Self.allCases.firstIndex(of: self) ?? 0) + 1) * 11.7 }
        /// 30 steps a second in the menus, 24 on the board, half of it on a warm phone.
        func step(light: Bool) -> Double { (light ? 2 : 1) / (onBoard ? 24 : 30) }

        /// Where the model stands in its picture and how the painter looked at it.
        fileprivate var stand: Stand {
            switch self {
            case .candle1: Stand(mesh: "candle1", unit: 24, pitch: 9.5, feet: [CGPoint(x: 44, y: 101)], flame: CGSize(width: 0.36, height: 0.92))
            case .candle2: Stand(mesh: "candle2", unit: 24, pitch: 9.5, feet: [CGPoint(x: 48, y: 101)], flame: CGSize(width: 0.31, height: 0.80))
            case .candle3: Stand(mesh: "candle3", unit: 24, pitch: 9.5, feet: [CGPoint(x: 48, y: 105)], flame: CGSize(width: 0.27, height: 0.70))
            case .lantern: Stand(mesh: "lantern", unit: 33, pitch: 4, feet: [CGPoint(x: 42, y: 8)], flame: CGSize(width: 0.30, height: 0.66))
            case .mug: Stand(mesh: "mug", unit: 27, pitch: 12.5, feet: [CGPoint(x: 50, y: 76)], flame: .zero)
            case .hearth: Stand(mesh: "hearth", unit: 31, pitch: 11, feet: [CGPoint(x: 52, y: 71)], flame: .zero)
            case .pair: Stand(mesh: "stub", unit: 8.2, pitch: 15, feet: [CGPoint(x: 12.4, y: 30.4), CGPoint(x: 70.6, y: 33.4)], flame: CGSize(width: 0.42, height: 1.05))
            case .board: Stand(mesh: "board", unit: 18.5, pitch: 73, feet: [CGPoint(x: 42, y: 62)], flame: CGSize(width: 0.50, height: 1.0), yaw: 142)
            }
        }
    }

    fileprivate struct Stand {
        let mesh: String
        /// Points of the picture to one unit of the model.
        let unit: CGFloat
        /// How far from above it is seen, in degrees.
        let pitch: Float
        /// Where the model's origin lies in the picture, once for each time it stands there.
        let feet: [CGPoint]
        let flame: CGSize
        /// How far it is turned on its foot, in degrees.
        var yaw: Float = 0
    }

    struct Pose: Equatable {
        /// Seconds on the page's clock.
        var time: Double = 0
        /// 1: burns bright, as the chosen candle does; 0: kept low.
        var glow: Float = 1
        /// How far the thing has swung, in radians.
        var swing: Float = 0
    }

    let kind: Kind
    var size: CGSize { kind.size }
    let scene = SCNScene()
    let camera = SCNNode()
    private var fires: [Fire] = []
    private var skin = SCNMaterial()
    private var fireside: [(light: SCNLight, power: CGFloat)] = []
    /// What falls on a candlestick from the room; a candle kept low stands in the dark.
    private var daylight: [(light: SCNLight, power: CGFloat)] = []
    private let hinge = SCNNode()

    private struct Fire {
        let material: SCNMaterial; let light: SCNLight?; let seed: Float
        /// Which sheet of the hearth's fire it is.
        var sheet: Float?
    }

    init?(_ kind: Kind, shelf: Inn3DShelf, library: MTLLibrary) {
        self.kind = kind
        let stand = kind.stand, name = "inn3d-" + stand.mesh
        guard let packed = shelf.mesh(name), let model = Inn3DModel(packed: packed) else { return nil }
        skin = Self.skin(name, shelf)
        model.geometry.materials = [skin]
        scene.rootNode.addChildNode(hinge)

        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.orthographicScale = Double(size.height / stand.unit / 2)
        lens.zNear = 0.1; lens.zFar = 60
        camera.camera = lens
        camera.simdOrientation = simd_quatf(angle: -stand.pitch * .pi / 180, axis: SIMD3(1, 0, 0))
        scene.rootNode.addChildNode(camera)
        // From a place in the picture to where that is before the eye.
        func spot(_ point: CGPoint) -> SIMD3<Float> { SIMD3(Float((point.x - size.width / 2) / stand.unit), Float((size.height / 2 - point.y) / stand.unit), 0) }
        camera.simdPosition = camera.simdOrientation.act(SIMD3(0, 0, 24))

        for (index, foot) in stand.feet.enumerated() {
            let body = SCNNode(geometry: model.geometry), turn = simd_quatf(angle: stand.yaw * .pi / 180, axis: SIMD3(0, 1, 0))
            body.simdOrientation = turn
            hinge.addChildNode(body)
            if index == 0, kind.swings { hinge.simdPosition = camera.simdOrientation.act(spot(foot)) } else { body.simdPosition = camera.simdOrientation.act(spot(foot)) }
            for (number, wick) in model.flames.enumerated() {
                burn(at: body.simdPosition + turn.act(wick), size: stand.flame, seed: kind.seed + Float(index * 5 + number) * 7.3, library: library)
            }
        }

        let warm: (CGFloat, CGFloat, CGFloat) = (1.0, 0.82, 0.55), honey: (CGFloat, CGFloat, CGFloat) = (1.0, 0.70, 0.36), moon: (CGFloat, CGFloat, CGFloat) = (0.34, 0.86, 0.84)
        scene.lightingEnvironment.contents = Self.room(fire: 0.25, moon: kind == .mug ? 0.5 : 0.35)
        scene.lightingEnvironment.intensity = 3.4
        switch kind {
        case .candle1, .candle2, .candle3, .pair:
            daylight = [(key(SIMD3(-3, 4, 5), colour: warm, power: 900), 900), (key(SIMD3(-1.5, -0.6, 5), colour: honey, power: 560), 560)]
        case .board:
            // Seen from above the dish faces the room's light: kept low, so the candle lights its own brass.
            scene.lightingEnvironment.intensity = 1.15
            key(SIMD3(-3, 2.4, -2.5), colour: warm, power: 200); key(SIMD3(-3, 2, 3.5), colour: honey, power: 210)
        case .lantern:
            scene.lightingEnvironment.intensity = 2.2
            key(SIMD3(-3.5, 1, 3), colour: honey, power: 900); key(SIMD3(4, 3, 2.5), colour: moon, power: 300)
        case .mug:
            scene.lightingEnvironment.intensity = 1.5
            fireside = [(key(SIMD3(-5, 0.6, 2.4), colour: (1.0, 0.66, 0.36), power: 1050), 1050), (key(SIMD3(-1.5, -2.2, 4), colour: (1.0, 0.72, 0.46), power: 260), 260)]
            key(SIMD3(4.5, -0.6, 1.8), colour: (0.55, 0.86, 0.88), power: 330); key(SIMD3(0.5, 5, 3), colour: warm, power: 420)
        case .hearth:
            scene.lightingEnvironment.intensity = 0.4
            kindle(at: hinge.simdPosition + camera.simdOrientation.act(spot(stand.feet[0])), library: library, wall: shelf.picture("inn3d-wall", true), unit: stand.unit)
        }
    }

    // MARK: Its parts

    private static func skin(_ name: String, _ shelf: Inn3DShelf) -> SCNMaterial {
        let skin = SCNMaterial()
        skin.lightingModel = .physicallyBased
        skin.diffuse.contents = shelf.picture(name + "-bc", true)
        skin.normal.contents = shelf.picture(name + "-n", false)
        let packed = shelf.picture(name + "-orm", false)
        for (property, channel) in [(skin.ambientOcclusion, SCNColorMask.red), (skin.roughness, .green), (skin.metalness, .blue)] {
            property.contents = packed
            property.textureComponents = channel
        }
        if let light = shelf.picture(name + "-e", true) { skin.emission.contents = light }
        // A soft shoulder instead of burnt-out brass, as the painter keeps his lights.
        skin.shaderModifiers = [.fragment: "float3 lit = max(_output.color.rgb, 0.0); _output.color.rgb = (1 - exp(-lit * 1.25)) * 0.98;"]
        for property in [skin.diffuse, skin.normal, skin.ambientOcclusion, skin.roughness, skin.metalness, skin.emission] { property.mipFilter = .linear; property.maxAnisotropy = 4 }
        return skin
    }

    private func sheet(_ width: CGFloat, _ height: CGFloat, _ fragment: String, _ library: MTLLibrary, blend: SCNBlendMode = .add) -> SCNNode {
        let quad = SCNPlane(width: width, height: height), program = SCNProgram(), fire = SCNMaterial()
        program.library = library
        program.vertexFunctionName = "innFlameVertex"; program.fragmentFunctionName = fragment
        program.isOpaque = false
        fire.program = program
        fire.blendMode = blend
        fire.writesToDepthBuffer = false
        fire.isDoubleSided = true
        quad.materials = [fire]
        let node = SCNNode(geometry: quad)
        node.renderingOrder = 10
        node.simdOrientation = camera.simdOrientation
        return node
    }

    private func lamp(_ place: SIMD3<Float>, colour: CGColor, reach: CGFloat) -> SCNLight {
        let light = SCNLight()
        light.type = .omni
        light.color = colour
        light.attenuationStartDistance = 0.4; light.attenuationEndDistance = reach; light.attenuationFalloffExponent = 1.6
        let node = SCNNode(); node.light = light; node.simdPosition = place
        hinge.addChildNode(node)
        return light
    }

    /// A flame on its wick, turned to the eye, and the light it gives: before and above it, so the wax is lit from the side it is seen from.
    private func burn(at place: SIMD3<Float>, size: CGSize, seed: Float, library: MTLLibrary) {
        let node = sheet(size.width * 6, size.height * 2, "innCandleFragment", library)
        node.simdPosition = place + node.simdOrientation.act(SIMD3(0, Float(size.height) * 0.5, 0.05))
        hinge.addChildNode(node)
        let light = lamp(place + SIMD3(0, 0.62, 0.75), colour: CGColor(srgbRed: 1, green: 0.78, blue: 0.48, alpha: 1), reach: 5)
        if let material = node.geometry?.firstMaterial { fires.append(Fire(material: material, light: light, seed: seed)) }
    }

    /// The hearth: the stones behind, a sheet of fire behind the logs, one among them and one before them.
    private func kindle(at foot: SIMD3<Float>, library: MTLLibrary, wall: MTLTexture?, unit: CGFloat) {
        let turn = camera.simdOrientation
        if let wall {
            let node = sheet(size.width / unit, size.height / unit, "innWallFragment", library, blend: .alpha)
            node.simdPosition = turn.act(SIMD3(0, 0, -9)); node.renderingOrder = -5
            if let material = node.geometry?.firstMaterial {
                material.blendMode = .alpha
                material.setValue(SCNMaterialProperty(contents: wall), forKey: "wall")
                fires.append(Fire(material: material, light: nil, seed: kind.seed))
            }
            hinge.addChildNode(node)
        }
        for (number, depth) in [Float(-0.95), -0.56, 0.62].enumerated() {
            let node = sheet(3.5, 2.3, "innHearthFragment", library)
            node.simdPosition = foot + SIMD3(0, 1.12 + (number == 2 ? 0.02 : 0.10), depth)
            let light = lamp(foot + [SIMD3(-0.7, 0.75, -0.3), SIMD3(0.55, 0.95, 0.35), SIMD3(-0.1, 0.35, 1.5)][number], colour: CGColor(srgbRed: 1, green: 0.50, blue: 0.16, alpha: 1), reach: 4.5)
            if let material = node.geometry?.firstMaterial { fires.append(Fire(material: material, light: light, seed: kind.seed + Float(number) * 3.1, sheet: Float(number))) }
            hinge.addChildNode(node)
        }
    }

    @discardableResult
    private func key(_ from: SIMD3<Float>, colour: (CGFloat, CGFloat, CGFloat), power: CGFloat) -> SCNLight {
        let light = SCNLight(); light.type = .directional; light.intensity = power
        light.color = CGColor(srgbRed: colour.0, green: colour.1, blue: colour.2, alpha: 1)
        let node = SCNNode(); node.light = light; node.simdPosition = from; node.simdLook(at: .zero)
        scene.rootNode.addChildNode(node)
        return light
    }

    /// The inn as brass sees it: the hearth's glow low on the left, a beam of light from above, moonlight behind on the right, the rest dark wood.
    static func room(fire: CGFloat, moon: CGFloat) -> CGImage? {
        let width = 256, height = 128
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.setFillColor(CGColor(srgbRed: 0.17, green: 0.088, blue: 0.04, alpha: 1)); canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ squash: CGFloat, _ colour: (CGFloat, CGFloat, CGFloat), _ strength: CGFloat) {
            let stops = [CGColor(srgbRed: colour.0, green: colour.1, blue: colour.2, alpha: strength), CGColor(srgbRed: colour.0, green: colour.1, blue: colour.2, alpha: 0)]
            guard let gradient = CGGradient(colorsSpace: space, colors: stops as CFArray, locations: [0, 1]) else { return }
            for shift in [-CGFloat(width), 0, CGFloat(width)] {
                canvas.saveGState()
                canvas.translateBy(x: x * CGFloat(width) + shift, y: y * CGFloat(height)); canvas.scaleBy(x: 1, y: squash)
                canvas.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
                canvas.restoreGState()
            }
        }
        glow(0.50, 0.98, 90, 0.42, (1.0, 0.72, 0.36), 0.75)
        glow(0.30, 0.50, 46, 0.9, (1.0, 0.52, 0.16), 0.5 + fire)
        glow(0.36, 0.60, 14, 1.0, (1.0, 0.88, 0.62), 1)
        glow(0.62, 0.72, 11, 0.8, (1.0, 0.80, 0.50), 0.8)
        glow(0.84, 0.55, 26, 1.1, (0.16, 0.62, 0.60), moon)
        return canvas.makeImage()
    }

    // MARK: A moment

    /// How bright a flame is now, round 1: a slow breath, a quick tremble and now and then a draught.
    static func flicker(_ time: Double, seed: Float) -> Float {
        func wave(_ rate: Double, _ shift: Double) -> Double { sin(time * rate + shift + 1.7 * sin(time * rate * 0.37 + shift * 2.1)) }
        let s = Double(seed), draught = max(0, wave(0.53, s * 1.3) - 0.72) * 0.9
        return Float(1 + 0.07 * wave(2.3, s) + 0.05 * wave(7.9, s * 3.1) + 0.03 * wave(17.3, s * 5.7) - draught * (0.5 + 0.5 * wave(13, s)))
    }

    func take(_ pose: Pose) {
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0
        hinge.simdOrientation = simd_quatf(angle: pose.swing, axis: SIMD3(0, 0, 1))
        var sum: Float = 0
        // Two flames do not light a thing twice as bright: the eye settles.
        let share = pow(CGFloat(max(1, kind == .pair ? 1 : fires.count)), 0.85) * (kind == .lantern ? 14 : kind == .board ? 2.1 : 1)
        for fire in fires {
            let now = Self.flicker(pose.time, seed: fire.seed)
            sum += now
            fire.light?.intensity = CGFloat(now) * (fire.sheet == nil ? CGFloat(34 + 71 * pose.glow) / share : 24)
            var state = SIMD4<Float>(Float(pose.time.truncatingRemainder(dividingBy: 4096)), fire.seed, 0.28 + 0.72 * pose.glow, fire.sheet ?? -pose.swing * 6)
            fire.material.setValue(Data(bytes: &state, count: 16), forKey: "s")
        }
        let all = CGFloat(fires.isEmpty ? Self.flicker(pose.time, seed: kind.seed) : sum / Float(fires.count))
        let room = CGFloat(0.34 + 0.66 * pose.glow)
        for side in daylight { side.light.intensity = side.power * room }
        if !daylight.isEmpty { scene.lightingEnvironment.intensity = 3.4 * room }
        for side in fireside { side.light.intensity = side.power * all }
        skin.emission.intensity = all * (kind == .hearth ? 1.7 : kind == .lantern ? 2.3 : kind == .board ? 0.3 : CGFloat(0.22 + 0.58 * pose.glow))
        SCNTransaction.commit()
    }
}
