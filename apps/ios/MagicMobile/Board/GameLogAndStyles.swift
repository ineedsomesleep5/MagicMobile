import SwiftUI
import PhotosUI
import UIKit

struct GameLogBottomKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct GameLogDrawer: View {
    let log: [GameLogEntry]
    /// One-line combat reasons by entry ID (CombatLogReasons).
    var reasons: [String: String] = [:]
    let close: () -> Void
    @Environment(\.magicReduceMotion) private var accessibilityReduceMotion
    /// The Arena board's log (Caleb, 2026-10-21): a gold serif title, a divider for each turn, an icon for each event,
    /// smart pass's lines dimmed, card names in gold, and the card read on the table rather than in a sheet.
    @Environment(\.arenaBoard) private var arena
    @State private var followingLatest = true
    @State private var inspectedLogCard: ZoneCard?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if arena {
                    Text("Game Log")
                        .font(ArenaMenuStyle.title(LookSkin.look == .ember ? 24 : 22))
                        .foregroundStyle(LookSkin.look == .ember ? ArenaMenuStyle.text : ArenaMenuStyle.gold)
                        .shadow(color: .black, radius: 2)
                } else {
                    Text("LOG")
                        .font(.caption.weight(.black))
                        .foregroundStyle(.orange)
                }
                Spacer()
                if LookSkin.look == .today {
                    Button(action: close) {
                        Image(sign: "xmark")
                    }
                    .buttonStyle(IconButtonStyle(small: true))
                    .accessibilityLabel("Close game log")
                } else { PlayBackButton(symbol: "xmark", identifier: "board.log.close", action: close).accessibilityLabel("Close game log") }
            }

            ScrollViewReader { proxy in
                GeometryReader { viewport in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if log.isEmpty {
                            Text("No public game actions yet.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(log) { entry in
                            let line = ArenaLogLine(entry)
                            if arena && line.kind == .turn {
                                ArenaLogTurnDivider(text: line.text).id(entry.id)
                            } else if arena && line.kind == .autoPass {
                                Label(line.text, sign: "forward.fill")
                                    .font(ArenaMenuStyle.title(12, .medium).italic())
                                    .foregroundStyle(LookSkin.look == .today ? .white.opacity(0.45) : ArenaGlass.text.opacity(0.7))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(entry.id)
                            } else {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if arena {
                                Image(sign: line.symbol)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(line.tint)
                                    .frame(width: 18)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                GameLogText(message: entry.message, usesDarkBackground: true, onInspect: { reference in
                                    // The public log authorizes the printed identity, not a lookup
                                    // of this object's current (possibly hidden) game state.
                                    guard NativeCardArtworkPolicy.permitsLookup(name: reference.name) else { return }
                                    inspectedLogCard = ZoneCard(instanceId: reference.objectID.uuidString,
                                        card: CardIdentity(name: reference.name, typeLine: "Card referenced in game log",
                                                           oracleText: "Loading local card text…"),
                                        tapped: nil, summoningSickness: nil, cardIcons: nil, counters: nil,
                                        power: nil, toughness: nil, isCreaturePermanent: nil, damage: nil,
                                        isAttacking: nil, blocking: nil, attachedToInstanceId: nil)
                                    Task { @MainActor in
                                        // Disk-only catalogue lookup off the UI thread. Never resolve
                                        // the historical object UUID against live/private game state.
                                        let printed = await Task.detached(priority: .userInitiated) {
                                            (try? NativeDeckMetadataCatalogue.bundled())?.card(named: reference.name)
                                        }.value
                                        guard inspectedLogCard?.instanceId == reference.objectID.uuidString,
                                              inspectedLogCard?.card.name == reference.name else { return }
                                        inspectedLogCard = ZoneCard(instanceId: reference.objectID.uuidString,
                                            card: CardIdentity(name: reference.name,
                                                typeLine: printed?.typeLine ?? "Card referenced in game log",
                                                oracleText: printed?.oracleText ?? "Rules unavailable in the local catalogue.",
                                                manaCost: printed?.manaCost),
                                            tapped: nil, summoningSickness: nil, cardIcons: nil, counters: nil,
                                            power: nil, toughness: nil, isCreaturePermanent: nil, damage: nil,
                                            isAttacking: nil, blocking: nil, attachedToInstanceId: nil)
                                    }
                                })
                                    .font(.subheadline)
                                // One line of public combat context under the engine's line.
                                if let reason = reasons[entry.id] {
                                    Text(reason)
                                        .font(.caption.italic())
                                        .foregroundStyle(LookSkin.look == .today ? .white.opacity(0.62) : ArenaGlass.text.opacity(0.75))
                                        .lineLimit(1).minimumScaleFactor(0.8)
                                        .accessibilityIdentifier("log.reason")
                                }
                            }
                            }
                            // Card names read as gold links on the Arena board, not the system's blue.
                            .tint(arena ? Color(red: 1, green: 0.84, blue: 0.46) : nil)
                            .padding(.top, !arena && line.kind == .turn ? 12 : 0)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(entry.id)
                            }
                        }
                        Color.clear.frame(height: 1).id("log-bottom")
                            .background(GeometryReader { geometry in
                                Color.clear.preference(key: GameLogBottomKey.self, value: geometry.frame(in: .named("game-log-scroll")).maxY)
                            })
                    }
                }
                .coordinateSpace(name: "game-log-scroll")
                .onPreferenceChange(GameLogBottomKey.self) { bottom in
                    followingLatest = bottom > 0 && bottom < viewport.size.height + 80
                }
                .overlay(alignment: .bottomTrailing) {
                    if !followingLatest {
                        Button("Latest actions ↓") {
                            proxy.scrollTo("log-bottom", anchor: .bottom)
                            followingLatest = true
                        }.modifier(LogLatestStyle()).padding(8)
                    }
                }
                .onAppear {
                    if let lastId = log.last?.id {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
                .onChange(of: log.last?.id) { _, _ in
                    if followingLatest, let lastId = log.last?.id {
                        if GameBoardMotion.reduced(accessibilityReduceMotion) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        } else {
                            withAnimation(.easeOut(duration: 0.18)) {
                                proxy.scrollTo(lastId, anchor: .bottom)
                            }
                        }
                    }
                }
                }
            }
        }
        .padding(10)
        // In a new look the log is written on the look's own panel, which stands behind it already.
        .background { if LookSkin.look == .today { RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.72)) } }
        .overlay { if LookSkin.look == .today { RoundedRectangle(cornerRadius: 8).stroke(ArenaMenuStyle.veil(0.16)) } }
        .overlay {
            // The Arena board reads a logged card on the table, its Arena inspector over a dim; a tap closes it.
            if arena, let card = inspectedLogCard {
                ZStack {
                    Color.black.opacity(0.6).onTapGesture { inspectedLogCard = nil }
                    CardInspector(card: card).padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityAddTraits(.isModal)
            }
        }
        .sheet(item: Binding(get: { arena ? nil : inspectedLogCard }, set: { inspectedLogCard = $0 })) { card in
            VStack(spacing: 8) {
                HStack {
                    Text("From the game log").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Done") { inspectedLogCard = nil }.frame(minHeight: 44)
                }
                CardInspector(card: card)
            }
            .padding(12).presentationDetents([.large])
        }
    }
}

