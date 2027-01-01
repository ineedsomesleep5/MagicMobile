import SwiftUI
import PhotosUI
import UIKit

/// One spelling for each stored appearance, with a deliberate fallback. An unrecognised
/// stored value previously fell through to "midnight" by accident rather than returning
/// to the real default.
enum BoardAppearancePreference {
    static let key = "magicmobile.boardAppearance"
    /// Walnut Tavern is the only board players can choose since 2026-10-11 (the picker is gone);
    /// `arena` (the classic layout) stays for UI tests that pin it with a launch argument.
    static let defaultValue = "tavern"
    static let options = BattlefieldBackdrop.allCases.map(\.rawValue)
    static func normalized(_ value: String) -> String { options.contains(value) ? value : defaultValue }
}

// MARK: - Rows on the page

extension View {
    /// The one line the menus draw, under a row that stands on the page (Caleb, 2026-12-30: no boxes).
    func settingRule(_ drawn: Bool = true) -> some View {
        overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(drawn ? 0.08 : 0)).frame(height: 1) }
    }
}

/// A switch as Play's rows are: what it is on the left, the switch on the right, on the page itself. Every menu and the Arena
/// board draw it; the Hearth board keeps its brass one.
struct SettingToggle: View {
    let title: String
    @Binding var isOn: Bool
    var identifier: String? = nil
    /// What it does, said by VoiceOver; the row shows its name alone (AGENTS.md: no helper text).
    var subtitle: String? = nil
    /// Off where the row under it belongs to it (a sound's level).
    var ruled = true
    @Environment(\.arenaBoard) private var arena
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if arena { row } else { TavernToggle(title: title, isOn: $isOn, identifier: identifier, subtitle: subtitle) }
    }

    private var row: some View {
        HStack(spacing: 12) {
            Text(title).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            SettingSwitchFace(isOn: isOn)
        }
        .frame(minHeight: 52)
        .opacity(isEnabled ? 1 : 0.45)
        .settingRule(ruled)
        .contentShape(Rectangle())
        .onTapGesture { if isEnabled { isOn.toggle() } }
        // VoiceOver and UI tests meet a real switch the size of the row; nothing of it is drawn.
        .accessibilityRepresentation {
            Toggle(title, isOn: $isOn)
                .accessibilityHint(subtitle ?? "")
                .accessibilityIdentifier(identifier ?? title)
        }
    }
}

/// The switch itself: ember while on, a quiet fill while off, no rim.
struct SettingSwitchFace: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion
    private static let lit = LinearGradient(colors: [Color(red: 1, green: 0.60, blue: 0.27), Color(red: 0.87, green: 0.32, blue: 0.10)],
                                            startPoint: .top, endPoint: .bottom)

    var body: some View {
        if LookSkin.look == .today { today } else { LookSwitch(isOn: isOn).frame(width: 50, height: 30).accessibilityHidden(true) }
    }

    private var today: some View {
        Capsule().fill(isOn ? AnyShapeStyle(Self.lit) : AnyShapeStyle(ArenaMenuStyle.veil(0.14)))
            .frame(width: 50, height: 30)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(isOn ? Color.white : ArenaMenuStyle.text.opacity(0.62)).frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1).padding(3)
            }
            .shadow(color: isOn ? ArenaMenuStyle.ember.opacity(0.35) : .clear, radius: 7)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: isOn)
            .accessibilityHidden(true)
    }
}

/// What a setting can be, as words: its value, its name and the identifier UI tests press.
typealias SettingOption<Value> = (value: Value, title: String, identifier: String)

/// Choices as words, the chosen one lit over an ember line, like `PlayWords`. These start at the page's edge and wrap, so every
/// choice is in view without a swipe sideways.
struct SettingWords<Value: Hashable>: View {
    let options: [SettingOption<Value>]
    @Binding var selection: Value
    var size: CGFloat = 17

    var body: some View {
        FlowChips(spacing: 0) {
            ForEach(options, id: \.value) { option in
                SettingWord(option: option, selection: $selection, size: size).padding(.trailing, 22)
            }
        }
    }
}

