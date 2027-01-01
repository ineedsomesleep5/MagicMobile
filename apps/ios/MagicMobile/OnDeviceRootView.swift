import SwiftUI
import Combine
import UIKit
import GameKit
import MagicMobileOnDevice

/// Native setup and lifecycle wiring around the existing portrait/landscape board.
@MainActor
struct OnDeviceRootView: View {
    @AppStorage("magicmobile.playerDisplayName") private var playerDisplayName = ""
    @ObservedObject private var account = PlayerAccount.shared
    @ObservedObject private var menuActivity = ScreenActivity.menu
    @State private var showFriends = false
    /// A player opened from the table chat: their public profile covers the chat.
    @State private var chatProfile: ChatProfileTarget?
    /// A friend's message that arrived during a game (the banner), and the Messages sheet it opens.
    @State private var messageBanner: MessageBannerItem?
    @State private var messagesHub: MessagesHubTarget?
    @AppStorage(PortraitModePreference.key) private var portraitModeEnabled = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @StateObject private var session: OnDeviceSession
    @StateObject private var setup: OnDeviceSetupModel
    @StateObject private var library = DeckLibraryStore()
    /// Deck sync (docs/DECK_SYNC.md), made on first appearance so the player's deletes become tombstones from then on.
    @State private var deckSync: DeckSync?
    @StateObject private var diagnostics: OnDeviceDiagnostics
    @StateObject private var resume: GameResumeCoordinator
    @State private var selectedCard: ZoneCard?
    @State private var inspectedCard: ZoneCard?
    @State private var zone: InspectedZone?
    @AppStorage(OnDeviceSetupPreferences.deckKey) private var selectedDeckID = OnDeviceSetupPreferences.defaultDeckID
    @AppStorage(OnDeviceSetupPreferences.aiDeckKey) private var aiPreconID = OnDeviceSetupPreferences.defaultAIDeckID
    @AppStorage(OnDeviceSetupPreferences.aiDeck2Key) private var aiPrecon2ID = ""
    @AppStorage(OnDeviceSetupPreferences.aiDeck3Key) private var aiPrecon3ID = ""
    @AppStorage(OnDeviceSetupPreferences.aiCountKey) private var opponentCount = 1
    @AppStorage(OnDeviceSetupPreferences.aiSkillKey) private var aiSkill = 2
    @AppStorage("magicmobile.ai.startingPlayerMode") private var aiStartingPlayerMode = "choose"
    @AppStorage(OnDeviceSetupPreferences.humanCountKey) private var playerCount = 2
    @AppStorage("magicmobile.gamecenter.aiOpponentCount") private var gameCenterAIStoredCount = 0
    @AppStorage(OnDeviceSetupPreferences.friendsKey) private var playWithFriends = false
    @AppStorage(AutoPassAfterCast.key) private var autoPassAfterCast = true
    @AppStorage(OnDeviceSmartPass.enabledKey) private var smartAutoPass = true
    @AppStorage(OnDeviceSmartPass.stopsKey) private var phaseStops = OnDeviceSmartPass.Settings.encode(OnDeviceSmartPass.defaultStops)
    @AppStorage(OnDeviceSmartPass.stopForOwnSpellsKey) private var stopForOwnSpells = false
    @AppStorage(OnDeviceSmartPass.stopForThreatsKey) private var stopForThreats = true
    @AppStorage("magicmobile.onlineMode") private var playOnline = false
    /// A draft room's code picked in the table browser, for the draft's online join.
    @State private var pendingDraftJoin: String?
    /// The house rules of a public table joined from the table browser, shown in its room.
    /// The table joined from the table browser: its house rules show in the room, and its terms hold until the game starts.
    @State private var joinedTable: TableListing?
    /// How the table this phone hosts is listed, kept here so it stays listed while its host plays the AI.
    @State private var hostChoice = TableHostChoice(listed: false)
    /// Report a card, over the game (CardReportPanel).
    @State private var cardReport: CardReportRequest?
    /// A table hosted from the Tables tab: its room starts listed or code only, with these house rules.
    @State private var lobbyHost: TableHostChoice?
    /// Home pages hidden by their X (a "New" card), by id, comma-separated.
    @AppStorage("magicmobile.home.dismissed") private var homeDismissed = ""
    @Environment(\.openURL) private var openURL
    /// The menus are Arena's everywhere; in a game the Hearth board keeps its own look.
    @AppStorage(BoardMode.key) private var boardMode = BoardMode.defaultValue
    @AppStorage(BoardFXLevel.key) private var boardEffects = BoardFXLevel.defaultValue
    @State private var showSetup = false
    @State private var showAppearance = false
    @State private var showUpdates = false
    @State private var showDownloads = false
    @State private var showHowToPlay = false
    @State private var howToPlayOpensTable = false
    @State private var showImport = false
    @State private var studioFocus: DeckStudioPlaySelection.FixRequest?
    @State private var confirmLeave = false
    /// When this game's engine match began, for the game's length on the profile.
    @State private var gameStartedAt: Date?
    /// Who went first, mulligans and a concession, for the game's facts. A class, so noting a snapshot draws nothing again.
    @State private var gameWatch = GameWatch()
    @StateObject private var emotes = EmoteCenter()
    /// Voice chat for this online game (VoiceRoom); nil in solo games and while the server's switch is off.
    @State private var voiceRoom: VoiceRoom?
    @State private var showDiagnostics = false
    @State private var confirmDeleteReport = false
    @State private var bannerError: String?
    /// The session error the player closed; a different error shows again.
    @State private var dismissedSessionError: String?
    @State private var didDismissStartingRoll = false
    @State private var showOfflineArtPrompt = false
    /// The first launch's welcome: a guided game, How to Play, or straight to the menu.
    @State private var showGuidedWelcome = false
    /// The game on the table is the guided first game: its coach shows notes (GuidedGame.swift).
    @State private var guidedGame = false
    @State private var guidedTip: GuidedGameTip?
    /// The game on the table is a lesson (Lessons.swift): recorded, coached, never counted.
    @State private var lessonRun: LessonRun?
    /// The table code typed or opened from a join link; a link that arrives before the
    /// catalogue is ready waits in `pendingJoinCode`.
    @State private var relayJoinCode = ""
    @State private var pendingJoinCode: String?
    @State private var attemptedStartingPromptID: String?
    @State private var startingChoiceFailedPromptID: String?
    @State private var aiStartingRoll: OnDeviceStartingRoll?
    @State private var aiRevealedRollCount = 0
    @State private var aiRollSeatNames: [String: String] = [:]
    @State private var versusIntro: VersusIntro?
    /// A resumed game skips the versus intro: it is already under way.
    @State private var skipNextVersusIntro = false
    // Quick Match, Ranked and the profile (Ranked/).
    @ObservedObject private var profileRecord = PlayerRecordStore.shared
    @StateObject private var matchmaker = RankedMatchmaker(service: nil)
    /// The freeze log's launch question and its answer (docs/FREEZE_LOG.md).
    @State private var freezePrompt: FreezeIncident?
    @State private var freezeResult: String?
    @StateObject private var challenges = FriendChallengeCoordinator(service: nil)
    /// The friend a challenge is waiting on, and its mode.
    @State private var challengeTarget: (name: String, mode: PlayMode)?
    @State private var lobby: LobbyScreen?
    /// A season pass reward just reached: its ceremony (PassCeremony).
    @State private var passCeremony: SeasonPass.Reward?
    /// Where the Collection's Back goes: the profile or the Ranked hall that opened it.
    @State private var collectionBack: LobbyScreen = .rankedHall
    /// The Play panel over the menu (Arena's blade), its way to play and its tab.
    @State private var playPanel = false
    /// The page in the menu has opened one of its own over itself (ArenaPageOverPage).
    @State private var pageOverPage = false
    /// Your decks are open over a table's room.
    @State private var roomChoosesDeck = false
    @AppStorage(ArenaPlayMode.storageKey) private var playModeRaw = ArenaPlayMode.quick.rawValue
    @State private var playTab: ArenaPlayTab = .find
    /// Commander Draft over the menus (CommanderDraftScreen), from the Play panel's Draft.
    @State private var showDraft = false
    /// The drafted deck whose booster to open when the draft page comes up.
    @State private var openingDraft: String?
    @State private var draftPrize: PackDraft.Prize?
    /// Bumped once your decks' colours are read from the card catalogue (their boxes' pips).
    @State private var deckColorsRevision = 0
    /// Development fixture: the Options page to open on (MAGICMOBILE_UI_TEST_OPEN=settings:board).
    @State private var optionsStartPage: ArenaOptionsView.Page?
    /// The look the player chose (docs/THEMES.md): every page takes its colours and parts from it.
    @AppStorage(AppLook.key) private var lookChoice = AppLook.defaultValue
    @AppStorage("magicmobile.quick.opponentBracket") private var quickBracket = 0
    @AppStorage("magicmobile.quick.opponentDeck") private var quickDeckID = ""
    @AppStorage("magicmobile.quick.aiSkill") private var quickSkill = 3
    /// Easy, Medium or Hard pick the AI's deck by Power and set its skill; "advanced" keeps the bracket, deck and skill controls.
    @AppStorage("magicmobile.quick.level") private var quickLevel = "medium"
    /// The game being played from Quick Match or Ranked, for its result.
    @State private var activeMatch: ActiveMatch?
    @AppStorage(ArenaTableDraw.pickKey) private var tablePick = ArenaTableDraw.random
    @AppStorage(ArenaTableTheme.key) private var pinnedTable = ArenaTableTheme.defaultValue
    @AppStorage(ArenaTableDraw.pinnedMatchKey) private var pinnedTableMatch = ""
    /// The table a starting game asked for, until its match exists.
    @State private var pendingTable: String?
    /// How the last ranked result moved the ladder (the result screen's rank strip).
    @State private var rankChange: RankChange?
    /// The season pass XP the last finished game earned, for its result.
    @State private var passGain: SeasonPass.Gain?
    /// Why the last ranked win left the ladder alone, once the server answers.
    @State private var rankNote: String?
    /// A division or tier change waiting for its full-screen moment.
    @State private var ceremony: RankChange?
    @State private var showBracketSheet = false
    /// Bumped when a deck's declared bracket changes, so the screens re-read it.
    @State private var bracketRevision = 0
    @State private var rankedConnectTask: Task<Void, Never>?

    /// The pages under the menu's top bar besides home (Play is the panel over them).
    private enum LobbyScreen: Equatable { case rankedHall, leaderboard, profile, collection }

    private struct ActiveMatch: Equatable {
        let mode: PlayMode
        let deckID: String
        let deckName: String
        let commander: String?
        let colors: [String]
        let deckBracket: Int
        let opponents: [MatchRecord.Opponent]
        let opponentBracket: Int?
        let aiSkill: Int?
        let aiDeckID: String?
        /// A ranked game against a person: the server's match, for both sides' reports.
        var rankedMatchID: UUID?
        /// A table for one particular person (a friend challenge): readied automatically, never shown to friends.
        var privateTable = false
        var recorded = false
        /// For the game's facts (GameFacts): Quick Match's level and the AI's mistake chance.
        var level: String?
        var aiMistakes: Int?

        var isPersonTable: Bool { rankedMatchID != nil || privateTable }
    }

    private struct VersusIntro {
        let you: VersusIntroOverlay.Seat
        let opponents: [VersusIntroOverlay.Seat]
    }

    /// Seats for the intro: the table's own players when known, else the chosen decks.
    /// Whose pictures the versus page will want: known seconds before the table opens, while the engine starts.
    private var versusCommanders: [String] {
        let seated = setup.usingMultiplayer ? (setup.multiplayer?.tableSeats ?? []).filter { !$0.isLocal }.compactMap(\.commanders.first) : []
        guard seated.isEmpty else { return Array(seated.prefix(3)) }
        return (activeMatch?.opponents ?? []).compactMap(\.commander)
    }

    private func makeVersusIntro() -> VersusIntro {
        let name = playerDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let tier = profileRecord.rank.shownPosition.tier
        let you = VersusIntroOverlay.Seat(id: "you", name: name.isEmpty ? "You" : name,
                                          commander: selectedDeck?.commander?.cardName, tier: tier)
        // A table knows everyone's commander before its first snapshot shows the command zones.
        if setup.usingMultiplayer, let seats = setup.multiplayer?.tableSeats, seats.contains(where: \.isLocal) {
            let opponents = seats.filter { !$0.isLocal }.prefix(3).map {
                VersusIntroOverlay.Seat(id: $0.id, name: $0.name, commander: $0.commanders.first)
            }
            if !opponents.isEmpty {
                let local = seats.first(where: \.isLocal)
                let tableYou = VersusIntroOverlay.Seat(id: "you", name: local?.name ?? you.name,
                                                       commander: local?.commanders.first ?? you.commander, tier: tier)
                return VersusIntro(you: tableYou, opponents: Array(opponents))
            }
        }
        if let snapshot = session.snapshot {
            let others = snapshot.players.filter { !snapshot.isViewer($0.playerId) }.prefix(3).map {
                VersusIntroOverlay.Seat(id: $0.playerId, name: $0.displayName ?? "Opponent",
                                        commander: $0.zones.command.first?.card.name)
            }
            if !others.isEmpty { return VersusIntro(you: you, opponents: Array(others)) }
        }
        if let match = activeMatch, !match.opponents.isEmpty {
            return VersusIntro(you: you, opponents: match.opponents.enumerated().map { index, foe in
                VersusIntroOverlay.Seat(id: "foe-\(index)", name: foe.name, commander: foe.commander)
            })
        }
        if playWithFriends {
            return VersusIntro(you: you, opponents: [VersusIntroOverlay.Seat(id: "friends", name: "Challengers", commander: nil)])
        }
        let opponents = aiPrecons.prefix(max(1, opponentCount)).enumerated().map { index, deck in
            VersusIntroOverlay.Seat(id: "ai-\(index)", name: deck.name, commander: deck.deckList.commander?.cardName)
        }
        return VersusIntro(you: you, opponents: opponents)
    }

    init() {
        let session = OnDeviceSession()
        let resume = Self.makeResumeCoordinator()
        _session = StateObject(wrappedValue: session)
        _resume = StateObject(wrappedValue: resume)
        _setup = StateObject(wrappedValue: OnDeviceSetupModel(session: session, resume: resume))
        var diagnosticDirectory: URL?
        #if DEBUG
        if OnDeviceAppConfiguration.entryPoint == .setupPreview,
           let value = ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_PREFERENCES"],
           let id = UUID(uuidString: value) {
            diagnosticDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("Diagnostics-UITests-\(id.uuidString)")
        }
        #endif
        _diagnostics = StateObject(wrappedValue: OnDeviceDiagnostics(directory: diagnosticDirectory))
    }

    /// Only the embedded app outside XCTest uses Application Support/Resume; tests and
    /// previews get a fresh temporary directory.
    private static func makeResumeCoordinator() -> GameResumeCoordinator {
        let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
        let directory = GameResumeStore.directory(entryPoint: OnDeviceAppConfiguration.entryPoint,
                                                  testing: NSClassFromString("XCTestCase") != nil,
                                                  applicationSupport: support)
        let resume = GameResumeCoordinator(store: GameResumeStore(directory: directory, protectsFiles: true))
        // Lower the chance that iOS ends the app in the background; everything reloads lazily.
        resume.backgroundPurges = [{ GameAudio.shared.unloadBuffers() }, { NativeDeckArtwork.purgeMemoryCaches() },
                                   { NativeArtworkMemory.shared.purge() }, { NativeDeckMetadataCatalogue.purgeShared() }]
        resume.runBackgroundTask = { name, body in ResumeBackgroundTask.run(name, body) }
        resume.backgroundTimeRemaining = { UIApplication.shared.backgroundTimeRemaining }
        return resume
    }

    /// Once the build identity is known: offer a saved game or explain why it is gone.
    private func evaluateResumeLaunch() {
        guard let identity = setup.identity,
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String else { return }
        resume.evaluateLaunch(appBuild: GameResumeIdentity.appBuild(version: version, build: build),
                              engineIdentity: GameResumeIdentity.engine(identity))
    }

    private func resumeSavedGame() {
        guard let record = resume.acceptOffer() else { return }
        // A guided game picks its coach up again and keeps the player's own deck and settings.
        guidedGame = record.setup.deckID == GuidedGameSetup.playerDeckID
            && MagicMobilePreferences.current.bool(forKey: GuidedGameLaunch.activeKey)
        guidedTip = nil
        if !guidedGame { applyResumeSetup(record.setup) }
        activeMatch = resumedMatch(record.setup, deckName: record.playerDeckName)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        showSetup = false
        skipNextVersusIntro = true
        Task {
            if !(await setup.resumeAI(record)) { skipNextVersusIntro = false }
        }
    }

    /// The saved game's own choices, so Rematch replays the same table.
    private func applyResumeSetup(_ saved: GameResumeSetup) {
        let precons = Set(AIDeckPool.all.map(\.id))
        let decks = allDeckIDs
        if decks.contains(saved.deckID) { selectedDeckID = saved.deckID }
        let aiIDs = saved.aiDeckIDs.filter(precons.contains)
        if saved.mode == nil, (1...3).contains(aiIDs.count), aiIDs.count == saved.aiDeckIDs.count {
            aiPreconID = aiIDs[0]
            if aiIDs.count > 1 { aiPrecon2ID = aiIDs[1] }
            if aiIDs.count > 2 { aiPrecon3ID = aiIDs[2] }
            opponentCount = aiIDs.count
        }
        aiSkill = min(10, max(1, saved.aiSkill))
        // A ranked game always rolls, so its saved "roll" is not the player's own choice.
        if saved.mode != PlayMode.ranked.rawValue, ["choose", "roll"].contains(saved.startingPlayerMode) {
            aiStartingPlayerMode = saved.startingPlayerMode
        }
        playWithFriends = false; playOnline = false
    }

    private var activeGame: Bool { session.matchID != nil }
    private var aiPrecon: AIDeck? { AIDeckPool.deck(id: aiPreconID) }
    private var aiPrecons: [AIDeck] {
        [aiPreconID, aiPrecon2ID, aiPrecon3ID].prefix(min(3, max(1, opponentCount)))
            .compactMap { id in AIDeckPool.deck(id: id) }
    }
    private func aiDeckSelection(_ index: Int) -> Binding<String> {
        Binding(get: { [aiPreconID, aiPrecon2ID, aiPrecon3ID][index] }, set: { id in
            switch index {
            case 0: aiPreconID = id
            case 1: aiPrecon2ID = id
            default: aiPrecon3ID = id
            }
        })
    }
    /// What every game start and match room sends (AI, Game Center host and joiner, Online):
    /// sideboard, maybeboard and considering cards stay in the saved deck and out of play.
    private var selectedDeck: DeckList? { selectedSourceDeck.map(DeckStudioPlaySelection.playingDeck) }
    private var selectedSourceDeck: DeckList? {
        if let precon = PreconCatalog.all.first(where: { "precon:\($0.id)" == selectedDeckID }) {
            return precon.deckList
        }
        if let included = AIDeckPool.playerDeck(id: selectedDeckID) { return included.deckList }
        if let official = OfficialPrecons.deck(selection: selectedDeckID) { return official.deckList }
        return library.decks.first(where: { "local:\($0.id)" == selectedDeckID })?.deckList
    }

    /// Every deck a player can pick: precons, the included bracket decks and saved decks.
    private var allDeckIDs: Set<String> {
        Set(PreconCatalog.all.map { "precon:\($0.id)" } + AIDeckPool.bracketDecks.map(\.playerDeckID)
            + OfficialPrecons.all.map(OfficialPrecons.selectionID) + library.decks.map { "local:\($0.id)" })
    }

    /// The deck pickers' sections: precons, then the included decks by bracket, then saved decks.
    private var deckPickerSections: [TavernPicker<String>.Section] {
        [.init(title: String(localized: "Included precons"), options: PreconCatalog.all.map { ($0.name, "precon:\($0.id)") })]
        + CommanderBracket.allCases.compactMap { bracket in
            let decks = AIDeckPool.bracketDecks.filter { $0.bracket == bracket }
            return decks.isEmpty ? nil : .init(title: String(localized: "Included · \(bracket.title)"),
                                               options: decks.map { ("\($0.name) · \($0.commander)", $0.playerDeckID) })
        }
        + OfficialPrecons.years.map { year in
            .init(title: String(localized: "Official precons · \(year)"),
                  options: OfficialPrecons.decks(of: year).map { ("\($0.name) · \($0.commander)", OfficialPrecons.selectionID($0)) })
        }
        + [.init(title: String(localized: "Saved on this device"), options: library.decks.map { ($0.name, "local:\($0.id)") })]
    }

    /// The AI deck pickers of the custom table: every AI deck, by bracket.
    private var aiDeckPickerSections: [TavernPicker<String>.Section] {
        CommanderBracket.allCases.compactMap { bracket in
            let decks = AIDeckPool.all.filter { $0.bracket == bracket }
            return decks.isEmpty ? nil : .init(title: bracket.title, options: decks.map { ($0.name, $0.id) })
        }
    }

    /// The selected deck's bracket: fixed for included decks, else the list check with the player's own call.
    private var selectedBracketReport: BracketReport? {
        _ = bracketRevision
        return selectedDeck.map { BracketRules.bundled.evaluate($0) }
    }
    private var selectedDeckBracket: CommanderBracket? {
        _ = bracketRevision
        if let included = AIDeckPool.playerDeck(id: selectedDeckID) { return included.bracket }
        if let official = OfficialPrecons.deck(selection: selectedDeckID) { return official.bracket }
        if selectedDeckID.hasPrefix("precon:") { return .battlecruiser }
        guard let report = selectedBracketReport else { return nil }
        return DeckBracketPreference.effective(minimum: report.minimum,
                                               declared: DeckBracketPreference.declared(selectedDeckID, in: MagicMobilePreferences.current))
    }
    /// The chosen deck as a table's terms see it.
    private var tableDeck: TableDeck {
        TableDeck(bracket: selectedDeckBracket?.rawValue,
                  isPrecon: selectedDeckID.hasPrefix("precon:") || OfficialPrecons.deck(selection: selectedDeckID) != nil)
    }
    private var selectedDeckColors: [String] {
        if let included = AIDeckPool.playerDeck(id: selectedDeckID) { return included.colors.map(String.init) }
        if let official = OfficialPrecons.deck(selection: selectedDeckID) { return official.colors.map(String.init) }
        if let precon = PreconCatalog.all.first(where: { "precon:\($0.id)" == selectedDeckID }) { return precon.colors.map(String.init) }
        return DeckStudioDeckColors.colors(for: selectedDeck?.commander.map { [$0.cardName] } ?? []) ?? (selectedDeck?.commander == nil ? [] : DeckStudioDeckColors.unknown)
    }
    /// In the match room, deck and name stay editable until the player is ready.
    private var editableInRoom: Bool { setup.multiplayer?.room.map { !$0.localReady } ?? false }

    private var validName: Bool { (try? OnDeviceSetupModel.playerName(playerDisplayName)) != nil }
    private var gameCenterAICount: Int { min(max(0, gameCenterAIStoredCount), max(0, 4 - playerCount)) }
    private var gameCenterAICountBinding: Binding<Int> {
        Binding(get: { gameCenterAICount }, set: { gameCenterAIStoredCount = min(max(0, $0), max(0, 4 - playerCount)) })
    }
    private var gameCenterAIDecks: [DeckList] {
        [aiPreconID, aiPrecon2ID, aiPrecon3ID].prefix(gameCenterAICount)
            .compactMap { id in AIDeckPool.deck(id: id)?.deckList }
    }
    private var mayStart: Bool {
        validName && selectedDeck != nil && (playWithFriends || aiPrecons.count == opponentCount)
            && (!playWithFriends || gameCenterAIDecks.count == gameCenterAICount)
            && setup.identity != nil && !setup.isBusy && !setup.needsLeave
    }
    private var playerMode: Binding<String> {
        Binding(get: { playWithFriends ? (playOnline ? "online" : "gamecenter") : "ai" }, set: { mode in
            playWithFriends = mode != "ai"
            playOnline = mode == "online"
        })
    }

    private var turnControl: NativeTurnControl {
        NativeTurnControl(
            canEndTurn: session.canEndTurn, canSkipResponses: session.canEndTurnSkippingResponses,
            canSkipToMyTurn: session.canSkipToMyTurn, isAutoPassing: session.isAutoPassing,
            status: session.autoPassStatus, endTurn: { session.endTurn() },
            skipResponses: { session.endTurnSkippingResponses() }, skipToMyTurn: { session.skipToMyTurn() },
            stop: { session.stopAutoPass() },
            isFullControl: session.isFullControl, toggleFullControl: { session.toggleFullControl() },
            // Only while a decision is yours: the engine can't step back in the middle of its own work.
            undoSteps: session.snapshot?.isCompleted != true && session.hasDecision && !setup.isBusy ? setup.undo.choices() : [],
            undo: { id in Task { await setup.takeBack(id) } }
        )
    }

