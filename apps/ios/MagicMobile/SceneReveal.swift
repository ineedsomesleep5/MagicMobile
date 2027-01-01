import SwiftUI

/// What a gold card's turn lets loose, each look's own (docs/MOTION.md, "Each style's own"): it plays once from the moment it is mounted
/// round a card of this size and leaves nothing running. Classic has its own circle of light (PremiumCard).
struct SceneBurst: View {
    let card: CGSize
    var tint = Color(red: 1, green: 0.77, blue: 0.36)
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var began: Date?

    /// Nil in Classic. The Gate's light comes from behind the card, everything else lies over it.
    static var own: BoardFXSceneArt.Gold? {
        switch LookSkin.look.manner {
        case .still: nil
        case .slide: .line
        case .slam: .star
        case .neon: .flare
        case .gild: .gilding
        case .drop: .dust
        case .stars: .constellation
        case .stone: .crack
        }
    }

    var body: some View {
        let whole = CGSize(width: card.height * 3.2, height: card.height * 3.2), skin = LookSkin.current
        ZStack {
            if let began, !reduceMotion, let own = Self.own {
                TimelineView(.animation(minimumInterval: DeviceHeat.shared.effectsFrameInterval)) { timeline in
                    Canvas { context, size in
                        let place = CGRect(x: (size.width - card.width) / 2, y: (size.height - card.height) / 2, width: card.width, height: card.height)
                        BoardFXSceneArt.gold(own, card: place, t: timeline.date.timeIntervalSince(began), tint: tint, light: .init(bright: skin.light), in: &context)
                    }
                }
            }
        }
        .frame(width: whole.width, height: whole.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            began = .now
            try? await Task.sleep(for: .seconds(BoardFXSceneArt.goldEnds))
            began = nil
        }
    }
}