/// One of the words.
private struct SettingWord<Value: Hashable>: View {
    let option: SettingOption<Value>
    @Binding var selection: Value
    let size: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let on = option.value == selection
        Button {
            GameAudio.shared.play(.uiTap); GameHaptics.selection()
            withAnimation(.easeOut(duration: 0.2)) { selection = option.value }
        } label: {
            Group {
                if LookSkin.look == .today {
                    Text(option.title).font(ArenaMenuStyle.title(size, .semibold)).foregroundStyle(on ? Color.white : ArenaMenuStyle.dim)
                        .lineLimit(1).fixedSize().padding(.vertical, 6)
                        .overlay(alignment: .bottom) { line(on) }
                } else {
                    LookWord(title: option.title, on: on, size: size).fixedSize()
                }
            }
                .frame(minHeight: 48).contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(BrandPressStyle())
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityAddTraits(on ? [.isSelected] : []).accessibilityIdentifier(option.identifier)
    }

    private func line(_ on: Bool) -> some View {
        Capsule().fill(on ? ArenaMenuStyle.ember : .clear).frame(height: 3).shadow(color: on ? ArenaMenuStyle.ember : .clear, radius: 5)
    }
}

/// A setting with a few values: its name on the left and the values as words on the right, or under it where they don't fit.
struct SettingChoice<Value: Hashable>: View {
    let title: String
    let options: [SettingOption<Value>]
    @Binding var selection: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                name.fixedSize()
                Spacer(minLength: 6)
                ForEach(options, id: \.value) { option in
                    SettingWord(option: option, selection: $selection, size: 16).padding(.leading, 16)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                name.padding(.top, 14)
                SettingWords(options: options, selection: $selection, size: 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 52)
        .settingRule()
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }

    private var name: some View {
        Text(title).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
    }
}

/// Something to read on one line: what it is, and its value.
struct SettingValue: View {
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).fixedSize()
            Spacer(minLength: 8)
            Text(value).font(ArenaMenuStyle.label(15, .semibold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .settingRule()
    }
}

/// A settings page's rows: one column upright, two side by side when the phone is held sideways.
struct SettingColumns<First: View, Second: View>: View {
    @ViewBuilder let first: First
    @ViewBuilder let second: Second
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        let wide = verticalSizeClass == .compact
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 40)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            VStack(alignment: .leading, spacing: 0) { first }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) { second }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(ArenaMenuStyle.text)
    }
}

// MARK: - Options' pages

/// Gameplay: when the game passes and stops for you, whose side the board shows, and how fast opponents play.
struct GameplayOptions: View {
    var body: some View {
        SettingColumns {
            SmartAutoPassToggle()
        } second: {
            AutoPassAfterCastToggle()
            FollowTurnsToggle()
            GameSpeedRow()
        }
    }
}

/// Board: the table you play on, how much of it moves, its cards, and the season pass's looks once you have earned one.
struct BoardOptions: View {
    @AppStorage(BoardMode.key) private var mode = BoardMode.defaultValue
    @AppStorage(AppLook.key) private var look = AppLook.today.rawValue
    @AppStorage(BoardFXLevel.key) private var effects = BoardFXLevel.defaultValue
    @AppStorage(MagicMotion.key) private var motion = MagicMotion.Setting.system.rawValue

    var body: some View {
        SettingColumns {
            // Only today's look has two tables.
            if AppLook.resolved(look) == .today {
                SettingChoice(title: String(localized: "Table"),
                              options: BoardMode.allCases.map { ($0.rawValue, $0.title, "settings.boardMode.\($0.title)") }, selection: $mode)
            }
            SettingChoice(title: String(localized: "Effects"),
                          options: BoardFXLevel.allCases.map { ($0.rawValue, $0.title, "settings.boardEffects.\($0.title)") }, selection: $effects)
            SettingChoice(title: String(localized: "Reduce Motion"),
                          options: MagicMotion.Setting.allCases.map { ($0.rawValue, $0.title, "settings.reduceMotion.\($0.title)") }, selection: $motion)
        } second: {
            FullArtCardsToggle()
            CardFramesToggle()
            TuckLandsToggle()
            SeasonPassLooks()
        }
    }
}

/// The season pass's looks, each shown once earned: the sleeve, the gilded foil, the living sleeve and the gilded deck. The
/// Collection keeps the same choices.
struct SeasonPassLooks: View {
    @State private var sleeve = SeasonPass.sleeveChoice() != "off"
    @AppStorage(SeasonPass.gildedKey, store: MagicMobilePreferences.current) private var gilded = true
    @AppStorage(SeasonPass.livingKey, store: MagicMobilePreferences.current) private var living = true
    @AppStorage(SeasonPass.gildedDeckKey, store: MagicMobilePreferences.current) private var gildedDeck = true