    private var presentedContent: some View {
        LookSkin.use(AppLook.resolved(lookChoice), playing: activeGame, decided: session.snapshot?.isCompleted == true)
        // Split in three so the compiler can type-check the long modifier chain in reasonable time.
        let menu = ZStack {
            if activeGame {
                game
                    .environment(\.arenaBoard, BoardMode.resolved(boardMode) == .arena)
            } else {
                BrandTheme.canvas.ignoresSafeArea()
                // A new look draws every page again.
                arenaMenu.id(LookSkin.look).environment(\.lookTint, LookTint(colors: Set(selectedDeckColors)))
            }
        }
        // The roll's own answer to "Select a starting player" stays quiet while it is on its way.
        .startingRollCovered(startingRollVisible || startingChoicePending)
        .lookProgress()
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.26), value: showSetup)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.26), value: lobby)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.88), value: playPanel)
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.24), value: activeGame)
        // Menu ambience pauses while anything covers the menu.
        // The profile is a long page of cards scrolling over the room, dimmed: the room holds still under it.
        .environment(\.brandAmbientMotion, !menuSheetOpen && lobby != .profile)
        let social = learningSheets(menu)
        .arenaPanel(isPresented: $showAppearance, maxWidth: 560, fitsContent: true) {
            ArenaOptionsView(portraitModeEnabled: $portraitModeEnabled, upstreamCommit: setup.identity?.upstreamCommit,
                             startPage: optionsStartPage, more: [
                                (String(localized: "What's new"), "menu.updates", { fromOptions { showUpdates = true } }),
                                (String(localized: "Downloads"), "menu.downloads", { fromOptions { showDownloads = true } }),
                                (HowToPlayText.title, "menu.howToPlay", { fromOptions { showHowToPlay = true } }),
                             ], sendFeedback: { kind, message, contact in
                                 await account.sendFeedback(kind: kind, message: message, contact: contact)
                             })
            .id("\(LookSkin.look.rawValue).\(optionsStartPage?.rawValue ?? "root")")
        }
        .arenaPanel(isPresented: $showUpdates, placement: .trailing) {
            NativeUpdateNewsView(upstreamCommit: setup.identity?.upstreamCommit, onFeedback: {
                optionsStartPage = .feedback
                showUpdates = false
                showAppearance = true
            })
        }
        .arenaPanel(isPresented: $showFriends, placement: .leading) {
            FriendsView(account: account, join: { code in
                // After the sheet closes, so the table setup can open.
                Task { try? await Task.sleep(for: .milliseconds(450)); openJoinLink(code) }
            }, myRankStep: profileRecord.rank.position.step, challenge: { friend, mode in challengeFriend(friend.username, mode: mode) })
        }
        // An Arena prompt, not the system alert (the menus have no iPhone dialogs).
        .arenaPanel(isPresented: $showOfflineArtPrompt, maxWidth: 460, fitsContent: true,
                    onDismiss: { OfflineArtLaunch.markSeen(in: MagicMobilePreferences.current) }) {
            ArenaPromptPanel(title: String(localized: "Play offline with card art?"),
                             message: String(localized: "Card art loads from Scryfall while you're online. Save your decks' images now so they show without a connection too."),
                             primary: String(localized: "Choose downloads"), secondary: String(localized: "Not now"),
                             identifier: "offlineArt") {
                showOfflineArtPrompt = false
                Task { try? await Task.sleep(for: .milliseconds(350)); showDownloads = true }
            }
        }
        .arenaPanel(isPresented: $showDownloads, fitsContent: true) {
            NativeDownloadsView(decks: downloadDecks, selectedDeckID: selectedDeckID,
                                engineReady: setup.identity != nil)
        }
        // A search or a challenge waits in the Play panel (Arena's blade: Play turns into Cancel under a timer).
        .onChange(of: matchmaker.isSearching) { _, searching in if searching { playPanel = true } }
        .onChange(of: activeGame) { _, live in if live { playPanel = false } }
        .onChange(of: challenges.isWaiting) { _, waiting in
            if waiting { playTab = .find; playModeRaw = ArenaPlayMode.friends.rawValue; playPanel = true }
        }
        .overlay(alignment: .top) {
            if menuIsFree, lobby == nil, !challenges.isWaiting, activeMatch == nil,
               let invite = challenges.incoming.first {
                ChallengeInviteBanner(challenge: invite, accept: { acceptChallenge(invite) },
                                      decline: { Task { await challenges.decline(invite) } })
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: challenges.incoming.first?.id)
        .animation(.easeOut(duration: 0.25), value: challenges.isWaiting)
        .overlay {
            if let ceremony {
                RankCeremonyOverlay(change: ceremony) { self.ceremony = nil }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: matchmaker.isSearching)
        .animation(.easeOut(duration: 0.3), value: ceremony)
        .arenaPanel(isPresented: $showBracketSheet, maxWidth: 560, fitsContent: true) { bracketSheet }
        return social
        .overlay(alignment: .bottom) { if !startingRollVisible { recoveryBanner } }
        // The roll belongs to the table: it wears the chosen board's look.
        .overlay { startingRollOverlay.environment(\.arenaBoard, BoardMode.resolved(boardMode) == .arena) }
        // The versus intro plays first, over the opaque starting roll that follows it.
        .overlay {
            if activeGame, let versusIntro {
                VersusIntroOverlay(you: versusIntro.you, opponents: versusIntro.opponents) { self.versusIntro = nil }
                    .transition(.opacity)
            }
        }
        .overlay {
            if !activeGame, let offer = resume.offer {
                GameResumePrompt(offer: offer, resume: resumeSavedGame, abandon: {
                    GameAudio.shared.play(.uiBack)
                    resume.abandon()
                })
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let notice = resume.notice {
                GameResumeNoticeBanner(message: notice) { resume.notice = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.24), value: resume.notice)
        .task(id: resume.notice) {
            guard resume.notice != nil else { return }
            do { try await Task.sleep(for: .seconds(GameResumeText.noticeSeconds)) } catch { return }
            resume.notice = nil
        }
        // A player left the table and the others play on (TableLeaveRules); on the menu, the server's notice (AppConfig).
        .overlay(alignment: .top) {
            if activeGame, setup.keepsTable, let room = setup.multiplayer?.room {
                TableReadyBanner(names: room.players.filter { !$0.isLocal }.map(\.name), go: goToTable)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if activeGame, let notice = setup.multiplayer?.tableNotice {
                GameResumeNoticeBanner(message: notice, symbol: setup.keepsTable ? "person.2.fill" : "figure.walk.departure") { setup.multiplayer?.tableNotice = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if !activeGame && !showSetup && lobby == nil && resume.notice == nil {
                AppNoticeBanner()
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.24), value: setup.multiplayer?.tableNotice)
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.24), value: setup.keepsTable && setup.multiplayer?.room != nil)
        .arenaPanel(isPresented: Binding(get: { cardReport != nil }, set: { if !$0 { cardReport = nil } }), maxWidth: 480, fitsContent: true) {
            if let cardReport {
                CardReportPanel(card: cardReport.card, names: cardReport.names, table: cardReport.table,
                                send: { [account] message in await account.sendFeedback(kind: "bug", message: message, contact: "") },
                                close: { self.cardReport = nil })
                    .id(cardReport.id)
            }
        }
        .task(id: setup.multiplayer?.tableNotice) {
            guard setup.multiplayer?.tableNotice != nil else { return }
            do { try await Task.sleep(for: .seconds(GameResumeText.noticeSeconds)) } catch { return }
            setup.multiplayer?.tableNotice = nil
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: LookFilm.menu)) { film($0.object as? String ?? "") }
        #endif
        .modifier(AwardCeremonyHost(account: account, busy: activeGame || showSetup || lobby != nil || ceremony != nil || passCeremony != nil))
        .overlay {
            if let reward = passCeremony, !activeGame {
                PassCeremony(reward: reward, season: seasonPass.season, commander: selectedDeck?.commander?.cardName,
                             close: { passCeremony = nil }, openCollection: { showSetup = false; playPanel = false; lobby = .collection })
                    .transition(.opacity)
            }
        }
        .onChange(of: activeGame, initial: true) { _, _ in checkSeasonPass() }
        .onChange(of: profileRecord.matches.count) { _, _ in checkSeasonPass() }
        .environment(\.nativeTurnControl, turnControl)
        .arenaPanel(isPresented: $showDiagnostics, fitsContent: true) { diagnosticSheet }
        .background {
            if let multiplayer = setup.multiplayer {
                OnDeviceGameCenterPresentation(multiplayer: multiplayer)
            }
        }
        .tavernConfirmation(active: false, title: "Leave this game?",
                            message: setup.multiplayer?.endpoint?.isHost == true
                                ? "You are hosting. Leaving ends this match for everyone; it cannot be resumed."
                                : setup.multiplayer?.endpoint != nil
                                ? "You leave the table and the others play on without you. You can't come back to this game."
                                : "This closes the current match. It cannot be resumed after leaving.",
                            isPresented: $confirmLeave,
                            actions: [TavernDialogAction(title: "Leave game", destructive: true) { closeGame() }])
        // Every menu, sheet and overlay wears the Arena look (the game sets its own board's).
        .environment(\.arenaBoard, true)
        // A friend's profile can join their open table: every page over the menu closes first, then the table setup opens.
        .environment(\.joinFriendTable, { code in
            showFriends = false; lobby = nil; chatProfile = nil
            Task { try? await Task.sleep(for: .milliseconds(450)); openJoinLink(code) }
        })
    }

    /// Decks is the Arena menus' Decks tab (Caleb, 2026-10-22; it was a spell book that opened on the table).
    private func openDecks() {
        guard !showImport else { return }
        playPanel = false
        showImport = true
    }

    private func closeDecks() {
        showImport = false
    }

    /// A join link: open the online table setup with its code and join right away with the
    /// chosen deck. During a game the code waits in the field instead.
    private func openJoinLink(_ code: String) {
        relayJoinCode = code
        guard !activeGame, !setup.needsLeave, setup.multiplayer?.tableCode == nil else {
            bannerError = String(localized: "Finish or leave this game, then join table \(code).")
            return
        }
        playerMode.wrappedValue = "online"
        playPanel = false; showImport = false; showDraft = false; lobby = nil
        showSetup = true
        guard setup.identity != nil else { pendingJoinCode = code; return }
        if mayStart, !setup.isBusy, let deck = selectedDeck {
            setup.joinRelay(code: code, name: playerDisplayName, deck: deck)
        }
    }

    /// Closes Options, then opens another of the menu's panels once it has gone.
    private func fromOptions(_ open: @escaping () -> Void) {
        showAppearance = false
        Task { try? await Task.sleep(for: .milliseconds(350)); open() }
    }

    /// A sheet or cover is open over the menu (its ambience pauses).
    private var menuSheetOpen: Bool {
        showImport || showAppearance || showUpdates || showDownloads || showDiagnostics || showHowToPlay || showGuidedWelcome || showFriends
    }

    /// How to Play and the first launch's welcome, which can start the guided first game.
    private func learningSheets<Content: View>(_ content: Content) -> some View {
        content
            .arenaPanel(isPresented: $showHowToPlay, fitsContent: true, onDismiss: closeHowToPlay) { howToPlaySheet }
            .arenaPanel(isPresented: $showGuidedWelcome, maxWidth: 560, dismissable: false, fitsContent: true) {
                GuidedGameWelcomeView(playGuided: { playGuidedFromWelcome() },
                                      readHowToPlay: { readHowToPlayFromWelcome() },
                                      skip: { answerGuidedWelcome() })
            }
    }

    /// The first visit opens straight into the table's tutorial; the menu offers both.
    private var howToPlaySheet: HowToPlayView {
        if howToPlayOpensTable {
            return HowToPlayView(tutorialID: HowToPlayText.tutorials[0].id, playGuided: nil)
        }
        return HowToPlayView(tutorialID: nil, playGuided: { startGuidedGame() }, playLesson: { startLesson($0) })
    }

    private func closeHowToPlay() {
        HowToPlayLaunch.markSeen(in: MagicMobilePreferences.current)
        howToPlayOpensTable = false
    }

    /// The main menu is showing with nothing over it (no game, setup, saved-game offer or sheet).
    private var menuIsFree: Bool {
        !activeGame && !showSetup && !setup.needsLeave && resume.offer == nil && !startingRollVisible
            && !menuSheetOpen
    }

    /// First visit to the menu after this update: the walkthrough opens once by itself.
    private func showHowToPlayIfFirstLaunch() async {
        do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
        guard menuIsFree else { return }
        if GuidedGameLaunch.shouldShowWelcome(defaults: MagicMobilePreferences.current) {
            showGuidedWelcome = true
        } else if HowToPlayLaunch.shouldShowAutomatically(defaults: MagicMobilePreferences.current) {
            howToPlayOpensTable = true
            showHowToPlay = true
        } else if OfflineArtLaunch.shouldShowAutomatically(defaults: MagicMobilePreferences.current) {
            showOfflineArtPrompt = true
        }
    }

    private func preparePresentation() async {
        MagicMobileOrientationController.shared.setPortraitModeEnabled(portraitModeEnabled)
        restoreSetupPreferences()
        setup.prepare()
        evaluateResumeLaunch()
        setup.setSceneActive(scenePhase == .active)
        #if DEBUG
        if OnDeviceAppConfiguration.entryPoint == .setupPreview,
           ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_ENGINE_ERROR"] == "1" {
            try? diagnostics.save(engineReport: "UI TEST FIXTURE: Sample engine incident", status: "Presentation test")
            setup.errorMessage = "UI test fixture: engine incident."
        }
        // UI tests and screenshots: MAGICMOBILE_UI_TEST_LESSON=<id> opens that lesson; it needs no engine.
        if OnDeviceAppConfiguration.entryPoint == .setupPreview,
           let lesson = ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_LESSON"] {
            startLesson(lesson)
        }
        // UI tests: MAGICMOBILE_UI_TEST_CEREMONY=tierUp|tierDown|divisionUp|divisionDown plays a rank moment.
        if OnDeviceAppConfiguration.entryPoint == .setupPreview,
           let kind = ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_CEREMONY"] {
            let samples: [String: (RankPosition, RankPosition, RankOutcome)] = [
                "tierUp": (RankPosition(tier: .silver, division: 1, pips: 3), RankPosition(tier: .gold, division: 4, pips: 0), .win),
                "tierDown": (RankPosition(tier: .gold, division: 4, pips: 0), RankPosition(tier: .silver, division: 1, pips: 3), .loss),
                "divisionUp": (RankPosition(tier: .diamond, division: 3, pips: 3), RankPosition(tier: .diamond, division: 2, pips: 0), .win),
                "placed": (RankPosition(tier: .silver, division: 2, pips: 0), RankPosition(tier: .gold, division: 2, pips: 0), .win),
                "divisionDown": (RankPosition(tier: .platinum, division: 2, pips: 0), RankPosition(tier: .platinum, division: 3, pips: 3), .loss)]
            if let (before, after, outcome) = samples[kind] {
                ceremony = RankChange(outcome: outcome, before: before, after: after, bonuses: [], placementLeft: kind == "placed" ? 0 : nil)
            }
        }
        #endif
    }

    /// The presented content with deck sync, preferences and the app's comings and goings (split from lifecycleContent
    /// to keep each modifier chain inside the type checker's budget).
    private var syncedContent: some View {
        presentedContent
        // Left untouched for a while, the menus and everything over them (panels, the pass ceremony) hold still and stop
        // redrawing (heat on an idle menu, Caleb 2026-12-04). A game keeps its own rest (ScreenActivity.board).
        .environment(\.ambientResting, !activeGame && menuActivity.isIdle)
        .holdInspectionScope().task { await preparePresentation() }
        .onChange(of: library.decks.map(\.id)) { _, _ in
            if !activeGame { restoreSetupPreferences() }
        }
        .task(id: library.decks.map(\.id)) { await rememberDeckColors() }
        // Deck sync: when the account is ready or its name changes, on coming back to the app and every 5 minutes while open.
        .task(id: "\(account.phase == .ready)|\(account.username ?? "")|\(scenePhase == .active)") {
            guard account.phase == .ready, scenePhase == .active else { return }
            while !Task.isCancelled {
                await syncDecks()
                try? await Task.sleep(for: .seconds(300))
            }
        }
        // A change here goes up a few seconds after the last one, when something waits to go up.
        .task(id: library.decks) {
            // The first run (on appearance) also makes the sync, which then notes the player's deletes.
            let sync = deckSyncer()
            guard account.phase == .ready, sync.hasPendingChanges else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { await syncDecks() }
        }
        // Cards drawn by name (the board, the opening hand, profile art) show the art chosen in the playing deck first.
        .onChange(of: selectedDeckID, initial: true) { _, id in CardArtChoices.shared.select(deckID: id) }
        .onChange(of: portraitModeEnabled) { _, enabled in
            MagicMobileOrientationController.shared.setPortraitModeEnabled(enabled)
        }
        .onChange(of: scenePhase) { previous, phase in
            setup.setSceneActive(phase == .active)
            // Leaving: the app switcher (from which the app may be closed) or on to the background.
            if previous == .active, phase == .inactive { resume.willLeave() }
            if phase == .background { resume.enteredBackground() }
            if phase == .active { resume.enteredForeground(); GameAudio.shared.resume() }
            account.setForeground(phase == .active)
            MainThreadWatchdog.shared.setPaused(phase != .active)
        }
        .onAppear { if scenePhase == .active { account.setForeground(true) } }
        // Each engine match's start, for the game's length on the profile.
        .onChange(of: session.matchID) { _, id in
            gameStartedAt = id == nil ? nil : Date()
            pinTable(to: id)
        }
    }

    // lifecycleContent in three parts: as one chain it was too much for the type checker of Xcode 26 on GitHub's Macs.
    private var reportedContent: some View {
        syncedContent
        // Freeze log (docs/FREEZE_LOG.md): what the game is, the ranked search's steps, and last session's freeze.
        .onChange(of: activeMatch, initial: true) { _, match in
            session.freezeMode = match.map { "\($0.mode.rawValue)\($0.opponents.contains { $0.isAI } ? " vs AI" : " vs people")" }
                ?? (setup.usingMultiplayer ? "table" : "custom")
        }
        .onChange(of: matchmaker.phase) { _, phase in
            switch phase {
            case .idle: FreezeLog.shared.note("Ranked search: idle")
            case .searching: FreezeLog.shared.note("Ranked search: looking for a player")
            case .matched: FreezeLog.shared.note("Ranked search: matched with a player")
            }
        }
        .task(id: account.phase == .ready) {
            // The server's settings for this build (AppConfig): the menu's notice, name fixes, feature switches.
            await account.refreshAppConfig()
            guard account.phase == .ready, !activeGame, freezePrompt == nil,
                  ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_PREFERENCES"] == nil else { return }
            let now = Date().timeIntervalSince1970
            let asked = UserDefaults.standard.object(forKey: FreezeLog.askedAtKey) as? Double
            guard FreezeRules.mayAsk(secondsSinceAsked: asked.map { now - $0 }), let incident = FreezeLog.shared.unsent else { return }
            UserDefaults.standard.set(now, forKey: FreezeLog.askedAtKey)
            freezePrompt = incident
        }
        .tavernConfirmation(active: true, title: "The last game froze",
                            message: "Send the report? It holds the game's state and your recent actions, not your account or decks.",
                            isPresented: Binding(get: { freezePrompt != nil && !activeGame }, set: { if !$0 { freezePrompt = nil } }),
                            actions: [TavernDialogAction(title: "Send") {
                                guard let incident = freezePrompt else { return }
                                freezePrompt = nil
                                Task { await sendFreezeReport(incident) }
                            }],
                            cancelTitle: "Not now",
                            onCancel: { if let incident = freezePrompt { FreezeLog.shared.dismiss(incident.id) }; freezePrompt = nil })
        .tavernConfirmation(active: true, title: freezeResult ?? "", message: nil,
                            isPresented: Binding(get: { freezeResult != nil }, set: { if !$0 { freezeResult = nil } }),
                            actions: [], cancelTitle: "OK", onCancel: { freezeResult = nil })
        #if DEBUG
        // Development fixtures (SocialFixtures): open the profile or the friends sheet at launch.
        .task {
            switch SocialFixtures.openScreen?.split(separator: ":").first.map(String.init) {
            case "profile": lobby = .profile
            case "rankedHall": lobby = .rankedHall
            case "leaderboard": lobby = .leaderboard
            case "collection": lobby = .collection
            case "play": openPlayPanel(.quick)
            case "play-cycle":
                // The deck boxes opening and shutting, for a screen recording.
                openPlayPanel()
                let first = selectedDeckID
                for next in ["precon:\(PreconCatalog.all[1].id)", "precon:\(PreconCatalog.all[3].id)", first] {
                    try? await Task.sleep(for: .seconds(2.5))
                    selectedDeckID = next
                }
            case "play-ranked", "queue": openPlayPanel(.ranked)
            case "play-custom": openPlayPanel(.custom)
            case "play-friends": openPlayPanel(.friends)
            case "play-host": playTab = .host; playPanel = true
            case "play-tables": playTab = .tables; playPanel = true
            case "decks", "deck": openDecks()
            case "draft": openDraft()
            case "custom": openPlayPanel(.custom)
            case "bracket": showBracketSheet = true
            case "guided": showGuidedWelcome = true
            case "report": cardReport = CardReportRequest(card: "Sol Ring", names: ["Arcane Signet", "Emmara, Soul of the Accord", "Sol Ring"], table: "")
            case "room": playWithFriends = true; playOnline = true; showSetup = true
            case "settings":
                optionsStartPage = SocialFixtures.openScreen?.split(separator: ":").dropFirst().first.flatMap { ArenaOptionsView.Page(rawValue: String($0)) }
                showAppearance = true
            case "learn-table": howToPlayOpensTable = true; showHowToPlay = true
            case "updates": showUpdates = true
            case "downloads": showDownloads = true
            case "learn": showHowToPlay = true
            case "friends", "public", "search", "messages", "conversation": showFriends = true
            default: break
            }
        }
        #endif
    }

    private var hostedContent: some View {
        reportedContent
        .task(id: versusCommanders) { await NativeDeckArtwork.shared.saveAhead(versusCommanders) }
        // Ember's versus page stands cut-out figures: they are made while the engine starts.
        .background { if LookSkin.look == .ember, !activeGame, setup.isBusy || setup.usingMultiplayer, !versusCommanders.isEmpty { EmberVersusAhead(you: activeMatch?.commander ?? selectedDeck?.commander?.cardName, them: versusCommanders) } }
        // The profile name is the name at every table.
        .onChange(of: account.username) { _, name in if let name { playerDisplayName = name } }
        // Friends see the table this phone hosts while it has open seats.
        .onChange(of: setup.multiplayer?.openHostedTable.map { "\($0.code):\($0.openSeats)" }) { _, _ in
            // A ranked or challenge table is for that one player only, never shown to friends.
            account.hosting = activeMatch?.isPersonTable != true ? setup.multiplayer?.openHostedTable : nil
        }
        // A table this phone opens starts the way it was hosted, and stays listed while its host plays the AI.
        .onChange(of: setup.multiplayer?.tableCode) { _, code in
            guard code != nil, setup.multiplayer?.isHostingRelay == true else { return }
            hostChoice = lobbyHost ?? TableHostChoice(listed: false)
        }
        .onChange(of: hostListing) { _, next in account.setListing(next) }
        .onChange(of: setup.multiplayer?.seatsTaken) { was, now in
            guard setup.keepsTable, let was, let now, now > was, let table = setup.multiplayer, table.room == nil,
                  let name = table.waitingSeats.last?.name else { return }
            GameAudio.shared.play(.uiConfirm)
            table.tableNotice = String(localized: "\(name) sat down. \(now) of \(table.seatsWanted) seats taken.")
        }
        .onChange(of: setup.multiplayer?.isFailed) { _, failed in
            if failed == true, setup.keepsTable { setup.multiplayer?.tableNotice = String(localized: "Your table closed.") }
        }
        .onChange(of: setup.identity) { _, _ in
            evaluateResumeLaunch()
            if let code = pendingJoinCode { pendingJoinCode = nil; openJoinLink(code) }
        }
        .onOpenURL { url in if let code = TableJoinLink.code(from: url) { openJoinLink(code) } }
    }

    private var lifecycleContent: some View {
        hostedContent
        .onChange(of: session.snapshot?.turn) { _, turn in GamePerformanceLog.shared.noteTurn(turn) }
        .onChange(of: session.snapshot?.id) { _, match in noteBoard(match: match) }
        // Memory warnings free the caches that reload by themselves (not the sounds or music, which would cut out).
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            GamePerformanceLog.shared.noteMemoryWarning()
            NativeDeckArtwork.purgeMemoryCaches()
            NativeArtworkMemory.shared.purge()
            NativeDeckMetadataCatalogue.purgeShared()
        }
        .task(id: menuIsFree) { if menuIsFree { await showHowToPlayIfFirstLaunch() } }
        // Friends' challenges arrive while the menu or lobby is open (never during a game).
        .task(id: watchesChallenges) {
            guard watchesChallenges else { return }
            challenges.service = account.challenges
            await challenges.watch(friendOnline: { [account] in account.onlineFriendCount > 0 })
        }
        .onAppear { GameAudio.shared.setScene(activeGame ? .game : .menu) }
        .onChange(of: activeGame) { _, playing in
            GameAudio.shared.setScene(playing ? .game : .menu)
            session.comboLoopsAllowed = playing && !setup.usingMultiplayer
            updateDevicePace()
            if playing {
                GamePerformanceLog.shared.begin(mode: lessonRun != nil ? "lesson" : activeMatch?.mode.rawValue ?? (setup.usingMultiplayer ? "online" : "custom"),
                                                aiSkill: activeMatch?.aiSkill)
            } else {
                GamePerformanceLog.shared.end()
                Task { [account] in await GamePerformanceLog.shared.flush { await account.recordHeat($0) } }
            }
            if playing { matchmaker.finish(); rankedConnectTask?.cancel() }
            guard playing else { versusIntro = nil; return }
            if skipNextVersusIntro { skipNextVersusIntro = false; return }
            if reduceMotion {
                GameAudio.shared.play(.versus, after: 0.2)
            } else {
                versusIntro = makeVersusIntro()
                GameAudio.shared.play(.versus, after: 0.05)
            }
        }
        .onChange(of: session.errorMessage) { _, message in
            if message != nil { Task { await setup.captureDiagnostics(in: diagnostics) } }
        }
        .onChange(of: setup.errorMessage) { _, message in
            if message != nil { Task { await setup.captureDiagnostics(in: diagnostics) } }
        }
        .task(id: setup.errorMessage ?? session.errorMessage) {
            bannerError = setup.errorMessage ?? session.errorMessage
            guard bannerError != nil else { return }
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            bannerError = nil
        }
    }

    var body: some View {
        lifecycleContent
        // Changing the look draws Settings again too, so it opens where you were.
        .onChange(of: lookChoice) { _, _ in if showAppearance { optionsStartPage = .look } }
        .onChange(of: setup.multiplayer?.isConnected) { _, _ in setup.updateSessionForeground() }
        .onChange(of: setup.multiplayer?.isSuspended) { _, _ in setup.updateSessionForeground() }
        .onChange(of: setup.multiplayer?.endpoint?.matchID) { _, matchID in
            if matchID != nil { Task { await setup.attachMultiplayer(deckID: selectedDeckID, deck: selectedDeck) } }
            syncVoiceRoom()
        }
        .onChange(of: session.snapshot?.bridgeRevision) { _, _ in
            refreshInspections()
            prepareAIRollIfNeeded()
            if let snapshot = session.snapshot { gameWatch.note(snapshot) }
        }
        .onChange(of: session.snapshot?.promptEnvelopeV2?.id) { _, _ in
            if let snapshot = session.snapshot { gameWatch.note(snapshot) }
            prepareAIRollIfNeeded()
            submitStartingChoiceIfNeeded()
        }
        .onChange(of: session.isWorking) { _, working in
            if !working { submitStartingChoiceIfNeeded() }
        }
        .onChange(of: session.snapshot?.isCompleted) { _, _ in recordFinishedGameIfNeeded() }
        .onChange(of: session.isOverForSeat) { _, _ in recordFinishedGameIfNeeded() }
        // A ranked or challenge table readies both players by itself once the room forms.
        .onChange(of: setup.multiplayer?.room != nil) { _, hasRoom in
            if hasRoom, setup.keepsTable {
                GameAudio.shared.play(.versus)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            guard hasRoom, activeMatch?.isPersonTable == true, setup.multiplayer?.room?.localReady == false,
                  let deck = selectedDeck else { return }
            setup.readyForMatch(name: playerDisplayName, deck: deck)
        }
        .onAppear {
            profileRecord.publish = { [account] rank, stats, title, commander in
                Task { await account.publishRank(rank, stats: stats, title: title, commander: commander) }
            }
            // Finished games go to the profile server too: now, and again whenever the app is open and online.
            let upload: () async -> Void = { [account, profileRecord] in
                await GameUploader.shared.flush(matches: profileRecord.matches) { await account.recordGame($0) }
                // A ranked game's facts wait for its result, which the server checks them against.
                let waiting = Set(profileRecord.pendingRankedResults.map(\.ticket))
                await GameUploader.facts.flush(matches: profileRecord.matches.filter { $0.facts != nil && !($0.rankedTicket.map(waiting.contains) ?? false) }) {
                    await account.recordFacts($0)
                }
            }
            // A ranked game goes up after its result counts on the server, which records its rank points then.
            profileRecord.didRecord = { match in if match.mode != .ranked { Task { await upload() } } }
            account.afterRefresh = { [account, profileRecord] in
                await account.syncRank(profileRecord)
                await upload()
                await GamePerformanceLog.shared.flush { await account.recordHeat($0) }
                // Badges wait on the phone, so the profile opens with them; an unseen award's big art is ready for its ceremony.
                await BadgeImages.prefetch(Achievement.allCases.compactMap(\.artURL) + (account.awards + account.trophies).compactMap(\.imageURL))
                await BadgeImages.prefetch(account.awards.filter { !$0.seen }.compactMap(\.imageURL), small: false)
            }
        }
        .onChange(of: setup.isBusy) { _, busy in
            if !busy { submitStartingChoiceIfNeeded() }
        }
        .onChange(of: setup.multiplayer?.startingRoll) { _, _ in
            didDismissStartingRoll = false
            attemptedStartingPromptID = nil
            startingChoiceFailedPromptID = nil
        }
        .onChange(of: setup.multiplayer?.rollProgress?.isComplete) { _, _ in submitStartingChoiceIfNeeded() }
        .onChange(of: session.matchID) { _, _ in
            // A table's roll outlives the session attaching to its match; resetting it here
            // replayed a finished roll. Tables reset on a new roll instead (below).
            if !setup.usingMultiplayer {
                didDismissStartingRoll = false
                attemptedStartingPromptID = nil
            }
            aiStartingRoll = nil
            aiRevealedRollCount = 0
            aiRollSeatNames = [:]
            prepareAIRollIfNeeded()
        }
    }

    private func refreshInspections() {
        guard let snapshot = session.snapshot else { zone = nil; inspectedCard = nil; return }
        let cards = PortraitInteractionPolicy.authorizedCards(snapshot)
        // Unscoped legacy callbacks must reopen after a state change rather than
        // keep a moved card under a stale zone heading. The board uses exact refs.
        zone = nil
        if let current = inspectedCard { inspectedCard = cards.first { $0.id == current.id } }
    }

    /// A Game Center table's shared roll (or its "Who goes first?" panel) is up.
    private var multiplayerRollVisible: Bool {
        guard setup.usingMultiplayer, let multiplayer = setup.multiplayer else { return false }
        return multiplayer.endpoint != nil && multiplayer.isConnected && !didDismissStartingRoll
    }

    /// Who goes first in this AI game: Ranked always rolls, other games follow the player's choice.
    private var startingPlayerMode: String {
        activeMatch?.mode.startingPlayerMode(preference: aiStartingPlayerMode) ?? aiStartingPlayerMode
    }

    /// An AI table's local roll is up.
    private var aiRollVisible: Bool {
        !setup.usingMultiplayer && session.matchID != nil && startingPlayerMode == "roll"
            && aiStartingRoll != nil && !didDismissStartingRoll
    }

    /// One flag for everything the starting roll covers (StartingRollCover, startingRollCovered).
    private var startingRollVisible: Bool { multiplayerRollVisible || aiRollVisible }

    @ViewBuilder
    private var startingRollOverlay: some View {
        if startingRollVisible {
            StartingRollCover {
                GeometryReader { proxy in
                    startingRollContent
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                // A roll error stays readable, and dismissible, on the opaque cover.
                if bannerError != nil {
                    VStack { Spacer(minLength: 0); recoveryBanner }
                }
            }
        }
    }

    @ViewBuilder
    private var startingRollContent: some View {
        if multiplayerRollVisible, let multiplayer = setup.multiplayer {
            if let roll = multiplayer.startingRoll {
                MultiplayerD20View(roll: roll, seatNames: multiplayer.seatNames,
                                   isLocalWinner: roll.winnerSeatID == multiplayer.endpoint?.seatID,
                                   revealedStepCount: multiplayer.rollProgress?.revealedCount ?? 0,
                                   localSeatID: multiplayer.endpoint?.seatID,
                                   rollPending: multiplayer.hasRolled,
                                   onRollTap: {
                                       do { try multiplayer.rollStartingPlayer() }
                                       catch { bannerError = error.localizedDescription }
                                   }, onStepPlayed: {
                                       do { try multiplayer.advanceAISeatIfNeeded() }
                                       catch { bannerError = error.localizedDescription }
                                   }) {
                    didDismissStartingRoll = true
                    submitStartingChoiceIfNeeded()
                }
            } else {
                // Until the host shares the dice: the same leather and brass the roll itself wears; dark glass and one
                // line of status on the Arena board.
                let arena = BoardMode.resolved(boardMode) == .arena
                VStack(spacing: 14) {
                    Text("Who goes first?")
                        .font(arena ? ArenaMenuStyle.title(26, .bold) : .system(.title2, design: .serif, weight: .heavy))
                        .foregroundStyle(Color(red: 0.98, green: 0.92, blue: 0.80))
                        .shadow(color: .black.opacity(0.7), radius: 0, y: 1)
                    Text(multiplayer.rollStatus)
                        .font(arena ? ArenaMenuStyle.font(14, .medium) : .system(.subheadline, design: .serif, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(arena ? ArenaGlass.text.opacity(0.8) : Color(red: 0.84, green: 0.72, blue: 0.52))
                    if !arena || multiplayer.hostAISeatSummary != nil {
                        Text(multiplayer.hostAISeatSummary ?? "Each player rolls a D20. Highest starts; ties reroll.")
                            .font(arena ? ArenaMenuStyle.font(.plate(12), .regular) : .system(.caption, design: .serif)).multilineTextAlignment(.center)
                            .foregroundStyle(arena ? ArenaGlass.text.opacity(0.7) : Color(red: 0.84, green: 0.72, blue: 0.52))
                    }
                    Button(multiplayer.hasRolled ? "Waiting for other players…" : "Roll D20") {
                        do { try multiplayer.rollStartingPlayer() }
                        catch { bannerError = error.localizedDescription }
                    }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 17, fullWidth: true))
                    .disabled(multiplayer.hasRolled)
                    .accessibilityIdentifier("ondevice.multiplayer.roll")
                }
                .padding(24)
                .frame(maxWidth: 440)
                .background {
                    if arena {
                        RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.7))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                    } else {
                        TavernFill(material: .leather).clipShape(RoundedRectangle(cornerRadius: 14)).padding(2)
                            .overlay { TavernBrassFrame() }
                    }
                }
                .shadow(color: .black.opacity(0.5), radius: 10, y: 5)
                .padding(.horizontal, 16)
            }
        } else if let roll = aiStartingRoll {
            MultiplayerD20View(roll: roll, seatNames: aiRollSeatNames,
                               isLocalWinner: roll.winnerSeatID == session.snapshot?.viewerID,
                               revealedStepCount: aiRevealedRollCount,
                               localSeatID: session.snapshot?.viewerID,
                               onRollTap: advanceLocalAIRoll,
                               onStepPlayed: advanceAIRollIfNeeded) {
                didDismissStartingRoll = true
                submitStartingChoiceIfNeeded()
            }
        }
    }

    private func prepareAIRollIfNeeded() {
        guard !setup.usingMultiplayer,
              startingPlayerMode == "roll", session.matchID != nil,
              aiStartingRoll == nil, !didDismissStartingRoll,
              let snapshot = session.snapshot,
              let targetIDs = OnDeviceStartingPlayerChoice.candidateIDs(snapshot: snapshot) else { return }
        do {
            let viewerFirst = [snapshot.viewerID] + targetIDs.filter { $0 != snapshot.viewerID }
            aiStartingRoll = try OnDeviceStartingRoll.generate(seatIDs: viewerFirst)
            aiRevealedRollCount = 0
            aiRollSeatNames = Dictionary(uniqueKeysWithValues: snapshot.players.map {
                ($0.playerId, $0.playerId == snapshot.viewerID ? "You" : ($0.displayName ?? "AI opponent"))
            })
            advanceAIRollIfNeeded()
        } catch {
            bannerError = "Could not roll for the starting player: \(error.localizedDescription)"
        }
    }

    private func advanceLocalAIRoll() {
        guard let roll = aiStartingRoll, let viewerID = session.snapshot?.viewerID,
              roll.steps.indices.contains(aiRevealedRollCount),
              roll.steps[aiRevealedRollCount].seatID == viewerID else { return }
        aiRevealedRollCount += 1
    }

    private func advanceAIRollIfNeeded() {
        guard let roll = aiStartingRoll, let viewerID = session.snapshot?.viewerID,
              roll.steps.indices.contains(aiRevealedRollCount),
              roll.steps[aiRevealedRollCount].seatID != viewerID else { return }
        let expectedCount = aiRevealedRollCount
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled, session.matchID != nil, aiStartingRoll == roll,
                  aiRevealedRollCount == expectedCount, !didDismissStartingRoll else { return }
            aiRevealedRollCount += 1
        }
    }

    /// The engine's "starting player" answer for the roll's winner, if this is that prompt.
    private func startingChoice(for snapshot: GameSnapshot) -> (command: GameCommand, winnerName: String)? {
        if setup.usingMultiplayer, let multiplayer = setup.multiplayer,
           let roll = multiplayer.startingRoll,
           let name = multiplayer.seatNames[roll.winnerSeatID] {
            return OnDeviceStartingPlayerChoice.command(snapshot: snapshot, winnerName: name).map { ($0, name) }
        } else if !setup.usingMultiplayer, startingPlayerMode == "roll", let roll = aiStartingRoll {
            return OnDeviceStartingPlayerChoice.command(snapshot: snapshot, winnerPlayerID: roll.winnerSeatID)
                .map { ($0, aiRollSeatNames[roll.winnerSeatID] ?? "winner") }
        }
        return nil
    }

    /// The table answers as soon as every die is shown (the host is the one XMage asks);
    /// an AI game answers when the player closes the roll.
    private func submitStartingChoiceIfNeeded() {
        let tableRollShown = setup.usingMultiplayer && setup.multiplayer?.rollProgress?.isComplete == true
        guard didDismissStartingRoll || tableRollShown,
              let snapshot = session.snapshot,
              let promptID = snapshot.promptEnvelopeV2?.id,
              attemptedStartingPromptID != promptID,
              startingChoice(for: snapshot) != nil else { return }
        attemptedStartingPromptID = promptID
        Task { @MainActor in
            // An automatic reply is never dropped: a busy session, a paused table or a stale
            // snapshot only delays it. A new prompt means it went through.
            for attempt in 0..<12 {
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(min(250 * attempt, 1500))) }
                guard attemptedStartingPromptID == promptID,
                      let current = session.snapshot, current.promptEnvelopeV2?.id == promptID else { return }
                guard !setup.isBusy, !session.isWorking, setup.canUseSession,
                      let choice = startingChoice(for: current) else { continue }
                do {
                    try await session.send(choice.command, label: "Start with \(choice.winnerName)",
                                           actionID: "starting-roll-\(promptID)")
                    return
                } catch { continue }
            }
            guard attemptedStartingPromptID == promptID, session.snapshot?.promptEnvelopeV2?.id == promptID else { return }
            startingChoiceFailedPromptID = promptID
            setup.errorMessage = String(localized: "The roll's winner couldn't be sent. Choose the starting player.")
        }
    }

    /// The roll's automatic answer is on its way, so the board hides the prompt it answers.
    private var startingChoicePending: Bool {
        guard let snapshot = session.snapshot, let promptID = snapshot.promptEnvelopeV2?.id,
              startingChoiceFailedPromptID != promptID,
              OnDeviceStartingPlayerChoice.candidateIDs(snapshot: snapshot) != nil else { return false }
        return setup.usingMultiplayer ? setup.multiplayer?.startingRoll != nil
            : (startingPlayerMode == "roll" && aiStartingRoll != nil)
    }

    private var game: some View {
        ImmersivePlayShell(
            // While a combo loop repeats, the board shows its quiet copy: no flickering prompts.
            snapshot: session.presentedSnapshot,
            selectedCard: $selectedCard, inspectedCard: $inspectedCard,
            playerDisplayName: playerDisplayName, avatarData: nil,
            pendingActionId: session.pendingActionID, pendingCardInstanceId: session.pendingCardID,
            lastActionRejection: nil,
            commandFailure: CardChoiceCommandFailure(setup.errorMessage ?? session.errorMessage,
                source: setup.errorMessage != nil ? .setup : .session),
            liveUpdateStatus: setup.liveStatus,
            onInteractionFeedback: { setup.feedback = $0 },
            runAction: { action in
                if action.type == "mulligan" { GameAudio.shared.play(.shuffle) }
                Task { await setup.perform { try await session.send(action: action) } }
            },
            runCommand: { command, label, id in
                Task {
                    // A card plan answers XMage's next one-card prompt as soon as it lands,
                    // while the previous answer's refresh is still finishing.
                    if id.hasPrefix("card-plan-") { await setup.waitUntilSessionIdle() }
                    await setup.perform(reportingBusy: id.hasPrefix("card-plan-")) {
                        try await session.send(command, label: label, actionID: id)
                    }
                }
            },
            refreshGame: refresh, reconnectGame: refresh,
            checkBridgeHealth: { setup.localHealth() },
            newGame: rematchOrLeave, quitGame: leaveFinishedOrAsk,
            loadProtocolDebug: { _ in
                throw EngineError.invalidMessage("Protocol debug export is not available for this on-device session.")
            },
            portraitModeEnabled: $portraitModeEnabled,
            viewZone: { title, cards in zone = InspectedZone(title: title, cards: cards) }
        )
        // The online turn timer's ring around the pass button; solo games have no clock.
        .environment(\.turnClockFeed, setup.usingMultiplayer ? setup.multiplayer?.clockFeed : nil)
        .overlay { zoneOverlay }
        .overlay(alignment: .top) {
            if guidedGame, let guidedTip {
                GuidedGameCoachCard(tip: guidedTip, dismiss: { self.guidedTip = nil }, turnOff: { endGuidedTips() })
                    .environment(\.arenaBoard, BoardMode.resolved(boardMode) == .arena)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.24), value: guidedTip)
        .onReceive(session.$snapshot) { snapshot in advanceGuidedTip(snapshot) }
        .overlay(alignment: .top) {
            // A lesson that ends in a win hands over to the result screen, whose button goes on to the next lesson.
            if let lessonRun, session.snapshot?.isCompleted != true {
                LessonCoachCard(run: lessonRun, nextTitle: LessonCatalog.next(after: lessonRun.script.id) == nil ? LessonText.guided : LessonText.next,
                                next: { nextLesson() }, done: { finishLesson() })
                    .environment(\.arenaBoard, BoardMode.resolved(boardMode) == .arena)
                    .padding(.top, 6)
            }
        }
        .modifier(LessonFocusIfAny(run: lessonRun))
        .environment(\.inspectorBattlefield, session.snapshot?.visibleBattlefield ?? [])
        .disabled(setup.isBusy)
        .environment(\.gameRematchTitle, lessonRun.map { LessonCatalog.next(after: $0.script.id) == nil ? LessonText.guided : LessonText.next }
                     ?? (setup.usingMultiplayer ? nil
                     : draftPrize != nil ? String(localized: "Open It")
                     : activeMatch?.deckID.hasPrefix("draft-") == true ? String(localized: "Your Drafts")
                     : activeMatch?.mode == .quick ? String(localized: "Play Again")
                     : activeMatch?.mode == .ranked ? String(localized: "Next Match") : "Rematch"))
        .environment(\.gameRankChange, rankChange)
        .environment(\.gameRankNote, rankNote)
        .environment(\.gamePassGain, passGain)
        .environment(\.gameDraftPrize, draftPrize)
        .environment(\.boardAnswerActions, BoardAnswerActions(
            supported: session.supportedAnswerActions, rememberedAnswers: session.rememberedAnswers,
            rememberedTriggerOrders: session.rememberedTriggerOrders,
            forgetAnswers: { session.forgetRememberedAnswers() }, forgetTriggerOrder: { session.forgetTriggerOrder() }))
        .onChange(of: autoPassAfterCast) { _, enabled in session.setAutoPassAfterCast(enabled) }
        .onReceive(DeviceHeat.shared.$thermal) { _ in updateDevicePace() }
        .onChange(of: smartAutoPass) { _, _ in session.setSmartPass(.load()) }
        .onChange(of: phaseStops) { _, _ in session.setSmartPass(.load()) }
        .onChange(of: stopForOwnSpells) { _, _ in session.setSmartPass(.load()) }
        .onChange(of: stopForThreats) { _, _ in session.setSmartPass(.load()) }
        .environment(\.gameConcede, GameConcedeHandler(concede: concede))
        .environment(\.gameFreezeReport, GameFreezeReportHandler(report: reportFreezeNow))
        .environment(\.cardReport, lessonRun == nil && account.phase == .ready ? CardReportHandler(open: reportCard) : nil)
        .environment(\.emoteCenter, emotes)
        .environment(\.voiceRoom, voiceRoom)
        // Messages from friends inside a game too: the game menu's Messages button, and a banner for a new one.
        .environment(\.friendMessages, account.phase == .ready && account.username != nil && account.messagesAvailable
                     ? FriendMessagesEntry(unread: account.unreadMessages, hub: { [account] in AnyView(FriendMessagesHub(account: account)) })
                     : nil)
        .overlay(alignment: .top) {
            if let banner = messageBanner {
                FriendMessageBanner(name: banner.name, text: banner.text,
                                    open: { messageBanner = nil; messagesHub = MessagesHubTarget(name: banner.name) },
                                    dismiss: { messageBanner = nil })
                    .padding(.horizontal, 16).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: banner.id) {
                        try? await Task.sleep(nanoseconds: 6_000_000_000)
                        if messageBanner?.id == banner.id { withAnimation { messageBanner = nil } }
                    }
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.25), value: messageBanner?.id)
        // The combo loop shortcut (solo games): the offer, the repeats and their result.
        .overlay(alignment: .top) { ComboLoopOverlay(session: session) }
        // The whole screen, as every page of the menus, not a system sheet; a cover keeps the message field clear of the keyboard.
        .fullScreenCover(item: $messagesHub) { target in FriendMessagesHub(account: account, initial: target.name) }
        // Checked more often during a game than the menu's heartbeat, so a friend's message shows within seconds.
        .task(id: activeGame && account.messagesAvailable) {
            guard activeGame, account.messagesAvailable else { return }
            var seen = account.unreadMessages
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard UIApplication.shared.applicationState == .active else { continue }
                await account.refreshUnread()
                if account.unreadMessages > seen, messagesHub == nil,
                   let newest = await account.conversations()?.first(where: { $0.unread > 0 && !$0.last.fromMe }) {
                    withAnimation { messageBanner = MessageBannerItem(name: newest.username, text: FriendMessageRules.shown(newest.last)) }
                }
                seen = account.unreadMessages
            }
        }
        .sheet(isPresented: $emotes.isChatOpen) {
            TableChatPanel(center: emotes, snapshot: session.snapshot,
                           report: account.phase == .ready ? { line in
                               Task { await account.report(line.name, message: line.text, context: "chat") }
                           } : nil,
                           block: account.phase == .ready ? { name in
                               emotes.mute(name)
                               Task { await account.block(name) }
                           } : nil,
                           viewProfile: account.phase == .ready ? { name in chatProfile = ChatProfileTarget(name: name) } : nil)
                .fullScreenCover(item: $chatProfile) { target in
                    PublicProfileView(account: account, username: target.name) { chatProfile = nil }
                }
                .presentationDetents([.medium, .large])
        }
        .onAppear { connectEmotes() }
        .onChange(of: session.snapshot?.id) { _, _ in emotes.reset(); connectEmotes() }
    }

    /// Voice chat (VoiceRoom; docs/VOICE_CHAT.md): one room per online game once it has its channel and the server's
    /// voiceChat switch is on. Nobody is in voice until they tap the mic; leaving the game leaves the channel.
    private func syncVoiceRoom() {
        let multiplayer = setup.usingMultiplayer ? setup.multiplayer : nil
        let channel = multiplayer?.voiceChannel
        let seat = VoiceChatRules.account(seat: multiplayer?.endpoint?.seatID)
        let on = AppConfigStore.shared.current.isOn(VoiceChatRules.switchName, default: false)
        if let room = voiceRoom, on, room.channel == channel, room.account == seat { return }
        voiceRoom?.close()
        voiceRoom = nil
        guard on, let channel, let seat else { return }
        let room = VoiceRoom(channel: channel, account: seat) { [account] channel, seat in
            try await account.voiceToken(channel: channel, account: seat)
        }
        room.table = multiplayer
        voiceRoom = room
    }

    /// Game Center games carry quick chat between devices; solo games only answer from the AI.
    private func connectEmotes() {
        let multiplayer = setup.usingMultiplayer ? setup.multiplayer : nil
        emotes.send = multiplayer.map { match in { emote in match.sendEmote(emote) } }
        multiplayer?.onEmote = { [weak emotes = self.emotes, weak session = self.session] name, emote in
            emotes?.receive(emote, fromName: name, in: session?.snapshot)
        }
        emotes.sendText = multiplayer.map { match in { text in match.sendChat(text) } }
        account.blocked.forEach(emotes.mute)
        multiplayer?.onChat = { [weak emotes = self.emotes] name, text in emotes?.receive(text: text, fromName: name) }
    }

    /// XMage records the loss. In a pod the others play on and you can watch.
    private func concede() {
        Task {
            do {
                gameWatch.conceded = true
                try await session.concede()
                resume.gameFinished()
            } catch let EngineError.rejected(code, _) where code == "unknown_operation" || code == "concede_unavailable" {
                // An engine from before concede existed: leaving the match is the forfeit.
                showSetup = false
                closeGame()
            } catch {
                setup.errorMessage = error.localizedDescription
            }
        }
    }

    /// After a solo game: close it and start again with the same deck, opponents and
    /// settings, no confirmation. During a game (or with other players) this still asks.
    private func rematchOrLeave() {
        guard session.snapshot?.isCompleted == true, !setup.usingMultiplayer else { return requestLeave() }
        let mode = activeMatch?.mode
        let guided = guidedGame
        if lessonRun != nil { return nextLesson() }
        let draft = activeMatch.flatMap { $0.deckID.hasPrefix("draft-") ? $0.deckID : nil }
        Task {
            guard await setup.close() else { return }
            if guided { return startGuidedGame() }
            if let draft {
                // A drafted deck's next stop is its booster, then its next table.
                selectedCard = nil; inspectedCard = nil; zone = nil
                activeMatch = nil; rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
                openDraft()
                openingDraft = draft
                return
            }
            selectedCard = nil; inspectedCard = nil; zone = nil
            activeMatch = nil; rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
            // Quick Match deals a new opponent; Ranked looks for the next match.
            switch mode {
            case .quick: startQuickMatch()
            case .ranked: openPlayPanel(.ranked); findRankedMatch()
            default: startAI()
            }
        }
    }

    /// A finished game closes straight to the main menu; a live one still asks first.
    private func leaveFinishedOrAsk() {
        // Solo games you already conceded leave at once; a host still warns the table.
        let spectatingSolo = session.snapshot?.isSpectating == true && !setup.usingMultiplayer
        guard session.snapshot?.isCompleted == true || spectatingSolo else { return requestLeave() }
        showSetup = false
        closeGame()
    }

    // The shell owns its normal board inspections. Its external zone callback (for
    // secondary details) uses the same inspector components and geometry here.
    @ViewBuilder
    private var zoneOverlay: some View {
        if let zone {
            GeometryReader { proxy in
                let rect = GameOrientationMode.isPortraitLayout(size: proxy.size, portraitEnabled: portraitModeEnabled)
                    ? PortraitBattlefieldLayoutMetrics(proxy: proxy).detailSheetRect
                    : BattlefieldLayoutMetrics(proxy: proxy).detailSheetRect
                CompactZoneInspectorOverlay(
                    title: zone.title, cards: zone.cards, legalActions: session.snapshot?.legalActions ?? [],
                    pendingActionId: session.pendingActionID, selectedCard: $selectedCard, inspectedCard: $inspectedCard,
                    runAction: { action in Task { await setup.perform { try await session.send(action: action) } } },
                    closeAction: { self.zone = nil }
                )
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                if let inspectedCard {
                    Color.black.opacity(0.01).ignoresSafeArea().onTapGesture { self.inspectedCard = nil }
                        .inspectionTouchPassthrough()
                    CardInspector(card: inspectedCard)
                        .inspectionTouchPassthrough()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
    }

    // MARK: - Quick Match, Ranked, profile

    /// The season pass from this phone's games (SeasonPass).
    private var seasonPass: SeasonPass.Progress {
        SeasonPass.progress(profileRecord.matches, doubleWeekends: AppConfigStore.shared.current.isOn("doubleWeekends"))
    }

    /// A reward reached for the first time is kept, and its ceremony shows once, back in the menus.
    private func checkSeasonPass() {
        guard !activeGame else { return }
        #if DEBUG
        // A fresh Simulator has every reward of the season still to come: one would lie over the whole film of the menus.
        guard LookFilm.current == nil else { return }
        #endif
        let progress = seasonPass
        guard SeasonPass.keep(progress), let newest = SeasonPass.rewards.reversed().first(where: { progress.reached.contains($0.reward) }) else { return }
        passCeremony = newest.reward
    }

    /// The tables the season pass gave (ArenaTableTheme raw values), kept or just reached.
    private var ownedTables: [String] {
        SeasonPass.ownedTables(ArenaTableTheme.allCases.map(\.rawValue), progress: seasonPass)
    }

    /// The table this deck wears when the season pass gave it (DeckLooks, set from its deck box).
    private var deckOwnTable: String? {
        DeckLooks().get(selectedDeckID).table.flatMap { ownedTables.contains($0) ? $0 : nil }
    }

    /// The table you picked when the pass gave it; Random (or none owned yet) lets the game draw its own.
    private var ownedPick: String? {
        ownedTables.contains(tablePick) ? tablePick : nil
    }

    @ViewBuilder
    private func lobbyContent(_ screen: LobbyScreen) -> some View {
        switch screen {
        case .rankedHall:
            RankedHallView(account: account, rank: profileRecord.rank, play: { openPlayPanel(.ranked) }, leaderboard: { lobby = .leaderboard },
                           profile: { lobby = .profile }, back: { lobby = nil }, pass: seasonPass,
                           commander: selectedDeck?.commander?.cardName, collection: { collectionBack = .rankedHall; lobby = .collection })
        case .leaderboard:
            RankedLeaderboardView(account: account, back: { lobby = .rankedHall })
        case .profile:
            PlayerProfileView(record: profileRecord, account: account, playerName: account.username ?? playerDisplayName,
                              deckCommanders: library.decks.compactMap { $0.deckList.commander?.cardName } + AIDeckPool.all.map(\.commander),
                              playingCommander: selectedDeck?.commander?.cardName,
                              openCollection: { collectionBack = .profile; lobby = .collection },
                              back: { lobby = nil })
        case .collection:
            SeasonCollectionView(progress: seasonPass, commander: selectedDeck?.commander?.cardName, back: { lobby = collectionBack })
        }
    }

    // MARK: - Arena menus

    /// Every menu page under Arena's top bar, over the 3D tavern room (Caleb, 2026-10-22).
    private var arenaMenu: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < proxy.size.height
            // Home, the profile and a table's room draw their own top edge upright; a draft has the whole screen. Every page keeps its own
            // edges, so the one being left doesn't move to where the next one stands.
            let edges = EdgeInsets(top: showDraft || compact && (isHome || isRoom || isProfile) ? 0 : ArenaMenuStyle.barHeight + (compact && innerPage != nil && LookSkin.look != .today ? 16 : 0),
                                   leading: 0, bottom: compact && !isRoom && !showDraft ? ArenaBottomBar.height : 0, trailing: 0)
            // What is taken from below Play goes by the turn it had while it lay there: unseen.
            let pageTurn = AnyTransition.lookPage(reduceMotion: reduceMotion, playPanel && LookSkin.look != .today ? .hidden : .next)
            ZStack(alignment: .top) {
                // Every page stands on the flat dark ground, home and Play included (Caleb, 2026-12-30: art, not the room).
                // A page being left is moved behind everything else at its depth, so a look's ground says that it lies deeper: with the ground
                // over it, the old page would be gone at the first touch.
                if LookSkin.look == .today { ArenaGlass.ground.ignoresSafeArea() } else { LookGround(page: lookPage).id(lookPage).transition(.lookPage(reduceMotion: reduceMotion, .ground)).zIndex(-1) }
                Group {
                    if showDraft {
                        DraftHub(compact: compact, youName: account.username ?? playerDisplayName,
                                 close: { showDraft = false; pendingDraftJoin = nil; openingDraft = nil }, play: startDraftGame,
                                 canHost: setup.relayIdentity != nil, online: draftOnline, opening: openingDraft, joinCode: pendingDraftJoin,
                                 list: { account.setListing($0) })
                            .padding(edges).transition(pageTurn)
                    } else if showImport {
                        // The Decks tab: Deck Studio under the top bar, as Arena's Decks page.
                        DeckStudioRootView(library: library, selectedDeckID: $selectedDeckID,
                                           isGameLive: { [setup = self.setup] in setup.needsLeave || setup.isBusy }, focus: studioFocus,
                                           preparePlay: { showImport = false; openPlay(playModeRaw == ArenaPlayMode.draft.rawValue ? .quick : nil) }, close: closeDecks, seasonPass: seasonPass)
                            .onDisappear { studioFocus = nil }
                            .padding(edges).transition(pageTurn)
                    } else if showSetup || (setup.needsLeave && activeMatch?.isPersonTable != true) {
                        setupContent.padding(edges).transition(pageTurn)
                    } else if let lobby {
                        lobbyContent(lobby).id(lobby)
                            .padding(edges).transition(pageTurn)
                    } else {
                        ArenaHomeView(content: homeContent, compact: compact)
                            .padding(edges).transition(pageTurn)
                    }
                }
                .environment(\.arenaMenuBackdrop, true)
                // Nothing of them shows behind the Play panel, and VoiceOver doesn't read what nobody sees.
                .modifier(LookPageUnder(covered: playPanel, reduceMotion: reduceMotion))
                .onPreferenceChange(ArenaPageOverPage.self) { open in pageOverPage = open }
                if playPanel {
                    // Tables is a page like the others: the foot bar stays. Setting up a game has the whole screen.
                    ArenaPlayPanel(model: playModel, compact: compact)
                        .padding(.top, playTab != .tables || (compact && LookSkin.look == .today) ? 0 : ArenaMenuStyle.barHeight)
                        .padding(.bottom, compact && playTab == .tables ? ArenaBottomBar.height : 0)
                        .transition(LookSkin.look == .today && !reduceMotion ? .opacity.combined(with: .offset(y: 24)) : .lookPage(reduceMotion: reduceMotion, .play))
                }
                if !showDraft && !(compact && pageOverPage) && !(compact && (isHome && !playPanel || isRoom)) && !(playPanel && ((compact && LookSkin.look == .today) || playTab != .tables)) { ArenaTopBar(selected: menuTab, compact: compact, select: selectMenuTab, name: account.username ?? playerDisplayName, rank: profileRecord.rank.shownPosition,
                            rankTitle: profileRecord.rank.isPlacing ? profileRecord.rank.shownTitle : nil,
                            openRank: { selectMenuTab(.ranked) },
                            friendsOnline: account.onlineFriendCount, unread: account.incomingCount + account.unreadMessages > 0,
                            messages: { showFriends = true }, updates: { showUpdates = true },
                            downloads: { showDownloads = true },
                            lit: showAppearance ? "menu.settings" : showUpdates ? "menu.updates" : showDownloads ? "menu.downloads"
                                : showFriends ? "menu.friends" : nil,
                            inner: innerPage,
                            settings: { optionsStartPage = nil; showAppearance = true })
                    // Home's head is part of its page: this one goes softly, and never comes half seen over the page's own name.
                    .transition(LookSkin.look == .today ? .opacity : .asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12)))) }
                // Setting up a game and a table's room have the foot to themselves.
                if compact && !isRoom && !showDraft && (!playPanel || playTab == .tables) {
                    ArenaBottomBar(selected: menuTab, select: selectMenuTab).frame(maxHeight: .infinity, alignment: .bottom)
                        // It stays under the keyboard instead of riding up on it.
                        .ignoresSafeArea(.keyboard, edges: .bottom).transition(.opacity)
                }
            }
        }
        // Every touch keeps the menus awake; coming back to them counts as one.
        .background { ScreenTouchActivity(activity: .menu) }
        .onAppear { ScreenActivity.menu.note() }
    }

    /// A table's room (or a game being left): its art runs to the top edge.
    private var isRoom: Bool { !showDraft && !showImport && (showSetup || (setup.needsLeave && activeMatch?.isPersonTable != true)) }
    /// The profile's art runs up behind the bar.
    private var isProfile: Bool { !isRoom && !showDraft && !showImport && lobby == .profile }
    private var isHome: Bool { !isRoom && !showDraft && !showImport && lobby == nil }

    /// The leaderboard and the collection, pages inside Ranked and the profile.
    private var innerPage: (title: String, back: () -> Void)? {
        guard !isRoom, !showDraft, !showImport, !playPanel else { return nil }
        switch lobby {
        case .leaderboard: return (String(localized: "Leaderboard"), { lobby = .rankedHall })
        case .collection: return (String(localized: "Collection"), { lobby = collectionBack })
        default: return nil
        }
    }

    /// What a look draws behind the page.
    private var lookPage: LookPage {
        if showDraft { return .draft }
        if playPanel { return playTab == .tables ? .tables : .play }
        if showImport { return .decks }
        if isRoom { return .room }
        switch lobby {
        case .profile: return .profile
        case .rankedHall: return .ranked
        // Under a panel's head stands a panel's ground.
        case .leaderboard, .collection: return .settings
        case nil: return .home
        }
    }

    /// The top bar's lit tab for what the menu shows.
    private var menuTab: ArenaMenuTab? {
        // A utility panel lights its own icon instead of a tab (the judge, 2026-10-22).
        if showAppearance || showUpdates || showDownloads || showFriends { return nil }
        if playPanel && playTab == .tables { return .tables }
        if showImport { return .decks }
        if showHowToPlay { return .learn }
        switch lobby {
        case .profile: return .profile
        case .rankedHall, .leaderboard, .collection: return .ranked
        case nil: return .home
        }
    }

    private func selectMenuTab(_ tab: ArenaMenuTab) {
        // A table being set up or left keeps its page until it's done; decks opened over it close first.
        if (setup.isBusy || setup.needsLeave), tab != .learn {
            showImport = false; playPanel = false
            return
        }
        LookPageTurn.go(from: menuTab, to: tab)
        switch tab {
        case .learn:
            showHowToPlay = true
            return
        case .decks:
            openDecks()
            return
        case .tables:
            showSetup = false; showImport = false; showDraft = false; lobby = nil
            playTab = .tables; openPlayPanel()
            return
        case .home: lobby = nil
        case .profile: lobby = .profile
        case .ranked: lobby = .rankedHall
        }
        showSetup = false
        showImport = false
        showDraft = false
        if !matchmaker.isSearching && !challenges.isWaiting { playPanel = false }
    }

    #if DEBUG
    /// The menus' film (LookFilm.pages): the same doors a player's touch opens.
    private func film(_ step: String) {
        switch step {
        case "home": selectMenuTab(.home)
        case "decks": selectMenuTab(.decks)
        case "ranked": selectMenuTab(.ranked)
        case "profile": selectMenuTab(.profile)
        case "play": openPlay()
        case "play-close": playPanel = false
        case "settings", "settings-close": showAppearance = step == "settings"
        case "friends", "friends-close": showFriends = step == "friends"
        case "question", "question-close": showGuidedWelcome = step == "question"
        default: break
        }
    }
    #endif

    /// Setting up a game, in the way last played unless one is named.
    private func openPlay(_ mode: ArenaPlayMode? = nil) { playTab = .find; openPlayPanel(mode) }
    private func openPlayPanel(_ mode: ArenaPlayMode? = nil) {
        if mode != nil { playTab = .find }
        if let mode { playModeRaw = mode.rawValue }
        GameAudio.shared.play(.uiOpen)
        playPanel = true
    }

    /// The home page's live pages first (web MenuShell, 2026-12-03): the new Commander Draft (until its X hides it), the
    /// event with its countdown (the server's, else the double XP weekend), the pass's next reward and the newest official
    /// precons.
    private var liveFeatures: [ArenaFeature] {
        let dismissed = Set(homeDismissed.split(separator: ",").map(String.init))
        var features: [ArenaFeature] = []
        if draftReady && !dismissed.contains("draft") {
            features.append(ArenaFeature(id: "draft", kicker: String(localized: "New"), title: String(localized: "Commander Draft"),
                                         art: ArenaHomeArt(asset: "", focus: UnitPoint(x: 0.5, y: 0.3), card: "Kenrith, the Returned King"),
                                         action: openDraft,
                                         dismiss: { homeDismissed = (dismissed.union(["draft"])).sorted().joined(separator: ",") }))
        }
        let config = AppConfigStore.shared.current
        if let event = HomeEvent.current(now: Date(), server: config.event, doubleWeekends: config.isOn("doubleWeekends")) {
            let mode: ArenaPlayMode? = switch event.play {
            case .quick: .quick
            case .ranked: .ranked
            case .custom: .custom
            case .draft: draftReady ? .draft : .quick
            case nil: nil
            }
            features.append(ArenaFeature(id: event.id, kicker: event.kicker, title: event.title,
                                         art: ArenaHomeArt(asset: "home-art-yshtola", focus: UnitPoint(x: 0.62, y: 0.25)),
                                         action: { mode == .draft ? openDraft() : openPlay(mode) },
                                         countdown: (event.countdownLabel.text, event.countdownAt)))
        }
        let pass = seasonPass
        let next = SeasonPass.nextReward(pass.points)
        features.append(ArenaFeature(id: "pass", kicker: String(localized: "Season pass"),
                                     title: next.map { String(localized: "\($0.left) XP to \($0.title)") } ?? String(localized: "Every reward is yours"),
                                     art: ArenaHomeArt(asset: "home-art-miirym", focus: UnitPoint(x: 0.55, y: 0.35)),
                                     action: { selectMenuTab(.ranked) }))
        if let newest = OfficialPrecons.all.first {
            features.append(ArenaFeature(id: "precons", kicker: String(localized: "New decks"),
                                         title: String(localized: "\(OfficialPrecons.all.count) official precons to play"),
                                         art: ArenaHomeArt(asset: "", focus: UnitPoint(x: 0.5, y: 0.3), card: newest.commander),
                                         action: { selectMenuTab(.decks) }))
        }
        return features
    }

    private var homeContent: ArenaHomeContent {
        let rank = profileRecord.rank, pass = seasonPass, next = SeasonPass.nextReward(pass.points)
        return ArenaHomeContent(
            name: account.username ?? playerDisplayName,
            features: liveFeatures + [
                ArenaFeature(id: "learn", kicker: String(localized: "New here?"), title: HowToPlayText.title,
                             art: ArenaHomeArt(asset: "home-art-giada", focus: UnitPoint(x: 0.6, y: 0.4)),
                             action: { showHowToPlay = true }),
                ArenaFeature(id: "updates", kicker: String(localized: "News"), title: String(localized: "What's new"),
                             art: ArenaHomeArt(asset: "home-art-edgar-markov", focus: UnitPoint(x: 0.55, y: 0.26)),
                             action: { showUpdates = true }),
                ArenaFeature(id: "downloads", kicker: String(localized: "Offline"), title: String(localized: "Download card art"),
                             art: ArenaHomeArt(asset: "home-art-ur-dragon", focus: UnitPoint(x: 0.62, y: 0.3)),
                             action: { showDownloads = true }),
                ArenaFeature(id: "friends", kicker: String(localized: "Friends"), title: String(localized: "Bring a friend to the table"),
                             art: ArenaHomeArt(asset: "home-art-yshtola", focus: UnitPoint(x: 0.62, y: 0.25)),
                             action: { showFriends = true }),
                // The tip jar (it was a strip at the foot of the old menu): the support page, in the browser.
                ArenaFeature(id: "support", kicker: String(localized: "Support"), title: String(localized: "Enjoying MagicMobile?"),
                             art: ArenaHomeArt(asset: "home-art-atraxa", focus: UnitPoint(x: 0.5, y: 0.2)),
                             action: { openURL(SupportProject.url) }),
            ],
            tiles: [
                ArenaHomeTile(id: "quick", title: String(localized: "Quick Match"), art: ArenaPlayMode.quick.art, action: { openPlay(.quick) }),
                ArenaHomeTile(id: "ranked", title: String(localized: "Ranked"), art: ArenaPlayMode.ranked.art, action: { openPlay(.ranked) }),
                ArenaHomeTile(id: "tables", title: String(localized: "Tables"), art: ArenaPlayMode.custom.art, action: { selectMenuTab(.tables) }),
                draftReady ? ArenaHomeTile(id: "draft", title: String(localized: "Draft"), art: ArenaPlayMode.draft.art, action: openDraft)
                    : ArenaHomeTile(id: "friends", title: String(localized: "Friends"), art: ArenaPlayMode.friends.art, action: { openPlay(.friends) }),
            ],
            deck: selectedDeckBox, bracket: selectedDeckBracket, deckList: LookSkin.look == .today ? nil : selectedDeck, sections: deckBoxSections, selectDeck: { selectedDeckID = $0 }, newDeck: { openDecks() },
            pass: next.map { (left: $0.left, title: $0.title) }, passShare: SeasonPass.share(pass.points),
            rank: rank.shownPosition, rankTitle: rank.isPlacing ? rank.shownTitle : nil,
            friendsOnline: account.onlineFriendCount, unread: account.incomingCount + account.unreadMessages > 0,
            play: { openPlay(playModeRaw == ArenaPlayMode.draft.rawValue ? .quick : nil) }, friends: { showFriends = true },
            settings: { optionsStartPage = nil; showAppearance = true }, openProfile: { selectMenuTab(.profile) }, openPass: { selectMenuTab(.ranked) })
    }

    /// The chosen deck as a deck box.
    private var selectedDeckBox: ArenaDeckBoxModel? {
        guard let deck = selectedDeck else { return nil }
        return ArenaDeckBoxModel(id: selectedDeckID, name: deck.name, commander: deck.commander?.cardName, colors: selectedDeckColors,
                                 subtitle: selectedDeckBracket?.name ?? "")
    }

    /// Every deck as a box, by shelf: your own, the precons, then the included decks by bracket.
    private var myDeckBoxes: [ArenaDeckBoxModel] {
        _ = bracketRevision
        _ = deckColorsRevision
        return library.decks.map { record -> ArenaDeckBoxModel in
            let id = "local:\(record.id)"
            let report = BracketRules.bundled.evaluate(record.deckList)
            let bracket = DeckBracketPreference.effective(minimum: report.minimum,
                                                          declared: DeckBracketPreference.declared(id, in: MagicMobilePreferences.current))
            let commanders = DeckStudioDraftPresentation.commanders(NativeDeckDraft(deck: record.deckList))
            return ArenaDeckBoxModel(id: id, name: record.name, commander: record.deckList.commander?.cardName,
                                     colors: DeckStudioDeckColors.colors(for: commanders) ?? (commanders.isEmpty ? [] : DeckStudioDeckColors.unknown), subtitle: bracket.name, bracket: bracket.rawValue)
        }
    }

    private var deckBoxSections: [ArenaDeckSection] {
        let mine = myDeckBoxes
        let precons = PreconCatalog.all.map {
            ArenaDeckBoxModel(id: "precon:\($0.id)", name: $0.name, commander: $0.commander, colors: $0.colors.map(String.init),
                              subtitle: CommanderBracket.battlecruiser.name, bracket: CommanderBracket.battlecruiser.rawValue, isPrecon: true)
        }
        let included = CommanderBracket.allCases.compactMap { bracket -> ArenaDeckSection? in
            let decks = AIDeckPool.bracketDecks.filter { $0.bracket == bracket }
            guard !decks.isEmpty else { return nil }
            return ArenaDeckSection(id: "included-\(bracket.rawValue)", title: String(localized: "Included · \(bracket.name)"),
                                    decks: decks.map { ArenaDeckBoxModel(id: $0.playerDeckID, name: $0.name, commander: $0.commander,
                                                                         colors: $0.colors.map(String.init), subtitle: bracket.name,
                                                                         bracket: bracket.rawValue) })
        }
        // Wizards' precons by year, newest first (OfficialPrecons).
        let official = OfficialPrecons.years.map { year in
            ArenaDeckSection(id: "official-\(year)", title: String(localized: "Official precons · \(year)"),
                             decks: OfficialPrecons.decks(of: year).map { ArenaDeckBoxModel(id: OfficialPrecons.selectionID($0), name: $0.name,
                                 commander: $0.commander, colors: $0.colors.map(String.init), subtitle: $0.bracket.name,
                                 bracket: $0.bracket.rawValue, isPrecon: true) })
        }
        let sections = [ArenaDeckSection(id: "mine", title: String(localized: "My Decks"), decks: mine, offersNewDeck: true),
                        ArenaDeckSection(id: "precons", title: String(localized: "Precons"), decks: precons)] + included + official
        // What you played last comes first when it isn't one of your own, which are first already.
        let all = Dictionary(sections.flatMap(\.decks).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set(mine.map(\.id))
        let recent = profileRecord.matches.sorted { $0.date > $1.date }.compactMap { seen.insert($0.deckID).inserted ? all[$0.deckID] : nil }.prefix(4)
        return recent.isEmpty ? sections : [sections[0], ArenaDeckSection(id: "recent", title: String(localized: "Played lately"), decks: Array(recent))] + sections.dropFirst()
    }

    /// Development fixture (MAGICMOBILE_UI_TEST_OPEN=queue): the Play panel as a ranked search runs.
    private var fixtureSearch: RankedMatchmaker.Phase? {
        #if DEBUG
        if SocialFixtures.openScreen == "queue" { return .searching(since: Self.fixtureLaunch) }
        #endif
        return nil
    }
    private static let fixtureLaunch = Date()

    private func deckSyncer() -> DeckSync {
        if let deckSync { return deckSync }
        let made = DeckSync(library: library, api: account.deckSyncAPI)
        deckSync = made
        return made
    }

    /// One deck sync for the signed-in profile. Errors stay quiet: the next sync tries again.
    private func syncDecks() async {
        let sync = deckSyncer()
        guard let profile = await account.deckSyncProfile() else { return }
        try? await sync.sync(account: profile)
        // Your own card pictures travel on the same schedule (docs/CARD_ART_SYNC.md).
        await CardArtSyncCoordinator.shared.sync()
        // A deck changed elsewhere may bring a commander whose colours this phone hasn't remembered yet.
        await rememberDeckColors()
    }

    /// Reads your decks' colours from the card catalogue once, off the main thread, for their boxes' pips.
    private func rememberDeckColors() async {
        let decks = library.decks.map { DeckStudioDraftPresentation.commanders(NativeDeckDraft(deck: $0.deckList)) }
        guard decks.contains(where: { DeckStudioDeckColors.colors(for: $0) == nil }),
              let metadata = try? await Task.detached(priority: .utility, operation: { try NativeDeckMetadataCatalogue.bundled() }).value
        else { return }
        for commanders in decks { DeckStudioDeckColors.remember(commanders: commanders, metadata: metadata) }
        deckColorsRevision += 1
    }

    private var playModel: ArenaPlayPanelModel {
        ArenaPlayPanelModel(
            sections: deckBoxSections, selectedDeckID: $selectedDeckID, deckName: selectedDeck?.name, deckBracket: selectedDeckBracket,
            mode: Binding(get: {
                let mode = ArenaPlayMode(rawValue: playModeRaw) ?? .quick
                return mode == .draft && !draftReady ? .quick : mode
            }, set: { playModeRaw = $0.rawValue }),
            tab: $playTab,
            quickBracket: $quickBracket, quickDeckID: $quickDeckID, quickSkill: $quickSkill, quickLevel: $quickLevel, startingPlayer: $aiStartingPlayerMode,
            ownedTables: ownedTables,
            rank: profileRecord.rank, canSearchPeople: account.rankedQueue != nil,
            search: matchmaker.isSearching ? matchmaker.phase : fixtureSearch,
            waitingFor: challenges.isWaiting ? challengeTarget?.name : nil,
            customTable: AnyView(customTable), mayStartCustom: mayStartCustom, deckCheck: AnyView(deckCheck), mayStart: mayStartSolo,
            status: setup.identity == nil || setup.isBusy ? setup.status : nil,
            close: { playPanel = false },
            newDeck: { openDecks() },
            explainBracket: { showBracketSheet = true },
            startQuick: startQuickMatch, findRanked: findRankedMatch,
            cancelSearch: { matchmaker.cancel() }, playAINow: { matchmaker.skipToAI() },
            cancelChallenge: { challenges.cancelOutgoing() },
            startCustom: { playWithFriends = false; startAI() },
            draftReady: draftReady, draftSaved: PackDraft.anyDraftSaved(MagicMobilePreferences.current),
            openDraft: openDraft,
            rankedHall: { playPanel = false; lobby = .rankedHall },
            leaderboard: { playPanel = false; lobby = .leaderboard },
            challengeFriend: { showFriends = true },
            joinCode: { code in
                guard let deck = selectedDeck else { return }
                lobbyHost = nil; joinedTable = nil; relayJoinCode = code
                playerMode.wrappedValue = "online"; playPanel = false; showSetup = true
                setup.joinRelay(code: code, name: playerDisplayName, deck: deck)
            },
            gameCenter: { playerMode.wrappedValue = "gamecenter"; playPanel = false; showSetup = true },
            lobby: account.lobby,
            refreshLobby: { [account] in await account.refreshLobby() },
            joinPublic: { table in joinPublicTable(table) },
            hostTable: { choice in hostLobbyTable(choice) },
            recent: recentTables, playAgain: playAgain)
    }

    /// Hosts a casual table from the Tables tab with the chosen deck, for that many people and no AI; its room opens listed
    /// (or code only) with the house rules chosen there (web MenuShell hostTable).
    private func hostLobbyTable(_ choice: TableHostChoice) {
        guard let deck = selectedDeck else { return }
        lobbyHost = choice
        joinedTable = nil
        playerCount = choice.seats
        playerMode.wrappedValue = "online"
        playPanel = false
        showSetup = true
        Task { await setup.hostRelay(name: playerDisplayName, deck: deck, playerCount: choice.seats, aiDecks: [], aiSkill: aiSkill) }
    }

    /// Joins a table from the table browser: a game by its code with its house rules, a draft room through the online
    /// draft's join.
    private func joinPublicTable(_ table: PublicTable) {
        switch table.listing.kind {
        case .game:
            guard let deck = selectedDeck else { return }
            lobbyHost = nil
            joinedTable = table.listing
            relayJoinCode = table.listing.code
            playerMode.wrappedValue = "online"
            playPanel = false
            showSetup = true
            setup.joinRelay(code: table.listing.code, name: playerDisplayName, deck: deck)
        case .draft:
            pendingDraftJoin = table.listing.code
            playPanel = false
            showDraft = true
        }
    }

    @ViewBuilder
    private var bracketSheet: some View {
        if let deck = selectedDeck, let report = selectedBracketReport {
            let fixed: CommanderBracket? = AIDeckPool.playerDeck(id: selectedDeckID)?.bracket
                ?? OfficialPrecons.deck(selection: selectedDeckID)?.bracket
                ?? (selectedDeckID.hasPrefix("precon:") ? .battlecruiser : nil)
            DeckBracketSheet(deckName: deck.name, report: report,
                             declared: fixed == nil ? Binding(
                                get: { _ = bracketRevision; return DeckBracketPreference.declared(selectedDeckID, in: MagicMobilePreferences.current) },
                                set: { DeckBracketPreference.setDeclared($0, for: selectedDeckID, in: MagicMobilePreferences.current); bracketRevision += 1 })
                                : nil,
                             fixedBracket: fixed)
        }
    }

    /// A one-AI game can start: a valid name and deck, the engine ready, nothing else running.
    private var mayStartSolo: Bool {
        validName && selectedDeck != nil && selectedDeckBracket != nil && setup.identity != nil
            && !setup.isBusy && (!setup.needsLeave || setup.tableWaits) && !matchmaker.isSearching
    }

    /// What this phone lists in the table browser: a public table it hosts, with seats open. Nil at once when the table
    /// starts, fills, closes or goes back to code only.
    private var hostListing: TableListing? {
        guard activeMatch?.isPersonTable != true, hostChoice.listed, let table = setup.multiplayer, table.isHostingRelay,
              let code = table.tableCode, table.room == nil, table.endpoint == nil, !table.isFailed, table.seatsTaken > 0 else { return nil }
        let open = table.seatsWanted - table.seatsTaken
        guard open > 0 else { return nil }
        // The others seated (the host not counted), shown on the listing's card.
        let seated = table.waitingSeats.filter { !$0.isHost }.map(\.name).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return TableListing(code: code, kind: .game, seats: table.seatsWanted, openSeats: min(3, open),
                            bracket: selectedDeckBracket.map { min(5, max(1, $0.rawValue)) },
                            rules: PackDraft.HouseRule.allCases.filter(hostChoice.rules.contains), players: seated,
                            tags: hostChoice.tags, brackets: hostChoice.brackets, commander: selectedDeck?.commander?.cardName)
    }

    /// Why the chosen deck can't play at the table in the room, or nil.
    private var tableRefusal: String? {
        if setup.multiplayer?.isHostingRelay == true { return hostChoice.listed ? hostChoice.refusal(tableDeck) : nil }
        return joinedTable?.refusal(tableDeck)
    }

    private var playWhileWaiting: (() -> Void)? {
        guard setup.tableWaits, mayStartSolo, activeMatch?.isPersonTable != true else { return nil }
        return { startQuickMatch() }
    }

    /// Leaves the AI game played while the table waited; the room is under it.
    private func goToTable() {
        Task {
            for _ in 0..<20 {
                await setup.waitUntilSessionIdle()
                if await setup.close() { break }
                try? await Task.sleep(for: .milliseconds(150))
            }
            guard session.matchID == nil else { return }
            selectedCard = nil; inspectedCard = nil; zone = nil
            activeMatch = nil; rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
            showSetup = true
        }
    }

    private func reportCard(_ card: String?) {
        guard let snapshot = session.snapshot else { return }
        inspectedCard = nil
        cardReport = CardReportRequest(card: card, names: CardReport.names(snapshot),
                                       table: CardReport.table(snapshot, engine: setup.identity?.upstreamCommit))
    }

    private struct CardReportRequest: Identifiable {
        let id = UUID()
        let card: String?
        let names: [String]
        let table: String
    }

    /// What the heat report says about the board: the table only means something on Arena.
    private func noteBoard(match: String?) {
        guard let match else { return }
        let arena = BoardMode.resolved(boardMode) == .arena
        let table = ArenaTableDraw.table(match: match, pinned: pinnedTable, pinnedMatch: pinnedTableMatch)
        let motion = WorldMotion.plan(match: match, config: AppConfigStore.shared.current)
        GamePerformanceLog.shared.noteBoard(GameBoardNote(board: BoardMode.resolved(boardMode).rawValue, table: arena ? table.rawValue : nil,
                                                          motion: arena ? motion.rawValue : nil, effects: boardEffects))
    }

    /// A game you set up yourself keeps the table you picked; every other game draws its own (ArenaTableDraw). A table
    /// online or on Game Center has no start of its own here, so it's known by being neither Ranked nor a friend's challenge.
    private func pinTable(to match: String?) {
        guard let match else { return }
        // The deck on the table, for its own sleeve (DeckLooks via SeasonPass.shownSleeve).
        SeasonPass.playingDeckID = activeMatch?.deckID ?? selectedDeckID
        if pendingTable == nil, setup.usingMultiplayer, activeMatch?.isPersonTable != true { pendingTable = tablePick }
        guard let table = pendingTable else { return }
        pendingTable = nil
        pinnedTable = table
        pinnedTableMatch = match
    }

    private var recentTables: [RecentTable] {
        RecentTable.list(profileRecord.matches, decks: allDeckIDs) { foe in AIDeckPool.all.first { $0.name == foe.name && $0.commander == foe.commander }?.id }
    }

    /// The same two decks and the same skill, at once.
    private func playAgain(_ table: RecentTable) {
        guard let opponent = AIDeckPool.deck(id: table.opponentDeckID) else { return }
        selectedDeckID = table.deckID
        guard let deck = selectedDeck, let bracket = selectedDeckBracket else { return }
        playPanel = false
        startSolo(mode: .quick, deck: deck, deckBracket: bracket, opponent: opponent, skill: table.skill)
    }

    private func startQuickMatch() {
        guard let deck = selectedDeck, let bracket = selectedDeckBracket else { return }
        pendingTable = quickLevel == "advanced" ? tablePick : nil
        let tuned = AppConfigStore.shared.current.quickMatch[quickLevel]
        if let level = tuned.map({ DeckPowerData.Level(power: $0.power, skill: $0.skill) }) ?? AIDeckPool.power?.quickMatch[quickLevel],
           let opponent = AIDeckPool.pick(targetPower: level.power, maxBracket: nil, avoidingCommander: deck.commander?.cardName,
                                          recent: profileRecord.recentAIDecks) {
            return startSolo(mode: .quick, deck: deck, deckBracket: bracket, opponent: opponent, skill: level.skill, level: quickLevel)
        }
        let opponentBracket = quickBracket == 0 ? min(4, bracket.rawValue) : quickBracket
        let chosen = quickDeckID.isEmpty ? nil : AIDeckPool.deck(id: quickDeckID)
        // "Match my deck" at Battlecruiser or below meets a precon: the Battlecruiser AI decks are tuned tribal lists.
        guard let opponent = chosen ?? AIDeckPool.pick(bracket: opponentBracket, avoidingCommander: deck.commander?.cardName,
                                                       recent: profileRecord.recentAIDecks,
                                                       preconsOnly: quickBracket == 0 && opponentBracket <= 2) else { return }
        startSolo(mode: .quick, deck: deck, deckBracket: bracket, opponent: opponent, skill: min(10, max(1, quickSkill)))
    }

    /// Commander Draft needs the engine's "draft" deck format, which the dac400b engine doesn't have.
    /// Straight to the draft's front page, from home or the Play page.
    private func openDraft() {
        playPanel = false
        showDraft = true
    }

    private var draftReady: Bool { CommanderDraft.isReady(upstreamCommit: setup.identity?.upstreamCommit) }

    /// A Commander Draft game: your drafted deck against the AI drafters' (one to three, named for their drafters), all in
    /// the engine's "draft" format. It records as a casual game.
    private func startDraftGame(mine: AIDeck, opponents: [AIDeck]) {
        guard let opponent = opponents.first else { return }
        diagnostics.beginAttempt()
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return }
        let skill = 6
        activeMatch = ActiveMatch(mode: .casual, deckID: mine.id, deckName: mine.name, commander: mine.commander,
                                  colors: mine.colors.map(String.init), deckBracket: mine.bracket.rawValue,
                                  opponents: opponents.map { .init(name: $0.name, commander: $0.commander, isAI: true) },
                                  opponentBracket: opponent.bracket.rawValue, aiSkill: skill, aiDeckID: nil)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        pendingTable = deckOwnTable ?? ownedPick
        showDraft = false
        openingDraft = nil
        Task {
            await setup.startAI(name: playerDisplayName, deck: mine.deckList, aiDecks: opponents.map(\.deckList), aiSkill: skill,
                                deckID: mine.id, aiDeckIDs: [], startingPlayerMode: PlayMode.casual.startingPlayerMode(preference: aiStartingPlayerMode),
                                mode: .casual, deckBracket: mine.bracket.rawValue, deckFormat: "draft")
            if session.matchID == nil { activeMatch = nil; pendingTable = nil; showDraft = true }
        }
    }

    /// An online draft's game tables (DraftRoom): the host opens one for the people plus the AI drafters, guests join it,
    /// and a host left with only AI drafters plays them here. Every deck is in the engine's "draft" format.
    private var draftOnline: OnlineDraftPlay {
        OnlineDraftPlay(host: { mine, ai, others in await hostDraftTable(mine: mine, ai: ai, others: others) },
                        join: { code, mine, others in joinDraftTable(code: code, mine: mine, others: others) },
                        solo: { mine, ai in startDraftGame(mine: mine, opponents: ai) })
    }

    private func draftMatch(_ mine: AIDeck, ai: [AIDeck], others: [String]) -> ActiveMatch {
        ActiveMatch(mode: .casual, deckID: mine.id, deckName: mine.name, commander: mine.commander, colors: mine.colors.map(String.init),
                    deckBracket: mine.bracket.rawValue,
                    opponents: others.map { .init(name: $0, commander: nil, isAI: false) } + ai.map { .init(name: $0.name, commander: $0.commander, isAI: true) },
                    opponentBracket: nil, aiSkill: ai.isEmpty ? nil : 6, aiDeckID: nil, privateTable: true)
    }

    /// The host's game table: its code once open, nil when it could not open (everyone may press Ready again).
    private func hostDraftTable(mine: AIDeck, ai: [AIDeck], others: [String]) async -> String? {
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return nil }
        activeMatch = draftMatch(mine, ai: ai, others: others)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        diagnostics.beginAttempt()
        await setup.hostRelay(name: playerDisplayName, deck: mine.deckList, playerCount: others.count + 1, aiDecks: ai.map(\.deckList),
                              aiSkill: 6, deckFormat: "draft")
        guard let code = setup.multiplayer?.tableCode else {
            activeMatch = nil
            if let message = setup.errorMessage { bannerError = message }
            return nil
        }
        pendingTable = ownedPick
        showDraft = false
        pendingDraftJoin = nil
        watchDraftTable()
        return code
    }

    private func joinDraftTable(code: String, mine: AIDeck, others: [String]) {
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return }
        activeMatch = draftMatch(mine, ai: [], others: others)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        diagnostics.beginAttempt()
        pendingTable = ownedPick
        showDraft = false
        pendingDraftJoin = nil
        setup.joinRelay(code: code, name: playerDisplayName, deck: mine.deckList, deckFormat: "draft")
        watchDraftTable()
    }

    /// A draft's game table that never fills closes, so nobody waits on a menu for players who aren't coming.
    private func watchDraftTable() {
        rankedConnectTask?.cancel()
        rankedConnectTask = Task {
            try? await Task.sleep(for: .seconds(90))
            guard !Task.isCancelled, session.matchID == nil, activeMatch?.privateTable == true else { return }
            await closeChallengeTable(String(localized: "Not every drafter reached the table. Start a new draft to play."))
        }
    }

    /// Ranked: a person from the queue when one is searching near your rank, else an AI at your tier.
    private func findRankedMatch() {
        guard let deck = selectedDeck, let bracket = selectedDeckBracket,
              bracket.rawValue <= profileRecord.rank.deckLimitTier.maxDeckBracket, mayStartSolo else { return }
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return }
        profileRecord.refreshSeason()
        matchmaker.service = account.rankedQueue
        Task {
            let outcome = await matchmaker.search(protocol: relayProtocol, rankStep: profileRecord.rank.position.step,
                                                  deckBracket: bracket.rawValue)
            switch outcome {
            case .cancelled: break
            case .ai: startRankedAI(deck: deck, bracket: bracket)
            case .human(let ticket): await startRankedHuman(ticket, deck: deck, bracket: bracket)
            }
        }
    }

    private func startRankedAI(deck: DeckList, bracket: CommanderBracket) {
        let position = profileRecord.rank.position
        // The deck nearest the division's Power from the tier's bracket or lower (docs/DECK_POWER.md); by bracket if unrated.
        // The server's ticket can name the Power instead (ranked_ai_tuning), when the game starts.
        let recent = profileRecord.recentAIDecks
        let pickByPower = { (target: Double, style: DeckStyle?) -> AIDeck? in
            AIDeckPool.power.flatMap { power in
                AIDeckPool.pick(targetPower: target, maxBracket: position.tier.maxDeckBracket, avoidingCommander: deck.commander?.cardName,
                                recent: recent, closest: power.closest(tier: position.tier.rawValue), style: style)
            }
        }
        let byPower = AIDeckPool.power.flatMap { power in
            pickByPower(AIDeckPool.rankedTarget(tier: position.tier.rawValue, division: position.division, tiers: power.rankedTiers), nil)
        }
        guard let opponent = byPower ?? AIDeckPool.pick(bracket: position.opponentBracket, avoidingCommander: deck.commander?.cardName,
                                             recent: profileRecord.recentAIDecks,
                                             preconsOnly: position.tier.preconOpponentsOnly,
                                             onlyPrecons: position.tier.preconOpponentsOnly ? AIDeckPool.gentlestPrecons : nil) else { return }
        startSolo(mode: .ranked, deck: deck, deckBracket: bracket, opponent: opponent, skill: position.tier.aiSkill, repick: pickByPower)
    }

    /// The host opens a two-seat relay table and shares its code; the guest joins it. Both ready up
    /// on their own. A table that never fills hands the seat to an AI.
    private func startRankedHuman(_ ticket: RankedTicket, deck: DeckList, bracket: CommanderBracket) async {
        guard let matchID = ticket.matchId else { return startRankedAI(deck: deck, bracket: bracket) }
        activeMatch = ActiveMatch(mode: .ranked, deckID: selectedDeckID, deckName: deck.name, commander: deck.commander?.cardName,
                                  colors: selectedDeckColors, deckBracket: bracket.rawValue,
                                  opponents: [.init(name: ticket.opponent ?? String(localized: "Challenger"), commander: nil, isAI: false)],
                                  opponentBracket: nil, aiSkill: nil, aiDeckID: nil, rankedMatchID: matchID)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        diagnostics.beginAttempt()
        if ticket.isHost {
            await setup.hostRelay(name: playerDisplayName, deck: deck, playerCount: 2, aiDecks: [], aiSkill: 2)
            if let code = setup.multiplayer?.tableCode { await matchmaker.shareTable(match: matchID, code: code) }
        } else if let code = ticket.tableCode {
            setup.joinRelay(code: code, name: playerDisplayName, deck: deck)
        }
        rankedConnectTask?.cancel()
        rankedConnectTask = Task {
            try? await Task.sleep(for: .seconds(75))
            guard !Task.isCancelled, session.matchID == nil, activeMatch?.rankedMatchID == matchID else { return }
            // Nobody arrived: close the empty table and play the AI instead; nothing was ranked.
            _ = await setup.close()
            matchmaker.finish()
            activeMatch = nil
            bannerError = String(localized: "Your opponent didn't connect. An AI took the seat.")
            startRankedAI(deck: deck, bracket: bracket)
        }
    }

    /// Phones share a table only with the same engine build (the ranked queue and challenges check it).
    private var relayProtocol: String {
        String((setup.relayIdentity.map { "\($0.upstreamCommit)/\($0.catalogueHash)/\($0.adapterVersion)" } ?? "offline").prefix(200))
    }

    /// Challenges check for incoming challenges while the app is open on the menu or a lobby, and
    /// only for a player with friends: nobody else can send one.
    private var watchesChallenges: Bool {
        scenePhase == .active && account.phase == .ready && account.username != nil && !activeGame && !setup.needsLeave
            && account.friends.contains(where: \.isFriend)
    }

    /// The deck for a game against a person, or why there is none. Ranked also needs a deck your tier allows.
    private func personGameDeck(ranked: Bool) -> (deck: DeckList, bracket: CommanderBracket)? {
        guard let deck = selectedDeck, let bracket = selectedDeckBracket, mayStartSolo else {
            bannerError = String(localized: "Choose a deck and let the engine finish loading, then try again.")
            return nil
        }
        if ranked, bracket.rawValue > profileRecord.rank.deckLimitTier.maxDeckBracket {
            bannerError = String(localized: "Your deck's bracket is above what your rank allows in Ranked.")
            return nil
        }
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return nil }
        return (deck, bracket)
    }

    /// Challenges a friend from the friends list: opens a two-seat table, sends its code and waits for
    /// the answer. A ranked challenge counts like any ranked game (same tier only).
    private func challengeFriend(_ friend: String, mode: PlayMode) {
        profileRecord.refreshSeason()
        guard let picked = personGameDeck(ranked: mode == .ranked) else { return }
        let (deck, bracket) = picked
        challenges.service = account.challenges
        matchmaker.service = account.rankedQueue
        Task {
            // After the friends sheet closes.
            try? await Task.sleep(for: .milliseconds(450))
            activeMatch = ActiveMatch(mode: mode, deckID: selectedDeckID, deckName: deck.name, commander: deck.commander?.cardName,
                                      colors: selectedDeckColors, deckBracket: bracket.rawValue,
                                      opponents: [.init(name: friend, commander: nil, isAI: false)],
                                      opponentBracket: nil, aiSkill: nil, aiDeckID: nil, privateTable: true)
            rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
            challengeTarget = (friend, mode)
            diagnostics.beginAttempt()
            await setup.hostRelay(name: playerDisplayName, deck: deck, playerCount: 2, aiDecks: [], aiSkill: 2)
            guard let code = setup.multiplayer?.tableCode else { activeMatch = nil; challengeTarget = nil; return }
            let answer = await challenges.challenge(friend, mode: mode, protocol: relayProtocol,
                                                    rankStep: profileRecord.rank.position.step, tableCode: code)
            challengeTarget = nil
            switch answer {
            case .accepted(let accepted):
                activeMatch?.rankedMatchID = accepted.matchId
                watchPersonTable(friend)
            case .declined: await closeChallengeTable(String(localized: "\(friend) declined your challenge."))
            case .expired: await closeChallengeTable(String(localized: "\(friend) didn't answer your challenge."))
            case .cancelled: await closeChallengeTable(nil)
            case .failed(let code): await closeChallengeTable(FriendChallengeRules.message(for: code))
            }
        }
    }

    /// Accepts a friend's challenge and joins their table.
    private func acceptChallenge(_ challenge: FriendChallenge) {
        profileRecord.refreshSeason()
        let step = profileRecord.rank.position.step
        if challenge.isRanked, !FriendChallengeRules.mayRank(myStep: step, friendStep: challenge.challengerStep) {
            bannerError = FriendChallengeRules.message(for: "rank_mismatch")
            Task { await challenges.decline(challenge) }
            return
        }
        guard let picked = personGameDeck(ranked: challenge.isRanked) else { return }
        let (deck, bracket) = picked
        matchmaker.service = account.rankedQueue
        let friend = challenge.challenger ?? String(localized: "Friend")
        Task {
            do {
                let accepted = try await challenges.accept(challenge, protocol: relayProtocol, rankStep: step)
                guard let code = accepted.tableCode else { throw SupabaseLite.Failure(code: "challenge_closed") }
                activeMatch = ActiveMatch(mode: challenge.playMode, deckID: selectedDeckID, deckName: deck.name,
                                          commander: deck.commander?.cardName, colors: selectedDeckColors, deckBracket: bracket.rawValue,
                                          opponents: [.init(name: friend, commander: nil, isAI: false)],
                                          opponentBracket: nil, aiSkill: nil, aiDeckID: nil, rankedMatchID: accepted.matchId,
                                          privateTable: true)
                rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
                diagnostics.beginAttempt()
                setup.joinRelay(code: code, name: playerDisplayName, deck: deck)
                watchPersonTable(friend)
            } catch {
                bannerError = FriendChallengeRules.message(for: SupabaseLite.code(of: error))
            }
        }
    }

    /// A challenge table that never starts closes after a while; nothing is recorded.
    private func watchPersonTable(_ friend: String) {
        rankedConnectTask?.cancel()
        rankedConnectTask = Task {
            try? await Task.sleep(for: .seconds(75))
            guard !Task.isCancelled, session.matchID == nil, activeMatch?.privateTable == true else { return }
            await closeChallengeTable(String(localized: "\(friend) didn't connect. Try the challenge again."))
        }
    }

    private func closeChallengeTable(_ message: String?) async {
        _ = await setup.close()
        activeMatch = nil
        if let message { bannerError = message }
    }

    // MARK: Guided first game

    /// The guided first game: Token Triumph against Grave Danger at skill 1, casual, with the
    /// coach on. It uses its own decks, so the player's chosen deck and settings stay as they are.
    private func startGuidedGame() {
        guard let precon = PreconCatalog.all.first(where: { $0.id == GuidedGameSetup.playerPreconID }),
              let opponent = AIDeckPool.deck(id: GuidedGameSetup.opponentDeckID) else { return }
        diagnostics.beginAttempt()
        let name = (try? OnDeviceSetupModel.playerName(playerDisplayName)) ?? String(localized: "You")
        GuidedGameLaunch.begin(in: MagicMobilePreferences.current)
        HowToPlayLaunch.markSeen(in: MagicMobilePreferences.current)
        guidedGame = true; guidedTip = nil
        lobby = nil; showSetup = false
        activeMatch = ActiveMatch(mode: .casual, deckID: GuidedGameSetup.playerDeckID, deckName: precon.name,
                                  commander: precon.commander, colors: precon.colors.map(String.init),
                                  deckBracket: CommanderBracket.battlecruiser.rawValue,
                                  opponents: [.init(name: opponent.name, commander: opponent.commander, isAI: true)],
                                  opponentBracket: opponent.bracket.rawValue, aiSkill: GuidedGameSetup.aiSkill, aiDeckID: opponent.id)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        Task {
            await setup.startAI(name: name, deck: precon.deckList, aiDecks: [opponent.deckList], aiSkill: GuidedGameSetup.aiSkill,
                                deckID: GuidedGameSetup.playerDeckID, aiDeckIDs: [opponent.id],
                                startingPlayerMode: aiStartingPlayerMode, mode: .casual,
                                deckBracket: CommanderBracket.battlecruiser.rawValue)
            if session.matchID == nil { activeMatch = nil; endGuidedGame() }
        }
    }

    // MARK: Lessons

    /// A lesson (Lessons.swift): the recorded game on the real board, with Maren's notes. Nothing is saved or counted.
    private func startLesson(_ id: String) {
        guard let info = LessonCatalog.all.first(where: { $0.id == id }) else { return }
        let script: LessonScript
        do { script = try LessonScript.load(id: id) } catch { setup.errorMessage = error.localizedDescription; return }
        HowToPlayLaunch.markSeen(in: MagicMobilePreferences.current)
        endGuidedGame()
        let run = LessonRun(script: info, defaults: MagicMobilePreferences.current)
        run.refresh = { [session] in Task { try? await session.refresh() } }
        lessonRun = run
        lobby = nil; showSetup = false
        activeMatch = nil; rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        Task {
            await setup.startLesson(script, run: run)
            if session.matchID == nil { lessonRun = nil }
        }
    }

    /// The next lesson, or after the last one the guided game.
    private func nextLesson() {
        guard let run = lessonRun else { return }
        let next = LessonCatalog.next(after: run.script.id)
        Task {
            guard await setup.close() else { return }
            selectedCard = nil; inspectedCard = nil; zone = nil
            lessonRun = nil
            if let next { startLesson(next.id) } else { startGuidedGame() }
        }
    }

    /// Back to the lessons.
    private func finishLesson() {
        Task {
            guard await setup.close() else { return }
            selectedCard = nil; inspectedCard = nil; zone = nil
            lessonRun = nil
            showHowToPlay = true
        }
    }

    /// Each snapshot may bring the next note, or retire the one on screen.
    private func advanceGuidedTip(_ snapshot: GameSnapshot?) {
        guard guidedGame, let snapshot else { return }
        let defaults = MagicMobilePreferences.current
        let step = GuidedGameCoach.advance(current: guidedTip, snapshot: snapshot, shown: GuidedGameLaunch.shownTips(in: defaults))
        if let shown = step.newlyShown { GuidedGameLaunch.remember(shown, in: defaults) }
        if step.current != guidedTip { guidedTip = step.current }
        if snapshot.isCompleted { GuidedGameLaunch.end(in: defaults) }
    }

    /// Turn off tips: the game plays on without the coach.
    private func endGuidedTips() {
        guidedTip = nil
        guidedGame = false
        GuidedGameLaunch.end(in: MagicMobilePreferences.current)
    }

    private func endGuidedGame() {
        guard guidedGame else { return }
        endGuidedTips()
    }

    private func answerGuidedWelcome() {
        GuidedGameLaunch.markWelcomeSeen(in: MagicMobilePreferences.current)
        HowToPlayLaunch.markSeen(in: MagicMobilePreferences.current)
        showGuidedWelcome = false
    }

    /// The welcome's main button: the first lesson (the guided game follows the last one).
    private func playGuidedFromWelcome() {
        answerGuidedWelcome()
        if let first = LessonCatalog.all.first { startLesson(first.id) } else { startGuidedGame() }
    }

    /// The slideshow opens once the welcome has slid away, straight into the table's tutorial.
    private func readHowToPlayFromWelcome() {
        answerGuidedWelcome()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            howToPlayOpensTable = true
            showHowToPlay = true
        }
    }

    /// `repick`: a ranked game's AI deck for the Power its server ticket names (ranked_ai_tuning), and for the player's own
    /// deck when the ticket asks for one that answers it.
    private func startSolo(mode: PlayMode, deck: DeckList, deckBracket: CommanderBracket, opponent: AIDeck, skill: Int, level: String? = nil,
                           repick: ((Double, DeckStyle?) -> AIDeck?)? = nil) {
        diagnostics.beginAttempt()
        do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
        catch { setup.errorMessage = error.localizedDescription; return }
        activeMatch = ActiveMatch(mode: mode, deckID: selectedDeckID, deckName: deck.name, commander: deck.commander?.cardName,
                                  colors: selectedDeckColors, deckBracket: deckBracket.rawValue,
                                  opponents: [.init(name: opponent.name, commander: opponent.commander, isAI: true)],
                                  opponentBracket: opponent.bracket.rawValue, aiSkill: skill, aiDeckID: opponent.id, level: level)
        rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        // The season pass's third reward: you choose the table in Quick Match and Ranked, the deck's own first.
        if let own = deckOwnTable { pendingTable = own }
        else if pendingTable == nil, mode == .quick || mode == .ranked { pendingTable = ownedPick }
        if mode == .ranked { profileRecord.beginRankedAIGame(ticket: nil) }
        Task {
            // The server's ticket for a ranked game, so its result counts there too; its seed deals this game.
            var seed: Int64?
            var foe = opponent, aiSkill = skill
            var mistakes: Int?
            if mode == .ranked {
                let ticket = await account.startRankedAIGame(deckBracket: deckBracket.rawValue)
                profileRecord.beginRankedAIGame(ticket: ticket?.id, seeded: ticket != nil)
                seed = ticket?.seed
                // The server tunes the AI without an app build: its skill, mistakes and the deck's Power.
                if let tuned = ticket?.ai {
                    var style: DeckStyle?
                    if tuned.counter { style = await DeckStyleStore.style(of: deck) }
                    foe = repick?(tuned.power, style) ?? opponent
                    aiSkill = tuned.skill; mistakes = tuned.mistakePercent
                    activeMatch = ActiveMatch(mode: mode, deckID: selectedDeckID, deckName: deck.name, commander: deck.commander?.cardName,
                                              colors: selectedDeckColors, deckBracket: deckBracket.rawValue,
                                              opponents: [.init(name: foe.name, commander: foe.commander, isAI: true)],
                                              opponentBracket: foe.bracket.rawValue, aiSkill: aiSkill, aiDeckID: foe.id, aiMistakes: mistakes)
                }
            }
            // Before the engine takes its memory, and only for a deck that is new or changed.
            if AppConfigStore.shared.current.isOn("gameFacts", default: false) { _ = await DeckStyleStore.style(of: deck) }
            await setup.startAI(name: playerDisplayName, deck: deck, aiDecks: [foe.deckList], aiSkill: aiSkill,
                                deckID: selectedDeckID, aiDeckIDs: [foe.id],
                                startingPlayerMode: mode.startingPlayerMode(preference: aiStartingPlayerMode),
                                mode: mode, deckBracket: deckBracket.rawValue, seed: seed, aiMistakePercent: mistakes)
            if session.matchID == nil { activeMatch = nil; pendingTable = nil }
        }
    }

    /// A saved Quick Match or Ranked game picks up its context again.
    private func resumedMatch(_ saved: GameResumeSetup, deckName: String) -> ActiveMatch? {
        guard let raw = saved.mode, let mode = PlayMode(rawValue: raw) else { return nil }
        let foes = saved.aiDeckIDs.compactMap(AIDeckPool.deck(id:))
        return ActiveMatch(mode: mode, deckID: saved.deckID, deckName: deckName, commander: selectedDeck?.commander?.cardName,
                           colors: selectedDeckColors, deckBracket: saved.deckBracket ?? selectedDeckBracket?.rawValue ?? 2,
                           opponents: foes.map { .init(name: $0.name, commander: $0.commander, isAI: true) },
                           opponentBracket: foes.first?.bracket.rawValue, aiSkill: saved.aiSkill, aiDeckID: foes.first?.id)
    }

    /// Records a finished game once: every game goes into the profile, ranked games move the ladder.
    /// The AI thinks for half as long in games this phone's engine runs (Caleb, 2026-12-30: "the AI opponent takes a while
    /// sometimes"; one search ran four seconds and its memory reached 2.6 GB). Never ranked, where the AI is the same for
    /// everyone, or online. It was only for a hot phone before.
    private func updateDevicePace() {
        session.devicePaceHot = activeGame && !setup.usingMultiplayer && activeMatch?.mode != .ranked && lessonRun == nil
    }

    private func recordFinishedGameIfNeeded() {
        guard lessonRun == nil, let snapshot = session.snapshot, snapshot.isCompleted || session.isOverForSeat else { return }
        var match = activeMatch ?? casualMatch(snapshot)
        guard let current = match, !current.recorded else { return }
        let winners = snapshot.winnerPlayerIds ?? []
        let outcome: RankOutcome = winners.contains(snapshot.viewerID) ? .win
            : (snapshot.isCompleted && winners.isEmpty ? .draw : .loss)
        match?.recorded = true
        activeMatch = match
        // The engine's game record first (solo games, before the match is destroyed), so a ranked result goes with it.
        Task {
            let file = await setup.finishedGameRecord().flatMap(profileRecord.keepGameRecord)
            saveResult(current, outcome: outcome, turns: snapshot.turn, snapshot: snapshot, gameRecordFile: file)
        }
    }

    /// Leaving a ranked game before it ends counts as a loss.
    private func recordAbandonedRankedGame() {
        guard var match = activeMatch, match.mode == .ranked, !match.recorded, session.matchID != nil else { return }
        saveResult(match, outcome: .loss, turns: session.snapshot?.turn ?? 0, snapshot: session.snapshot, left: true)
        match.recorded = true
        activeMatch = match
    }

    private func saveResult(_ match: ActiveMatch, outcome: RankOutcome, turns: Int, snapshot: GameSnapshot?, gameRecordFile: String? = nil, left: Bool = false) {
        let colors = match.colors.isEmpty ? PlayerStats.colors(manaCost: snapshot?.human?.zones.command.first?.card.manaCost) : match.colors
        let doubleWeekends = AppConfigStore.shared.current.isOn("doubleWeekends")
        passGain = SeasonPass.gain(before: SeasonPass.progress(profileRecord.matches, doubleWeekends: doubleWeekends).points, outcome: outcome,
                                   date: Date(), doubleWeekends: doubleWeekends)
        let change = profileRecord.record(mode: match.mode, outcome: outcome, opponents: match.opponents, opponentBracket: match.opponentBracket,
                                   aiSkill: match.aiSkill, deckID: match.deckID, deckName: match.deckName, commander: match.commander,
                                   colors: colors, deckBracket: match.deckBracket, turns: turns,
                                   durationSeconds: gameStartedAt.map { Int(Date().timeIntervalSince($0)) }, aiDeckID: match.aiDeckID,
                                   engineMatchID: session.matchID, gameRecordFile: gameRecordFile, facts: facts(match, outcome: outcome, snapshot: snapshot, left: left))
        rankChange = change
        rankNote = nil
        draftPrize = PackDraft.finishGame(deckID: match.deckID, won: outcome == .win, MagicMobilePreferences.current)
        let rankedMatchID = match.rankedMatchID, ranked = match.mode == .ranked
        let recordedID = ranked ? profileRecord.matches.first?.id : nil
        Task { [account] in
            if let rankedMatchID { await matchmaker.report(match: rankedMatchID, outcome: outcome) }
            // The server keeps score: send the result and take its standing (the phone's own count shows meanwhile),
            // then upload the game so its rank history point is the standing after it.
            if ranked { await account.afterRefresh?() }
            // The server's word replaces the phone's guess on the result screen still showing this game.
            if let recordedID, rankChange == change, let settled = profileRecord.matches.first(where: { $0.id == recordedID }) {
                rankChange = settled.rankChange
                rankNote = settled.rankNote
            }
        }
        if let change, [.divisionUp, .divisionDown, .tierUp, .tierDown, .placed].contains(change.kind) {
            // After the result screen's own reveal.
            Task { try? await Task.sleep(for: .milliseconds(1500)); if rankChange == change { ceremony = change } }
        }
    }

    /// What this game says about how it plays; nothing while the server's switch is off.
    private func facts(_ match: ActiveMatch, outcome: RankOutcome, snapshot: GameSnapshot?, left: Bool) -> GameFacts? {
        guard AppConfigStore.shared.current.isOn("gameFacts", default: false) else { return nil }
        var facts = gameWatch.facts(snapshot, outcome: outcome, left: left)
        facts.build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")
        facts.level = match.level
        if let id = match.aiDeckID {
            facts.aiDeck = id; facts.deckFile = AIDeckPool.revision; facts.aiPower = AIDeckPool.power?.decks[id]; facts.aiMistakes = match.aiMistakes
        }
        if match.deckID == selectedDeckID, let deck = selectedDeck { facts.style = DeckStyleStore.kept(deck) }
        return facts
    }

    /// A custom-table game, recorded for the profile only.
    private func casualMatch(_ snapshot: GameSnapshot) -> ActiveMatch? {
        guard let deck = selectedDeck else { return nil }
        let foes = snapshot.players.filter { !snapshot.isViewer($0.playerId) }.map { player in
            MatchRecord.Opponent(name: player.displayName ?? String(localized: "Opponent"), commander: player.zones.command.first?.card.name,
                                 isAI: !setup.usingMultiplayer)
        }
        return ActiveMatch(mode: .casual, deckID: selectedDeckID, deckName: deck.name, commander: deck.commander?.cardName,
                           colors: selectedDeckColors, deckBracket: selectedDeckBracket?.rawValue ?? 2, opponents: foes,
                           opponentBracket: nil, aiSkill: setup.usingMultiplayer ? nil : aiSkill, aiDeckID: nil)
    }

    private var downloadDecks: [NativeDownloadDeck] {
        PreconCatalog.all.map { NativeDownloadDeck(id: "precon:\($0.id)", deck: $0.deckList) }
        + AIDeckPool.bracketDecks.map { NativeDownloadDeck(id: $0.playerDeckID, deck: $0.deckList) }
        + library.decks.map { NativeDownloadDeck(id: "local:\($0.id)", deck: $0.deckList) }
    }

    /// Your own table against the AI, on the Play page: who sits at it, how well they play, who goes first.
    private var customTable: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Opponents")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            setupSeats.padding(.bottom, 14)
            if account.username == nil { setupNamePlate.padding(.bottom, 14) }
            setupSkill.padding(.bottom, 4)
            PlayFirstRow(choice: $aiStartingPlayerMode).disabled(setup.isBusy)
            ArenaTableRow()
            setupRecovery.padding(.top, 12)
        }
    }

    /// Only a deck XMage won't accept says so, with the way to its cards.
    private var deckCheck: some View {
        OnDeviceSetupDeckDetails(deckID: selectedDeckID, deck: selectedDeck, resolver: setup.deckResolver, startIssues: setup.startIssues) { cards in
            studioFocus = DeckStudioPlaySelection.FixRequest(deckID: selectedDeckID, cards: cards); openDecks()
        }
        .disabled(setup.isBusy || setup.needsLeave)
    }

    private var mayStartCustom: Bool {
        validName && selectedDeck != nil && aiPrecons.count == opponentCount && setup.identity != nil && !setup.isBusy && !setup.needsLeave
    }

    /// A table with people: its code, who is here, what it asks for, and Ready. Your deck's art stands over it.
    private var setupContent: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < proxy.size.height, box = selectedDeckBox
            let mayChange = !setup.isBusy && (!setup.needsLeave || editableInRoom)
            ZStack {
                PlayScaffold(compact: compact, art: PlayHeroArt(commander: box?.commander, colors: box?.colors ?? []),
                             back: setup.isBusy || setup.needsLeave ? nil : { showSetup = false; playTab = playOnline ? .tables : .find; openPlayPanel() },
                             stage: LookStageModel(art: PlayHeroArt(commander: box?.commander, colors: box?.colors ?? []),
                                                   deck: box.map { LookDeckTileModel(name: $0.name, commander: $0.commander, colors: $0.colors, bracket: selectedDeckBracket) },
                                                   name: box?.name ?? String(localized: "Choose a deck"), explain: selectedDeckBracket == nil ? nil : { showBracketSheet = true },
                                                   change: mayChange ? { roomChoosesDeck = true } : nil)) {
                    PlayDeckTitle(name: box?.name, colors: box?.colors ?? [], bracket: selectedDeckBracket, explain: { showBracketSheet = true },
                                  change: mayChange ? { roomChoosesDeck = true } : nil)
                } words: { EmptyView() } options: {
                    deckCheck
                    if playWithFriends { setupFriendsTable } else { customTable }
                    if account.username == nil && playWithFriends { setupNamePlate }
                    if playWithFriends { ArenaTableRow().padding(.top, 14); setupRecovery.padding(.top, 14) }
                } foot: { setupStartBar }
                if roomChoosesDeck {
                    PlayDeckChooser(sections: deckBoxSections, selected: $selectedDeckID, compact: compact, newDeck: setup.needsLeave ? nil : { roomChoosesDeck = false; openDecks() },
                                    close: { roomChoosesDeck = false })
                        .transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(2)
                }
            }
            .animation(.spring(response: 0.36, dampingFraction: 0.9), value: roomChoosesDeck)
        }
    }

    /// Until you sign in your name can be written here.
    private var setupNamePlate: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Player name", text: $playerDisplayName)
                .textContentType(.nickname).autocorrectionDisabled().textFieldStyle(.plain)
                .font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text)
                .accessibilityIdentifier("ondevice.playerName")
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.gold.opacity(0.45)).frame(height: 1) }
            // Only a name that can't be used says why.
            if !validName { setupNote("Choose a name with 1–24 characters.") }
        }
        .padding(.top, 14)
    }

    private var setupSkill: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(String(localized: "AI skill")).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                Spacer()
                Text("\(aiSkill)").font(ArenaMenuStyle.title(20)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
            }
            ArenaSlider(value: Binding(get: { Double(aiSkill) }, set: { aiSkill = min(10, max(1, Int($0.rounded()))) }),
                        range: 1...10, label: "AI skill", identifier: "onDevice.aiSkill", valueText: "AI skill: \(aiSkill)")
                .disabled(setup.isBusy || setup.needsLeave)
        }
    }

    @ViewBuilder private var setupRecovery: some View {
        if setup.needsLeave {
            Button(setup.closeFailed ? String(localized: "Try closing again") : String(localized: "Leave the table"), role: .destructive) { confirmLeave = true }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true)).accessibilityIdentifier("setup.leave")
                .disabled(setup.isBusy || session.isWorking)
        }
        if setup.identity == nil {
            Button("Retry loading local catalogue") { setup.prepare() }
                .buttonStyle(ArenaPillButtonStyle())
        }
        if diagnostics.report != nil {
            Button("Engine error report") { showDiagnostics = true }
                .buttonStyle(ArenaPillButtonStyle())
                .accessibilityIdentifier("ondevice.diagnostics")
        }
    }

    /// Online and Game Center: the table code or the room, and the people at the table.
    @ViewBuilder private var setupFriendsTable: some View {
        if !(playOnline && setup.multiplayer?.isRelayTable == true) {
            TavernPicker(title: "Human players", selection: $playerCount,
                         sections: [.init(options: (2...4).map { ("\($0) players", $0) })])
                .disabled(setup.isBusy || setup.needsLeave)
        }
        if playOnline {
            RelayTablePanel(multiplayer: setup.multiplayer, code: $relayJoinCode, mayEnter: mayStart && !setup.needsLeave,
                            locked: setup.isBusy || setup.needsLeave,
                            aiCount: gameCenterAICountBinding, maxAI: max(0, 4 - playerCount),
                            aiDeckSelection: aiDeckSelection, aiSkill: $aiSkill,
                            deckName: selectedDeck?.name, localCommander: selectedDeck?.commander?.cardName,
                            host: {
                                guard let deck = selectedDeck else { return }
                                lobbyHost = nil
                                Task { await setup.hostRelay(name: playerDisplayName, deck: deck, playerCount: playerCount,
                                                             aiDecks: gameCenterAIDecks, aiSkill: aiSkill) }
                            },
                            join: { code in
                                guard let deck = selectedDeck else { return }
                                lobbyHost = nil
                                joinedTable = nil
                                setup.joinRelay(code: code, name: playerDisplayName, deck: deck)
                            },
                            ready: {
                                guard let deck = selectedDeck else { return }
                                setup.readyForMatch(name: playerDisplayName, deck: deck)
                            },
                            mayList: activeMatch?.isPersonTable != true, hosted: $hostChoice, joined: joinedTable,
                            refusal: tableRefusal, playWhileWaiting: playWhileWaiting)
        } else {
            TavernStepper(title: "AI opponents: \(gameCenterAICount)", value: gameCenterAICountBinding,
                          range: 0...max(0, 4 - playerCount), identifier: "ondevice.gameCenterAI.count")
                .disabled(setup.isBusy || setup.needsLeave)
            ForEach(0..<gameCenterAICount, id: \.self) { index in
                TavernPicker(title: "AI \(index + 1) deck", selection: aiDeckSelection(index),
                             sections: aiDeckPickerSections,
                             identifier: "ondevice.gameCenterAI.deck.\(index + 1)")
                    .disabled(setup.isBusy || setup.needsLeave)
            }
            if gameCenterAICount > 0 {
                TavernStepper(title: "AI skill: \(aiSkill)", value: $aiSkill, range: 1...10)
                    .disabled(setup.isBusy || setup.needsLeave)
            }
            setupNote("Every player needs the same app version and must keep the app open during the match.")
            if let room = setup.multiplayer?.room {
                MatchRoomView(room: room, deckName: selectedDeck?.name,
                              localCommander: selectedDeck?.commander?.cardName) {
                    guard let deck = selectedDeck else { return }
                    setup.readyForMatch(name: playerDisplayName, deck: deck)
                }
            }
            if setup.multiplayer?.isAuthenticated != true {
                Button("Sign in to Game Center") { setup.multiplayer?.authenticate() }
                    .buttonStyle(ArenaPillButtonStyle())
                    .disabled(setup.multiplayer == nil || setup.isBusy || setup.needsLeave)
            }
        }
    }

    /// The AI seats as deck boxes: tap one for its deck, its × empties it, and a + seat adds an opponent.
    private var setupSeats: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(0..<min(3, max(1, opponentCount)), id: \.self) { index in
                    setupSeat(index)
                }
                if opponentCount < 3 {
                    Button { addAISeat() } label: {
                        // The box is the seat; its name plate and the "+" say enough (no captions under them).
                        ArenaNewDeckTile(width: 104)
                    }
                    .buttonStyle(BrandPressStyle())
                    .accessibilityLabel(String(localized: "Add an AI opponent"))
                    .accessibilityIdentifier("ondevice.aiSeat.add")
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .disabled(setup.isBusy || setup.needsLeave)
    }

    private func setupSeat(_ index: Int) -> some View {
        let deck = AIDeckPool.deck(id: aiDeckSelection(index).wrappedValue)
        return VStack(spacing: 4) {
            TavernMenu(arrowEdge: .top, scrollHeight: 420, scrollAnchor: AnyHashable(aiDeckSelection(index).wrappedValue)) {
                ForEach(Array(aiDeckPickerSections.enumerated()), id: \.offset) { _, section in
                    if let heading = section.title { ArenaCaps(text: heading, size: 9.5).padding(.top, 4) }
                    ForEach(Array(section.options.enumerated()), id: \.offset) { _, option in
                        TavernMenuItem(title: option.label, systemImage: option.value == aiDeckSelection(index).wrappedValue ? "checkmark" : nil) {
                            aiDeckSelection(index).wrappedValue = option.value
                        }
                        .id(AnyHashable(option.value))
                    }
                }
            } label: {
                ArenaDeckTile(deck: ArenaDeckBoxModel(id: deck?.id ?? "seat-\(index)", name: deck?.name ?? String(localized: "Choose a deck"),
                                                     commander: deck?.deckList.commander?.cardName,
                                                     colors: deck.map { $0.colors.map(String.init) } ?? [],
                                                     subtitle: deck?.bracket.name ?? ""),
                             width: 104)
            }
            .accessibilityLabel("AI \(index + 1) deck, \(deck?.name ?? "Choose")")
            .accessibilityIdentifier("ondevice.aiDeck.\(index + 1)")
        }
        .overlay(alignment: .topTrailing) {
            if opponentCount > 1 {
                Button { removeAISeat(index) } label: {
                    Image(sign: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(LookSkin.look == .today ? ArenaMenuStyle.onArt : ArenaMenuStyle.text)
                        .frame(width: 20, height: 20)
                        .background {
                            if LookSkin.look == .today {
                                Circle().fill(Color.black.opacity(0.85)).overlay(Circle().strokeBorder(ArenaGlass.hairline, lineWidth: 0.8))
                            } else { LookWell(round: true) }
                        }
                        .frame(width: 34, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: 10, y: -10)
                .accessibilityLabel(String(localized: "Remove AI \(index + 1)"))
                .accessibilityIdentifier("ondevice.aiSeat.remove.\(index + 1)")
            }
        }
    }

    /// A seat comes back with the deck it last had; an empty one gets a precon.
    private func addAISeat() {
        guard opponentCount < 3 else { return }
        let index = opponentCount
        if AIDeckPool.deck(id: aiDeckSelection(index).wrappedValue) == nil {
            let taken = Set((0..<index).map { aiDeckSelection($0).wrappedValue })
            aiDeckSelection(index).wrappedValue = (PreconCatalog.all.map(\.id).first { !taken.contains($0) }) ?? aiPreconID
        }
        opponentCount = index + 1
    }

    /// Empties a seat; its deck waits just past the remaining seats, so adding a seat brings it back.
    private func removeAISeat(_ index: Int) {
        guard opponentCount > 1, index < opponentCount else { return }
        var ids = [aiPreconID, aiPrecon2ID, aiPrecon3ID]
        let removed = ids.remove(at: index)
        ids.insert(removed, at: opponentCount - 1)
        aiPreconID = ids[0]; aiPrecon2ID = ids[1]; aiPrecon3ID = ids[2]
        opponentCount -= 1
    }

    /// What the table is doing, and Start (or Find players); a table with people is started by everyone's Ready.
    @ViewBuilder private var setupStartBar: some View {
        let status = setup.status == "Choose your deck and players." ? "" : setup.status
        if !status.isEmpty { Text(status).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(2).multilineTextAlignment(.center) }
        if !playWithFriends {
            Button(String(localized: "Play")) { startAI() }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 24)).frame(height: 58).disabled(!mayStart).accessibilityLabel("Start game")
        } else if !playOnline {
            Button(String(localized: "Find players")) { startMatchmaking() }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 22)).frame(height: 58)
                .disabled(!mayStart || setup.multiplayer?.isAuthenticated != true).accessibilityLabel("Find players")
        }
    }

    private func setupNote(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A session error stays up until updates resume or it is dismissed: polling has stopped, and a
    /// board that only says "waiting" reads as frozen.
    private var stickySessionError: String? {
        guard activeGame, let message = session.errorMessage, message != dismissedSessionError else { return nil }
        return message
    }

    @ViewBuilder
    private var recoveryBanner: some View {
        let message = bannerError ?? stickySessionError
        if setup.isBusy || message != nil ||
            (activeGame && (session.snapshot == nil || !setup.canUseSession)) {
            VStack(alignment: .leading, spacing: 10) {
                if setup.isBusy {
                    HStack(spacing: 8) {
                        ProgressView().tint(TavernPalette.parchment)
                        Text(setup.status)
                    }
                }
                if let message {
                    HStack(alignment: .top) {
                        Text(message).lineLimit(3)
                        Spacer(minLength: 8)
                        Button {
                            if message == session.errorMessage { dismissedSessionError = message }
                            bannerError = nil
                        } label: { TavernSealLabel() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss notification")
                        .accessibilityIdentifier("ondevice.dismissNotification")
                    }
                } else if activeGame && !setup.canUseSession {
                    Text(setup.liveStatus)
                    // Everyone still at the table may vote to go on without a player who is away (TableLeaveRules).
                    if let vote = setup.multiplayer?.continueVote {
                        Button(vote.voted ? String(localized: "Waiting for the others (\(vote.voters.count)/\(vote.needed))")
                               : TableLeaveRules.buttonTitle(vote)) { setup.multiplayer?.voteToContinue() }
                            .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                            .disabled(vote.voted)
                            .accessibilityIdentifier("ondevice.continueWithout")
                    }
                } else if activeGame && session.snapshot == nil {
                    Text("Waiting for the first game update.")
                }
                if activeGame {
                    HStack(spacing: 8) {
                        Button("Refresh", action: refresh).disabled(!setup.canUseSession)
                            .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                        if session.pendingActionID != nil {
                            Button("Retry response") { Task { await setup.perform { try await session.retryPending() } } }
                                .disabled(!setup.canUseSession)
                                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                        }
                        Button(setup.closeFailed ? "Retry closing" : "Leave") {
                            if setup.closeFailed { closeGame() } else { confirmLeave = true }
                        }
                        .buttonStyle(ArenaButtonStyle(kind: .danger, compact: true))
                    }
                    .disabled(setup.isBusy || session.isWorking)
                }
                if message != nil && diagnostics.report != nil {
                    Button("Review engine error report") { showDiagnostics = true }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                        .accessibilityIdentifier("ondevice.failureReport")
                }
            }
            .font(ArenaMenuStyle.font(15, .semibold))
            .foregroundStyle(TavernPalette.parchment)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TavernPanelChrome(tavern: true))
            .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    /// Sends one freeze incident with the phone's crash and hang summaries (docs/FREEZE_LOG.md), only when the player chose to.
    private func sendFreezeReport(_ incident: FreezeIncident) async {
        let sections = [FreezeLog.text(incident), OnDeviceSystemReports.section(OnDeviceSystemReports.load(directory: OnDeviceDiagnostics.defaultDirectory))]
        let sent = await account.sendDiagnostic(kind: incident.kind, report: sections.compactMap { $0 }.joined(separator: "\n\n"))
        if sent { FreezeLog.shared.markSent(incident.id) }
        freezeResult = sent ? String(localized: "Report sent. Thank you.") : String(localized: "Couldn't send the report. It will ask again next time.")
    }

    /// The game menu's Report a freeze: record this moment with the game around it, then send it.
    private func reportFreezeNow() {
        session.refreshFreezeContext()
        let id = FreezeLog.shared.record(kind: "reported", extra: FreezeDevice.summary(foreground: scenePhase == .active))
        guard let incident = FreezeLog.shared.incidents.first(where: { $0.id == id }) else { return }
        Task { await sendFreezeReport(incident) }
    }

    private func startAI() {
        diagnostics.beginAttempt()
        guard let deck = selectedDeck, aiPrecons.count == opponentCount else { return }
        activeMatch = nil; rankChange = nil; rankNote = nil; passGain = nil; draftPrize = nil
        pendingTable = deckOwnTable ?? tablePick
        let opponentDecks = aiPrecons.map(\.deckList)
        Task {
            do { playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName) }
            catch { setup.errorMessage = error.localizedDescription; pendingTable = nil; return }
            await setup.startAI(name: playerDisplayName, deck: deck, aiDecks: opponentDecks, aiSkill: aiSkill,
                                deckID: selectedDeckID, aiDeckIDs: aiPrecons.map(\.id),
                                startingPlayerMode: aiStartingPlayerMode)
            if session.matchID == nil { pendingTable = nil }
        }
    }

    /// The engine error report, on an Arena panel.
    private var diagnosticSheet: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: String(localized: "Engine error report"), closeIdentifier: "diagnostics.close")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Only the latest engine error report is kept on this phone, excluded from backups. Error text may contain private card information. Nothing is uploaded automatically; review it before sharing.")
                    if let error = diagnostics.errorMessage { Text(error).foregroundStyle(ArenaMenuStyle.loss) }
                    if let report = diagnostics.report {
                        Text(diagnostics.isHistorical ? "Saved report from an earlier session" : "Latest local incident")
                            .font(ArenaMenuStyle.font(15, .bold))
                        ShareLink(item: report) { Label("Share report", sign: "square.and.arrow.up") }
                            .accessibilityIdentifier("ondevice.shareReport")
                    }
                    if diagnostics.report != nil || diagnostics.errorMessage != nil {
                        Button("Delete saved report", role: .destructive) { confirmDeleteReport = true }
                    }
                    if let report = diagnostics.report {
                        Text(report).font(.board(11, design: .monospaced)).foregroundStyle(ArenaMenuStyle.dim).textSelection(.enabled)
                    } else if diagnostics.errorMessage == nil {
                        Text("No engine exception has been captured yet. Try starting the match again, then return here if it stops.")
                    }
                    // Developer replays (scripts/dev/replay_record.sh): the record shows every hand and library order.
                    if let latest = profileRecord.gameRecordFiles().first {
                        Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.4)
                        Text("Your last game's record lists every decision so it can be replayed on a computer. It shows your hands and library order.")
                            .font(ArenaMenuStyle.font(.plate(12), .medium))
                        ShareLink(item: latest) { Label("Share last game record", sign: "square.and.arrow.up") }
                            .accessibilityIdentifier("ondevice.shareGameRecord")
                    }
                    // Memory peak and heat per game, to compare builds on this phone. Nothing about cards or players.
                    if let performance = GamePerformanceLog.section(GamePerformanceLog.shared.entries) {
                        Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.4)
                        Text("Recent games' memory and heat, to compare app versions on this phone.").font(ArenaMenuStyle.font(.plate(12), .medium))
                        ShareLink(item: performance) { Label("Share game performance", sign: "square.and.arrow.up") }
                            .accessibilityIdentifier("ondevice.sharePerformance")
                        Text(performance).font(.board(11, design: .monospaced)).foregroundStyle(ArenaMenuStyle.dim).textSelection(.enabled)
                    }
                }
                .font(ArenaMenuStyle.font(14, .medium))
                .tint(ArenaMenuStyle.gold)
                .padding(16)
            }
            .task { await setup.captureDiagnostics(in: diagnostics) }
            .tavernConfirmation(active: false, title: "Delete the local engine report?",
                                message: "This removes the saved report and its in-memory copy. Reports you already shared are not removed.",
                                isPresented: $confirmDeleteReport,
                                actions: [TavernDialogAction(title: "Delete report", destructive: true) { Task { await setup.clearDiagnostics(in: diagnostics) } }])
        }
    }

    private func startMatchmaking() {
        guard let deck = selectedDeck else { return }
        do {
            playerDisplayName = try OnDeviceSetupModel.playerName(playerDisplayName)
            diagnostics.beginAttempt()
            try setup.startMatchmaking(name: playerDisplayName, deck: deck, playerCount: playerCount,
                                      aiDecks: gameCenterAIDecks, aiSkill: aiSkill)
        } catch { setup.errorMessage = error.localizedDescription }
    }

    private func refresh() {
        Task { await setup.perform { try await session.refresh(); setup.updateSessionForeground() } }
    }

    private func restoreSetupPreferences() {
        let selected = OnDeviceSetupPreferences.normalize(
            .init(deckID: selectedDeckID, aiDeckID: aiPreconID, aiOpponents: opponentCount,
                  humanPlayers: playerCount, friends: playWithFriends, aiSkill: OnDeviceSetupPreferences.readAISkill(from: MagicMobilePreferences.current)),
            deckIDs: allDeckIDs,
            aiDeckIDs: AIDeckPool.all.map(\.id)
        )
        selectedDeckID = selected.deckID; aiPreconID = selected.aiDeckID
        let aiIDs = OnDeviceSetupPreferences.normalizedAIDeckIDs([aiPreconID, aiPrecon2ID, aiPrecon3ID], available: AIDeckPool.all.map(\.id))
        aiPrecon2ID = aiIDs[1]; aiPrecon3ID = aiIDs[2]
        opponentCount = selected.aiOpponents; playerCount = selected.humanPlayers
        aiSkill = selected.aiSkill
    }

    private func requestLeave() {
        guard !setup.isBusy, !session.isWorking else { return }
        confirmLeave = true
    }

    private func closeGame() {
        recordAbandonedRankedGame()
        Task {
            if await setup.close() {
                endGuidedGame()
                lessonRun = nil
                selectedCard = nil; inspectedCard = nil; zone = nil
                activeMatch = nil; rankChange = nil; ceremony = nil
                matchmaker.finish(); rankedConnectTask?.cancel()
            }
        }
    }

    private struct InspectedZone {
        let title: String
        let cards: [ZoneCard]
    }
}

