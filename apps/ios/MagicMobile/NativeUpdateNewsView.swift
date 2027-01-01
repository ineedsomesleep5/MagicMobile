import SwiftUI

/// What's new: every release as its picture, its name and what it brought, on the page itself (Caleb, 2026-12-30: "the
/// settings and inbox have the old UI look"). The newest stands large at the top with its notes open; a tap opens an older one
/// in place. The build, XMage's news and the links are the last row, About & links.
/// Bundled release notes remain readable offline. Upstream links never imply installed support.
struct NativeUpdateNewsView: View {
    let upstreamCommit: String?
    /// Opens Send feedback (the same screen as Options).
    var onFeedback: () -> Void = {}
    @State private var open: Set<String> = Set(UpdateNews.messages.prefix(1).map(\.id))
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let aboutID = "about"

    var body: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: String(localized: "What's new"), closeIdentifier: "updates.close")
            if verticalSizeClass == .compact {
                // Sideways the newest has the left of the screen, as the art has on Play.
                HStack(alignment: .top, spacing: 0) {
                    page { newest }
                    page { older }
                }
            } else {
                page { newest; older }
            }
        }
        .tint(ArenaMenuStyle.gold)
        .preferredColorScheme(ArenaMenuStyle.scheme)
    }

    private func page<Rows: View>(@ViewBuilder _ rows: @escaping () -> Rows) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) { rows() }
                    .frame(maxWidth: 560).frame(maxWidth: .infinity)
                    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .mask(ArenaScrollFade(depth: 22))
            // The last row opens under the screen's foot: bring it up, so what opened is in view.
            .onChange(of: open.contains(Self.aboutID)) { _, shown in
                if shown { withAnimation(.easeOut(duration: 0.3)) { reader.scrollTo(Self.aboutID, anchor: .top) } }
            }
        }
    }

    @ViewBuilder private var newest: some View {
        if let message = UpdateNews.messages.first {
            entry(message) { UpdateNewsLead(message: message) }.padding(.bottom, 14)
        }
    }

    @ViewBuilder private var older: some View {
        ForEach(UpdateNews.messages.dropFirst()) { message in
            entry(message) { UpdateNewsRow(message: message, open: open.contains(message.id)) }
        }
        VStack(alignment: .leading, spacing: 0) {
            let shown = open.contains(Self.aboutID)
            toggle(Self.aboutID) { PlayRowLabel(title: String(localized: "About & links"), symbol: shown ? "chevron.up" : "chevron.down") }
                .accessibilityLabel(String(localized: "About & links"))
            if shown { about.transition(.opacity) }
        }
        .id(Self.aboutID)
    }

    /// A release: a tap on it opens its notes under it, or puts them away.
    private func entry<Face: View>(_ message: UpdateNewsMessage, @ViewBuilder face: () -> Face) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            toggle(message.id, label: face)
            if open.contains(message.id), !message.notes.isEmpty {
                UpdateNewsNotes(message: message).padding(.bottom, 14).transition(.opacity)
            }
        }
    }

    private func toggle<Face: View>(_ id: String, @ViewBuilder label: () -> Face) -> some View {
        let shown = open.contains(id)
        return Button {
            GameAudio.shared.play(shown ? .uiBack : .uiOpen)
            withAnimation(.easeOut(duration: 0.22)) { if shown { open.remove(id) } else { open.insert(id) } }
        } label: { label() }
            .buttonStyle(BrandPressStyle())
            .accessibilityAddTraits(shown ? [.isSelected] : [])
            .accessibilityHint(shown ? String(localized: "Closes the message") : String(localized: "Opens the message"))
            .accessibilityIdentifier("updates.inbox.\(id)")
    }

    // MARK: About & links

    @ViewBuilder private var about: some View {
        SettingValue(title: String(localized: "Installed build"), value: "MagicMobile \(InstalledBuild.text)")
        UpdateNewsSection(title: String(localized: "XMage news"),
                          footer: String(localized: "Opens GitHub. Upstream changes are not installed automatically. New cards and abilities become available only after a compatible MagicMobile build is tested and released.")) {
            link(String(localized: "XMage release notes"), URL(string: "https://github.com/magefree/mage/releases")!)
            link(String(localized: "Latest upstream changes"), URL(string: "https://github.com/magefree/mage/commits/master/")!)
        }
        UpdateNewsSection(title: String(localized: "About"),
                          footer: String(localized: "Independent fan project. Not affiliated with Wizards of the Coast. Magic: The Gathering and card artwork belong to their respective owners."),
                          footerIdentifier: "updates.fanContentNotice") {
            PlayRow(title: String(localized: "Send feedback"), value: "", identifier: "updates.feedback", action: onFeedback)
            Text(String(localized: "Card images from Scryfall")).font(ArenaMenuStyle.label(16, .medium))
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).settingRule()
            link(String(localized: "Privacy"), URL(string: "https://magicmobile-downloads.vercel.app/privacy/")!, identifier: "updates.privacy")
        }
        UpdateNewsSection(title: String(localized: "Support MagicMobile"), footer: SupportProject.note) {
            link(SupportProject.action, SupportProject.url, identifier: "updates.support")
        }
    }

    private func link(_ title: String, _ url: URL, identifier: String = "") -> some View {
        Link(destination: url) { PlayRowLabel(title: title, symbol: "arrow.up.right") }
            .accessibilityLabel(title).accessibilityIdentifier(identifier)
    }
}