    var body: some View {
        if !SeasonPass.sleeves().isEmpty {
            SettingToggle(title: String(localized: "Season Sleeve"), isOn: sleeveOn, identifier: "settings.passSleeve")
        }
        if SeasonPass.has(.gilded) { SettingToggle(title: String(localized: "Gilded Foil"), isOn: $gilded, identifier: "settings.passGilded") }
        if SeasonPass.has(.livingSleeve) { SettingToggle(title: String(localized: "Living Sleeve"), isOn: $living, identifier: "settings.passLiving") }
        if SeasonPass.has(.gildedDeck) { SettingToggle(title: String(localized: "Gilded Deck"), isOn: $gildedDeck, identifier: "settings.passGildedDeck") }
    }

    private var sleeveOn: Binding<Bool> {
        Binding(get: { sleeve }, set: { on in
            sleeve = on
            SeasonPass.setSleeveChoice(on ? SeasonPass.sleeves().first ?? "off" : "off")
        })
    }
}

/// Audio: each sound with its level under it. A change is heard at once. The game menu has the same choices
/// (GameAudioSettings).
struct AudioOptions: View {
    @Environment(\.arenaOpenSoundLab) private var openSoundLab
    @AppStorage(GameAudio.effectsKey, store: MagicMobilePreferences.current) private var effects = true
    @AppStorage(GameAudio.worldSoundsKey, store: MagicMobilePreferences.current) private var worldSounds = true
    @AppStorage(GameAudio.musicKey, store: MagicMobilePreferences.current) private var music = true
    @AppStorage(GameAudio.effectsVolumeKey, store: MagicMobilePreferences.current) private var effectsVolume = 0.9
    @AppStorage(GameAudio.musicVolumeKey, store: MagicMobilePreferences.current) private var musicVolume = GameAudio.defaultMusicVolume
    @AppStorage(VoiceChatRules.pushToTalkKey, store: MagicMobilePreferences.current) private var pushToTalk = false

    /// A level of zero reads as off, and switching music back on brings back a level you can hear.
    private var musicOn: Binding<Bool> {
        Binding(get: { music && musicVolume > 0 }, set: { on in
            music = on
            if on && musicVolume <= 0.02 { musicVolume = GameAudio.defaultMusicVolume }
        })
    }

    var body: some View {
        SettingColumns {
            SettingToggle(title: "Effect Sounds", isOn: $effects, identifier: "settings.boardSounds", ruled: !effects)
            if effects {
                level($effectsVolume, "Effects volume", "settings.effectsVolume")
                SettingToggle(title: "World Sounds", isOn: $worldSounds, identifier: "settings.worldSounds")
            }
        } second: {
            SettingToggle(title: "Music", isOn: musicOn, identifier: "settings.music", ruled: !musicOn.wrappedValue)
            if musicOn.wrappedValue { level($musicVolume, "Music volume", "settings.musicVolume") }
            SettingToggle(title: "Push to Talk", isOn: $pushToTalk, identifier: "settings.pushToTalk")
            PlayRow(title: String(localized: "Sound Lab"), value: "", identifier: "settings.soundLab") { openSoundLab?() }
        }
        .onChange(of: effects) { _, on in
            GameAudio.shared.settingsChanged()
            if on { GameAudio.shared.play(.uiToggle) }
        }
        .onChange(of: worldSounds) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: music) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: musicVolume) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: effectsVolume) { _, _ in GameAudio.shared.play(.uiTick) }
    }

    private func level(_ value: Binding<Double>, _ label: String, _ identifier: String) -> some View {
        ArenaSlider(value: value, label: label, identifier: identifier).padding(.bottom, 12).settingRule()
    }
}