@MainActor
private final class OnDeviceSetupModel: ObservableObject {
    @Published private(set) var identity: BuildIdentity?
    @Published private(set) var multiplayer: OnDeviceMultiplayer?
    @Published private(set) var isBusy = false
    @Published private(set) var usingMultiplayer = false
    @Published private(set) var closeFailed = false
    @Published private(set) var status = "Preparing local decks"
    @Published var errorMessage: String?
    @Published var feedback: String?
    /// XMage rejected the player's deck at Start; it is stored, and the setup screen explains it.
    @Published private(set) var startIssues: DeckStudioStartIssues?
    private let session: OnDeviceSession
    private let resume: GameResumeCoordinator
    private let runtime = OnDeviceRuntimeManager()
    /// Undo in this solo game.
    let undo = GameUndo()
    private var undoObservation: AnyCancellable?
    private var undoDriver: GameUndoDriver?
    /// The table this phone hosts waits, still open and listed, behind the AI game being played.
    @Published private(set) var keepsTable = false
    /// The answer actions this phone's engine accepts (docs/PROTOCOL.md); empty on an older engine.
    private var engineAnswerActions: Set<String> {
        Set(runtime.capabilities?["answerActions"]?.array?.compactMap(\.string) ?? [])
    }
    /// Settings → Pass After Casting (on by default).
    private var autoPassAfterCastSetting: Bool {
        UserDefaults.standard.object(forKey: AutoPassAfterCast.key) as? Bool ?? true
    }
    private var resolver: OnDeviceDeckResolver?
    private var multiplayerObservation: AnyCancellable?
    private var resumeObservations: [AnyCancellable] = []
    private var aiClient: EngineClient?
    private var aiMatchID: String?
    private var sceneActive = true

