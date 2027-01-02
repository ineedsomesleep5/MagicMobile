import SwiftUI
import PhotosUI
import UIKit

struct CardTile: View {
    let card: ZoneCard
    let selected: Bool
    var pending = false
    var legal = false
    // An engine offer permits starting a cast, not a promise of affordability.
    var castOffered = false
    var targetable = false
    var zoneName: String? = nil
    var width: CGFloat = 82
    var height: CGFloat = 112
    var ignoreTappedRotation: Bool = false
    var imageVariant: CardImageCacheVariant = .board
    /// Room a token copy's tag leaves at the trailing edge (TokenCopyFrameLayout.tagTrailingReserve).
    var tokenCopyTagTrailingReserve: CGFloat = 0
    /// A token copy's "Token copy" tag; off where the caller marks the copy itself (an Arena tile crops the card).
    var tokenCopyTag = true
    /// The printed card even in an Arena game: a battlefield tile that crops it to the art.
    var printed = false
    @Environment(\.magicReduceMotion) private var accessibilityReduceMotion
    @Environment(\.nativeTurnControl) private var nativeTurnControl
    /// The Arena board: the hand's cards glow around their own outline (ArenaOutlineGlow) instead of a coloured line.
    @Environment(\.arenaBoard) private var arena
    @Environment(\.look) private var look

    private var arenaHand: Bool { arena && zoneName == "Hand" }
    @Environment(\.cardDesign) private var design
    /// The printed card, or our own full-art card, wherever a card is read as a card: the player's choice (CardDesign).
    private var fullArt: Bool { design.fullArt(look) }
    private var lookPrinted: Bool {
        arena && !fullArt && !printed && zoneName != "Inspector" && card.tokenCopySourceName == nil && NativeCardArtworkPolicy.permitsLookup(card: card)
    }
    /// Every readable card in an Arena game is the showcase face; the inspector keeps the printed card.
    private var showcase: Bool {
        arena && fullArt && !printed && zoneName != "Inspector" && card.tokenCopySourceName == nil && NativeCardArtworkPolicy.permitsLookup(card: card)
    }

    /// The hand's glow border: a land you can play breathes green, a spell cyan; a card being cast or chosen glows gold.
    private var arenaHandGlow: (tone: ArenaOutlineGlow.Tone, breathes: Bool)? {
        guard arenaHand else { return nil }
        if pending || selected { return (.selected, false) }
        if targetable { return (.target, false) }
        if legal { return (.land, true) }
        if castOffered { return (.playable, true) }
        return nil
    }