/// Card art from Scryfall, on or off, over what it shares: this switch is the consent, so its terms stay in view.
struct OnlineArtRow: View {
    let title: String
    let terms: String
    var hint: String? = nil
    @AppStorage(NativeArtworkPreference.key) private var remoteArtwork = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingToggle(title: title, isOn: $remoteArtwork, identifier: "nativeArtwork.downloads", subtitle: hint)
            Text(terms).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Recent games' memory and heat (GamePerformanceLog), always reachable here so the player can share it to compare app
/// versions. Numbers only: no cards or player names. Android's GamePerformancePanel matches it.
struct GamePerformancePanel: View {
    @State private var entries: [GamePerformanceEntry] = []
    @State private var showReport = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entries.last.map { String(localized: "Last game: \($0.line)") } ?? String(localized: "Finish a game to record one."))
                .font(ArenaMenuStyle.font(15, .medium))
                .foregroundStyle(ArenaMenuStyle.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 14)
                .accessibilityIdentifier("settings.performance.last")
            PlayRow(title: String(localized: "View and Share"), value: "", identifier: "settings.performance") { showReport = true }
                .disabled(entries.isEmpty)
                .opacity(entries.isEmpty ? 0.45 : 1)
        }
        .onAppear {
            entries = GamePerformanceLog.shared.entries
            #if DEBUG
            // UI tests: two recorded games without playing them.
            if ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_PERFORMANCE"] != nil {
                let start = Date().addingTimeInterval(-7_200)
                entries = [GamePerformanceEntry(started: start, mode: "quick", aiSkill: 3, minutes: 18, turns: 11, peakFootprintMB: 612, hottest: 1),
                           GamePerformanceEntry(started: start.addingTimeInterval(3_600), mode: "ranked", aiSkill: 4, minutes: 34, turns: 19,
                                                peakFootprintMB: 845, lowestAvailableMB: 410, hottest: 2, hotMinutes: 6, memoryWarnings: 1)]
            }
            #endif
        }
        .fullScreenCover(isPresented: $showReport) { GamePerformanceSheet(report: GamePerformanceLog.section(entries) ?? "") }
    }
}

/// The full performance report on a page of its own, with Share at its foot.
struct GamePerformanceSheet: View {
    let report: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: String(localized: "Game Performance"), closeIdentifier: "performance.close")
                // Options is still open under this page: closing it goes back there.
                .environment(\.arenaPanelClose, { dismiss() })
            ScrollView {
                Text(report)
                    .font(.board(13, design: .monospaced))
                    .foregroundStyle(ArenaMenuStyle.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("performance.report")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
            }
            .mask(ArenaScrollFade(depth: 22))
            ShareLink(item: report) { Label("Share Report", sign: "square.and.arrow.up") }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 20))
                .frame(maxWidth: 420).frame(height: 54)
                .padding(.horizontal, 20).padding(.bottom, 10)
                .accessibilityIdentifier("performance.share")
        }
        .background(PageGround(page: .sheet))
        .preferredColorScheme(ArenaMenuStyle.scheme)
    }
}

// MARK: - Switches the game menu shares

struct PortraitModeToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        SettingToggle(title: "Auto-Rotate", isOn: $isOn, subtitle: "Portrait and landscape")
            .modifier(TavernSettingsPanel())
    }
}

/// The top of the board switches to whoever's turn starts (BoardFocusTracker). On by default.
/// Tavern frames on battlefield cards, for the board mode chosen above (CardFramesPreference).
struct CardFramesToggle: View {
    @AppStorage(BoardMode.key) private var mode = BoardMode.defaultValue
    @AppStorage(CardFramesPreference.hearthKey) private var hearth = CardFramesPreference.hearthDefault
    @AppStorage(CardFramesPreference.arenaKey) private var arena = CardFramesPreference.arenaDefault
    @AppStorage(CardFramesPreference.tavernKey) private var tavern = CardFramesPreference.tavernDefault
    @AppStorage(AppLook.key) private var look = AppLook.defaultValue

    var body: some View {
        switch AppLook.resolved(look) {
        case .today: today
        case .tavern: SettingToggle(title: "Card Frames", isOn: $tavern, identifier: "settings.cardFrames").modifier(TavernSettingsPanel())
        default: EmptyView()
        }
    }

    @ViewBuilder private var today: some View {
        let isArena = BoardMode.resolved(mode) == .arena
        SettingToggle(title: "Card Frames", isOn: isArena ? $arena : $hearth, identifier: "settings.cardFrames",
                     subtitle: isArena ? "Tavern frames on the Arena board's battlefield cards. Off, they show the card's art without the frame."
                                       : "Tavern frames on Hearth's battlefield cards. Off, they show the card's art without the frame.")
            .modifier(TavernSettingsPanel())
    }
}

/// Our own full-art card, or the real printed one, for every card you read in a game (CardDesign).
struct FullArtCardsToggle: View {
    @AppStorage(CardDesign.key) private var design = CardDesign.look
    @AppStorage(AppLook.key) private var look = AppLook.defaultValue
    @AppStorage(BoardMode.key) private var mode = BoardMode.defaultValue

