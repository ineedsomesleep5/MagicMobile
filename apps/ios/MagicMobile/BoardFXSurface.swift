import SwiftUI

/// What a look hands the board's effects, and all it hands them (docs/MOTION.md): how its cards and portraits look, so the
/// thing that flies is the thing on the board; the outline a glow follows; and whether its table is bright. Every timing,
/// path, particle and sound is shared. A look sets it once on its board: `.environment(\.boardFXSurface, .init(...))`.
struct BoardFXSurface {
    /// A permanent as it lies on this look's table, in the size its tile has there.
    var permanent: (ZoneCard, CGSize) -> AnyView
    /// A card read in the hand or on the stack.
    var card: (ZoneCard, CGSize) -> AnyView
    /// A card nobody may see: what is drawn, dealt or milled face down.
    var cardBack: (CGSize) -> AnyView
    /// A player's picture without its life.
    var portrait: (PlayerGameState, CGFloat) -> AnyView
    /// The edge of a permanent's tile in `rect`, for light around it.
    var outline: (ZoneCard?, CGRect) -> Path
    /// The edge of a portrait in `rect`.
    var portraitOutline: (CGRect) -> Path
    /// A bright table (cream stone, a daylight world): light alone disappears there, so effects paint and darken more.
    var brightTable = false
    /// The light of your turn and of theirs, as the look's phase sign has them.
    var yours = BoardFXPainter.gold
    var theirs = Color(red: 0.62, green: 0.74, blue: 1)
    /// How large the full-screen scenes are drawn (BoardFXShow): 1 as they are meant, 0 a board without them.
    var strength = 0.0
    /// The look's dark and its light, for the last hit held in two colours and a commander's name, and the face that name is set in.
    var shade = Color.black
    var flare = BoardFXPainter.gold
    var title: (CGFloat) -> Font = { ArenaMenuStyle.font($0, .bold) }
    /// A commander's name in letters of the look's own making, at a size. Nil: the face above, in the light above.
    var name: ((String, CGFloat) -> AnyView)?

    /// Today's Arena board, and what any look starts from.
    @MainActor static func today(theme: ArenaTableTheme = .walnut, cardFrames: Bool = false) -> BoardFXSurface {
        BoardFXSurface(
            permanent: { card, size in AnyView(ArenaBattlefieldCard(card: card, zoneName: "Effect", width: size.width, height: size.height)) },
            card: { card, size in
                AnyView(CardTile(card: card, selected: false, zoneName: "Effect", width: size.width, height: size.height, ignoreTappedRotation: true))
            },
            cardBack: { size in AnyView(ArenaCardBack().frame(width: size.width, height: size.height)) },
            portrait: { player, diameter in AnyView(PlayerPortrait(player: player, size: diameter).frame(width: diameter, height: diameter).clipShape(Circle())) },
            outline: { card, rect in
                guard let card, !cardFrames else { return Path(roundedRect: rect, cornerRadius: rect.width * 0.09) }
                let token = card.card.isToken == true || card.card.typeLine.localizedCaseInsensitiveContains("token")
                return ArenaTileShape(arched: token, corner: rect.width * 0.07).path(in: rect)
            },
            portraitOutline: { Path(ellipseIn: $0) },
            brightTable: theme.isBright)
    }
}

private struct BoardFXSurfaceKey: EnvironmentKey { static let defaultValue: BoardFXSurface? = nil }

extension EnvironmentValues {
    /// Nil on the Hearth board, which keeps the effects it had.
    var boardFXSurface: BoardFXSurface? {
        get { self[BoardFXSurfaceKey.self] }
        set { self[BoardFXSurfaceKey.self] = newValue }
    }
}