    /// A printed card's own corner: a smaller one left the picture's white corners showing on a card held up.
    private var corner: CGFloat { max(6, width * 0.05) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if NativeCardArtworkPolicy.showsBack(card: card) {
                    ArenaCardBack()
                } else if !NativeCardArtworkPolicy.permitsLookup(card: card) {
                    CardArtPlaceholder(card: card, width: width, height: height)
                } else if let source = card.tokenCopySourceName {
                    TokenCopyCardFace(card: card, source: source, width: width, height: height, imageVariant: imageVariant,
                                      showsTag: tokenCopyTag,
                                      tagTrailingReserve: tokenCopyTagTrailingReserve)
                } else if showcase {
                    ArenaCardFace(card: card, width: width, height: height, variant: imageVariant, sideCost: arenaHand).equatable()
                } else if lookPrinted {
                    // Until the print has arrived, or without a connection, its words stand where the print has them. In the hand the
                    // cost is the column's (LookCostStrip).
                    NativeCardArtworkView(card: card, variant: imageVariant) { _, _ in
                        LookPrintStandIn(card: card, width: width, height: height, showsCost: zoneName != "Hand")
                    }
                } else if nativeTurnControl != nil {
                    NativeCardArtworkView(card: card, variant: imageVariant) { loading, _ in
                        CardArtPlaceholder(card: card, width: width, height: height, loading: loading)
                    }
                } else {
                    AsyncImage(url: CardImageURL.image(card.card.name, variant: imageVariant)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                        case .empty:
                            CardArtPlaceholder(card: card, width: width, height: height, loading: true)
                        case .failure, _:
                            CardArtPlaceholder(card: card, width: width, height: height)
                        }
                    }
                }
            }
            .saturation(card.tapped == true && !ignoreTappedRotation ? 0.3 : 1)
            .brightness(card.tapped == true && !ignoreTappedRotation ? -0.12 : 0)
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .overlay { if card.card.faceDown == true { FaceDownMark(width: width) } }

            XmageCardIconStrip(icons: ignoreTappedRotation ? [] : card.visibleXmageIcons, cardWidth: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, 2)
                .allowsHitTesting(false)

            // A token copy's frame and the showcase face print the live P/T themselves.
            if !showcase && !lookPrinted && !ignoreTappedRotation && card.showsPowerToughness && card.tokenCopySourceName == nil,
               let power = card.displayPower, let toughness = card.displayToughness {
                Text("\(power)/\(toughness)")
                    .font(.board(10, .black))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.92), in: Capsule())
                    .padding(3)
            }

            if card.tapped == true && !ignoreTappedRotation {
                Image(sign: "arrow.turn.down.right")
                    .font(.system(size: max(10, width * 0.15), weight: .bold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(.black.opacity(0.72), in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(3)
                    .allowsHitTesting(false)
            }

            if !ignoreTappedRotation && card.isCreature && card.summoningSickness == true {
                Image(sign: "hourglass")
                    .font(.system(size: max(width * 0.105, 7), weight: .black))
                    .foregroundStyle(MagicPalette.iron)
                    .frame(width: max(width * 0.22, 13), height: max(width * 0.22, 13))
                    .background(MagicPalette.warningAmber.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(.black.opacity(0.32), lineWidth: 0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(3)
            }

            if !ignoreTappedRotation && !card.counterBadges.isEmpty {
                CardCounterBadgeStrip(badges: Array(card.counterBadges.prefix(3)), cardWidth: width)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(3)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .overlay(RoundedRectangle(cornerRadius: corner).stroke(arenaHand ? .black.opacity(0.45) : strokeColor,
                                                          lineWidth: arenaHand ? 0.8 : strokeWidth))
        .overlay(alignment: .topLeading) {
            if castOffered && !pending && !arenaHand {
                Image(sign: "arrow.up")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .padding(4).background(.black.opacity(0.85), in: Circle()).padding(3)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .overlay {
            if !arenaHand {
            Group {
            if castOffered && legal && !selected && !pending && !targetable {
                RoundedRectangle(cornerRadius: corner + 2)
                    .stroke(LinearGradient(stops: [
                        .init(color: MagicPalette.legalEmerald, location: 0),
                        .init(color: MagicPalette.legalEmerald, location: 0.49),
                        .init(color: .white, location: 0.51),
                        .init(color: .white, location: 1)
                    ], startPoint: .leading, endPoint: .trailing), lineWidth: 3)
                    .shadow(color: .white.opacity(0.5), radius: 8)
                    .padding(-3)
                    .allowsHitTesting(false)
            } else if castOffered && !selected && !pending && !targetable {
                RoundedRectangle(cornerRadius: corner + 2)
                    .stroke(.white.opacity(0.98), lineWidth: 2.8)
                    .shadow(color: .white.opacity(0.85), radius: 7)
                    .shadow(color: .white.opacity(0.45), radius: 14)
                    .padding(-2)
                    .allowsHitTesting(false)
            }
            if legal && !castOffered && !selected && !pending && !targetable {
                RoundedRectangle(cornerRadius: corner + 2)
                    .stroke(MagicPalette.legalEmerald.opacity(0.92), lineWidth: max(width * 0.030, 2.1))
                    .shadow(
                        color: MagicPalette.legalEmerald.opacity(0.85),
                        radius: Self.playableGlowRadius(legal: legal, selected: selected, pending: pending, targetable: targetable, width: width)
                    )
                    .padding(-3)
            }
            if targetable {
                RoundedRectangle(cornerRadius: corner + 2)
                    .stroke(Color.red.opacity(0.94), lineWidth: 2.8)
                    .shadow(color: Color.red.opacity(0.78), radius: 11)
                    .padding(-3)
            }
            }
            // The existing playable glow breathes in the hand; nothing new is drawn.
            .modifier(PlayableGlowPulse(active: zoneName == "Hand" && (legal || castOffered) && !selected && !pending && !targetable))
            }
        }
        .shadow(color: tileShadow.color, radius: tileShadow.radius, y: tileShadow.y)
        // After the shadow, so the light casts none.
        .modifier(HandGlowBackground(glow: arenaHandGlow))
        .rotationEffect(.degrees(card.tapped == true && !ignoreTappedRotation ? 90 : 0))
        .animation(GameBoardMotion.reduced(accessibilityReduceMotion) ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: card.tapped)
        .contentShape(RoundedRectangle(cornerRadius: corner))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.accessibilityLabel(zoneName: zoneName, selected: selected, legal: legal, pending: pending))
        .accessibilityIdentifier(card.accessibilityIdentifier(zoneName: zoneName))
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(zoneName == "Hand" ? CardPlayAffordance(land: legal, spell: castOffered).accessibilityValue : "")
        .accessibilityHint(playHint)
    }


    /// The tile's shadow, typed here so the body stays inside CI's 200 ms type-check budget.
    private var tileShadow: (color: Color, radius: CGFloat, y: CGFloat) {
        arenaHand ? (Color.black.opacity(0.5), 4, 2) : (shadowColor, shadowRadius, 0)
    }

    private var playHint: String {
        switch CardPlayAffordance(land: legal, spell: castOffered) {
        case .landAndSpell: return "Land play and spell cast available. Select to choose a face. Hold to inspect."
        case .spell: return "Spell cast available. Drag upward to start casting. The engine will ask for payment and choices. Hold to inspect."
        case .land: return "Tap to select. Long press to inspect."
        case .none: return "Tap to select. Long press to inspect."
        }
    }

    private var strokeColor: Color {
        if pending {
            return MagicPalette.warningAmber
        }
        if selected {
            return MagicPalette.antiqueGold
        }
        if targetable {
            return Color.red
        }
        if legal {
            return MagicPalette.legalEmerald.opacity(0.72)
        }
        if castOffered { return .white }
        return .black.opacity(0.55)
    }

    private var strokeWidth: CGFloat {
        if selected || pending || targetable { return 3 }
        if legal || castOffered { return 2.2 }
        return 1
    }

    private var shadowColor: Color {
        if pending {
            return MagicPalette.warningAmber.opacity(0.75)
        }
        if selected {
            return MagicPalette.antiqueGold.opacity(0.55)
        }
        if targetable {
            return Color.red.opacity(0.64)
        }
        if legal {
            return MagicPalette.legalEmerald.opacity(0.58)
        }
        return .clear
    }

    private var shadowRadius: CGFloat {
        if selected || pending {
            return 11
        }
        return Self.playableGlowRadius(legal: legal, selected: selected, pending: pending, targetable: targetable, width: width)
    }

    static func playableGlowRadius(legal: Bool, selected: Bool, pending: Bool, targetable: Bool, width: CGFloat) -> CGFloat {
        guard legal && !selected && !pending && !targetable else { return 0 }
        return max(width * 0.18, 10)
    }
}

/// Slow breathing for the hand's playable-card glow. Full board effects only,
/// never with Reduce Motion, and only while the card is actually playable.
struct PlayableGlowPulse: ViewModifier {
    let active: Bool
    @AppStorage(BoardFXLevel.key) private var level = BoardFXLevel.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && BoardFXLevel(rawValue: level) == .full && !reduceMotion {
            // Thirty steps a second on the shared clock, not the display's full rate (BoardBreath).
            BoardBreath(period: 1.2, low: 0.5, high: 1) { content.opacity($0) }
        } else {
            content
        }
    }
}

struct CardCounterBadgeStrip: View {
    let badges: [CardCounterBadge]
    let cardWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: max(cardWidth * 0.012, 1)) {
            ForEach(badges, id: \.self) { badge in
                // Shrinks rather than wraps when a caller caps the strip's width.
                HStack(spacing: 2) {
                    Text(badge.label)
                        .font(.board(max(cardWidth * 0.065, 5.5), .black))
                    Text("\(badge.count)")
                        .font(.board(max(cardWidth * 0.083, 6.5), .black))
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .padding(.horizontal, max(cardWidth * 0.035, 2.5))
                .padding(.vertical, max(cardWidth * 0.015, 1))
                .background(counterColor(for: badge).opacity(0.90), in: Capsule())
                .overlay(Capsule().stroke(.black.opacity(0.38), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
        }
    }

    private func counterColor(for badge: CardCounterBadge) -> Color {
        let label = badge.label
        if label == "+1/+1" { return MagicPalette.legalEmerald }
        if label == "-1/-1" { return MagicPalette.oxblood }
        if label == "LOY" { return MagicPalette.arcaneBlue }
        if label == "SHD" { return MagicPalette.antiqueGold }
        return MagicPalette.leather
    }
}

/// Your own face-down card (exiled by Hideaway or Foretell, a morph, a manifest): its real face, dimmed, with a closed
/// eye, as only you see it.
struct FaceDownMark: View {
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.38))
            Image(sign: "eye.slash.fill")
                .font(.system(size: max(width * 0.13, 8), weight: .bold))
                .foregroundStyle(MagicPalette.parchment)
                .padding(max(width * 0.04, 3))
                .background(MagicPalette.iron.opacity(0.85), in: Capsule())
                .overlay(Capsule().stroke(MagicPalette.antiqueGold.opacity(0.5), lineWidth: 0.7))
                .padding(.top, max(width * 0.05, 3))
        }
        .allowsHitTesting(false)
        .accessibilityLabel(String(localized: "Face down: only you can see it"))
    }
}

extension XmageCardIcon {
    /// Every look draws a card's abilities from this, so none of them misses one.
    var picture: UIImage? { pictureName.flatMap(UIImage.ability) }
}

extension UIImage {
    private static let numbered = NSCache<NSString, UIImage>()

    /// An ability's sign by `XmageCardIcon.pictureName`; a number after the dot is cut out of it, so it shows in any colour.
    static func ability(_ name: String) -> UIImage? {
        guard let dot = name.lastIndex(of: "."), let sign = UIImage(named: String(name[..<dot])) else { return UIImage(named: name) }
        if let made = numbered.object(forKey: name as NSString) { return made }
        let side: CGFloat = 48, number = String(name[name.index(after: dot)...])
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3; format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            sign.withRenderingMode(.alwaysTemplate).withTintColor(.black).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            let base = UIFont.systemFont(ofSize: number.count > 1 ? 22 : 29, weight: .black)
            let words = NSAttributedString(string: number, attributes: [.font: base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: base.pointSize) } ?? base])
            let size = words.size()
            context.cgContext.setBlendMode(.destinationOut)
            words.draw(at: CGPoint(x: (side - size.width) / 2, y: side * 0.63 - size.height / 2))
        }
        numbered.setObject(image, forKey: name as NSString)
        return image
    }
}