    var body: some View {
        let look = AppLook.resolved(look)
        // The Hearth board always shows the printed card.
        if BoardMode.resolved(mode, look: look) == .arena {
            SettingToggle(title: "Full-Art Cards", isOn: Binding(get: { design.fullArt(look) }, set: { design = $0 ? .fullArt : .printed }),
                          identifier: "settings.fullArtCards")
                .modifier(TavernSettingsPanel())
        }
    }
}

/// The looks' tables: a crowded side's lands behind the row in front, or always in a row of their own.
struct TuckLandsToggle: View {
    @AppStorage(BoardLands.tuckKey) private var isOn = false
    @AppStorage(AppLook.key) private var look = AppLook.defaultValue

    var body: some View {
        if AppLook.resolved(look) != .today {
            SettingToggle(title: "Tuck Lands", isOn: $isOn, identifier: "settings.tuckLands",
                          subtitle: "On a crowded board your lands stand behind the row in front, so the other cards are larger.")
                .modifier(TavernSettingsPanel())
        }
    }
}

struct FollowTurnsToggle: View {
    @AppStorage(BoardFocusTracker.followTurnsKey) private var isOn = true

    var body: some View {
        SettingToggle(title: "Follow Turns", isOn: $isOn, identifier: "settings.followTurns",
                     subtitle: "Show whose turn it is at the top. A tap on an opponent holds until the next turn.")
            .modifier(TavernSettingsPanel())
    }
}

/// After you cast a spell, priority passes so it resolves without another tap (opponents can still respond). On by default.
enum AutoPassAfterCast {
    static let key = "magicmobile.autoPassAfterCast"
}

struct AutoPassAfterCastToggle: View {
    @AppStorage(AutoPassAfterCast.key) private var isOn = true

    var body: some View {
        SettingToggle(title: "Pass After Casting", isOn: $isOn, identifier: "settings.autoPassAfterCast",
                     subtitle: "Your spell resolves without another tap. Opponents can still respond.")
            .modifier(TavernSettingsPanel())
    }
}

/// Smart auto-pass (OnDeviceSmartPass, on by default) and the way to its phase stops.
struct SmartAutoPassToggle: View {
    @Environment(\.arenaBoard) private var arena
    @Environment(\.arenaOpenPhaseStops) private var openPhaseStops
    @AppStorage(OnDeviceSmartPass.enabledKey) private var isOn = true
    @AppStorage(OnDeviceSmartPass.stopForOwnSpellsKey) private var stopForOwn = false
    @AppStorage(OnDeviceSmartPass.stopForThreatsKey) private var stopForThreats = true
    @State private var showStops = false

    var body: some View {
        VStack(alignment: .leading, spacing: arena ? 0 : 10) {
            SettingToggle(title: "Smart Auto-Pass", isOn: $isOn, identifier: "settings.smartAutoPass",
                          subtitle: "Passes for you when you have nothing to play, and skips steps you don’t stop at.")
            SettingToggle(title: "Stop for My Own Spells", isOn: $stopForOwn, identifier: "settings.stopForOwnSpells",
                          subtitle: "Off: your own spells and triggers resolve without a stop.")
                .disabled(!isOn)
            SettingToggle(title: "Stop for Removal", isOn: $stopForThreats, identifier: "settings.stopForThreats",
                          subtitle: "An opponent's spell that destroys, exiles or takes your permanents waits for you, even when you can't answer it.")
            phaseStops.disabled(!isOn)
        }
        .modifier(TavernSettingsPanel())
        .sheet(isPresented: $showStops) { PhaseStopsSheet().environment(\.boardPanelClose, nil) }
    }

    @ViewBuilder private var phaseStops: some View {
        if arena {
            PlayRow(title: String(localized: "Phase Stops"), value: "", identifier: "settings.phaseStops", action: open)
                .opacity(isOn ? 1 : 0.45)
        } else {
            Button(action: open) { Label("Phase Stops", sign: "hand.raised.fill").frame(maxWidth: .infinity) }
                .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                .accessibilityIdentifier("settings.phaseStops")
        }
    }

    private func open() { if let openPhaseStops { openPhaseStops() } else { showStops = true } }
}