    /// The human seat in a solo game (OnDeviceAppConfiguration.aiGameSeats).
    static let soloSeatID = "player1"

    init(session: OnDeviceSession, resume: GameResumeCoordinator) {
        self.session = session
        self.resume = resume
        resumeObservations = [
            // Keep the sidecar in step with the engine's latest save.
            session.$checkpoint.compactMap { $0 }.sink { [weak resume] in resume?.checkpointSaved($0) },
            // A finished game (win, loss or draw), or one this seat lost or left and now
            // spectates, is never offered again.
            session.$isOverForSeat.removeDuplicates().filter { $0 }
                .sink { [weak self, weak resume] _ in self?.endUndo(); resume?.gameFinished() }
        ]
        undoObservation = undo.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        // Saving when the player leaves goes to the live solo game's engine. The coordinator
        // asks only when that engine advertises checkpointOnDemand.
        resume.requestSave = { [weak self] wait in
            guard let client = self?.aiClient, let matchID = self?.aiMatchID else {
                return .unavailable(code: EngineSaveResume.matchUnavailableCode)
            }
            return try await client.requestCheckpoint(matchID: matchID, waitMillis: wait)
        }
        resume.cancelSave = { [weak self] in
            guard let client = self?.aiClient, let matchID = self?.aiMatchID else { return }
            try await client.cancelCheckpoint(matchID: matchID)
        }
    }

