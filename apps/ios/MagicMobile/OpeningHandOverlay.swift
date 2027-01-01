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

/// The opening hand over a dimmed table, with Mulligan and Keep: spread on the Arena board with each
/// card's name and text, a small fan on the others. Hold or tap a card to read it full size.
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
    /// The hand you send back is on its way to the library.
    @State private var gathered = false
    @State private var focused: ZoneCard?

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

    /// Your hand spread like cards on a table, each with its name and text (Caleb, 2026-12-30: "I liked it originally when it
    /// looked like a card spread", after a version with one huge card at a time): two arcs upright, so nothing hides behind
    /// its neighbour, one sideways. A hold or a tap opens a card whole.
    private var arenaHand: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height
            ZStack {
                Color.black.opacity(0.84).ignoresSafeArea()
                VStack(spacing: 0) {
                    VStack(spacing: 3) {
                        Text(String(localized: "Keep this hand?")).font(ArenaMenuStyle.title(landscape ? 25 : 33)).foregroundStyle(ArenaGlass.text).accessibilityAddTraits(.isHeader)
                        Text(heading ?? choice.message).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaGlass.text.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityIdentifier("board.opening.message")
                    }
                    .shadow(color: .black, radius: 4).padding(.top, landscape ? 6 : 26)
                    Spacer(minLength: 0)
                    spread(in: CGSize(width: proxy.size.width, height: proxy.size.height - (landscape ? 128 : 190)), landscape: landscape)
                    Spacer(minLength: 0)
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
        // A mulligan deals another seven.
        .onChange(of: cards.map(\.id)) { _, _ in
            focused = nil
            guard !reduceMotion else { return }
            gathered = false
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { dealt = false }
            GameAudio.shared.play(.cardDraw)
            Task { @MainActor in dealt = true }
        }
    }

    /// The hand goes back; if no new one comes (the answer was lost), it lies there again.
    private func gather() {
        guard !reduceMotion else { return }
        gathered = true
        Task { @MainActor in
            try? await BoardFXTime.sleep(3)
            gathered = false
        }
    }

    private func open(_ card: ZoneCard) { GameHaptics.selection(); GameAudio.shared.play(.uiOpen); withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { focused = card } }
    private func close() { GameAudio.shared.play(.uiClose); withAnimation(.easeOut(duration: 0.18)) { focused = nil } }

    /// How far one card stands from the next, as a share of its width: they overlap by their edges, so no name, text or cost hides.
    static let pitch: CGFloat = 0.95

    private func spread(in room: CGSize, landscape: Bool) -> some View {
        let first = landscape || cards.count <= 3 ? cards.count : (cards.count + 1) / 2
        let rows = [Array(cards.prefix(first)), Array(cards.dropFirst(first))].filter { !$0.isEmpty }
        let across = CGFloat(max(1, first)), tallest = (room.height - 24) / (CGFloat(rows.count) * 1.4 + 0.12)
        let width = min(landscape ? 150 : 136, (room.width - 26) / (1 + (across - 1) * Self.pitch), tallest)
        return VStack(spacing: width * 0.1) {
            ForEach(Array(rows.enumerated()), id: \.offset) { row, held in arc(held, width: width, from: row * first) }
        }
    }

    private func arc(_ held: [ZoneCard], width: CGFloat, from start: Int) -> some View {
        let out = dealt && !gathered
        return ZStack {
            ForEach(Array(held.enumerated()), id: \.element.id) { index, card in
                let offset = CGFloat(index) - CGFloat(held.count - 1) / 2
                CardTile(card: card, selected: false, zoneName: "Opening hand", width: width, height: width * 1.4, ignoreTappedRotation: true, imageVariant: .inspection)
                    .shadow(color: .black.opacity(0.6), radius: 9, y: 6)
                    .contentShape(Rectangle())
                    .onTapGesture { open(card) }
                    .onLongPressGesture(minimumDuration: 0.3) { open(card) }
                    .modifier(ArenaDealtCard(face: dealt && !gathered ? 1 : 0, width: width))
                    .rotationEffect(.degrees(out ? Double(offset) * 2.2 : 0))
                    .offset(x: out ? offset * width * Self.pitch : 0, y: out ? offset * offset * width * 0.028 : 260)
                    .opacity(out ? 1 : 0)
                    // Dealt one by one, each turning over as it lies down; sent back all at once.
                    .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84).delay(Double(start + index) * 0.06), value: dealt)
                    .animation(reduceMotion ? nil : .easeIn(duration: 0.22), value: gathered)
                    .accessibilityLabel(card.card.name).accessibilityAddTraits(.isButton).accessibilityHint("Shows this card full size")
                    .accessibilityIdentifier("board.opening.card.\(start + index + 1)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func answers(landscape: Bool) -> some View {
        HStack(spacing: 12) {
            Button(choice.mulliganLabel) { gather(); GameAudio.shared.play(.shuffle); answer(choice.mulligan, choice.mulliganLabel, "opening-mulligan-\(choice.promptID)") }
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
                            .font(ArenaMenuStyle.label(13, .black)).tracking(3)
                            .foregroundStyle(MagicPalette.antiqueGold)
                        Text(choice.message)
                            .font(ArenaMenuStyle.title(20, .black))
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
                            Label(choice.mulliganLabel, sign: "arrow.triangle.2.circlepath")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OpeningHandButtonStyle(primary: false))
                        .accessibilityIdentifier("board.opening.mulligan")
                        Button {
                            answer(choice.keep, choice.keepLabel, "opening-keep-\(choice.promptID)")
                        } label: {
                            Label(choice.keepLabel, sign: "hand.thumbsup.fill")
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