struct XmageCardIconStrip: View {
    let icons: [XmageCardIcon]
    let cardWidth: CGFloat

    var body: some View {
        VStack(spacing: max(cardWidth * 0.018, 1)) {
            ForEach(visibleIcons, id: \.self) { icon in
                if icon.textBadge == "Menace" {
                    Image(sign: "person.2.fill")
                        .font(.system(size: iconSize * 0.75, weight: .bold))
                        .foregroundStyle(MagicPalette.parchment)
                        .frame(width: iconSize + 4, height: iconSize + 4)
                        .background(MagicPalette.iron.opacity(0.9), in: Circle())
                        .accessibilityLabel("Menace: requires two or more blockers")
                } else if let image = icon.picture {
                    Image(uiImage: image)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(MagicPalette.parchment)
                        .frame(width: iconSize, height: iconSize)
                        .padding(max(cardWidth * 0.025, 1.5))
                        .background(MagicPalette.iron.opacity(0.72), in: Circle())
                        .overlay(Circle().stroke(MagicPalette.antiqueGold.opacity(0.45), lineWidth: 0.7))
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .accessibilityLabel(icon.displayText ?? icon.iconType)
                }
            }
            if icons.count > visibleIcons.count {
                Text("+\(icons.count - visibleIcons.count)")
                    .font(.board(max(cardWidth * 0.08, 6), .black))
                    .foregroundStyle(MagicPalette.iron)
                    .frame(width: iconSize, height: iconSize)
                    .background(MagicPalette.antiqueGold.opacity(0.9), in: Circle())
            }
        }
    }