    var needsLeave: Bool { usingMultiplayer || runtime.isOpen || session.matchID != nil || multiplayer?.needsCleanup == true }
    /// This phone's own table still has seats open and no game runs: an AI game may start in front of it.
    var tableWaits: Bool {
        guard usingMultiplayer, session.matchID == nil, !runtime.isOpen, let multiplayer, multiplayer.isHostingRelay, multiplayer.tableCode != nil else { return false }
        return multiplayer.room == nil && multiplayer.endpoint == nil && !multiplayer.isFailed && !multiplayer.needsCleanup
    }
    var canUseSession: Bool {
        sceneActive && (!usingMultiplayer || (multiplayer?.isConnected == true && multiplayer?.isSuspended == false))
    }
    var liveStatus: String {
        if usingMultiplayer, let multiplayer, !multiplayer.isConnected || multiplayer.isSuspended { return multiplayer.status }
        return feedback ?? session.status
    }

    static func playerName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...24).contains(name.count), !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw EngineError.invalidMessage("Enter a player name with 1–24 characters and no line breaks.")
        }
        return name
    }

    /// Reads the deck resolver before the first screen is usable, so every screen can count on the
    /// build identity. The decoded catalogue is shared (OnDeviceDeckResolver.bundled), not read again.
    func prepare() {
        guard identity == nil else { return }
        do {
            let resolver = try OnDeviceDeckResolver.bundled()
            guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                  !version.isEmpty, !build.isEmpty else {
                throw EngineError.invalidMessage("This app is missing its build identity. Install a complete app build.")
            }
            let identity = BuildIdentity(upstreamCommit: resolver.upstreamCommit, catalogueHash: resolver.catalogueHash,
                                         adapterVersion: "ondevice-0.1/app-\(version)/build-\(build)/rollstep-2/room-1/concede-1/emote-1/clock-1")
            let multiplayer = OnDeviceMultiplayer(identity: identity,
                makeHostEngine: { [runtime] in try await runtime.makeClient(identity: identity) },
                closeHostEngine: { [runtime] _ in try await runtime.close() })
            multiplayerObservation = multiplayer.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
            // Quiet sign-in with the phone's Game Center account; no sheet unless the player asks.
            multiplayer.authenticate(userInitiated: false)
            self.resolver = resolver; self.identity = identity; self.multiplayer = multiplayer
            errorMessage = nil; status = "Choose your deck and players."
        } catch { errorMessage = error.localizedDescription; status = "Local setup unavailable" }
    }

    /// A lesson: its recording answers for the engine (LessonTransport). No runtime, save or game record.
    func startLesson(_ script: LessonScript, run: LessonRun) async {
        guard !isBusy, !needsLeave else { return }
        isBusy = true; errorMessage = nil; feedback = nil; status = "Starting lesson"
        defer { isBusy = false }
        do {
            let client = EngineClient(transport: LessonTransport(script: script, run: run))
            updateSessionForeground()
            try await session.attach(client: client, matchID: script.matchID, seatID: script.viewer, close: {})
            status = "Lesson started"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func startAI(name: String, deck: DeckList, aiDecks: [DeckList], aiSkill: Int = 2,
                 deckID: String, aiDeckIDs: [String], startingPlayerMode: String,
                 mode: PlayMode? = nil, deckBracket: Int? = nil, seed: Int64? = nil, aiMistakePercent: Int? = nil,
                 deckFormat: String? = nil) async {
        let waits = tableWaits
        guard !isBusy, !needsLeave || waits, let resolver, let identity else { return }
        isBusy = true; errorMessage = nil; feedback = nil; status = "Starting XMage"
        if waits { keepsTable = true; usingMultiplayer = false }
        defer {
            isBusy = false
            // No game after all: back to the waiting table.
            if waits, session.matchID == nil, !runtime.isOpen { returnToTable() }
        }
        do {
            let name = try Self.playerName(name)
            // A Commander Draft game sends every deck in the engine's "draft" format (docs/COMMANDER_DRAFT.md).
            func engineDeck(_ list: DeckList) throws -> MagicMobileOnDevice.JSONValue {
                let resolved = try resolver.resolve(list)
                guard let deckFormat, case .object(var fields) = resolved else { return resolved }
                fields["format"] = .string(deckFormat)
                return .object(fields)
            }
            let humanDeck = try engineDeck(deck)
            let opponentDecks = try aiDecks.map(engineDeck)
            let seats = try OnDeviceAppConfiguration.aiGameSeats(name: name, humanDeck: humanDeck,
                aiDecks: opponentDecks, aiSkill: aiSkill, aiMistakePercent: aiMistakePercent)
            let client = try await runtime.makeClient(identity: identity)
            aiClient = client
            // A ranked game's server seed, on engines that keep a game record (docs/PROTOCOL.md "Game record").
            var configuration: [String: MagicMobileOnDevice.JSONValue] = ["seats": .array(seats)]
            if let seed, runtime.capabilities?["gameRecord"] != nil { configuration["seed"] = .integer(seed) }
            // Checkpointed only when this engine advertises saveResume; otherwise sent unchanged.
            let plan = resume.planSoloGame(configuration: .object(configuration), capabilities: runtime.capabilities)
            let created = try await runtime.create(client: client, configuration: plan.configuration)
            guard let matchID = created["matchId"]?.string, !matchID.isEmpty else {
                throw EngineError.invalidMessage("XMage did not return a match ID. Close the runtime before trying again.")
            }
            aiMatchID = matchID
            resume.soloGameStarted(plan, setup: GameResumeSetup(
                configuration: plan.baseConfiguration, seatID: Self.soloSeatID, playerName: name, deckID: deckID,
                aiDeckIDs: aiDeckIDs, aiSkill: aiSkill, startingPlayerMode: startingPlayerMode,
                mode: mode?.rawValue, deckBracket: deckBracket), playerDeckName: deck.name)
            updateSessionForeground()
            beginUndo(plan.savesOnDemand && GameUndoRules.allows(mode: mode))
            try await session.attach(client: client, matchID: matchID, seatID: Self.soloSeatID, pollReader: runtime.clientTransport.map { OnDevicePollReader(transport: $0) },
                                     allowsSeatScopedAutoYield: true,
                                     answerActions: engineAnswerActions, autoPassAfterCast: autoPassAfterCastSetting, smartPass: .load(), close: { [self] in try await closeAI() })
            status = "Game started"
            // XMage checked every deck when it created the game: the player's deck passed (a drafted deck isn't in Deck Studio).
            if deckFormat == nil { recordStartPass(deckID: deckID, deck: deck) }
        } catch {
            errorMessage = error.localizedDescription
            // A rejection of the player's deck is stored like a Deck Studio check and explained.
            if deckFormat == nil, let rejection = DeckStudioStartRejection(error),
               let check = rejection.check(deckID: deckID, deck: deck, resolver: resolver,
                                           appBuild: DeckStudioValidationService.appBuild, store: .shared) {
                DeckStudioReceiptStore.shared.record(check)
                startIssues = DeckStudioStartIssues(name: deck.name, check: check)
            }
            if !runtime.isOpen, aiMatchID == nil { aiClient = nil }
            status = needsLeave ? "Game startup interrupted. Refresh or leave before starting again." : "Unable to start local game"
        }
    }

    /// The finished solo game's record (the engine's `record` op), fetched before the match is destroyed. Nil on engines
    /// without game records, outside a solo game, or when recording stopped (`broken`). Local only: never sent to an
    /// online opponent; a ranked AI result uploads it.
    func finishedGameRecord() async -> Data? {
        guard runtime.capabilities?["gameRecord"] != nil, let aiClient, let aiMatchID,
              let record = try? await aiClient.call("record", fields: ["matchId": .string(aiMatchID)]),
              record["format"]?.string == "magicmobile-game-record", record["broken"] == nil else { return nil }
        return try? record.encoded()
    }

    /// Restores a saved solo game. On any failure the save is deleted, the player is told,
    /// and the app stays on the menu.
    func resumeAI(_ record: GameResumeRecord) async -> Bool {
        guard !isBusy, !needsLeave, let identity else { resume.restoreFailed(); return false }
        isBusy = true; errorMessage = nil; feedback = nil; status = "Resuming your game"
        defer { isBusy = false }
        do {
            let client = try await runtime.makeClient(identity: identity)
            aiClient = client
            let restored = try await resume.restore(record, capabilities: runtime.capabilities) { path in
                try await runtime.restore(client: client, checkpointPath: path)
            }
            aiMatchID = restored.matchID
            updateSessionForeground()
            beginUndo(EngineSaveResume.supportsOnDemand(runtime.capabilities)
                      && GameUndoRules.allows(mode: record.setup.mode.flatMap(PlayMode.init(rawValue:))))
            try await session.attach(client: client, matchID: restored.matchID, seatID: record.setup.seatID,
                                     pollReader: runtime.clientTransport.map { OnDevicePollReader(transport: $0) },
                                     allowsSeatScopedAutoYield: true, answerActions: engineAnswerActions,
                                     autoPassAfterCast: autoPassAfterCastSetting, smartPass: .load(), close: { [self] in try await closeAI() })
            status = "Game resumed"
            return true
        } catch {
            resume.restoreFailed()
            if session.matchID != nil { try? await session.close() }
            else if aiMatchID != nil { try? await closeAI() }
            else if runtime.isOpen { try? await runtime.close() }
            if !runtime.isOpen { aiClient = nil; aiMatchID = nil }
            status = "Choose your deck and players."
            return false
        }
    }

    func startMatchmaking(name: String, deck: DeckList, playerCount: Int,
                          aiDecks: [DeckList], aiSkill: Int) throws {
        guard !isBusy, !needsLeave, let resolver, let multiplayer else {
            throw EngineError.invalidMessage("Close the current match before finding players.")
        }
        let name = try Self.playerName(name)
        let bots = try aiDecks.map { try OnDeviceMultiplayer.AISeatDescriptor(deck: resolver.resolve($0), skill: aiSkill) }
        _ = try multiplayer.makeMatchmaker(playerCount: playerCount, name: name,
                                          deck: resolver.resolve(deck), aiSeats: bots)
        usingMultiplayer = true; errorMessage = nil; feedback = nil
        status = "Connecting Game Center players"
        updateSessionForeground()
    }

    /// Cross-play tables share one identity on iPhone and Android: protocol, rules source, card
    /// registry and table features. App build numbers differ between the platforms, so they are left out.
    var relayIdentity: BuildIdentity? {
        identity.map { BuildIdentity(upstreamCommit: $0.upstreamCommit, catalogueHash: $0.catalogueHash,
                                     adapterVersion: "ondevice-0.1/relay-1/rollstep-2/room-1/concede-1/emote-1/chat-1/clock-1") }
    }

    /// Opens a cross-play table this phone hosts: `playerCount` people plus any AI seats.
    /// `deckFormat`: a Commander Draft table's "draft", on every deck (the engine's format; DraftRoom).
    func hostRelay(name: String, deck: DeckList, playerCount: Int, aiDecks: [DeckList], aiSkill: Int, deckFormat: String? = nil) async {
        guard !isBusy, !needsLeave, let resolver, let multiplayer, let relayIdentity else { return }
        isBusy = true; errorMessage = nil; feedback = nil
        defer { isBusy = false }
        do {
            let name = try Self.playerName(name)
            let bots = try aiDecks.map { try OnDeviceMultiplayer.AISeatDescriptor(deck: Self.formatted(resolver.resolve($0), deckFormat), skill: aiSkill) }
            let resolved = try Self.formatted(resolver.resolve(deck), deckFormat)
            usingMultiplayer = true
            updateSessionForeground()
            try await multiplayer.hostRelay(humans: playerCount, name: name, deck: resolved, aiSeats: bots, relayIdentity: relayIdentity)
        } catch {
            errorMessage = error.localizedDescription
            // Nothing was opened: the setup stays free to start again.
            if multiplayer.tableCode == nil { usingMultiplayer = false; updateSessionForeground() }
        }
    }

    /// Joins another player's cross-play table by its code.
    func joinRelay(code: String, name: String, deck: DeckList, deckFormat: String? = nil) {
        guard !isBusy, !needsLeave, let resolver, let multiplayer, let relayIdentity else { return }
        errorMessage = nil; feedback = nil
        do {
            let name = try Self.playerName(name)
            let resolved = try Self.formatted(resolver.resolve(deck), deckFormat)
            usingMultiplayer = true
            updateSessionForeground()
            try multiplayer.joinRelay(code: code, name: name, deck: resolved, relayIdentity: relayIdentity)
        } catch {
            errorMessage = error.localizedDescription
            if multiplayer.tableCode == nil { usingMultiplayer = false; updateSessionForeground() }
        }
    }

    /// A resolved deck in an engine format ("draft"), or as it is.
    private static func formatted(_ deck: MagicMobileOnDevice.JSONValue, _ format: String?) -> MagicMobileOnDevice.JSONValue {
        guard let format, case .object(var fields) = deck else { return deck }
        fields["format"] = .string(format)
        return .object(fields)
    }

    /// Match room: confirm the currently selected deck and ready up.
    func readyForMatch(name: String, deck: DeckList) {
        guard let resolver, let multiplayer else { return }
        do { try multiplayer.markReady(name: Self.playerName(name), deck: resolver.resolve(deck)) }
        catch { errorMessage = error.localizedDescription }
    }

    /// `deck` is the local player's playing deck; the table locks it once the game starts.
    func attachMultiplayer(deckID: String, deck: DeckList?) async {
        guard usingMultiplayer, !isBusy, session.matchID == nil,
              let multiplayer, let endpoint = multiplayer.endpoint else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            updateSessionForeground()
            // A table seats only phones with this exact build, so this phone's engine speaks for the host's.
            try await session.attach(client: endpoint.client, matchID: endpoint.matchID, seatID: endpoint.seatID,
                                     allowsSeatScopedAutoYield: true, table: endpoint.table,
                                     answerActions: engineAnswerActions, autoPassAfterCast: autoPassAfterCastSetting, smartPass: .load(),
                                     close: { try await multiplayer.leave() })
            resume.tableGameStarted()
            // Only the host's engine created this game, so only the host's deck check is local.
            if endpoint.isHost, let deck { recordStartPass(deckID: deckID, deck: deck) }
            status = multiplayer.isRelayTable ? "Table connected" : "Game Center match connected"
        } catch { errorMessage = error.localizedDescription }
    }

    func setSceneActive(_ active: Bool) {
        sceneActive = active
        if active { multiplayer?.onResumed() } else { multiplayer?.onSuspended() }
        updateSessionForeground()
    }

    func updateSessionForeground() { session.setForeground(canUseSession) }

    func perform(reportingBusy: Bool = false, _ operation: @MainActor () async throws -> Void) async {
        guard !isBusy, !session.isWorking, canUseSession else {
            // A dropped tap is intentional; a dropped automatic reply must not look like progress.
            if reportingBusy { errorMessage = String(localized: "The game was busy. Choose again to continue.") }
            return
        }
        errorMessage = nil; feedback = nil
        do { try await operation() } catch { if !error.isLessonNudge { errorMessage = error.localizedDescription } }
    }

    /// Waits up to 3 seconds for the current response and its refresh to finish.
    func waitUntilSessionIdle() async {
        for _ in 0..<150 where isBusy || session.isWorking { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func close() async -> Bool {
        guard !isBusy, !session.isWorking else { return false }
        // Leaving forgets the saved game, even when cleanup has to be retried.
        resume.gameFinished()
        isBusy = true; status = "Closing game"; errorMessage = nil
        defer { isBusy = false }
        do {
            if session.matchID != nil { try await session.close() }
            else if usingMultiplayer { try await multiplayer?.leave() }
            else { try await closeAI() }
            // A failed host factory can retain its handle before Game Center owns
            // an EngineClient. Leave succeeds in that case; the root still owns cleanup.
            if runtime.isOpen { try await runtime.close() }
            usingMultiplayer = false; closeFailed = false; feedback = nil
            if keepsTable { returnToTable() }
            status = "Game closed"; updateSessionForeground()
            return true
        } catch {
            closeFailed = true; errorMessage = error.localizedDescription
            status = "Closing failed. Retry closing to release the current game."
            return false
        }
    }

    // MARK: Undo

    private func beginUndo(_ allowed: Bool) {
        endUndo()
        guard allowed else { return }
        undo.begin(checkpoint: resume.store.checkpointURL)
        undoDriver = GameUndoDriver(history: undo, session: session) { [weak self] in
            guard let client = self?.aiClient, let matchID = self?.aiMatchID else {
                return .unavailable(code: EngineSaveResume.matchUnavailableCode)
            }
            return try await client.requestCheckpoint(matchID: matchID, waitMillis: 0)
        }
    }

    private func endUndo() {
        undoDriver?.stop(); undoDriver = nil
        undo.end()
    }

    /// Takes back the play with this step's ID and everything after it.
    func takeBack(_ id: Int) async {
        guard !isBusy, !session.isWorking, let client = aiClient, aiMatchID != nil, let undoDriver else { return }
        isBusy = true; errorMessage = nil; feedback = nil
        defer { isBusy = false }
        do {
            let step = try await undoDriver.takeBack(id) { [self] checkpoint in
                guard let matchID = aiMatchID else { throw EngineError.invalidMessage("The game is closing") }
                let restored = try await runtime.rewind(client: client, matchID: matchID, checkpointPath: checkpoint.path)
                aiMatchID = restored.matchID
                return restored.matchID
            }
            feedback = String(localized: "Took back \(step.label)")
        } catch { errorMessage = error.localizedDescription }
        resume.rewound()
    }

    /// The AI game is over or left: the hosted table comes back to the front.
    private func returnToTable() {
        keepsTable = false
        usingMultiplayer = multiplayer?.tableCode != nil
        updateSessionForeground()
    }

    private func closeAI() async throws {
        endUndo()
        if let client = aiClient, let matchID = aiMatchID {
            try await runtime.closeMatch(client: client, matchID: matchID)
            aiMatchID = nil
        } else {
            try await runtime.close()
        }
        aiClient = nil
    }

    func localHealth() -> EngineHealth {
        let connected = usingMultiplayer
            ? multiplayer?.isConnected == true && multiplayer?.isSuspended == false
            : runtime.isOpen
        let reason = usingMultiplayer
            ? "Game Center connection: \(multiplayer?.status ?? "unavailable")"
            : "Local runtime \(runtime.isOpen ? "open" : "closed"); capabilities \(runtime.capabilities == nil ? "unavailable" : "loaded")."
        return EngineHealth(status: connected ? "ok" : "unavailable", reason: reason,
                            checkedAt: ISO8601DateFormatter().string(from: Date()), recoveryAction: nil)
    }

    func captureDiagnostics(in store: OnDeviceDiagnostics) async {
        await store.capture(status: session.status) { try await runtime.diagnosticReport() }
    }

    func clearDiagnostics(in store: OnDeviceDiagnostics) async {
        do {
            try await store.clear(engine: { try await runtime.clearDiagnostics() })
        } catch { store.errorMessage = "Could not delete the local engine report: \(error.localizedDescription)" }
    }
}

private extension OnDeviceSetupModel {
    /// The setup screen reads deck check status with the same resolver games use.
    var deckResolver: OnDeviceDeckResolver? { resolver }

    /// A game this phone's engine created is a passed Commander check for the player's deck.
    func recordStartPass(deckID: String, deck: DeckList) {
        guard let resolver, let pass = DeckStudioStartRejection.pass(deckID: deckID, deck: deck, resolver: resolver,
                                                                    appBuild: DeckStudioValidationService.appBuild) else { return }
        DeckStudioReceiptStore.shared.record(pass)
    }
}

@MainActor
private struct OnDeviceGameCenterPresentation: View {
    @ObservedObject var multiplayer: OnDeviceMultiplayer
    @State private var presentation: ControllerPresentation?

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .onReceive(multiplayer.$authenticationController) { controller in
                if let controller { presentation = ControllerPresentation(controller: controller) }
                else if presentation?.controller is GKMatchmakerViewController == false { presentation = nil }
            }
            .onReceive(multiplayer.$matchmakerController) { controller in
                if let controller { presentation = ControllerPresentation(controller: controller) }
                else if presentation?.controller is GKMatchmakerViewController { presentation = nil }
            }
            .sheet(item: $presentation) { item in
                OnDeviceControllerView(controller: item.controller).interactiveDismissDisabled()
            }
    }

    private struct ControllerPresentation: Identifiable {
        let controller: UIViewController
        var id: ObjectIdentifier { ObjectIdentifier(controller) }
    }
}

private struct OnDeviceControllerView: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

@MainActor
private struct OnDeviceTextImportView: View {
    @ObservedObject var library: DeckLibraryStore
    @Binding var selectedDeckID: String
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Imported Commander Deck"
    @State private var text = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Deck name", text: $name)
                    TextEditor(text: $text).font(.body.monospaced()).frame(minHeight: 220)
                        .accessibilityLabel("Deck list text")
                } header: {
                    Text("Deck")
                } footer: {
                    Text("Use Commander, Deck, and Companion headings, then one card per line, such as 1 Sol Ring. Card names must match this app’s local catalogue.")
                }
                if let errorMessage { Section { Text(errorMessage).foregroundStyle(MagicPalette.warningAmber) } }
                Button("Import and use deck") {
                    do {
                        let resolver = try OnDeviceDeckResolver.bundled()
                        let deck = try resolver.importDeck(text: text, name: name.trimmingCharacters(in: .whitespacesAndNewlines))
                        let record = try library.addLocalDurably(deck)
                        selectedDeckID = "local:\(record.id)"
                        dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .scrollContentBackground(.hidden)
            .background(BattlefieldSurface().ignoresSafeArea())
            .navigationTitle("Import deck text").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// Host or join a cross-play table (iPhone and Android) through the relay, then the match room.
/// The root re-renders on every multiplayer change (the setup model re-publishes them).
@MainActor
private struct RelayTablePanel: View {
    let multiplayer: OnDeviceMultiplayer?
    @Binding var code: String
    let mayEnter: Bool
    let locked: Bool
    @Binding var aiCount: Int
    let maxAI: Int
    let aiDeckSelection: (Int) -> Binding<String>
    @Binding var aiSkill: Int
    let deckName: String?
    let localCommander: String?
    let host: () -> Void
    let join: (String) -> Void
    let ready: () -> Void
    /// A casual table may be listed in the table browser (never a ranked or challenge table).
    var mayList = true
    /// How this phone's own table is listed: public or not, its brackets, mood and house rules.
    @Binding var hosted: TableHostChoice
    /// The terms of a table joined from the table browser.
    var joined: TableListing? = nil
    /// Why the chosen deck can't play at this table ("Bracket 3 only"), or nil.
    var refusal: String? = nil
    /// Starts an AI game while the seats fill; the table stays open and listed behind it.
    var playWhileWaiting: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let multiplayer, multiplayer.isRelayTable, multiplayer.tableCode != nil {
                activeTable(multiplayer)
            } else {
                TavernStepper(title: "AI opponents: \(aiCount)", value: $aiCount, range: 0...maxAI,
                              identifier: "ondevice.relay.aiCount")
                    .disabled(locked)
                ForEach(0..<aiCount, id: \.self) { index in
                    TavernPicker(title: "AI \(index + 1) deck", selection: aiDeckSelection(index),
                                 sections: [.init(options: PreconCatalog.all.map { ($0.name, $0.id) })])
                        .disabled(locked)
                }
                if aiCount > 0 {
                    TavernStepper(title: "AI skill: \(aiSkill)", value: $aiSkill, range: 1...10).disabled(locked)
                    Text("The host’s AI choices apply to everyone. Higher skill may slow turns.")
                        .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim)
                }
                if LookSkin.look == .today {
                    Text("Share the invite link, or friends type the table code. Every player needs this app version and keeps it open during the match.")
                        .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim)
                }
                Button("Host a table", action: host)
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 18))
                    .frame(height: 46)
                    .disabled(!mayEnter)
                    .accessibilityIdentifier("ondevice.relay.host")
                if LookSkin.look == .today { BrandDivider(title: "or join") } else {
                    Text("Join a table").font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text).padding(.top, 14).accessibilityAddTraits(.isHeader)
                }
                TextField("Table code", text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .modifier(TavernFieldChrome(tavern: true))
                    .font(ArenaMenuStyle.title(17)).tracking(2)
                    .onChange(of: code) { _, value in
                        let clean = String(value.uppercased().filter { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains($0) }.prefix(6))
                        if clean != value { code = clean }
                    }
                    .disabled(locked)
                    .accessibilityIdentifier("ondevice.relay.code")
                Button("Join table") { join(code) }
                    .buttonStyle(BrandButtonStyle(kind: .secondary))
                    .disabled(!mayEnter || code.count != 6)
                    .accessibilityIdentifier("ondevice.relay.join")
            }
        }
    }

    @ViewBuilder
    private func activeTable(_ multiplayer: OnDeviceMultiplayer) -> some View {
        if let tableCode = multiplayer.tableCode {
            VStack(spacing: 6) {
                Text(String(localized: "Table code")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                Text(stride(from: 0, to: tableCode.count, by: 3).map { start -> String in
                    let from = tableCode.index(tableCode.startIndex, offsetBy: start)
                    return String(tableCode[from..<tableCode.index(from, offsetBy: min(3, tableCode.count - start))])
                }.joined(separator: " "))
                    .font(ArenaMenuStyle.title(46, .black)).tracking(4).foregroundStyle(ArenaMenuStyle.gold)
                    .shadow(color: ArenaMenuStyle.ember.opacity(0.5), radius: 12)
                    .accessibilityLabel("Table code \(tableCode)")
                    .accessibilityIdentifier("ondevice.relay.tableCode")
                if multiplayer.room == nil, multiplayer.endpoint == nil, !multiplayer.isFailed {
                    if let link = TableJoinLink.url(code: tableCode) {
                        ShareLink(item: link, subject: Text("Join my MagicMobile table"),
                                  message: Text("Tap to join my MagicMobile table (code \(tableCode)).")) {
                            Label("Invite friends", sign: "square.and.arrow.up")
                        }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 16))
                        .accessibilityIdentifier("ondevice.relay.share")
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        if multiplayer.isFailed || multiplayer.room != nil { Text(multiplayer.status).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim) }
        let waiting = multiplayer.room == nil && multiplayer.endpoint == nil && !multiplayer.isFailed
        if waiting, multiplayer.isHostingRelay, mayList {
            ArenaPillSwitch(label: String(localized: "Who can join"), options: [
                .init(value: false, label: String(localized: "Code only"), identifier: "relay.host.private"),
                .init(value: true, label: String(localized: "Public"), identifier: "relay.host.public"),
            ], selection: $hosted.listed)
        }
        if waiting, multiplayer.isHostingRelay, let playWhileWaiting {
            Button(String(localized: "Play the AI while you wait"), action: playWhileWaiting)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 17))
                .frame(height: 46)
                .accessibilityIdentifier("relay.playWhileWaiting")
        }
        terms(multiplayer, editing: waiting && multiplayer.isHostingRelay && hosted.listed)
        if waiting, !multiplayer.waitingSeats.isEmpty {
            RelayWaitingRoomView(seats: multiplayer.waitingSeats, open: max(0, multiplayer.seatsWanted - multiplayer.seatsTaken)) { multiplayer.removeFromTable($0) }
        }
        if let room = multiplayer.room {
            MatchRoomView(room: room, deckName: deckName, localCommander: localCommander, refusal: refusal, ready: ready)
        }
    }

    /// What this table asks for: the host's to change while seats are open, words for everyone else.
    @ViewBuilder
    private func terms(_ multiplayer: OnDeviceMultiplayer, editing: Bool) -> some View {
        if editing {
            Text(hosted.brackets?.title ?? String(localized: "Any bracket")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).padding(.top, 8)
            PlayBracketPicker(brackets: $hosted.brackets)
            FlowChips(spacing: 6) {
                ForEach(TableTag.allCases) { tag in
                    ArenaRuleChip(text: tag.title, on: hosted.tags.contains(tag), toggle: { hosted.tags = TableTag.toggled(tag, in: hosted.tags) },
                                  identifier: "relay.tag.\(tag.rawValue)")
                }
                ForEach(PackDraft.HouseRule.allCases) { rule in
                    ArenaRuleChip(rule: rule, on: hosted.rules.contains(rule), toggle: {
                        if hosted.rules.contains(rule) { hosted.rules.removeAll { $0 == rule } } else { hosted.rules.append(rule) }
                    }, identifier: "relay.rule.\(rule.rawValue)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("relay.room.rules")
        } else {
            let own = multiplayer.isHostingRelay
            let brackets = own ? hosted.brackets : joined?.brackets
            let words = [brackets?.title].compactMap { $0 } + (own ? hosted.tags : joined?.tags ?? []).map(\.title)
                + (own ? hosted.rules : joined?.rules ?? []).map(\.chip)
            if !words.isEmpty, !own || hosted.listed {
                Text(words.joined(separator: " · ")).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("relay.room.rules")
            }
        }
        if let refusal {
            Text(String(localized: "Your deck doesn't fit: \(refusal). Pick another above."))
                .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.emberWord)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("relay.refusal")
        }
    }
}

/// Chips that wrap onto as many lines as they need.
struct FlowChips: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { y += line + spacing; x = 0; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// A relay table that is still filling: who has joined and, for the host, a Remove control per joiner.
@MainActor
private struct RelayWaitingRoomView: View {
    let seats: [RelayWaitingSeat]
    /// Seats still to fill, drawn dashed.
    var open = 0
    let remove: (String) -> Void
    @State private var removal: RelayWaitingSeat?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "At the table")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
            ForEach(Array(seats.enumerated()), id: \.element.id) { index, seat in
                HStack(spacing: 10) {
                    ArenaSeatAvatar(name: seat.name, seat: index, connected: seat.connected)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(seat.name).font(ArenaMenuStyle.font(15, .bold))
                            if seat.isHost {
                                TavernTag(text: "HOST")
                            }
                        }
                        Text(seat.isLocal ? "You" : seat.connected ? "Joined" : "Reconnecting…")
                            .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    }
                    Spacer()
                    if seat.removable {
                        Button("Remove", role: .destructive) { removal = seat }
                            .font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.loss)
                            .accessibilityLabel("Remove \(seat.name)")
                            .accessibilityIdentifier("ondevice.relay.remove.\(index + 1)")
                    }
                }
            }
            ForEach(0..<open, id: \.self) { slot in
                HStack(spacing: 10) {
                    ArenaSeatAvatar(name: nil, seat: seats.count + slot)
                    Text(String(localized: "Open seat")).font(ArenaMenuStyle.font(15, .bold)).foregroundStyle(ArenaMenuStyle.dim)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("relay.seat.open.\(slot + 1)")
            }
            if seats.contains(where: \.removable) {
                Text("Remove anyone you did not invite. The match room opens when every seat is taken.")
                    .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
        }
        .padding(.top, 10)
        .tavernConfirmation(active: false, title: "Remove \(removal?.name ?? "this player") from the table?",
                            message: "Their seat opens for someone else. Anyone with the code can still join.",
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            actions: removal.map { seat in [TavernDialogAction(title: "Remove", destructive: true) { remove(seat.id) }] } ?? [])
    }
}

