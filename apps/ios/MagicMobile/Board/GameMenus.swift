import SwiftUI
import PhotosUI
import UIKit

struct MagicPathPhaseRail: View {
    let snapshot: GameSnapshot
    let passAction: LegalAction?
    let yieldActions: [LegalAction]
    let logAction: () -> Void
    let settingsAction: () -> Void
    let runAction: (LegalAction) -> Void
    var onlyPhases: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            if onlyPhases {
                HStack(spacing: 7) {
                    PhaseChip(label: "Phase", phase: (snapshot.step ?? snapshot.phase).arenaPhaseTitle, active: true)
                    PhaseChip(label: "Priority", phase: snapshot.playerLabel(snapshot.priorityPlayerId), active: snapshot.isViewer(snapshot.priorityPlayerId))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    Button {
                        if let passAction {
                            runAction(passAction)
                        }
                    } label: {
                        Text(GameplayActionPresentation.title(for: passAction, snapshot: snapshot))
                            .font(ArenaMenuStyle.title(12, .black))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CompactActionButtonStyle(isPrimary: true))
                    .disabled(passAction == nil)

                    YieldActionsControl(
                        snapshot: snapshot,
                        actions: yieldActions,
                        fontSize: 8,
                        runAction: runAction
                    )
                }

                HStack(spacing: 6) {
                    Button(action: logAction) {
                        Image(sign: "list.bullet.rectangle")
                    }
                    .buttonStyle(IconButtonStyle(small: true))
                    .accessibilityLabel("Open game log")
                    Button(action: settingsAction) {
                        Image(sign: "gearshape.fill")
                    }
                    .buttonStyle(IconButtonStyle(small: true))
                    .accessibilityLabel("Open game settings")
                }
            }
        }
        .padding(onlyPhases ? 0 : 8)
        .background(onlyPhases ? Color.clear : MagicPalette.iron.opacity(0.64), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if !onlyPhases {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(MagicPalette.antiqueGold.opacity(0.26), lineWidth: 1)
            }
        }
    }

    static func skipButtonLabel(snapshot: GameSnapshot, action: LegalAction?) -> String {
        GameplayActionPresentation.title(for: action, snapshot: snapshot)
    }
}

struct YieldActionsControl: View {
    let snapshot: GameSnapshot
    let actions: [LegalAction]
    let fontSize: CGFloat
    var iconOnly = false
    let runAction: (LegalAction) -> Void

    var body: some View {
        Group {
            if actions.count == 1, let action = actions.first {
                Button {
                    runAction(action)
                } label: {
                    actionLabel(GameplayActionPresentation.title(for: action, snapshot: snapshot), showsDisclosure: false)
                }
                .modifier(CompactOrCircleButtonStyle(circular: iconOnly))
                .accessibilityLabel(GameplayActionPresentation.title(for: action, snapshot: snapshot))
            } else {
                Menu {
                    ForEach(actions) { action in
                        Button(GameplayActionPresentation.title(for: action, snapshot: snapshot)) {
                            runAction(action)
                        }
                    }
                } label: {
                    actionLabel("Timing Options", showsDisclosure: true)
                }
                .modifier(CompactOrCircleButtonStyle(circular: iconOnly))
                .disabled(actions.isEmpty)
                .accessibilityLabel(actions.isEmpty ? "No timing options available" : "Open timing options")
                .accessibilityHint(actions.isEmpty ? "" : "Choose how far XMage should yield priority")
            }
        }
        .frame(minHeight: 44)
    }

