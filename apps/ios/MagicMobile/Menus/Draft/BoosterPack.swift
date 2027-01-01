import Metal
import SceneKit
import SwiftUI
import UIKit

/// The draft's booster packs on the stage (the web's draft/BoosterPack.tsx Pack3DView): the 3D foil pouches of Pack3D.swift
/// in an SCNView, or, on a phone without Metal, flat SwiftUI packs. No pack carries card art. Frames run only while
/// something moves, at 30 a second while the phone is hot.
enum PackLook: Hashable {
    case theme(PackDraft.Theme)
    case commander
    case roll

    /// The key into PackFoil's tables.
    var key: String {
        switch self {
        case .commander: return "commander"
        case .roll: return "roll"
        case .theme(let theme): return theme.rawValue
        }
    }

    /// The deep colour and the light that marbles through it.
    var foil: (Color, Color) {
        let hex = PackFoil.colors[key] ?? PackFoil.colors["everything"]!
        return (Color(draftHex: hex.0), Color(draftHex: hex.1))
    }
}

/// One pack on the stage.
struct PackItem: Identifiable {
    let look: PackLook
    let title: String
    let count: String?
    let id: String
    /// What is in it, beside the pack where packs stand down the page.
    var line: String? = nil

    var spec: PackSpec { PackSpec(look: look.key, title: title, count: count) }
}

/// Packs to look at, in 3D: fanned out, or one alone. They turn with the finger, and light runs over the foil three times, then rests.
struct PackFan: View {
    let items: [PackItem]
    @State private var proxy = PackSceneProxy()
    @State private var ready = false
    @AppStorage(BoardFXLevel.key) private var effects = BoardFXLevel.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// The three the draft's first page shows.
    static var sample: [PackItem] {
        [PackDraft.Theme.graveyard, .creatures, .artifacts].map { PackItem(look: .theme($0), title: $0.title, count: nil, id: $0.rawValue) }
    }

    /// Paints the first page's packs before it opens, where a player is one touch away from it.
    static func warm() {
        guard PackSceneSupport.metal else { return }
        let specs = sample.map(\.spec)
        DispatchQueue.global(qos: .utility).async { _ = PackArtCache.shared.arts(for: specs) }
    }