    private var visibleIcons: [XmageCardIcon] {
        Array(icons.prefix(5))
    }

    private var iconSize: CGFloat {
        max(cardWidth * 0.18, 11)
    }
}

struct TargetingStatusPill: View {
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(sign: "scope")
                .font(.system(size: 12, weight: .black))
            VStack(alignment: .leading, spacing: 1) {
                Text("Choose a glowing target")
                    .font(.board(11, .black))
                Text("\(count) eligible target\(count == 1 ? "" : "s")")
                    .font(.board(8, .bold))
                    .opacity(0.75)
            }
        }
        .foregroundStyle(MagicPalette.parchment)
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .background(MagicPalette.iron.opacity(0.90), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(MagicPalette.legalEmerald.opacity(0.56), lineWidth: 1.3))
        .shadow(color: MagicPalette.legalEmerald.opacity(0.24), radius: 14, y: 5)
    }
}

struct CardArtPlaceholder: View {
    let card: ZoneCard
    let width: CGFloat
    let height: CGFloat
    var loading = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    MagicPalette.parchment,
                    Color(red: 0.72, green: 0.59, blue: 0.38),
                    MagicPalette.parchmentShadow
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: max(height * 0.025, 2)) {
                HStack(alignment: .top, spacing: 3) {
                    Text(card.card.name)
                        .font(.plaque(max(width * 0.115, 6), .black))
                        .foregroundStyle(MagicPalette.iron)
                        .lineLimit(2)
                        .minimumScaleFactor(0.58)
                    Spacer(minLength: 2)
                }
                .padding(.horizontal, max(width * 0.03, 2))
                .padding(.vertical, max(height * 0.018, 1.5))
                .background(MagicPalette.parchment.opacity(0.72), in: RoundedRectangle(cornerRadius: 3))

                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [
                                    MagicPalette.leather.opacity(0.78),
                                    MagicPalette.moss.opacity(0.62),
                                    MagicPalette.iron.opacity(0.86)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(sign: loading ? "hourglass" : "sparkles")
                        .font(.system(size: max(width * 0.18, 10), weight: .semibold))
                        .foregroundStyle(MagicPalette.antiqueGold.opacity(loading ? 0.34 : 0.42))
                }
                .frame(height: max(height * 0.38, 22))

                Text(card.card.typeLine.isEmpty ? "Card" : card.card.typeLine)
                    .font(.plaque(max(width * 0.075, 5), .bold))
                    .foregroundStyle(MagicPalette.iron.opacity(0.78))
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, max(width * 0.035, 2))
                    .padding(.vertical, max(height * 0.012, 1))
                    .background(MagicPalette.parchmentShadow.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))

                Spacer(minLength: 0)
            }
            .padding(max(width * 0.07, 3.5))

            if loading {
                ProgressView()
                    .tint(MagicPalette.antiqueGold)
                    .scaleEffect(0.58)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(max(width * 0.07, 4))
            }
        }
        .frame(width: width, height: height)
        .preference(key: CardArtPlaceholderShownKey.self, value: true)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    LinearGradient(
                        colors: [MagicPalette.borderBronze.opacity(0.70), MagicPalette.borderIron.opacity(0.62)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(width * 0.035, 1)
                )
        )
    }
}

