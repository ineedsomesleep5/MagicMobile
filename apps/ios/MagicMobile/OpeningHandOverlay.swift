import SwiftUI

/// XMage's mulligan question ("Mulligan to 6 cards?"), answered from the opening-hand screen.
struct OpeningHandChoice {
    let message: String
    let keepLabel: String
    let mulliganLabel: String
    let keep: GameCommand
    let mulligan: GameCommand
    let promptID: String

    init?(_ snapshot: GameSnapshot) {
        guard let prompt = snapshot.promptEnvelopeV2, let confirmation = prompt.confirmation,
              prompt.message.localizedCaseInsensitiveContains("mulligan"),
              let yes = confirmation.yesCommand, let no = confirmation.noCommand else { return nil }
        func command(_ response: XmageResponseCommand) -> GameCommand? {
            guard let type = response.type, let promptId = response.promptId,
                  let confirmed = response.confirmed ?? response.pay else { return nil }
            return UniversalPromptResponseCommandBuilder.command(
                gameId: snapshot.id, bridgeRevision: snapshot.bridgeRevision, promptEnvelope: prompt,
                type: type, promptId: promptId, playerId: prompt.playerId,
                ids: [confirmed ? "true" : "false"], useCommandZone: nil, manaType: nil, pay: response.pay ?? confirmed)
        }
        // XMage's left button (yes) mulligans; the right one (no) keeps.
        guard let mulligan = command(yes), let keep = command(no) else { return nil }
        self.mulligan = mulligan
        self.keep = keep
        promptID = prompt.id
        message = prompt.message.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        mulliganLabel = confirmation.yesLabel ?? String(localized: "Mulligan")
        keepLabel = confirmation.noLabel ?? String(localized: "Keep")
    }
}

/// The opening hand over a dimmed table, with Mulligan and Keep: on the Arena board the seven cards large, side by side; on the
/// others fanned. Tap a card to read it full size.
struct OpeningHandOverlay: View {
    let choice: OpeningHandChoice
    let cards: [ZoneCard]
    let pending: Bool
    /// Who goes first, as Arena titles this screen ("You Go First"); nil when the table doesn't say yet.
    var heading: String? = nil
    let answer: (GameCommand, String, String) -> Void
    @Environment(\.arenaBoard) private var arena
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var dealt = false
    @State private var focused: ZoneCard?
    /// The card in the middle of the row (the Arena board's opening hand).
    @State private var shown: String?