/// Game speed: how long opponents' plays stay on screen (GameSpeed).
struct GameSpeedRow: View {
    @AppStorage(GameSpeed.key) private var stored = GameSpeed.standard.rawValue

    var body: some View {
        SettingChoice(title: String(localized: "Game Speed"),
                      options: GameSpeed.allCases.map { ($0, $0.title, "settings.speed.\($0.rawValue)") },
                      selection: Binding(get: { GameSpeed.resolved(stored) }, set: { stored = $0.rawValue }))
    }
}

// MARK: - Phase stops

/// Opens Phase Stops as a page of Options (Gameplay's Phase Stops button) instead of a sheet.
private struct ArenaOpenPhaseStopsKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }

extension EnvironmentValues {
    var arenaOpenPhaseStops: (() -> Void)? {
        get { self[ArenaOpenPhaseStopsKey.self] }
        set { self[ArenaOpenPhaseStopsKey.self] = newValue }
    }
}

/// The phase stops on their own sheet, or on the Arena board's panel; also opened by tapping the phase plate in a game.
struct PhaseStopsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.boardPanelClose) private var panelClose
    @Environment(\.arenaBoard) private var arena
    /// Closes the sheet, or the Arena board's panel on the table.
    private func close() { if let panelClose { panelClose() } else { dismiss() } }

    var body: some View {
        VStack(spacing: 0) {
            if arena {
                ArenaPanelHeader(title: String(localized: "Phase Stops"), closeIdentifier: "phaseStops.close")
                    .environment(\.arenaPanelClose, close)
            } else {
                tavernHeader
            }
            ScrollView { PhaseStopsGrid().padding(.horizontal, arena ? 20 : 18).padding(.vertical, arena ? 12 : 18) }
        }
        .background { TavernSheetBackground() }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(ArenaMenuStyle.scheme)
    }

    private var tavernHeader: some View {
        HStack {
            TavernPanelTitle(text: "Phase Stops")
            Spacer()
            Button { close() } label: { TavernSealLabel() }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("phaseStops.close")
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
    }
}

/// Where smart auto-pass stops when you have something to play: one row per step, a stop for
/// your turn and one for your opponents' turns.
struct PhaseStopsGrid: View {
    @Environment(\.arenaBoard) private var arena
    @AppStorage(OnDeviceSmartPass.enabledKey) private var enabled = true
    @AppStorage(OnDeviceSmartPass.stopsKey) private var raw = OnDeviceSmartPass.Settings.encode(OnDeviceSmartPass.defaultStops)

    private var explanation: String {
        enabled ? "With something to play, the game stops at the steps you mark. With nothing to play it passes for you. It stops when you can answer an opponent's spell or attack, and lets your own spells resolve unless you turn on Stop for My Own Spells in Settings."
                : "Smart Auto-Pass is off, so every step waits for you. Turn it on in Settings to use these stops."
    }

    var body: some View {
        let stops: Set<String> = OnDeviceSmartPass.Settings.decode(raw)
        VStack(alignment: .leading, spacing: 0) {
            // In the Arena look the grid speaks for itself (AGENTS.md: no helper text); off, it says why nothing stops.
            if !arena || !enabled {
                Text(explanation)
                    .font(arena ? ArenaMenuStyle.font(14, .medium) : .board(13, design: .serif))
                    .foregroundStyle(arena ? ArenaMenuStyle.dim : TavernPalette.parchment.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12)
            }
            header
            ForEach(OnDeviceSmartPass.Step.allCases) { step in
                PhaseStopRow(step: step, stops: stops, toggle: toggle)
            }
            Button("Reset Stops") { raw = OnDeviceSmartPass.Settings.encode(OnDeviceSmartPass.defaultStops) }
                .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                .frame(maxWidth: .infinity, alignment: arena ? .leading : .center)
                .padding(.top, 14)
                .accessibilityIdentifier("phaseStops.reset")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Spacer()
            PhaseStopColumnTitle(text: String(localized: "Your turn"))
            PhaseStopColumnTitle(text: String(localized: "Theirs"))
        }
        .padding(.bottom, 4)
    }

    private func toggle(_ key: String) {
        var next: Set<String> = OnDeviceSmartPass.Settings.decode(raw)
        if next.contains(key) { next.remove(key) } else { next.insert(key) }
        raw = OnDeviceSmartPass.Settings.encode(next)
    }
}

