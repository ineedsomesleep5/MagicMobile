import SwiftUI
import UIKit

/// The draft's cards (the web's draft/PremiumCard.tsx, Caleb 2026-12-03: "the cards had this 3D glow that made it feel
/// premium"): a real card that turns toward the finger with a foil light over it, a glow around its outline in its tier's
/// colour (gold for what the app's decks play most, blue for the next), face down and blurred until it flips, and read in
/// full by holding it. Before a blue or gold card flips its back glows in its colour; a gold card turns slower, with a burst
/// of light. Nothing moves on its own: the flip plays once, the tilt only follows a finger. Still (Reduce Motion, or board
/// effects Off): no flip, no tilt.
struct PremiumCard: View {
    let name: String
    var info: PackDraft.Card? = nil
    var tier: PackDraft.Tier = .plain
    var selected = false
    var dim = false
    /// Face down until this many seconds pass, then it flips (nil: face up from the start).
    var revealDelay: Double? = nil
    /// Flip now, whatever the delay (tap to skip the reveal).
    var revealNow = false
    var still = false
    var identifier: String? = nil
    var tap: (() -> Void)? = nil
    /// Hold: `true` while the finger stays down (letting go calls `release`); `false` from VoiceOver's Read.
    var read: ((_ held: Bool) -> Void)? = nil
    var release: (() -> Void)? = nil
    /// While held: how far the finger has moved up (negative) or down since the hold began, in points.
    var lift: ((CGFloat) -> Void)? = nil

    @State private var turned: Double
    /// The back's glow before a blue or gold card flips, 0–1.
    @State private var omen = 0.0
    /// A gold card's burst of light as it turns, 0–1.
    @State private var burst = 0.0
    /// From a gold card's turn on (the looks; SceneBurst).
    @State private var turning = false
    /// Where the finger is on the card, 0–1 each way.
    @State private var touch: CGPoint?
    @ObservedObject private var heat = DeviceHeat.shared

    init(name: String, info: PackDraft.Card? = nil, tier: PackDraft.Tier = .plain, selected: Bool = false, dim: Bool = false,
         revealDelay: Double? = nil, revealNow: Bool = false, still: Bool = false, identifier: String? = nil,
         tap: (() -> Void)? = nil, read: ((_ held: Bool) -> Void)? = nil, release: (() -> Void)? = nil,
         lift: ((CGFloat) -> Void)? = nil) {
        self.name = name; self.info = info; self.tier = tier; self.selected = selected; self.dim = dim
        self.revealDelay = revealDelay; self.revealNow = revealNow; self.still = still; self.identifier = identifier
        self.tap = tap; self.read = read; self.release = release; self.lift = lift
        _turned = State(initialValue: revealDelay == nil || still || revealNow ? 0 : 180)
    }