    var body: some View {
        Group { if arena { arenaHand } else { classic } }
            .onAppear {
                if reduceMotion { dealt = true } else { withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { dealt = true } }
                GameAudio.shared.play(.cardDraw)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("board.opening")
    }

    // MARK: The Arena board

    /// Your seven cards large enough to read, one swipe apart, the whole hand under them, what it holds, and the two answers
    /// (Caleb, 2026-12-30: "you can't inspect any cards in your opening hand"). A tap or a hold opens a card whole.
    private var arenaHand: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height
            ZStack {
                Color.black.opacity(0.84).ignoresSafeArea()
                VStack(spacing: landscape ? 8 : 16) {
                    VStack(spacing: 3) {
                        Text(String(localized: "Keep this hand?")).font(ArenaMenuStyle.title(landscape ? 25 : 33)).foregroundStyle(ArenaGlass.text).accessibilityAddTraits(.isHeader)
                        Text(heading ?? choice.message).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaGlass.text.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityIdentifier("board.opening.message")
                    }
                    .shadow(color: .black, radius: 4).padding(.top, landscape ? 6 : 26)
                    if landscape {
                        let width = min(132, (proxy.size.width - 24 - 8 * CGFloat(max(0, cards.count - 1))) / CGFloat(max(1, cards.count)), (proxy.size.height - 150) / 1.4)
                        HStack(spacing: 8) { ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in large(card, width: width, index: index) } }.frame(maxHeight: .infinity)
                    } else {
                        let width = min(268, proxy.size.width * 0.68, (proxy.size.height - 372) / 1.4)
                        ScrollView(.horizontal) {
                            HStack(spacing: 14) { ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in large(card, width: width, index: index).id(card.id) } }.scrollTargetLayout()
                        }
                        .contentMargins(.horizontal, (proxy.size.width - width) / 2, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned).scrollPosition(id: $shown, anchor: .center).scrollIndicators(.hidden).scrollClipDisabled()
                        .frame(height: width * 1.4)
                        strip(width: min(48, (proxy.size.width - 40 - 6 * CGFloat(max(0, cards.count - 1))) / CGFloat(max(1, cards.count))))
                        counts
                        Spacer(minLength: 0)
                    }
                    answers(landscape: landscape).padding(.bottom, landscape ? 10 : 18)
                }
                if let focused {
                    Color.black.opacity(0.75).ignoresSafeArea().onTapGesture { close() }
                    CardInspector(card: focused).padding(.horizontal, landscape ? 20 : 18).padding(.vertical, landscape ? 12 : 60)
                        .onTapGesture { close() }.transition(.scale(scale: 0.9).combined(with: .opacity))
                        .accessibilityHint("Tap to return to your hand")
                }
            }
        }
        .onAppear { if shown == nil { shown = cards.first?.id } }
        // A mulligan deals another seven: back to the first.
        .onChange(of: cards.map(\.id)) { _, ids in shown = ids.first; focused = nil }
    }

    private func open(_ card: ZoneCard) { GameHaptics.selection(); GameAudio.shared.play(.uiOpen); withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { focused = card } }
    private func close() { GameAudio.shared.play(.uiClose); withAnimation(.easeOut(duration: 0.18)) { focused = nil } }

    private func large(_ card: ZoneCard, width: CGFloat, index: Int) -> some View {
        CardTile(card: card, selected: false, zoneName: "Opening hand", width: width, height: width * 1.4, ignoreTappedRotation: true, imageVariant: .inspection)
            .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
            .offset(y: dealt || reduceMotion ? 0 : 90).opacity(dealt ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(Double(index) * 0.045), value: dealt)
            .contentShape(Rectangle())
            .onTapGesture { open(card) }
            .onLongPressGesture(minimumDuration: 0.3) { open(card) }
            .accessibilityLabel(card.card.name).accessibilityAddTraits(.isButton).accessibilityHint("Shows this card full size")
            .accessibilityIdentifier("board.opening.card.\(index + 1)")
    }

    /// The whole hand at a glance; a tap brings that card to the middle.
    private func strip(width: CGFloat) -> some View {
        HStack(spacing: 6) {
            ForEach(cards) { card in
                let on = card.id == shown, land = card.card.typeLine.contains("Land"), shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                Button { GameAudio.shared.play(.uiTap); GameHaptics.selection(); withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { shown = card.id } } label: {
                    ArtWindow(focus: 0.3) { NativeCardArtworkView(card: card, variant: .board, contentMode: .fill, artOnly: true) { _, _ in ArenaColorGlass(colors: ArenaCardFace.colors(card)) } }
                        .frame(width: width, height: width * 1.36).clipShape(shape)
                        .overlay(shape.strokeBorder(on ? ArenaMenuStyle.gold : land ? Color(red: 0.3, green: 1, blue: 0.42).opacity(0.75) : .white.opacity(0.2), lineWidth: on ? 2.5 : 1.5))
                        .shadow(color: on ? ArenaMenuStyle.gold.opacity(0.6) : .clear, radius: 7).scaleEffect(on ? 1.08 : 1).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Show \(card.card.name)")).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// What the hand holds: its lands, what you can cast by turn three, and the rest.
    private var counts: some View {
        let lands = cards.filter { $0.card.typeLine.contains("Land") }.count
        let early = cards.filter { !$0.card.typeLine.contains("Land") && ShowcaseText.manaValue($0.card.manaCost) <= 3 }.count
        return HStack(spacing: 34) {
            count(lands, String(localized: "lands"), Color(red: 0.5, green: 0.88, blue: 0.55))
            count(early, String(localized: "early plays"), ArenaMenuStyle.gold)
            count(cards.count - lands - early, String(localized: "later plays"), ArenaMenuStyle.ember)
        }
        .padding(.top, 4).accessibilityElement(children: .combine)
    }
    private func count(_ value: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(value)").font(ArenaMenuStyle.title(30)).monospacedDigit().foregroundStyle(color)
            Text(label).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaGlass.text.opacity(0.8))
        }
    }

    private func answers(landscape: Bool) -> some View {
        HStack(spacing: 12) {
            Button(choice.mulliganLabel) { GameAudio.shared.play(.shuffle); answer(choice.mulligan, choice.mulliganLabel, "opening-mulligan-\(choice.promptID)") }
                .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 19)).accessibilityIdentifier("board.opening.mulligan")
            Button(choice.keepLabel) { answer(choice.keep, choice.keepLabel, "opening-keep-\(choice.promptID)") }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 22)).accessibilityIdentifier("board.opening.keep")
        }
        .frame(maxWidth: 460).frame(height: landscape ? 48 : 60).padding(.horizontal, 18).disabled(pending)
    }

    // MARK: The other boards

    private var classic: some View {
        GeometryReader { proxy in
            let count = max(cards.count, 1)
            let available = proxy.size.width
            let width = min(116, (available - 72) / (CGFloat(count) * 0.5 + 0.62))
            let height = width * BattlefieldLayoutMetrics.magicCardHeightToWidth
            ZStack {
                Color.black.opacity(0.78).ignoresSafeArea()
                RadialGradient(colors: [MagicPalette.antiqueGold.opacity(0.16), .clear], center: .center,
                               startRadius: 10, endRadius: proxy.size.width * 0.7)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                VStack(spacing: 14) {
                    Spacer(minLength: 0)
                    VStack(spacing: 4) {
                        Text("OPENING HAND")
                            .font(.system(size: 13, weight: .black)).tracking(3)
                            .foregroundStyle(MagicPalette.antiqueGold)
                        Text(choice.message)
                            .font(.system(size: 20, weight: .black, design: .serif))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .accessibilityIdentifier("board.opening.message")
                    }
                    fan(width: width, height: height, available: available)
                        .frame(height: height * 1.2)
                        .padding(.bottom, 10)
                    HStack(spacing: 12) {
                        Button {
                            GameAudio.shared.play(.shuffle)
                            answer(choice.mulligan, choice.mulliganLabel, "opening-mulligan-\(choice.promptID)")
                        } label: {
                            Label(choice.mulliganLabel, systemImage: "arrow.triangle.2.circlepath")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OpeningHandButtonStyle(primary: false))
                        .accessibilityIdentifier("board.opening.mulligan")
                        Button {
                            answer(choice.keep, choice.keepLabel, "opening-keep-\(choice.promptID)")
                        } label: {
                            Label(choice.keepLabel, systemImage: "hand.thumbsup.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OpeningHandButtonStyle(primary: true))
                        .accessibilityIdentifier("board.opening.keep")
                    }
                    .disabled(pending)
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 20)
                    Spacer(minLength: 0)
                }
                if let focused {
                    Color.black.opacity(0.6).ignoresSafeArea()
                        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { self.focused = nil } }
                    let big = min(proxy.size.width - 56, 320)
                    CardTile(card: focused, selected: false, zoneName: "Opening hand", width: big,
                             height: big * BattlefieldLayoutMetrics.magicCardHeightToWidth,
                             ignoreTappedRotation: true, imageVariant: .inspection)
                        .shadow(color: .black.opacity(0.7), radius: 20, y: 10)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { self.focused = nil } }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Tap to return to your hand")
                }
            }
        }
    }

    private func fan(width: CGFloat, height: CGFloat, available: CGFloat) -> some View {
        let count = cards.count
        let mid = CGFloat(count - 1) / 2
        // Leave room for the tilt of the outer cards.
        let step = min(width * 0.52, (available - 64 - width) / CGFloat(max(count - 1, 1)))
        return ZStack {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let offset = CGFloat(index) - mid
                CardTile(card: card, selected: false, zoneName: "Opening hand", width: width, height: height,
                         ignoreTappedRotation: true, imageVariant: .inspection)
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 5)
                    .rotationEffect(.degrees(dealt ? Double(offset) * 5 : 0), anchor: .bottom)
                    .offset(x: dealt ? offset * step : 0, y: dealt ? abs(offset) * abs(offset) * 2.2 : height * 0.6)
                    .opacity(dealt ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(Double(index) * 0.05), value: dealt)
                    .onTapGesture { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { focused = card } }
                    .accessibilityLabel(card.card.name)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Shows this card full size")
            }
        }
    }
}