/// The newest release: its picture across the page with its name on it, as Home's news is, and what it is about.
private struct UpdateNewsLead: View {
    let message: UpdateNewsMessage
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            picture
            Text(message.lede).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 14)
        .contentShape(Rectangle())
    }

    private var picture: some View {
        ZStack(alignment: .bottomLeading) {
            ArenaArt(name: message.art, colors: message.colors, variant: .inspection, focus: 0.3)
            LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: ArenaGlass.ground.opacity(0.72), location: 0.6),
                                   .init(color: ArenaGlass.ground.opacity(0.96), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(String(localized: "New")).foregroundStyle(ArenaMenuStyle.emberWord)
                    Text(message.date).foregroundStyle(ArenaMenuStyle.text.opacity(0.8))
                }
                .font(ArenaMenuStyle.font(14, .semibold))
                Text(message.title).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
                    .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
            }
            .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 4, y: 1)
            .padding(16)
        }
        .frame(height: verticalSizeClass == .compact ? 168 : 236)
        .clipShape(LookPicture(radius: 18))
    }
}

/// An older release: its picture beside its name, what it is about and the day it came.
private struct UpdateNewsRow: View {
    let message: UpdateNewsMessage
    let open: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ArenaArt(name: message.art, colors: message.colors, focus: 0.3)
                .frame(width: 112, height: 84)
                .clipShape(LookPicture(radius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(message.title).font(ArenaMenuStyle.title(18)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Text(message.lede).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.78))
                    .lineLimit(open ? nil : 2).fixedSize(horizontal: false, vertical: true)
                Text(message.date).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// All a release brought, one line of thought at a time.
private struct UpdateNewsNotes: View {
    let message: UpdateNewsMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(message.notes.enumerated()), id: \.offset) { _, note in
                Text(note).font(ArenaMenuStyle.font(15, .regular)).foregroundStyle(ArenaMenuStyle.text.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("updates.message.\(message.id)")
    }
}

/// One release's message in the inbox: a card's art, the title and the day it came, and what it brought.
struct UpdateNewsMessage: Identifiable {
    let id: String
    let title: String
    /// The day the release notes were written.
    let day: Int
    var month = 10
    var year = 2026
    let art: String
    let colors: [String]
    let lede: String
    let notes: [String]

    var date: String {
        let components = DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day)
        return components.date?.formatted(date: .long, time: .omitted) ?? ""
    }
}

/// The releases' notes, newest first, dated by the day they were written (git history of this file).
enum UpdateNews {
    static let messages: [UpdateNewsMessage] = [
        UpdateNewsMessage(id: "ember", title: String(localized: "Ember, the eighth look"), day: 1, month: 1, year: 2027,
                          art: "Prosper, Tome-Bound", colors: ["B", "R"],
                          lede: String(localized: "A loud comic-book night: characters step out of their cards, hits burst and words slam onto the table."),
                          notes: [
                            String(localized: "Change your look in the middle of a game: the gear, then Look."),
                            String(localized: "In Tavern the fire, candles and lantern are real 3D now, and their light moves."),
                            String(localized: "Your hand follows your finger more closely. Swipe to read card by card, hold to see one whole."),
                            String(localized: "What your opponent casts stays in view long enough to read before it happens."),
                            String(localized: "Lands stand in full view. Tuck Lands in Settings, under Board, puts them behind your creatures."),
                          ]),
        UpdateNewsMessage(id: "seven-looks", title: String(localized: "Seven looks to play in"), day: 1, month: 1, year: 2027,
                          art: "Atraxa, Praetors' Voice", colors: ["W", "U", "B", "G"],
                          lede: String(localized: "Modern, Ink, Arcana, Tavern, Observatory and The Gate each draw the menus, your decks and the table in their own way. Classic is still here."),
                          notes: [
                            String(localized: "Choose one in Settings, under Look. You can change it at any time."),
                            String(localized: "Full-Art Cards shows our own cards in a game, or the printed ones. In Tavern, Card Frames takes the frames off the battlefield."),
                            String(localized: "Each look moves in its own way: how a turn is called, a page turns and a rank is won. Attacks, blocks and abilities have new animations in all of them."),
                            String(localized: "Card art is framed on its character, wherever a picture is cut to fit."),
                            String(localized: "Drafted decks stay on your shelf and earn a booster after every game."),
                            String(localized: "Win very fast in Ranked and the AI brings a stronger deck, one that answers yours. Every win still counts."),
                          ]),
        UpdateNewsMessage(id: "draft-pages", title: String(localized: "Draft, on the whole screen"), day: 31, month: 12,
                          art: "Kenrith, the Returned King", colors: ["W", "U", "B", "R", "G"],
                          lede: String(localized: "The Commander Draft has new pages from the first pack to the finished deck."),
                          notes: [
                            String(localized: "Boosters stand beside their names, and each page takes the colors of the pack you open."),
                            String(localized: "Your drafted deck is one page: its commander, curve, lands and cards, with a single button."),
                            String(localized: "A draft you left waits under Continue. Starting a new one is always one tap away."),
                            String(localized: "Card pictures are smaller to download, so they show sooner and take less room."),
                          ]),
        UpdateNewsMessage(id: "new-menus", title: String(localized: "New menus, deck to table"), day: 30, month: 12,
                          art: "Jadzia Dax, Living Legacy", colors: ["G"],
                          lede: String(localized: "Home, Play, Tables, Ranked, your profile and Options share one new look, and a game is fewer taps away."),
                          notes: [
                            String(localized: "Play goes straight to setting up the game with the deck you chose, with a picture for every way to play."),
                            String(localized: "Tables has a page of its own. Join one, enter a code or host yours."),
                            String(localized: "Ideas in Deck Studio takes a deck to another bracket: pick the bracket, then swap card by card or all at once."),
                            String(localized: "Your opening hand is spread out with every card's name and text. Hold one to see it whole."),
                            String(localized: "View Battlefield keeps the card on the stack in sight while you decide."),
                            String(localized: "The board draws less each moment, and the AI takes shorter turns outside Ranked."),
                          ]),
        UpdateNewsMessage(id: "undo-tables", title: String(localized: "Undo, and tables your way"), day: 30, month: 12,
                          art: "Time Reversal", colors: ["U"],
                          lede: String(localized: "Take back a play against the AI, and host a table that takes only the decks you want to meet."),
                          notes: [
                            String(localized: "Undo sits by the main button in games against the AI, except Ranked. Go back one play or several; the cards you draw stay the same."),
                            String(localized: "Host a table for Bracket 3 only, casual, precons only and more. The game checks each deck before it sits down."),
                            String(localized: "Play the AI while your table fills. It stays open, and you're told when it's ready."),
                            String(localized: "Game Speed in Options, under Gameplay: Relaxed, Standard or Fast."),
                            String(localized: "A card did something wrong? Report it from the game menu or from the card itself."),
                          ]),
        UpdateNewsMessage(id: "trophies-placements", title: String(localized: "Placements and trophies"), day: 1, month: 11,
                          art: "Trophy Mage", colors: ["U"],
                          lede: String(localized: "Every season now starts with five placement matches, and there are twelve new trophies to earn."),
                          notes: [
                            String(localized: "A placement win climbs two divisions and a loss costs nothing. The highest start is Gold II, or Platinum IV if you made Mythic last season."),
                            String(localized: "Games you already played this season count toward your placements."),
                            String(localized: "New trophies wait on your profile, dark until you earn them."),
                          ]),
        UpdateNewsMessage(id: "living-worlds", title: String(localized: "Living worlds"), day: 1, month: 11,
                          art: "Valakut, the Molten Pinnacle", colors: ["R"],
                          lede: String(localized: "Four new tables that move, sound alive and answer the game: Volcano, Utopia, Halloween and Radio Night."),
                          notes: [
                            String(localized: "Every game draws a table at random. To pick one, choose Advanced in Quick Match or set up a Custom Table."),
                            String(localized: "Tap a lit corner of the table and it answers."),
                            String(localized: "World Sounds has its own switch in Options, under Audio."),
                          ]),
        UpdateNewsMessage(id: "own-art", title: String(localized: "Your own card art"), day: 27,
                          art: "Zur the Enchanter", colors: ["W", "U", "B"],
                          lede: String(localized: "Put your own picture on any card in Deck Studio. It becomes the whole card, follows you to every phone and browser you sign in on, and only you see it."),
                          notes: [
                            String(localized: "The art you chose shows from a game's first moment, without the default art swapping in."),
                            String(localized: "Smart Auto-Pass waits on your own trigger when you have an ability that can use it, like Gogo copying Zur's attack trigger."),
                            String(localized: "The starting roll says \"You roll\" when it's your turn to roll."),
                          ]),
        UpdateNewsMessage(id: "arena-menus", title: String(localized: "The menus follow the Arena board"), day: 22,
                          art: "Rhystic Study", colors: ["U"],
                          lede: String(localized: "Every menu now matches the Arena board: Play opens a panel beside your deck boxes, and the boxes open when you choose one."),
                          notes: [
                            String(localized: "Your decks stand in boxes with the commander on the front; the one you choose opens and its commander rises out."),
                            String(localized: "Play is a panel on the right with Find Match, Friends and Recently Played, and a search waits in it with a timer."),
                            String(localized: "Decks, Options, Updates, Downloads and How to Play open as panels over the room."),
                            String(localized: "Held sideways, the deck builder shows the cards to add beside your deck as a list."),
                          ]),
        UpdateNewsMessage(id: "messages", title: String(localized: "Messages and the Ranked Hall"), day: 17,
                          art: "Kynaios and Tiro of Meletis", colors: ["W", "U", "R", "G"],
                          lede: String(localized: "Message your friends from Friends, or from the game menu in the middle of a game. A banner shows a new message."),
                          notes: [
                            String(localized: "Repeat a combo: do the same thing three times in a turn and the game offers to repeat it, as many times as you pick, until you can't, or until they lose. It waits for your triggers and keeps choosing the same kind of target."),
                            String(localized: "Ranked opens the Ranked Hall, with a live leaderboard of this season's players and who's online."),
                            String(localized: "Spread-out token piles stack back up with the Stack chip."),
                          ]),
        UpdateNewsMessage(id: "sign-in", title: String(localized: "Keep your profile"), day: 8,
                          art: "Atraxa, Praetors' Voice", colors: ["W", "U", "B", "G"],
                          lede: String(localized: "Sign in with Apple or Google on the Profile screen, and your name, friends and rank follow you to any phone."),
                          notes: []),
        UpdateNewsMessage(id: "turns", title: String(localized: "Smoother turns"), day: 7,
                          art: "Thousand-Year Storm", colors: ["U", "R"],
                          lede: String(localized: "Your spells resolve without an extra tap. Turn off Pass After Casting in Options to hold priority."),
                          notes: [
                            String(localized: "Don't ask again: tick it on a card's \"you may\" question and the game answers it for you for the rest of the game. Change your mind in the game menu."),
                            String(localized: "Resolve all: one tap lets a pile of triggers on the stack resolve, and it stops if an opponent responds."),
                            String(localized: "Pick any number of cards at once with Select all, and remember which of your triggers goes first."),
                            String(localized: "The AI waits less while your triggers resolve, and XMage is updated with 78 new cards and many card fixes."),
                          ]),
        UpdateNewsMessage(id: "table", title: String(localized: "More on the table"), day: 7,
                          art: "Courser of Kruphix", colors: ["G"],
                          lede: String(localized: "When you can see the top of your library, it sits beside your portrait. Tap it to see it large and cast or play it."),
                          notes: [
                            String(localized: "The stack shows what resolves next, whose it is, its targets, and Resolve all."),
                            String(localized: "Your portrait glows when you can cast from your graveyard, exile or the top of your library, not only your commander, and the zone menu says which."),
                            String(localized: "A small sun or moon shows when it's day or night, the storm count shows under the turn plate, and City's Blessing shows on your medallion."),
                            String(localized: "The starting roll has more table: the header sits at the top and the dice get the room below it."),
                          ]),
        UpdateNewsMessage(id: "art", title: String(localized: "Choose your card art"), day: 7,
                          art: "Krenko, Mob Boss", colors: ["R"],
                          lede: String(localized: "Choose the artwork for any card in Deck Studio. Your pick shows in games and offline, survives export and import, and online images match it."),
                          notes: [String(localized: "The offline download now includes every token and emblem.")]),
        UpdateNewsMessage(id: "profile", title: String(localized: "Your games at a glance"), day: 6,
                          art: "Edgar Markov", colors: ["W", "B", "R"],
                          lede: String(localized: "Your profile shows win rate, favourite commanders, colours and rank history. Your game history lives there now."),
                          notes: [
                            String(localized: "Find friends as you type their name, and open any player's profile. Choose whether yours is public, friends only or private."),
                            String(localized: "The starting roll happens on the table: every player's d20 tumbles across it and lands."),
                          ]),
        UpdateNewsMessage(id: "battery", title: String(localized: "Easier on your battery"), day: 5,
                          art: "Lightning Greaves", colors: [],
                          lede: String(localized: "The game rests while it waits for you, and the app is a smaller download."),
                          notes: []),
        UpdateNewsMessage(id: "ranked", title: String(localized: "Ranked seasons"), day: 4,
                          art: "Elesh Norn, Grand Cenobite", colors: ["W"],
                          lede: String(localized: "Climb from Bronze to Mythic in monthly seasons, against players near your rank or an AI at your tier."),
                          notes: [
                            String(localized: "Quick Match: one AI at your deck's bracket, or choose its bracket, deck and skill."),
                            String(localized: "Challenge a friend to a Quick Match, or to Ranked when you're in the same tier. Friend ranked games count."),
                            String(localized: "Every deck shows its Commander bracket, with the Game Changers and combos behind it."),
                            String(localized: "Your profile: rank, season history, stats, achievements, titles and match history. Your profile picture is your favorite commander's art."),
                            String(localized: "21 new included decks from Bracket 1 to 4, for you and for the AI."),
                            String(localized: "A real 3D tavern room behind the menu that shifts as you tilt your phone, with flickering candles."),
                          ]),
        UpdateNewsMessage(id: "tavern", title: String(localized: "A new table"), day: 3,
                          art: "Prossh, Skyraider of Kher", colors: ["B", "R", "G"],
                          lede: String(localized: "A new table with painted card frames, in portrait and landscape, and every spell cast with its own moment at the centre of it."),
                          notes: [
                            String(localized: "Tap a player's medallion for their counters, poison and commander damage, and swap between opponents."),
                            String(localized: "Big boards run smoother: identical tokens stack once there are eight."),
                            String(localized: "A Back button while declaring attackers and blockers."),
                            String(localized: "Friends, table chat and invite links that open straight into your table."),
                          ]),
    ]
}

/// The tip jar. Every support link opens the download site's support page in the browser (never an
/// in-app purchase or a payment page). That page (apps/site/public/support) holds the donation link,
/// so changing the provider never needs an app update.
enum SupportProject {
    static let url = URL(string: "https://magicmobile-downloads.vercel.app/support/")!
    static let dismissedKey = "magicmobile.supportBanner.dismissed"
    static let pitch = "Enjoying MagicMobile? Help cover server costs."
    static let action = "Help cover server costs"
    static let note = "MagicMobile is free with no ads. Tips help pay for the servers and open in your browser. Unofficial fan app, not affiliated with Wizards of the Coast."
}

/// A small strip at the foot of the main menu. Its x hides it for good; Settings and Updates keep the link.
struct SupportBanner: View {
    @AppStorage(SupportProject.dismissedKey) private var dismissed = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        if !dismissed {
            HStack(spacing: 0) {
                Button { openURL(SupportProject.url) } label: {
                    HStack(spacing: 7) {
                        Image(sign: "heart.fill").foregroundStyle(TavernPalette.ember)
                        Text(SupportProject.pitch).lineLimit(1).minimumScaleFactor(0.7)
                        Image(sign: "arrow.up.right").font(.system(size: 10, weight: .heavy))
                    }
                    .font(ArenaMenuStyle.font(13, .semibold))
                    .foregroundStyle(TavernPalette.parchment.opacity(0.85))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("menu.support")
                Button { dismissed = true } label: {
                    Image(sign: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(TavernPalette.parchment.opacity(0.6))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide support banner")
                .accessibilityIdentifier("menu.support.dismiss")
            }
            .padding(.leading, 14)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            .overlay(Capsule().strokeBorder(TavernPalette.brass.opacity(0.35), lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }
}

/// Options' Support page: what tips pay for, and the way to give one.
struct SupportSettingsPanel: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(SupportProject.note)
                .font(ArenaMenuStyle.font(16, .regular))
                .foregroundStyle(ArenaMenuStyle.text)
                .fixedSize(horizontal: false, vertical: true)
            Button { openURL(SupportProject.url) } label: { Label(SupportProject.action, sign: "heart.fill") }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 19))
                .frame(maxWidth: 420).frame(height: 54)
                .accessibilityIdentifier("settings.support")
        }
        .padding(.top, 6)
    }
}

/// A part of About & links: its heading, its rows and the small print under them.
private struct UpdateNewsSection<Content: View>: View {
    let title: String
    var footer: String? = nil
    var footerIdentifier: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlayHead(text: title)
            content
            if let footer {
                Text(footer).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .accessibilityIdentifier(footerIdentifier ?? "")
            }
        }
        .foregroundStyle(ArenaMenuStyle.text)
    }
}