    private static let reach = 9.0
    private let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    var body: some View {
        let faceUp = turned < 90
        let lit = touch != nil
        let spot = touch ?? CGPoint(x: 0.3, y: 0.3)
        let rotateY: Double = touch.map { Double($0.x - 0.5) * Self.reach * 2 } ?? 0
        let rotateX: Double = touch.map { Double(0.5 - $0.y) * Self.reach * 1.4 } ?? 0
        ZStack {
            if tier == .gold, !still, SceneBurst.own == .crack { goldTurn }
            glow
                .opacity(faceUp ? (dim && !selected ? 0.25 : 1) : 0)
                .animation(still ? nil : .easeOut(duration: 0.5), value: faceUp)
            DraftFlip(angle: turned, soft: !still && !heat.isLight) {
                face(spot: spot, lit: lit)
            } back: {
                DraftCardBack()
                    .background { omenGlow.opacity(omen) }
            }
        }
        .overlay {
            // Always there on a gold card (clear at 0 and 1), so its progress animates.
            if tier == .gold && !still {
                if LookSkin.look == .today { DraftGoldBurst(progress: burst).allowsHitTesting(false) } else if SceneBurst.own != .crack { goldTurn }
            }
        }
        .aspectRatio(63.0 / 88.0, contentMode: .fit)
        .rotation3DEffect(.degrees(rotateX), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        .rotation3DEffect(.degrees(rotateY), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .offset(y: selected ? -11 : 0)
        .opacity(dim ? 0.42 : 1)
        .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.78), value: selected)
        .animation(still ? nil : .easeOut(duration: 0.16), value: touch)
        .overlay {
            if tap != nil || read != nil {
                DraftCardTouch(tilts: !still && faceUp,
                               tap: { tap?() },
                               hold: faceUp && read != nil ? { read?(true) } : nil,
                               release: { release?() },
                               moved: { touch = $0 },
                               lift: lift)
                    .accessibilityHidden(true)
            }
        }
        .task(id: revealNow) { await flip() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(faceUp ? name : String(localized: "Face-down card"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { tap?() }
        .accessibilityAction(named: String(localized: "Read")) { read?(false) }
        .accessibilityIdentifier(identifier ?? name)
    }

    /// The flip, once: after its delay (a blue or gold back glowing in over it), or straight away when the reveal is skipped.
    /// Gold turns slower and bursts with light.
    private func flip() async {
        guard turned != 0 else { return }
        if still { turned = 0; return }
        if !revealNow, let delay = revealDelay, delay > 0 {
            if tier != .plain { withAnimation(.easeIn(duration: delay)) { omen = 1 } }
            try? await Task.sleep(for: .seconds(delay))
            if Task.isCancelled { return }
        }
        let gold = tier == .gold && !revealNow
        turning = gold
        withAnimation(.timingCurve(0.2, 0.75, 0.25, 1, duration: revealNow ? 0.3 : gold ? 0.95 : 0.62)) { turned = 0 }
        guard gold else { return }
        try? await Task.sleep(for: .seconds(0.3))
        if Task.isCancelled { return }
        withAnimation(.linear(duration: 0.9)) { burst = 1 } completion: { burst = 0 }
    }

    /// What a gold card's turn lets loose in this look.
    @ViewBuilder private var goldTurn: some View {
        if turning {
            GeometryReader { proxy in
                SceneBurst(card: proxy.size).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                if LookSkin.look == .ember { EmberCardName(name: name, card: proxy.size).anchorPreference(key: EmberPullKey.self, value: .bounds) { $0 } }
            }
            .allowsHitTesting(false)
        }
    }

    /// A ring and a soft glow in the tier's colour around the back (the web's pomen).
    @ViewBuilder private var omenGlow: some View {
        if tier != .plain {
            let color = tier == .gold ? Color(red: 1, green: 0.77, blue: 0.35).opacity(0.9) : Color(red: 0.43, green: 0.78, blue: 1).opacity(0.8)
            ZStack {
                shape.fill(color).padding(-4).shadow(color: color, radius: 15)
                shape.stroke(color, lineWidth: 4)
            }
        }
    }

    private func face(spot: CGPoint, lit: Bool) -> some View {
        DeckStudioCardImageTile(name: name, card: (try? NativeDeckMetadataCatalogue.bundled())?.card(named: name))
        .overlay { foil(spot: spot, lit: lit) }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.black.opacity(0.6), lineWidth: 0.8))
    }

    /// The foil: a band of light that runs across the card with the tilt, warmer on gold, cooler on blue, faint on the rest
    /// until touched; and a soft spot of light under the finger.
    private func foil(spot: CGPoint, lit: Bool) -> some View {
        let tint: Color = switch tier {
        case .gold: Color(red: 1, green: 0.82, blue: 0.45)
        case .blue: Color(red: 0.55, green: 0.85, blue: 1)
        case .plain: Color.white
        }
        let strength = tier == .plain ? (lit ? 0.3 : 0.05) : (lit ? 0.6 : 0.22)
        return ZStack {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: tint.opacity(0.35), location: 0.38),
                .init(color: Color.white.opacity(0.55), location: 0.5),
                .init(color: Color(red: 0.85, green: 0.6, blue: 1).opacity(0.3), location: 0.6),
                .init(color: .clear, location: 1),
            ], startPoint: UnitPoint(x: spot.x - 0.9, y: spot.y - 0.9), endPoint: UnitPoint(x: spot.x + 0.9, y: spot.y + 0.9))
                .blendMode(.overlay)
                .opacity(strength)
            EllipticalGradient(colors: [Color.white.opacity(0.4), .clear], center: UnitPoint(x: spot.x, y: spot.y),
                               startRadiusFraction: 0, endRadiusFraction: 0.6)
                .blendMode(.softLight)
                .opacity(lit ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    /// The tier's glow around the card's outline; chosen, a brighter gold.
    @ViewBuilder private var glow: some View {
        if selected {
            ZStack {
                shape.fill(Color(red: 1, green: 0.62, blue: 0.24)).shadow(color: Color(red: 1, green: 0.63, blue: 0.24).opacity(0.35), radius: 24)
                shape.fill(Color(red: 1, green: 0.78, blue: 0.35)).shadow(color: Color(red: 1, green: 0.78, blue: 0.35).opacity(0.85), radius: 10)
                shape.stroke(Color(red: 1, green: 0.88, blue: 0.56), lineWidth: 6)
            }
        } else {
            switch tier {
            case .gold:
                ZStack {
                    shape.fill(Color(red: 1, green: 0.59, blue: 0.16)).shadow(color: Color(red: 1, green: 0.59, blue: 0.16).opacity(0.35), radius: 18)
                    shape.fill(Color(red: 1, green: 0.75, blue: 0.31)).shadow(color: Color(red: 1, green: 0.75, blue: 0.31).opacity(0.75), radius: 7)
                    shape.stroke(Color(red: 1, green: 0.84, blue: 0.47).opacity(0.95), lineWidth: 3)
                }
            case .blue:
                ZStack {
                    shape.fill(Color(red: 0.24, green: 0.55, blue: 1)).shadow(color: Color(red: 0.24, green: 0.55, blue: 1).opacity(0.28), radius: 16)
                    shape.fill(Color(red: 0.35, green: 0.75, blue: 1)).shadow(color: Color(red: 0.35, green: 0.75, blue: 1).opacity(0.65), radius: 6)
                    shape.stroke(Color(red: 0.55, green: 0.86, blue: 1).opacity(0.9), lineWidth: 3)
                }
            case .plain:
                shape.fill(Color.white.opacity(0.22)).shadow(color: Color.white.opacity(0.12), radius: 5)
                    .overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 2))
            }
        }
    }
}

