import SwiftUI

enum GameBoardDesignPreviewState: String, CaseIterable, Identifiable {
    case normalBattlefield = "normal-battlefield"
    case selectedCardActionTray = "selected-card-action-tray"
    case manaPaymentPrompt = "mana-payment-prompt"
    case searchSelectPrompt = "search-select-prompt"
    case stackResponsePrompt = "stack-response-prompt"
    case commanderReplacementPrompt = "commander-replacement-prompt"
    case damageAssignmentPrompt = "damage-assignment-prompt"
    case unsupportedPromptFallback = "unsupported-prompt-fallback"
    case aiThinking = "ai-thinking"
    case bridgeUnavailable = "bridge-unavailable"
    case missingCardArt = "missing-card-art"
    case crowdedBattlefield = "crowded-battlefield"
    case attachedPermanents = "attached-permanents"
    case fourPlayerFocus = "four-player-focus"
    case playerTargetPrompt = "player-target-prompt"
    case cardTargetPrompt = "card-target-prompt"
    case combatArrows = "combat-arrows"
    case fullHandInspection = "full-hand-inspection"
    case scryChoice = "scry-choice"
    case libraryChoice = "library-choice"
    case emptyLibraryChoice = "empty-library-choice"
    case mixedCardChoice = "mixed-card-choice"
    case handDrag = "hand-drag"
    case handScrubber = "hand-scrubber"
    case zoneInspection = "zone-inspection"
    case abilityChoice = "ability-choice"
    case modeChoice = "mode-choice"
    case phaseAnnouncement = "phase-announcement"
    case lifeChange = "life-change"
    case largeText = "large-text"
    case stackTray = "stack-tray"
    /// A card's "you may" trigger question over a pile of its triggers (Quest for the Goblin Lord): "Don't ask again".
    case mayTriggerPrompt = "may-trigger-prompt"
    case victory = "victory"
    case defeat = "defeat"
    case spectating = "spectating"
    case fourPlayerSpectating = "four-player-spectating"
    case openingHand = "opening-hand"
    case tokenCopyInspection = "token-copy-inspection"
    case abilityShowcase = "ability-showcase"
    case firstStrike = "first-strike"
    /// "Sacrifice three" over a pile of ten tokens, two chosen and pulled out beside the pile.
    case tokenPileChoice = "token-pile-choice"

    var id: String { rawValue }

    var title: String {
        rawValue.replacingOccurrences(of: "-", with: " ").capitalized
    }
}

struct GameBoardDesignPreviewLabel: View {
    let state: GameBoardDesignPreviewState

    var body: some View {
        HStack(spacing: 6) {
            Image(sign: "paintpalette.fill")
            Text("DESIGN PREVIEW")
            Text(state.title)
        }
        .font(ArenaMenuStyle.label(9, .black))
        .foregroundStyle(.black)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(GameBoardTheme.current.antiqueGold, in: Capsule())
        .accessibilityLabel("Design preview mode. Not gameplay proof. \(state.title)")
    }
}