/// Whose turn a column of stops is for: ordinary letters in the menus, engraved capitals on the Hearth board.
private struct PhaseStopColumnTitle: View {
    let text: String
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        Group {
            if arena {
                Text(text).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
            } else {
                Text(text.plated).font(ArenaMenuStyle.title(.plate(10), .heavy)).plated(0.8)
                    .foregroundStyle(BrandTheme.brassGradient)
            }
        }
        .frame(width: 76)
    }
}

/// One step: its name, then the stop for your turn and the stop for your opponents' turns.
private struct PhaseStopRow: View {
    let step: OnDeviceSmartPass.Step
    let stops: Set<String>
    let toggle: (String) -> Void
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(step.title)
                    .font(arena ? .board(16, .medium) : .plaque(15, .semibold))
                    .foregroundStyle(arena ? ArenaMenuStyle.text : TavernPalette.parchment)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                PhaseStopButton(step: step, myTurn: true, isOn: stops.contains(OnDeviceSmartPass.stopKey(step, myTurn: true)), toggle: toggle)
                PhaseStopButton(step: step, myTurn: false, isOn: stops.contains(OnDeviceSmartPass.stopKey(step, myTurn: false)), toggle: toggle)
            }
            .frame(minHeight: 48)
            Rectangle().fill(arena ? ArenaMenuStyle.veil(0.08) : TavernPalette.brass.opacity(0.35)).frame(height: 1)
        }
    }
}

/// A stop: ember glass with a raised hand when set, dark leather when the step passes. In the Arena look a raised hand in an
/// ember disc when set, an empty quiet one when not.
private struct PhaseStopButton: View {
    let step: OnDeviceSmartPass.Step
    let myTurn: Bool
    let isOn: Bool
    let toggle: (String) -> Void
    @Environment(\.arenaBoard) private var arena

    private var key: String { OnDeviceSmartPass.stopKey(step, myTurn: myTurn) }
    private var tint: Color { isOn ? Color(red: 1, green: 0.91, blue: 0.66) : TavernPalette.brass.opacity(0.6) }
    private var material: TavernFill.Material { isOn ? .ember : .leather }
    private var label: String {
        let side: String = myTurn ? String(localized: "your turn") : String(localized: "opponents’ turns")
        return "\(step.title), \(side)"
    }

    var body: some View {
        Button { toggle(key) } label: { if arena { disc } else { plaque } }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityLabel(label)
            .accessibilityValue(isOn ? String(localized: "Stop") : String(localized: "Pass"))
            .accessibilityAddTraits(isOn ? AccessibilityTraits.isSelected : [])
            .accessibilityIdentifier("phaseStops.\(key)")
    }

    @ViewBuilder private var disc: some View {
        if LookSkin.look == .ember {
            // Plates, as every switch of this look.
            Image(sign: "hand.raised.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(LookChip.words(on: true)).opacity(isOn ? 1 : 0)
                .frame(width: 44, height: 32).background { LookChip(on: isOn).opacity(isOn ? 1 : 0.7) }
                .frame(width: 76, height: 44).contentShape(Rectangle())
        } else { round }
    }

    private var round: some View {
        Circle().fill(isOn ? AnyShapeStyle(ArenaMenuStyle.orange) : AnyShapeStyle(ArenaMenuStyle.veil(0.09)))
            .frame(width: 34, height: 34)
            .overlay { if isOn { Image(sign: "hand.raised.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(.white) } }
            .shadow(color: isOn ? ArenaMenuStyle.ember.opacity(0.35) : .clear, radius: 6)
            .frame(width: 76, height: 44).contentShape(Rectangle())
    }

    private var plaque: some View {
        Image(sign: isOn ? "hand.raised.fill" : "circle.dotted")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 76, height: 36)
            .background { TavernFill(material: material).clipShape(Capsule()).padding(1.5) }
            .overlay { TavernCapsuleRim(thin: true) }
            .contentShape(Capsule())
    }
}

/// One group of settings: on the page itself in the Arena look, menus and board alike (Caleb, 2026-12-30: no boxes); a leather
/// panel in brass trim with parchment text on the Hearth board.
struct TavernSettingsPanel: ViewModifier {
    @Environment(\.arenaBoard) private var arena

    func body(content: Content) -> some View {
        if arena {
            content
                .foregroundStyle(ArenaMenuStyle.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            content
                .foregroundStyle(TavernPalette.parchment)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .modifier(TavernPanelChrome(tavern: true, cornerRadius: 10))
        }
    }
}