/// A gold card's burst as it turns (the web's pburst): a warm circle of light, screen-blended over the card, that swells
/// from 0.4 to 1.5 times its size, brightest a quarter of the way through.
private struct DraftGoldBurst: View, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let radius = 0.527 * hypot(proxy.size.width, proxy.size.height)
            let out = { (t: Double) in 1 - (1 - min(1, max(0, t))) * (1 - min(1, max(0, t))) }
            Circle()
                .fill(RadialGradient(stops: [
                    .init(color: Color(red: 1, green: 0.96, blue: 0.84).opacity(0.95), location: 0),
                    .init(color: Color(red: 1, green: 0.77, blue: 0.38).opacity(0.5), location: 0.48),
                    .init(color: Color(red: 1, green: 0.59, blue: 0.24).opacity(0), location: 1),
                ], center: .center, startRadius: 0, endRadius: radius))
                .frame(width: radius * 2, height: radius * 2)
                .scaleEffect(0.4 + 1.1 * out(progress))
                .opacity(progress < 0.25 ? out(progress / 0.25) : 1 - out((progress - 0.25) / 0.75))
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .blendMode(.screen)
    }
}

/// A card's two faces turning over: the back until halfway, then the face, blurred and dark at first and clearing as it
/// lands (the web's pflip and pblur). Animatable, so only a flip in progress draws frames.
private struct DraftFlip<Face: View, Back: View>: View, Animatable {
    /// 180 face down, 0 face up.
    var angle: Double
    /// Blur and light the face as it turns (off while still or hot).
    let soft: Bool
    @ViewBuilder var face: Face
    @ViewBuilder var back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let progress = 1 - min(180, max(0, angle)) / 180
        let showingFace = angle < 90
        let turning = angle > 0.5
        ZStack {
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showingFace ? 0 : 1)
            face
                .blur(radius: soft && turning ? 9 * pow(1 - progress, 1.4) : 0)
                .brightness(soft && turning ? Self.light(progress) : 0)
                .opacity(showingFace ? 1 : 0)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .scaleEffect(turning ? 0.9 + 0.1 * progress : 1)
    }

    /// Dark at the start of the turn, a flash past the middle, then the card's own light.
    private static func light(_ progress: Double) -> Double {
        progress < 0.55 ? -0.35 + 0.55 * (progress / 0.55) : 0.2 * (1 - (progress - 0.55) / 0.45)
    }
}