/// A token copy drawn as its own card: the token's live name, type line, rules and P/T
/// around the copied card's illustration, with a tag naming the source. The printed
/// source card is never shown, because its name or stats can differ from the token's.
struct TokenCopyCardFace: View {
    let card: ZoneCard
    let source: String
    let width: CGFloat
    let height: CGFloat
    var imageVariant: CardImageCacheVariant = .board
    var showsTag = true
    var tagTrailingReserve: CGFloat = 0
    @Environment(\.nativeTurnControl) private var nativeTurnControl

    var body: some View {
        let frame = TokenCopyFrameLayout(size: CGSize(width: width, height: height), tagTrailingReserve: tagTrailingReserve)
        let rules = card.card.oracleText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [MagicPalette.parchment, Color(red: 0.72, green: 0.59, blue: 0.38), MagicPalette.parchmentShadow],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            Text(card.card.name)
                .font(.plaque(frame.nameFontSize, .black))
                .foregroundStyle(MagicPalette.iron)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, max(width * 0.03, 2))
                .frame(width: frame.nameBar.width, height: frame.nameBar.height, alignment: .leading)
                .background(MagicPalette.parchment.opacity(0.72), in: RoundedRectangle(cornerRadius: 3))
                .offset(x: frame.nameBar.minX, y: frame.nameBar.minY)