/// Game Center pregame room: who is here, who is ready, and their commanders.
@MainActor
private struct MatchRoomView: View {
    let room: OnDeviceMultiplayer.MatchRoom
    let deckName: String?
    let localCommander: String?
    /// The table's terms the chosen deck doesn't meet; Ready waits for one that does.
    var refusal: String? = nil
    let ready: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Match room")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
            ForEach(room.players) { player in
                let commanders = player.isLocal && !room.localReady ? (localCommander.map { [$0] } ?? []) : player.commanders
                HStack(spacing: 10) {
                    CommanderDeckPortrait(name: commanders.first, namespace: nil)
                        .frame(width: 40, height: 56)
                        .opacity(player.isReady ? 1 : 0.4)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(player.name).font(ArenaMenuStyle.font(15, .bold))
                            if player.isHost {
                                TavernTag(text: "HOST")
                            }
                        }
                        Text(commanders.isEmpty ? (player.isReady ? "Ready" : "Choosing a deck…")
                             : commanders.joined(separator: " & "))
                            .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(2)
                    }
                    Spacer()
                    Image(sign: player.isReady ? "checkmark.circle.fill" : "hourglass")
                        .font(.title3)
                        .foregroundStyle(player.isReady ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                        .accessibilityLabel(player.isReady ? "Ready" : "Not ready")
                }
                .accessibilityElement(children: .combine)
            }
            if let aiSummary = room.aiSummary { Text(aiSummary).font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim) }
            if room.localReady {
                Label("You're ready. The game starts when everyone is.", sign: "checkmark.seal.fill")
                    .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            } else {
                Text("Pick your deck above, then ready up\(deckName.map { " with \($0)" } ?? "").")
                    .font(ArenaMenuStyle.font(.plate(12), .medium)).foregroundStyle(ArenaMenuStyle.dim)
                Button("Ready") { ready() }
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 18))
                    .frame(height: 46)
                    .disabled(deckName == nil || refusal != nil)
                    .accessibilityIdentifier("ondevice.matchRoom.ready")
            }
        }
        .padding(.top, 10)
    }
}

/// iOS background time for saving the game when the player leaves the app.
@MainActor
private enum ResumeBackgroundTask {
    static func run(_ name: String, _ body: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let token = Token()
        token.identifier = UIApplication.shared.beginBackgroundTask(withName: name) {
            MainActor.assumeIsolated { token.end() }
        }
        return Task { @MainActor in
            await body()
            token.end()
        }
    }

    @MainActor
    private final class Token {
        var identifier = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
    }
}

/// A player whose profile is open over the table chat.
private struct MessageBannerItem: Equatable {
    let id = UUID()
    let name: String
    let text: String
}

private struct MessagesHubTarget: Identifiable {
    let name: String?
    let id = UUID()
}

private struct ChatProfileTarget: Identifiable {
    let name: String
    var id: String { name }
}