/// A card's face without its picture (art not on this phone): the name, cost, type line and words on a dark card.
struct DraftTextCard: View {
    let name: String
    let info: PackDraft.Card?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 4) {
                Text(name).font(ArenaMenuStyle.title(11, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            if let cost = info?.manaCost, !cost.isEmpty {
                NativeDeckManaCost(cost: cost).scaleEffect(0.7, anchor: .leading).frame(height: 12, alignment: .leading)
            }
            if let typeLine = info?.typeLine {
                Text(typeLine).font(ArenaMenuStyle.font(8.5, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .lineLimit(2).minimumScaleFactor(0.8)
            }
            if let text = info?.oracleText {
                Text(text).font(.board(8, .regular)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85))
                    .lineLimit(9).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LinearGradient(colors: [Color(red: 0.13, green: 0.11, blue: 0.10), Color(red: 0.05, green: 0.045, blue: 0.04)],
                                   startPoint: .top, endPoint: .bottom))
    }
}

/// A card read in full: the real card large and its words over the dimmed draft. Held, its words wait in a panel under
/// it that the holding finger drags up (Caleb, 2026-12-03); dragged past `pinLift`, the reading stays once the finger
/// lifts, otherwise letting go closes it. Opened any other way (VoiceOver, the deck drawer), the words show at once and a
/// tap anywhere or the close button closes it.
struct DraftCardReader: View {
    let name: String
    let info: PackDraft.Card?
    let held: Bool
    let compact: Bool
    /// The holding finger's travel since the hold began (negative is up).
    var lift: CGFloat = 0
    let close: () -> Void

    /// How far up the finger drags the words open and keeps the reading.
    static let pinLift: CGFloat = 56

    /// 0 closed … 1 open: the words panel.
    private var open: CGFloat { held ? min(1, max(0, -lift / Self.pinLift)) : 1 }

    var body: some View {
        GeometryReader { proxy in
            let tall = compact ? proxy.size.height * 0.52 : proxy.size.height - 40
            let width = min(compact ? proxy.size.width - 80 : 340, tall * 63 / 88)
            ZStack {
                Color.black.opacity(0.74)
                let layout = compact ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 20))
                layout {
                    NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in
                        DraftTextCard(name: name, info: info)
                    }
                    .frame(width: width, height: width * 88 / 63)
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.045, style: .continuous))
                    .background(RoundedRectangle(cornerRadius: width * 0.045, style: .continuous).fill(Color.black)
                                    .shadow(color: .black.opacity(0.7), radius: 18, y: 8))
                    if info?.oracleText != nil || info?.typeLine != nil {
                        VStack(spacing: 6) {
                            if held {
                                Capsule().fill(ArenaMenuStyle.gold.opacity(0.4 + 0.6 * open)).frame(width: 36, height: 4)
                                    .accessibilityHidden(true)
                            }
                            words
                                .frame(maxWidth: compact ? .infinity : 300, maxHeight: compact ? proxy.size.height * 0.34 : tall)
                                .modifier(ArenaGlassPanel(cornerRadius: 12, opacity: 0.92))
                                .opacity(0.35 + 0.65 * open)
                        }
                        .offset(y: (1 - open) * (compact ? 90 : 60))
                        .accessibilityIdentifier("draft.reader.details")
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .contentShape(Rectangle())
        .onTapGesture { if !held { close() } }
        .onChange(of: open >= 1) { _, pinned in
            if pinned && held { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        }
        .overlay(alignment: .topTrailing) {
            if !held { ArenaCloseButton(identifier: "draft.reader.close", action: close).padding(6) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
        .accessibilityIdentifier("draft.reader")
    }

    /// The words as they are, or scrolling when they are too long for the space.
    private var words: some View {
        ViewThatFits(in: .vertical) {
            wording
            ScrollView { wording }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var wording: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(ArenaMenuStyle.title(18, .bold)).foregroundStyle(ArenaMenuStyle.text)
            if let typeLine = info?.typeLine {
                Text(typeLine).font(ArenaMenuStyle.font(12.5, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            }
            if let text = info?.oracleText {
                ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                    Text(String(line)).font(ArenaMenuStyle.font(13.5, .regular)).foregroundStyle(ArenaMenuStyle.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A card's touch: a tap chooses, a hold reads, and a finger anywhere on it tilts it (reported 0–1 each way). UIKit owns
/// the gestures so they share the scroll view fairly: a swipe cancels them all (HoldCardInspection's pattern).
struct DraftCardTouch: UIViewRepresentable {
    let tilts: Bool
    let tap: () -> Void
    let hold: (() -> Void)?
    let release: () -> Void
    let moved: (CGPoint?) -> Void
    var lift: ((CGFloat) -> Void)? = nil

    func makeUIView(context: Context) -> TouchView { TouchView() }

    func updateUIView(_ view: TouchView, context: Context) {
        view.tilts = tilts
        view.tap = tap
        view.hold = hold
        view.release = release
        view.moved = moved
        view.lift = lift
    }

    static func dismantleUIView(_ view: TouchView, coordinator: ()) { view.finish() }

    final class TouchView: UIView {
        var tilts = false
        var tap: (() -> Void)?
        var hold: (() -> Void)?
        var release: (() -> Void)?
        var moved: ((CGPoint?) -> Void)?
        var lift: ((CGFloat) -> Void)?
        private var holding = false
        /// Where the hold began (window coordinates), for how far the finger drags up after it.
        private var start: CGPoint?
        private var tilting = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isAccessibilityElement = false
            let press = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            press.minimumPressDuration = 0.35
            press.allowableMovement = 8
            let choose = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            choose.require(toFail: press)
            addGestureRecognizer(press)
            addGestureRecognizer(choose)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { finish() }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            report(touches.first)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesMoved(touches, with: event)
            report(touches.first)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            settle()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            settle()
        }

        private func report(_ touch: UITouch?) {
            guard tilts, let touch, bounds.width > 0, bounds.height > 0 else { return }
            let point = touch.location(in: self)
            tilting = true
            moved?(CGPoint(x: min(1, max(0, point.x / bounds.width)), y: min(1, max(0, point.y / bounds.height))))
        }

        private func settle() {
            guard tilting else { return }
            tilting = false
            moved?(nil)
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            if gesture.state == .ended { tap?() }
        }

        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began:
                guard let hold else { return }
                holding = true
                start = gesture.location(in: nil)
                hold()
            case .changed:
                if holding, let start { lift?(gesture.location(in: nil).y - start.y) }
            case .ended, .cancelled, .failed:
                finish()
            default:
                break
            }
        }

        func finish() {
            settle()
            guard holding else { return }
            holding = false
            start = nil
            release?()
        }
    }
}