    private func actionLabel(_ title: String, showsDisclosure: Bool) -> some View {
        HStack(spacing: 5) {
            if iconOnly {
                Image(sign: "forward.end").font(.system(size: 16, weight: .semibold))
            } else {
            Text(title)
                .font(ArenaMenuStyle.title(fontSize, .black))
                .multilineTextAlignment(.center)
            if showsDisclosure {
                Image(sign: "chevron.up.chevron.down")
                    .font(.system(size: max(fontSize - 2, 7), weight: .bold))
            }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

enum GameMenuConfirmation: Equatable {
    case startNew
    case quit

    var title: String {
        switch self {
        case .startNew: return "Start a new game?"
        case .quit: return "Quit this game?"
        }
    }

    var message: String {
        switch self {
        case .startNew: return "MagicMobile will ask XMage to clean up the current game, then open setup."
        case .quit: return "MagicMobile will ask XMage to clean up the current game, then return to the main menu."
        }
    }
}

struct PromptDebugInspector: View {
    let snapshot: GameSnapshot
    let liveUpdateStatus: String
    let lastActionRejection: ActionRejectionNotice?
    let protocolDebug: XmageProtocolDebug?
    let protocolDebugError: String?
    let isProtocolDebugLoading: Bool
    let refreshProtocolDebug: () -> Void

    private var prompt: PromptEnvelopeV2? { snapshot.promptEnvelopeV2 }
    private var presentation: MobilePromptPresentation? {
        MobilePromptPresentation.make(snapshot: snapshot, legalActions: snapshot.legalActions ?? [])
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Prompt Debug")
                    .font(.board(22, .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("XMage prompt and bridge state")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.62))

                HStack {
                    Text(isProtocolDebugLoading ? "Loading gateway protocol..." : "Gateway protocol")
                        .font(ArenaMenuStyle.label(10, .black))
                        .foregroundStyle(MagicPalette.antiqueGold)
                    Spacer()
                    Button(action: refreshProtocolDebug) {
                        Image(sign: "arrow.clockwise")
                            .font(.system(size: 12, weight: .black))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.white)
                }

                if let protocolDebugError {
                    Text(protocolDebugError)
                        .font(ArenaMenuStyle.label(10, .bold))
                        .foregroundStyle(MagicPalette.warningAmber)
                }

                if let protocolDebug {
                    debugGrid([
                        ("Debug game", protocolDebug.gameId ?? "none"),
                        ("Debug source", protocolDebug.source ?? "none"),
                        ("Debug revision", protocolDebug.bridgeRevision.map(String.init) ?? "n/a"),
                        ("Debug cycle", protocolDebug.xmageCycle.map(String.init) ?? "n/a"),
                        ("Debug pending", protocolDebug.pendingStatus ?? "none"),
                        ("Debug priority", protocolDebug.priorityPlayerId ?? "none"),
                        ("Debug waiting", protocolDebug.waitingOnPlayerId ?? "none"),
                        ("Debug legal", protocolDebug.legalActionCount.map(String.init) ?? "n/a"),
                        ("Debug types", protocolDebug.legalActionTypes?.joined(separator: ", ") ?? "none"),
                        ("Debug prompt", protocolDebug.promptSummary?.id ?? "none"),
                        ("Debug method", protocolDebug.promptSummary?.method ?? "none"),
                        ("Debug response", protocolDebug.promptSummary?.responseKind ?? "none"),
                        ("Debug command", protocolDebug.promptSummary?.responseCommandType ?? "none")
                    ])
                }

                debugGrid([
                    ("Kind", presentation?.kind.rawValue ?? "none"),
                    ("Method", prompt?.method ?? "none"),
                    ("Response", prompt?.responseKind ?? "none"),
                    ("Command", prompt?.responseCommand?.type ?? "none"),
                    ("Prompt ID", prompt?.id ?? "none"),
                    ("Message", prompt?.messageId.description ?? "none"),
                    ("Revision", snapshot.bridgeRevision.map(String.init) ?? "n/a"),
                    ("Cycle", snapshot.xmageCycle.map(String.init) ?? "n/a"),
                    ("Pending", snapshot.pendingStatus ?? "none"),
                    ("Priority", snapshot.priorityPlayerId ?? "none"),
                    ("Waiting", snapshot.waitingOnPlayerId ?? "none"),
                    ("Legal", "\(snapshot.legalActions?.count ?? 0)"),
                    ("WS", liveUpdateStatus)
                ])

                if let lastActionRejection {
                    PromptPanelSection(title: "Last rejection", detail: lastActionRejection.category.rawValue, isHighlighted: true) {
                        Text(lastActionRejection.message)
                            .font(ArenaMenuStyle.label(11, .bold))
                            .foregroundStyle(MagicPalette.warningAmber)
                    }
                }

                if let actions = snapshot.legalActions, !actions.isEmpty {
                    PromptPanelSection(title: "Legal action types", detail: "\(actions.count)", isHighlighted: false) {
                        Text(Array(Set(actions.map(\.type))).sorted().joined(separator: ", "))
                            .font(ArenaMenuStyle.label(10, .bold))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
            }
            .padding(18)
        }
        .background(BattlefieldSurface().ignoresSafeArea())
    }

    private func debugGrid(_ rows: [(String, String)]) -> some View {
        VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    Text(row.0.uppercased())
                        .font(ArenaMenuStyle.label(8, .black))
                        .foregroundStyle(MagicPalette.antiqueGold)
                        .frame(width: 76, alignment: .leading)
                    Text(row.1)
                        .font(ArenaMenuStyle.label(10, .bold))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(10)
        .background(MagicPalette.iron.opacity(0.70), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(MagicPalette.borderBronze.opacity(0.35), lineWidth: 1))
    }
}

struct GameManagementMenu: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.boardPanelClose) private var panelClose
    /// Closes the sheet, or the Arena board's panel on the table.
    private func close() { if let panelClose { panelClose() } else { dismiss() } }
    @Environment(\.gameConcede) private var gameConcede
    @Environment(\.tavernBoard) private var tavern
    @Environment(\.friendMessages) private var friendMessages
    @Environment(\.gameFreezeReport) private var gameFreezeReport
    @State private var confirmingConcede = false
    @State private var confirmingFreezeReport = false
    @State private var showHowToPlay = false
    @State private var showMessages = false
    let snapshot: GameSnapshot
    let concedeAction: LegalAction?
    let runAction: (LegalAction) -> Void
    @Binding var portraitModeEnabled: Bool
    let openPromptInspector: () -> Void
    let confirmStartNew: () -> Void
    let confirmQuit: () -> Void
    /// The looks, without leaving the game.
    var openLooks: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if LookSkin.look == .today {
                    TavernPanelTitle(text: "Game Menu")
                    Spacer()
                    Button("Done") { close() }
                        .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                        .accessibilityIdentifier("board.menu.done")
                } else {
                    Text("Game Settings").font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaGlass.text).lineLimit(1).minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 10)
                    PlayBackButton(symbol: "xmark", identifier: "board.menu.done") { close() }.accessibilityLabel("Done")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, LookSkin.look == .today ? 12 : 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // The game itself first (Caleb, 2026-10-11): concede, start over or leave without scrolling.
                    if snapshot.isSpectating {
                        Label("You’re out of this game and watching the others play. Quit when you’re done.", sign: "eye.fill")
                            .font(ArenaMenuStyle.title(.plate(12), .semibold))
                            .foregroundStyle(TavernPalette.parchment.opacity(0.8))
                            .accessibilityIdentifier("board.menu.spectating")
                    }
                    HStack(spacing: 10) {
                        Button {
                            confirmingConcede = true
                        } label: {
                            Label("Concede", sign: "flag.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CompactActionButtonStyle(isDanger: true, isPrimary: false))
                        .disabled(!canConcede)
                        .accessibilityIdentifier("board.menu.concede")

                        Button(action: confirmStartNew) {
                            Label("Start New", sign: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CompactActionButtonStyle(isPrimary: true))

                        Button(action: confirmQuit) {
                            Label("Quit", sign: "rectangle.portrait.and.arrow.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                        .accessibilityIdentifier("board.menu.quit")
                    }

                    Button { showHowToPlay = true } label: {
                        Label(HowToPlayText.title, sign: "questionmark.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                    .accessibilityIdentifier("board.menu.howToPlay")

                    // The game stopped moving: send what it looks like now (docs/FREEZE_LOG.md).
                    if gameFreezeReport != nil {
                        Button { confirmingFreezeReport = true } label: {
                            Label("Report a freeze", sign: "exclamationmark.bubble.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                        .accessibilityIdentifier("board.menu.reportFreeze")
                    }

                    // Friends' messages without leaving the game.
                    if let friendMessages {
                        Button { showMessages = true } label: {
                            HStack(spacing: 8) {
                                Label("Messages", sign: "bubble.left.and.bubble.right.fill")
                                if friendMessages.unread > 0 {
                                    Text("\(friendMessages.unread)")
                                        .font(ArenaMenuStyle.label(11, .black)).monospacedDigit().foregroundStyle(.white)
                                        .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                                        .background(TavernPalette.ember, in: Capsule())
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                        .accessibilityValue(friendMessages.unread > 0 ? "\(friendMessages.unread) unread" : "")
                        .accessibilityIdentifier("board.menu.messages")
                    }

                    RememberedChoicesPanel()

                    GameMenuSectionLabel(text: "Options")
                    // Only today's look has two tables.
                    if LookSkin.look == .today { BoardModePicker() }
                    Button(action: openLooks) {
                        HStack(spacing: 8) {
                            Label("Look", sign: "paintpalette.fill")
                            Spacer(minLength: 8)
                            Text(LookSkin.look.title)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                    .accessibilityIdentifier("board.menu.look")
                    FullArtCardsToggle()
                    CardFramesToggle()
                    TuckLandsToggle()
                    PortraitModeToggle(isOn: $portraitModeEnabled)
                    FollowTurnsToggle()
                    AutoPassAfterCastToggle()
                    SmartAutoPassToggle()
                    BoardEffectsPicker()

                    Button(action: openPromptInspector) {
                        Label("Prompt Debug", sign: "ladybug.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CompactActionButtonStyle(isPrimary: false))
                    .padding(.top, 8)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .accessibilityIdentifier("board.menu.scroll")
        }
        .background {
            // The leather sheet backing on the tavern (`.tavernSheet`); the table plate behind a menu read as clutter.
            // A look's panel brings its own ground (`LookPanel`).
            if LookSkin.look != .today || tavern && TavernUIKit.available { Color.clear } else { BattlefieldSurface().ignoresSafeArea() }
        }
        .sheet(isPresented: $showHowToPlay) { HowToPlayView().environment(\.boardPanelClose, nil) }
        .sheet(isPresented: $showMessages) { friendMessages?.hub().environment(\.boardPanelClose, nil) }
        .tavernConfirmation(
            active: tavern,
            title: "Concede this game?",
            message: snapshot.remainingOpponents.count > 1
                ? "You leave the game and can keep watching the others play it out."
                : "Your opponent wins this game.",
            isPresented: $confirmingConcede,
            actions: [TavernDialogAction(title: "Concede", destructive: true) {
                close()
                if let gameConcede { gameConcede.concede() } else if let concedeAction { runAction(concedeAction) }
            }],
            cancelTitle: "Keep Playing"
        )
        .tavernConfirmation(
            active: tavern,
            title: "Report a freeze?",
            message: "Sends this game's state and your recent actions to the developer. Not your account or decks.",
            isPresented: $confirmingFreezeReport,
            actions: [TavernDialogAction(title: "Send") {
                close()
                gameFreezeReport?.report()
            }]
        )
    }

    /// Engine concede on device; XMage's own action on hosted games. Never after you're out.
    private var canConcede: Bool {
        !snapshot.isCompleted && snapshot.human?.isOut != true && (gameConcede != nil || concedeAction != nil)
    }
}

/// A small engraved heading between groups of the game menu.
private struct GameMenuSectionLabel: View {
    let text: String

    var body: some View {
        Text(text.plated)
            .font(ArenaMenuStyle.title(.plate(12), .heavy))
            .plated(1)
            .foregroundStyle(TavernPalette.label)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(text)
    }
}

/// The questions and trigger orders this game remembers ("Don't ask again", "Always first"), with a button to forget
/// each kind. Hidden until something is remembered.
struct RememberedChoicesPanel: View {
    @Environment(\.boardAnswerActions) private var answerActions

    var body: some View {
        if answerActions.rememberedAnswers > 0 || answerActions.rememberedTriggerOrders > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text("Remembered this game")
                    .font(ArenaMenuStyle.title(15))
                if LookSkin.look == .today {
                    Text("XMage answers these for you until you forget them.")
                        .font(ArenaMenuStyle.title(12, .regular).italic())
                        .foregroundStyle(TavernPalette.parchment.opacity(0.75))
                }
                if answerActions.rememberedAnswers > 0 {
                    Button("Ask Again (\(answerActions.rememberedAnswers) answered)") { answerActions.forgetAnswers() }
                        .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                        .accessibilityIdentifier("board.menu.forgetAnswers")
                }
                if answerActions.rememberedTriggerOrders > 0 {
                    Button("Ask Trigger Order Again") { answerActions.forgetTriggerOrder() }
                        .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                        .accessibilityIdentifier("board.menu.forgetTriggerOrder")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TavernSettingsPanel())
        }
    }
}

struct PhaseChip: View {
    let label: String
    let phase: String
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased())
                .font(ArenaMenuStyle.label(6, .black))
                .foregroundStyle(active ? .black.opacity(0.7) : .white.opacity(0.55))
            Text(phase.compactPhaseTitle)
                .font(ArenaMenuStyle.label(9, .black))
                .foregroundStyle(active ? .black : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(active ? MagicPalette.antiqueGold : MagicPalette.iron.opacity(0.50), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(active ? MagicPalette.brass.opacity(0.55) : MagicPalette.borderBronze.opacity(0.20)))
    }
}

/// Holographic sheen on the held card image only (never its rules text): a slow
/// glint sweep with a slight tilt. Full board effects without Reduce Motion only;
/// the timeline exists only while the inspector is on screen. It steps with the board's breathing glows
/// (AmbientTimelineSchedule), so the two never alternate frames, and at half rate while the phone is hot.
struct InspectionFoil: ViewModifier {
    let size: CGSize
    @AppStorage(BoardFXLevel.key) private var level = BoardFXLevel.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion
    @ObservedObject private var heat = DeviceHeat.shared
    @State private var start = Date()

    func body(content: Content) -> some View {
        if BoardFXLevel(rawValue: level) == .full && !reduceMotion {
            TimelineView(AmbientTimelineSchedule(interval: heat.ambientInterval)) { timeline in
                let t = timeline.date.timeIntervalSince(start)
                content
                    .colorEffect(ShaderLibrary.mmFoil(.float2(size), .float(t * 0.3), .float(0.55)))
                    .rotation3DEffect(.degrees(sin(t * 0.9) * 3), axis: (x: 0.3, y: 1, z: 0), perspective: 0.5)
            }
        } else {
            content
        }
    }
}