/// Keep glows gold; Mulligan is a gold-edged outline, both easy to hit.
private struct OpeningHandButtonStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tavernBoard) private var tavern

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if tavern && TavernUIKit.available {
            // Keep is the ember plaque, Mulligan the leather one.
            TavernButtonStyle(kind: primary ? .primary : .secondary, fontSize: 17)
                .makeBody(configuration: configuration)
                .pressSound(primary ? .uiConfirm : nil, isPressed: configuration.isPressed)
        } else {
            classicBody(configuration)
        }
    }

    private func classicBody(_ configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .black, design: .rounded))
            .foregroundStyle(primary ? Color(red: 0.16, green: 0.11, blue: 0.05) : MagicPalette.parchment)
            .padding(.vertical, 14)
            .frame(minHeight: 50)
            .background(
                Capsule().fill(primary
                    ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.5), MagicPalette.antiqueGold],
                                                   startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(Color.black.opacity(0.55)))
            )
            .overlay(Capsule().stroke(MagicPalette.antiqueGold.opacity(primary ? 0 : 0.8), lineWidth: 1.5))
            .shadow(color: primary ? MagicPalette.antiqueGold.opacity(0.5) : .clear, radius: 10)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .pressSound(primary ? .uiConfirm : nil, isPressed: configuration.isPressed)
    }
}