            illustration
                .frame(width: frame.art.width, height: frame.art.height)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(MagicPalette.iron.opacity(0.55), lineWidth: max(width * 0.006, 0.5)))
                .offset(x: frame.art.minX, y: frame.art.minY)

            Text(card.card.typeLine.isEmpty ? "Token" : card.card.typeLine)
                .font(.rules(frame.typeFontSize, .bold, plaque: true))
                .foregroundStyle(MagicPalette.iron.opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, max(width * 0.03, 2))
                .frame(width: frame.typeBar.width, height: frame.typeBar.height, alignment: .leading)
                .background(MagicPalette.parchment.opacity(0.72), in: RoundedRectangle(cornerRadius: 3))
                .offset(x: frame.typeBar.minX, y: frame.typeBar.minY)

            RoundedRectangle(cornerRadius: 3)
                .fill(MagicPalette.parchment.opacity(0.42))
                .frame(width: frame.textBox.width, height: frame.textBox.height)
                .offset(x: frame.textBox.minX, y: frame.textBox.minY)

            if frame.showsRules && !rules.isEmpty {
                let area = frame.rulesArea(showsPowerToughness: card.showsPowerToughness)
                GameRulesText(source: rules, cardName: card.card.name, symbolSize: frame.rulesFontSize)
                    .font(.rules(frame.rulesFontSize, .medium, plaque: true))
                    .foregroundStyle(MagicPalette.iron)
                    .lineLimit(frame.rulesLineLimit(showsPowerToughness: card.showsPowerToughness))
                    .frame(width: area.width, height: area.height, alignment: .topLeading)
                    .clipped()
                    .offset(x: area.minX, y: area.minY)
            }

            if card.showsPowerToughness, let power = card.displayPower, let toughness = card.displayToughness {
                let box = frame.powerToughnessBox
                Text("\(power)/\(toughness)")
                    .font(.board(frame.powerToughnessFontSize, .black))
                    .foregroundStyle(MagicPalette.iron)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: box.width, height: box.height)
                    .background(MagicPalette.parchment, in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(MagicPalette.borderBronze, lineWidth: max(width * 0.01, 0.8)))
                    .offset(x: box.minX, y: box.minY)
            }

            let slot = frame.tagSlot
            if showsTag {
            Text(TokenCopyPresentation.tag(source: source, cardWidth: width))
                .font(.board(frame.tagFontSize, .black))
                .tracking(0.3)
                .foregroundStyle(MagicPalette.antiqueGold)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, slot.height * 0.45)
                .frame(height: slot.height)
                .background(MagicPalette.iron.opacity(0.88), in: Capsule())
                .overlay(Capsule().stroke(MagicPalette.antiqueGold.opacity(0.6), lineWidth: 0.7))
                .frame(width: slot.width, height: slot.height, alignment: .leading)
                .offset(x: slot.minX, y: slot.minY)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(LinearGradient(colors: [MagicPalette.borderBronze.opacity(0.70), MagicPalette.borderIron.opacity(0.62)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(width * 0.035, 1))
        )
    }

    /// The source's illustration only: NativeCardArtworkView crops copy art itself, and a
    /// whole printed image (previews, hosted games) is framed down to its art window.
    @ViewBuilder private var illustration: some View {
        if nativeTurnControl != nil {
            NativeCardArtworkView(name: card.card.name, variant: imageVariant, contentMode: .fill, artOnly: true,
                                  tokenTypeLine: card.card.tokenArtwork?.typeLine ?? card.card.typeLine,
                                  tokenOracleText: card.card.tokenArtwork?.oracleText ?? card.card.oracleText,
                                  tokenPower: card.card.tokenArtwork?.power ?? card.displayPower,
                                  tokenToughness: card.card.tokenArtwork?.toughness ?? card.displayToughness,
                                  tokenColors: card.card.tokenArtwork?.colors ?? card.card.tokenColors,
                                  tokenSourceName: source) { loading, _ in
                artPlaceholder(loading: loading)
            }
        } else {
            // Like CardTile: previews with forced placeholders pass no URL and stay loading.
            AsyncImage(url: CardImageURL.image(source, variant: imageVariant)) { phase in
                switch phase {
                case .success(let image):
                    GeometryReader { proxy in
                        let placement = CardIllustrationCrop.imageFrame(filling: proxy.size)
                        image.resizable()
                            .frame(width: placement.width, height: placement.height)
                            .offset(x: placement.minX, y: placement.minY)
                    }
                case .empty:
                    artPlaceholder(loading: true)
                case .failure, _:
                    artPlaceholder(loading: false)
                }
            }
        }
    }

    private func artPlaceholder(loading: Bool) -> some View {
        ZStack {
            LinearGradient(colors: [MagicPalette.leather.opacity(0.78), MagicPalette.moss.opacity(0.62), MagicPalette.iron.opacity(0.86)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(sign: loading ? "hourglass" : "sparkles")
                .font(.system(size: max(width * 0.18, 10), weight: .semibold))
                .foregroundStyle(MagicPalette.antiqueGold.opacity(loading ? 0.34 : 0.42))
        }
    }
}

/// The Arena hand's outline glow behind a tile. A modifier keeps the background closure out of the tile's long modifier
/// chain, where its overload inference alone measured 205 ms in CI (budget 200 ms).
private struct HandGlowBackground: ViewModifier {
    let glow: (tone: ArenaOutlineGlow.Tone, breathes: Bool)?

    func body(content: Content) -> some View {
        // One branch for the content, so a tile keeps its identity as the glow comes and goes.
        content.background { glowView }
    }

    @ViewBuilder private var glowView: some View {
        if let glow {
            ArenaOutlineGlow(outline: .card, tone: glow.tone, breathes: glow.breathes)
        }
    }
}