struct CompactActionButtonStyle: ButtonStyle {
    var isDanger = false
    var isPrimary = false
    @Environment(\.tavernBoard) private var tavern
    /// The Arena board: glass rows in a gold hairline, oxblood glass for a destructive one (Caleb, 2026-10-21: the game
    /// menu's Concede, Start New and Quit were the Hearth board's tooled leather).
    @Environment(\.arenaBoard) private var arena
    @Environment(\.isEnabled) private var isEnabled

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if arena {
            configuration.label
                .font(ArenaMenuStyle.title(15, .semibold))
                .foregroundStyle(isDanger ? Color(red: 1, green: 0.78, blue: 0.72) : ArenaGlass.text)
                .lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .modifier(ArenaGlassRow(primary: isPrimary, danger: isDanger))
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
        } else if tavern && TavernUIKit.available {
            TavernButtonStyle(kind: isDanger ? .danger : (isPrimary ? .primary : .secondary), compact: true)
                .makeBody(configuration: configuration)
        } else {
            CompactActionFace(label: configuration.label, pressed: configuration.isPressed, style: self)
        }
    }

    fileprivate func backgroundColor(isPressed: Bool) -> Color {
        if isDanger {
            return isPressed ? MagicPalette.oxblood.opacity(0.66) : MagicPalette.oxblood.opacity(0.84)
        }
        if isPrimary {
            return isPressed ? MagicPalette.brass.opacity(0.70) : MagicPalette.antiqueGold.opacity(0.88)
        }
        return isPressed ? MagicPalette.panelParchment.opacity(0.18) : MagicPalette.iron.opacity(0.58)
    }
}

/// A view, so a disabled button reads as disabled (dimmed, desaturated) wherever it is used.
struct CompactActionFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let style: CompactActionButtonStyle
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .font(.board(style.isPrimary ? 15 : 13, .black, design: .rounded))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.55))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, style.isPrimary ? 15 : 12)
            .padding(.vertical, style.isPrimary ? 10 : 8)
            .frame(minWidth: style.isPrimary ? 112 : 94, minHeight: 44, alignment: .center)
            .background(style.backgroundColor(isPressed: pressed), in: Capsule())
            .saturation(isEnabled ? 1 : 0.1)
            .opacity(pressed ? 0.82 : isEnabled ? 1 : 0.5)
    }
}