    var body: some View {
        Group {
            if PackSceneSupport.metal {
                Pack3DView(specs: items.map(\.spec), mode: .fan, still: reduceMotion || BoardFXLevel(rawValue: effects) == .off, proxy: proxy, events: PackSceneEvents(),
                           loaded: { ready = true })
                    .modifier(PackEntrance(ready: ready))
            } else {
                GeometryReader { geo in
                    let middle = Double(items.count - 1) / 2, width = min(geo.size.height / 1.9, geo.size.width / (1 + middle * 1.4))
                    ZStack {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            let side = Double(index) - middle
                            PackFace(look: item.look, title: item.title, count: item.count).frame(width: width, height: width * CGFloat(PackPouch.height / PackPouch.width))
                                .rotationEffect(.degrees(side * 12)).offset(x: width * 0.6 * side, y: width * 0.08 * abs(side)).zIndex(-abs(side))
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The packs rise into their place once they are painted, so a slow phone never shows an empty stage that suddenly fills.
private struct PackEntrance: ViewModifier {
    let ready: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.opacity(ready ? 1 : 0).offset(y: ready || reduceMotion ? 0 : 34).scaleEffect(ready || reduceMotion ? 1 : 0.94)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.46, dampingFraction: 0.76), value: ready)
    }
}

enum PackSceneSupport {
    static let metal = MTLCreateSystemDefaultDevice() != nil
}

/// The packs: "choose" stands the offered packs side by side and a tap picks one; "tear" is one sealed pack you rip open
/// (`opened` once it has fallen away, with the box in this view where the cards that slid out of it stand, for the screen
/// to deal them from; nil from the flat packs). Still (Reduce Motion, effects Off): choosing is at once and a pack opens at
/// once.
struct PackStage: View {
    let items: [PackItem]
    let mode: PackScene.Mode
    let still: Bool
    var choose: (Int) -> Void = { _ in }
    var opened: (CGRect?) -> Void = { _ in }
    @State private var proxy = PackSceneProxy()
    /// The scene is built and drawn: until then there is no pack to read or tap.
    @State private var ready = false
    @State private var picked: Int?

    var body: some View {
        Group {
            if PackSceneSupport.metal {
                GeometryReader { geo in
                    Pack3DView(specs: items.map(\.spec), mode: mode, still: still, proxy: proxy,
                               events: PackSceneEvents(choose: { index in
                                                           GameAudio.shared.play(.uiOpen)
                                                           choose(index)
                                                       },
                                                       opened: opened,
                                                       rip: { GameAudio.shared.play(.shuffle) }),
                               loaded: { ready = true })
                        .modifier(PackEntrance(ready: ready))
                        .overlay { names(geo.size) }
                        .overlay { if ready { voiceOver(geo.size) } }
                }
            } else {
                GeometryReader { geo in
                    FlatPacks(items: items, mode: mode, still: still, choose: choose, opened: opened).overlay { names(geo.size) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(mode == .tear ? "draft.pack" : "draft.boosters")
    }

    /// Down the page, each pack's name and what is in it stand beside it; they choose it too.
    @ViewBuilder private func names(_ size: CGSize) -> some View {
        if PackScene.isList(count: items.count, mode: mode, size: size) {
            let rects = PackScene.layout(count: items.count, mode: mode, size: size).rects
            ZStack(alignment: .topLeading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let rect = rects[index], left = rect.maxX + 22
                    Button {
                        guard picked == nil else { return }
                        withAnimation(.easeOut(duration: 0.2)) { picked = index }
                        if PackSceneSupport.metal { proxy.activate(index) } else { choose(index) }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.title).font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).minimumScaleFactor(0.75)
                            if let line = item.line { Text(line).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.72)).lineLimit(2) }
                        }
                        .multilineTextAlignment(.leading).shadow(color: ArenaMenuStyle.shade.opacity(0.7), radius: 4, y: 1)
                        .frame(width: max(80, size.width - left - 16), height: rect.height, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle())
                    .opacity(picked == nil || picked == index ? 1 : 0.2)
                    .position(x: left + max(80, size.width - left - 16) / 2, y: rect.midY)
                    // The pack itself is the element VoiceOver and the tests use.
                    .accessibilityHidden(true)
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    /// The scene is one view: each pack gets an element of its own where it stands, for VoiceOver and UI tests. Touches go
    /// through to the scene.
    private func voiceOver(_ size: CGSize) -> some View {
        let rects = PackScene.layout(count: items.count, mode: mode, size: size).rects
        return ZStack(alignment: .topLeading) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if rects.indices.contains(index) {
                    let rect = rects[index]
                    Rectangle().fill(Color.clear)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .accessibilityElement()
                        .accessibilityLabel(mode == .tear ? String(localized: "Open \(item.title)") : item.title)
                        .accessibilityValue(item.count ?? "")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { proxy.activate(index) }
                        .accessibilityIdentifier(mode == .tear ? "draft.pack.tear" : item.id)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}

/// Lets VoiceOver reach the scene: a pack's action chooses it, or rips the sealed pack.
final class PackSceneProxy {
    weak var host: PackSceneHost?

    @MainActor func activate(_ index: Int) {
        guard let host, let scene = host.scene else { return }
        if scene.mode == .tear { scene.rip() } else { scene.choose(index) }
        host.wake()
    }
}

/// The SCNView holding a pack scene.
struct Pack3DView: UIViewRepresentable {
    let specs: [PackSpec]
    let mode: PackScene.Mode
    let still: Bool
    let proxy: PackSceneProxy
    let events: PackSceneEvents
    /// Once the scene is built and in the view.
    var loaded: () -> Void = {}

    func makeCoordinator() -> PackSceneHost { PackSceneHost() }

    func makeUIView(context: Context) -> PackSCNView {
        let view = PackSCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = false
        view.isPlaying = false
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isMultipleTouchEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        let host = context.coordinator
        host.view = view
        host.events = events
        host.loaded = loaded
        view.host = host
        proxy.host = host
        host.start(specs: specs, mode: mode, still: still)
        return view
    }

    func updateUIView(_ view: PackSCNView, context: Context) {
        context.coordinator.events = events
        context.coordinator.loaded = loaded
        proxy.host = context.coordinator
    }

    static func dismantleUIView(_ view: PackSCNView, coordinator: PackSceneHost) { coordinator.shutdown() }
}

/// Hands the view's touches and size to its host.
final class PackSCNView: SCNView {
    weak var host: PackSceneHost?

    override func layoutSubviews() {
        super.layoutSubviews()
        host?.resize(bounds.size)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if let touch = touches.first { host?.touch(.began, touch.location(in: self)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        if let touch = touches.first { host?.touch(.moved, touch.location(in: self)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        if let touch = touches.first { host?.touch(.ended, touch.location(in: self)) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        host?.touch(.cancelled, .zero)
    }
}

/// Paints the packs off the main thread, builds the scene and runs its frames: a display link only while the scene says
/// something moves, then the view stops drawing until a touch or the next hint.
@MainActor
final class PackSceneHost: NSObject {
    enum Touch { case began, moved, ended, cancelled }

    weak var view: PackSCNView?
    private(set) var scene: PackScene?
    var events = PackSceneEvents()
    /// Called once the scene is in the view (PackStage then offers the packs to VoiceOver and UI tests).
    var loaded: (() -> Void)?
    private var link: CADisplayLink?
    private var quiet = 0
    private var hot: Bool?
    private var alarm: DispatchWorkItem?
    private var closed = false

    func start(specs: [PackSpec], mode: PackScene.Mode, still: Bool) {
        DispatchQueue.global(qos: .userInitiated).async {
            let arts = PackArtCache.shared.arts(for: specs)
            Task { @MainActor [weak self] in self?.build(specs: specs, arts: arts, mode: mode, still: still) }
        }
    }

    private func build(specs: [PackSpec], arts: [PackArt], mode: PackScene.Mode, still: Bool) {
        guard !closed, let view else { return }
        let back = mode == .tear && !still ? Self.cardBack() : nil
        let scene = PackScene(specs: specs, arts: arts, mode: mode, still: still, back: back, events: PackSceneEvents(
            choose: { [weak self] index in self?.events.choose?(index) },
            opened: { [weak self] rect in self?.events.opened?(rect) },
            rip: { [weak self] in self?.events.rip?() }))
        self.scene = scene
        view.scene = scene.scene
        view.pointOfView = scene.camera
        scene.layout(size: view.bounds.size)
        wake()
        loaded?()
    }

    /// The card back as the draft screen draws it (DraftCardBack), for the cards that slide out of a torn pack, so the
    /// screen's cards take over from them without a change.
    private static func cardBack() -> CGImage? {
        let renderer = ImageRenderer(content: DraftCardBack().frame(width: 488, height: 680))
        renderer.scale = 2
        return renderer.cgImage
    }

    func resize(_ size: CGSize) {
        guard let scene else { return }
        scene.layout(size: size)
        wake()
    }

    func touch(_ kind: Touch, _ location: CGPoint) {
        guard let scene else { return }
        switch kind {
        case .began: scene.touchBegan(location)
        case .moved: scene.touchMoved(location)
        case .ended: scene.touchEnded(location)
        case .cancelled: scene.touchCancelled()
        }
        wake()
    }

    /// Starts the frames (at 60 a second, 30 while the phone draws light).
    func wake() {
        guard !closed, scene != nil, let view else { return }
        alarm?.cancel()
        alarm = nil
        quiet = 0
        let isHot = DeviceHeat.shared.isLight
        if hot != isHot {
            hot = isHot
            view.preferredFramesPerSecond = isHot ? 30 : 60
            view.antialiasingMode = isHot ? .multisampling2X : .multisampling4X
            link?.preferredFrameRateRange = Self.rate(hot: isHot)
        }
        guard link == nil else { return }
        let made = CADisplayLink(target: self, selector: #selector(frame(_:)))
        made.preferredFrameRateRange = Self.rate(hot: isHot)
        made.add(to: .main, forMode: .common)
        link = made
        view.rendersContinuously = true
        view.isPlaying = true
    }

    private static func rate(hot: Bool) -> CAFrameRateRange {
        hot ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard let scene else { return sleep(wakeIn: nil) }
        let step = scene.step(now: link.timestamp)
        if step.busy {
            quiet = 0
        } else {
            // A couple of still frames so the last pose is drawn, then rest.
            quiet += 1
            if quiet >= 3 { sleep(wakeIn: step.wake) }
        }
    }

    private func sleep(wakeIn seconds: Double?) {
        link?.invalidate()
        link = nil
        view?.rendersContinuously = false
        view?.isPlaying = false
        guard let seconds, !closed else { return }
        let work = DispatchWorkItem { [weak self] in self?.wake() }
        alarm = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, seconds), execute: work)
    }

    func shutdown() {
        closed = true
        alarm?.cancel()
        link?.invalidate()
        link = nil
        view?.rendersContinuously = false
        view?.isPlaying = false
        view?.scene = nil
        scene = nil
    }
}

// MARK: Without Metal

/// Flat packs in SwiftUI, for a phone without Metal: the same foil colours, sigil, lettering and seals, no art.
private struct FlatPacks: View {
    let items: [PackItem]
    let mode: PackScene.Mode
    let still: Bool
    let choose: (Int) -> Void
    let opened: (CGRect?) -> Void

    var body: some View {
        GeometryReader { geo in
            let rects = PackScene.layout(count: items.count, mode: mode, size: geo.size).rects
            ZStack(alignment: .topLeading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if rects.indices.contains(index) {
                        let rect = rects[index]
                        Group {
                            if mode == .tear {
                                TearPack(item: item, still: still, opened: { opened(nil) })
                            } else {
                                PackChoice(item: item, delay: Double(index) * 0.08, still: still) { choose(index) }
                            }
                        }
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// A pack's outline: small crimped teeth along the top and the bottom.
struct CrimpedPackShape: Shape {
    var teeth = 22
    var depth: CGFloat = 0.016

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tooth = rect.height * depth
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        for index in 1...teeth {
            path.addLine(to: CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(teeth), y: rect.minY + (index % 2 == 1 ? tooth : 0)))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        for index in 1...teeth {
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * CGFloat(index) / CGFloat(teeth), y: rect.maxY - (index % 2 == 1 ? tooth : 0)))
        }
        path.closeSubpath()
        return path
    }
}

/// A pack emblem from its SVG path, in its 512-unit box (PackEmblems).
private struct EmblemShape: Shape {
    let path: String

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / PackEmblems.box
        return Path(SVGPath.parse(path)).applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }
}

/// A flat pack's face: the foil, the seals, the lettering, the emblem raised on its coin in the ring, the title and its count.
struct PackFace: View {
    let look: PackLook
    let title: String
    var count: String? = nil

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let foil = look.foil
            let ink = look == .commander ? Color(draftHex: "#fff3d2") : Color(draftHex: "#f4e8d0")
            let metal = look == .commander ? Color(draftHex: "#d9b062") : Color(draftHex: "#c9ccd3")
            ZStack {
                LinearGradient(colors: [foil.1.opacity(0.9), foil.0, foil.0.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .background(Color.black)
                LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .white.opacity(0.18), location: 0.42),
                                       .init(color: .clear, location: 0.6)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: height * 0.012) {
                    Text(verbatim: "MAGICMOBILE").font(ArenaMenuStyle.title(width * 0.064, .semibold)).tracking(width * 0.016).lineLimit(1).fixedSize()
                    Text(String(localized: "Commander Draft").uppercased()).font(ArenaMenuStyle.font(width * 0.026, .semibold))
                        .tracking(width * 0.011).lineLimit(1).fixedSize().opacity(0.72)
                    Spacer(minLength: 0)
                    ZStack {
                        Circle().fill(Color.black.opacity(0.2)).padding(width * 0.028)
                        Circle().stroke(ink.opacity(0.85), lineWidth: max(1, width * 0.005))
                        EmblemShape(path: PackEmblems.path(look.key))
                            .fill(ink.opacity(0.95))
                            .shadow(color: .white.opacity(0.35), radius: 3)
                            .frame(width: (width * 0.19 - width * 0.028) * 1.5, height: (width * 0.19 - width * 0.028) * 1.5)
                    }
                    .frame(width: width * 0.38, height: width * 0.38)
                    Spacer(minLength: 0)
                    if !title.isEmpty {
                        Text(title.uppercased()).font(ArenaMenuStyle.title(max(10, width * 0.084), .bold)).tracking(width * 0.008)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if let count {
                        Text(count.uppercased()).font(ArenaMenuStyle.font(max(6, width * 0.027), .semibold)).tracking(width * 0.009)
                            .opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    BrandMark(size: width * 0.1, glint: false).padding(.top, height * 0.02)
                }
                .foregroundStyle(ink)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                .padding(.horizontal, width * 0.07)
                .padding(.top, height * 0.12)
                .padding(.bottom, height * 0.09)
                VStack(spacing: 0) {
                    metal.frame(height: height * 0.056)
                    Spacer(minLength: 0)
                    metal.frame(height: height * 0.056)
                }
            }
            .clipShape(CrimpedPackShape())
        }
        .accessibilityHidden(true)
    }
}

/// A flat pack you can choose: it rises in once, lifts while pressed, and a tap chooses it.
private struct PackChoice: View {
    let item: PackItem
    let delay: Double
    let still: Bool
    let choose: () -> Void
    @State private var shown: Bool

    init(item: PackItem, delay: Double, still: Bool, choose: @escaping () -> Void) {
        self.item = item
        self.delay = delay
        self.still = still
        self.choose = choose
        _shown = State(initialValue: still)
    }

    var body: some View {
        Button {
            GameAudio.shared.play(.uiOpen)
            choose()
        } label: {
            PackFace(look: item.look, title: item.title, count: item.count)
                .background(CrimpedPackShape().fill(Color.black).shadow(color: .black.opacity(0.6), radius: 12, y: 8))
        }
        .buttonStyle(FlatPackPress(glow: item.look.foil.1, still: still))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 36)
        .onAppear {
            guard !shown else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(delay)) { shown = true }
        }
    }
}

private struct FlatPackPress: ButtonStyle {
    let glow: Color
    let still: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(CrimpedPackShape().fill(glow.opacity(configuration.isPressed ? 0.5 : 0)).blur(radius: 14))
            .offset(y: configuration.isPressed && !still ? -12 : 0)
            .scaleEffect(configuration.isPressed ? 1.03 : 1)
            .animation(still ? nil : .easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

/// A flat sealed pack: drag across its top to tear it, or tap; the strip flies off and the pack drops away.
private struct TearPack: View {
    let item: PackItem
    let still: Bool
    let opened: () -> Void

    @State private var tear: CGFloat = 0
    @State private var torn = false
    @State private var fromTop: Bool?
    @State private var finished = false

    private static let strip = CGFloat(1 - PackPouch.tear)
    private static let enough: CGFloat = 0.62

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                PackFace(look: item.look, title: item.title, count: item.count)
                    .mask(alignment: .bottom) { Rectangle().frame(height: size.height * (1 - Self.strip)) }
                    .offset(y: torn ? size.height * 1.1 : 0)
                    .opacity(torn ? 0 : 1)
                    .animation(.timingCurve(0.5, 0, 0.9, 0.6, duration: 0.62).delay(0.14), value: torn)
                PackFace(look: item.look, title: item.title, count: item.count)
                    .mask(alignment: .top) { Rectangle().frame(height: size.height * Self.strip) }
                    .rotationEffect(.degrees(Double(-8 * tear) - (torn ? 30 : 0)), anchor: .topTrailing)
                    .offset(x: torn ? -size.width * 0.9 : -tear * 14, y: torn ? -size.height * 0.45 : -tear * 8)
                    .opacity(torn ? 0 : 1)
            }
            .contentShape(Rectangle())
            .gesture(drag(size))
        }
        .onAppear { if still { finish() } }
    }

    private func drag(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !torn, size.width > 0, size.height > 0 else { return }
                if fromTop == nil { fromTop = value.startLocation.y < size.height * 0.3 }
                let across = abs(value.translation.width)
                guard fromTop == true, across > 6 else { return }
                tear = min(1, across / (size.width * 0.75))
                if tear >= Self.enough { finish() }
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height) > 6
                fromTop = nil
                guard !torn else { return }
                if !moved { finish() } else if tear < Self.enough { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { tear = 0 } }
            }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        GameAudio.shared.play(.shuffle)
        withAnimation(still ? nil : .timingCurve(0.3, 0.6, 0.4, 1, duration: 0.6)) { tear = 1; torn = true }
        Task {
            if !still { try? await Task.sleep(for: .milliseconds(720)) }
            opened()
        }
    }
}