struct IconButtonStyle: ButtonStyle {
    var small = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if LookSkin.look == .today { disc(configuration) } else {
            // A small button on a look's table or panel stands on the look's own cut, never on a round disc.
            configuration.label.font(ArenaMenuStyle.label(small ? 14 : 18, .black)).foregroundStyle(LookChip.words(on: false))
                .frame(width: small ? 32 : 42, height: small ? 32 : 42).background(LookChip()).opacity(configuration.isPressed ? 0.7 : 1)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
    }

    private func disc(_ configuration: Configuration) -> some View {
        configuration.label
            .font(ArenaMenuStyle.label(small ? 12 : 16, .black))
            .foregroundStyle(.white)
            .frame(width: small ? 28 : 42, height: small ? 28 : 42)
            .background(configuration.isPressed ? Color.white.opacity(0.18) : Color.black.opacity(0.45), in: Circle())
            .overlay(Circle().stroke(ArenaMenuStyle.veil(0.16)))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// One line of the game log as the Arena board shows it: a turn divider, smart pass's quiet line, or an event with
/// an icon for what happened, read from the engine's public text.
struct ArenaLogLine {
    enum Kind { case turn, autoPass, event }
    let kind: Kind
    let text: String
    let symbol: String
    let tint: Color

    init(_ entry: GameLogEntry) {
        let plain = GameLogPresentation(entry.message).plainText
        let lower = plain.lowercased()
        text = plain
        if plain.hasPrefix("TURN ") {
            kind = .turn; symbol = ""; tint = .clear
            return
        }
        if entry.id.hasPrefix("local:auto-pass:") || plain.hasPrefix("Auto-passed") {
            kind = .autoPass; symbol = "forward.fill"; tint = .white
            return
        }
        kind = .event
        let gold = Color(red: 1, green: 0.84, blue: 0.46), red = Color(red: 1, green: 0.45, blue: 0.38)
        let cyan = Color(red: 0.5, green: 0.9, blue: 1), green = Color(red: 0.5, green: 0.9, blue: 0.55)
        switch true {
        case lower.contains(" died") || lower.contains("destroy"): symbol = "xmark.octagon.fill"; tint = red
        case lower.contains("exile"): symbol = "sparkles"; tint = Color(red: 0.75, green: 0.7, blue: 1)
        case lower.contains("gains control") || lower.contains("from graveyard onto the battlefield"): symbol = "arrow.uturn.left.circle.fill"; tint = red
        case lower.contains(" casts "): symbol = "wand.and.stars"; tint = gold
        case lower.contains(" attacks") || lower.contains("attacking") || lower.contains("blocks"): symbol = "bolt.fill"; tint = Color(red: 1, green: 0.6, blue: 0.3)
        case lower.contains("loses") && lower.contains("life") || lower.contains("damage"): symbol = "heart.slash.fill"; tint = red
        case lower.contains("gains") && lower.contains("life"): symbol = "heart.fill"; tint = green
        case lower.contains("draws"): symbol = "rectangle.stack.fill"; tint = cyan
        case lower.contains(" plays ") || lower.contains("onto the battlefield"): symbol = "square.stack.3d.down.right.fill"; tint = green
        case lower.contains("activates") || lower.contains("ability"): symbol = "bolt.horizontal.circle.fill"; tint = gold
        default: symbol = "circle.fill"; tint = .white.opacity(0.35)
        }
    }
}

/// "TURN 9 for AI 1 (40 - 32)" as a gold divider across the log.
/// "Jump to latest" on the log.
private struct LogLatestStyle: ViewModifier {
    func body(content: Content) -> some View {
        if LookSkin.look == .today { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(ArenaPlaqueButtonStyle(kind: .secondary, fontSize: 15)).frame(height: 40) }
    }
}

struct ArenaLogTurnDivider: View {
    let text: String

    var body: some View {
        Group {
            if LookSkin.look == .today {
                HStack(spacing: 10) {
                    Rectangle().fill(ArenaGlass.hairline).frame(height: 1)
                    Text(text.replacingOccurrences(of: "TURN ", with: "Turn ").uppercased())
                        .font(ArenaMenuStyle.title(11, .heavy)).tracking(1.2)
                        .foregroundStyle(ArenaMenuStyle.gold)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    Rectangle().fill(ArenaGlass.hairline).frame(height: 1)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text.replacingOccurrences(of: "TURN ", with: "Turn ")).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LookRule()
                }
            }
        }
        .padding(.top, 14).padding(.bottom, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}
