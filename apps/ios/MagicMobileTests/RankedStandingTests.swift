import XCTest
@testable import MagicMobile

/// The server keeps the ranked standing (mm_ranked_standing); the phone counts each result at once, sends ranked
/// AI results with their ticket, and adopts the server's standing when nothing is still on its way.
@MainActor
final class RankedStandingTests: XCTestCase {
    private let october = Date(timeIntervalSince1970: 1_791_000_000) // October 2026

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("RankedStandingTests-\(UUID().uuidString)")
    }

    private func standing(season: String = "2026-10", points: Int, peak: Int? = nil, wins: Int = 0, losses: Int = 0,
                          unsettled: Int = 0, history: String = "[]") throws -> RankedStanding {
        let json = """
        {"seeded": true, "unsettled": \(unsettled), "season": "\(season)", "points": \(points), "peakPoints": \(peak ?? points),
         "wins": \(wins), "losses": \(losses), "draws": 0, "winStreak": 2, "history": \(history), "settlement": "counted",
         "change": {"outcome": "win"}}
        """
        return try RankedStanding.parse(Data(json.utf8))
    }

    private func play(_ store: PlayerRecordStore, _ outcome: RankOutcome, human: Bool = false) {
        _ = store.record(mode: .ranked, outcome: outcome, opponents: [.init(name: "Foe", commander: nil, isAI: !human)],
                         opponentBracket: 2, aiSkill: 1, deckID: "precon:x", deckName: "Goblins", commander: "Krenko, Mob Boss",
                         colors: ["R"], deckBracket: 2, turns: 9)
    }

    func testParsesTheServerStanding() throws {
        let value = try standing(points: 9, peak: 12, wins: 5, losses: 2,
                                 history: #"[{"season": "2026-09", "finalPoints": 30, "peakPoints": 33, "wins": 9, "losses": 4}]"#)
        XCTAssertEqual(value.points, 9)
        XCTAssertEqual(value.history?.first?.finalPoints, 30)
        XCTAssertEqual(value.settlement, "counted")
    }

    func testTheServersAnswerReplacesThePhonesGuessOnThatGame() throws {
        let store = PlayerRecordStore(directory: directory(), now: { self.october })
        let ticket = UUID()
        store.beginRankedAIGame(ticket: ticket, seeded: true)
        play(store, .win)
        XCTAssertEqual(store.matches.first?.rankedTicket, ticket)
        // Counted: the server's own move on the ladder.
        let counted = try RankedStanding.parse(Data(#"{"seeded": true, "unsettled": 0, "season": "2026-10", "points": 6, "peakPoints": 6, "wins": 1, "losses": 0, "draws": 0, "winStreak": 1, "settlement": "counted", "change": {"pointsBefore": 4, "pointsAfter": 6, "bonuses": ["underdog"]}, "check": null}"#.utf8))
        store.settleRanked(ticket: ticket, settlement: counted.settlement, check: counted.check, change: counted.change)
        XCTAssertEqual(store.matches.first?.rankChange?.after, RankPosition(points: 6))
        XCTAssertEqual(store.matches.first?.rankChange?.bonuses, [.underdog])
        XCTAssertNil(store.matches.first?.rankNote)
        // Held back: no move, and why.
        store.settleRanked(ticket: ticket, settlement: "unverified", check: "too_short", change: nil)
        XCTAssertEqual(store.matches.first?.rankChange?.pipDelta, 0)
        XCTAssertEqual(store.matches.first?.rankNote, "Not ranked: wins before turn 5 don't count")
        XCTAssertEqual(RankSettlement.note("unverified", check: "too_short", deckBracket: 5), "Not ranked: wins before turn 3 don't count")
        XCTAssertEqual(RankSettlement.note("capped", check: nil, deckBracket: 2), "Not ranked: 12 ranked wins a day")
        XCTAssertNil(RankSettlement.note("counted", check: nil, deckBracket: 2))
    }

    func testAdoptsTheServerStanding() throws {
        let store = PlayerRecordStore(directory: directory(), now: { self.october })
        play(store, .win)
        store.adopt(try standing(points: 9, peak: 12, wins: 5, losses: 2))
        XCTAssertEqual(store.rank.position, RankPosition(tier: .bronze, division: 2, pips: 1))
        XCTAssertEqual(store.rank.peak, RankPosition(tier: .bronze, division: 1, pips: 0))
        XCTAssertEqual(store.rank.wins, 5)
        XCTAssertEqual(store.rank.losses, 2)
        XCTAssertEqual(store.rank.winStreak, 2)
        // The match history the phone recorded stays.
        XCTAssertEqual(store.matches.count, 1)
    }

    func testKeepsItsOwnCountWhileAResultIsOnItsWay() throws {
        let store = PlayerRecordStore(directory: directory(), now: { self.october })
        play(store, .win)
        let shown = store.rank
        // A friend match the other side hasn't reported yet.
        store.adopt(try standing(points: 0, unsettled: 1))
        XCTAssertEqual(store.rank, shown)
        // An AI result not sent yet.
        store.beginRankedAIGame(ticket: UUID())
        play(store, .win)
        XCTAssertEqual(store.pendingRankedResults.count, 1)
        let afterSecond = store.rank
        store.adopt(try standing(points: 1))
        XCTAssertEqual(store.rank, afterSecond)
    }

    func testANewSeasonOnTheServerRollsOverAndKeepsItsHistory() throws {
        let store = PlayerRecordStore(directory: directory(), now: { self.october })
        for _ in 0..<3 { play(store, .win) }
        store.adopt(try standing(season: "2026-11", points: 4,
                                 history: #"[{"season": "2026-10", "finalPoints": 20, "peakPoints": 22, "wins": 9, "losses": 4}]"#))
        XCTAssertEqual(store.rank.season, "2026-11")
        XCTAssertEqual(store.rank.position, RankPosition(points: 4))
        XCTAssertEqual(store.rank.history.first?.season, "2026-10")
        XCTAssertEqual(store.rank.history.first?.final, RankPosition(points: 20))
        XCTAssertEqual(store.rank.history.first?.wins, 9)
        // An older season from the server never replaces a newer one on the phone.
        let current = store.rank
        store.adopt(try standing(season: "2026-09", points: 60))
        XCTAssertEqual(store.rank, current)
    }

    func testRankedAIResultsWaitWithTheirTicketAcrossARelaunch() {
        let folder = directory()
        let store = PlayerRecordStore(directory: folder, now: { self.october })
        let ticket = UUID()
        store.beginRankedAIGame(ticket: ticket)
        play(store, .win)
        XCTAssertNil(store.rankedTicket)
        XCTAssertEqual(store.pendingRankedResults.map(\.ticket), [ticket])
        XCTAssertEqual(store.pendingRankedResults.first?.outcome, .win)
        // A game against a person never uses an AI ticket.
        store.beginRankedAIGame(ticket: UUID())
        play(store, .loss, human: true)
        XCTAssertEqual(store.pendingRankedResults.count, 1)
        XCTAssertNotNil(store.rankedTicket)

        let again = PlayerRecordStore(directory: folder, now: { self.october })
        XCTAssertEqual(again.pendingRankedResults.map(\.ticket), [ticket])
        XCTAssertEqual(again.rankedTicket, store.rankedTicket)
        again.resolvePendingRankedResult(ticket)
        XCTAssertTrue(again.pendingRankedResults.isEmpty)
        XCTAssertTrue(PlayerRecordStore(directory: folder, now: { self.october }).pendingRankedResults.isEmpty)
    }

    /// Bronze ranked faces only the three softest precons (C3's round-robin); an empty match falls back to every precon.
    func testBronzePicksOnlyTheGentlestPrecons() {
        let precons = AIDeckPool.all.filter(\.isPrecon)
        XCTAssertEqual(precons.count, 5)
        for roll in 0..<10 {
            let pick = AIDeckPool.pick(bracket: 2, avoidingCommander: nil, recent: [], preconsOnly: true,
                                       onlyPrecons: AIDeckPool.gentlestPrecons, in: precons) { _ in roll }
            XCTAssertTrue(AIDeckPool.gentlestPrecons.contains(pick?.id ?? ""), "\(String(describing: pick?.id))")
        }
        let fallback = AIDeckPool.pick(bracket: 2, avoidingCommander: nil, recent: [], preconsOnly: true,
                                       onlyPrecons: ["no-such-precon"], in: precons) { _ in 4 }
        XCTAssertNotNil(fallback)
    }

    /// Phase 5: a seeded ticket's result goes with the game record kept on the phone, and survives a relaunch.
    func testSeededTicketKeepsTheGameRecordWithTheResult() throws {
        let folder = directory()
        let store = PlayerRecordStore(directory: folder, now: { self.october })
        let ticket = UUID()
        store.beginRankedAIGame(ticket: ticket, seeded: true)
        let file = try XCTUnwrap(store.keepGameRecord(Data(#"{"format":"magicmobile-game-record"}"#.utf8)))
        _ = store.record(mode: .ranked, outcome: .win, opponents: [.init(name: "Foe", commander: nil, isAI: true)],
                         opponentBracket: 2, aiSkill: 1, deckID: "precon:x", deckName: "Goblins", commander: nil,
                         colors: ["R"], deckBracket: 2, turns: 9, gameRecordFile: file)
        let reloaded = PlayerRecordStore(directory: folder, now: { self.october })
        let pending = try XCTUnwrap(reloaded.pendingRankedResults.first)
        XCTAssertEqual(pending.ticket, ticket)
        XCTAssertEqual(pending.seeded, true)
        XCTAssertEqual(pending.recordFile, file)
        XCTAssertEqual(reloaded.gameRecord(named: file), Data(#"{"format":"magicmobile-game-record"}"#.utf8))
        XCTAssertNil(reloaded.gameRecord(named: "../player-record.json"))
        // The next ticket starts unseeded until the server says otherwise.
        XCTAssertNil(reloaded.rankedTicket)
        reloaded.beginRankedAIGame(ticket: UUID())
        play(reloaded, .loss)
        XCTAssertEqual(reloaded.pendingRankedResults.last?.seeded, false)
    }

    func testKeepsTheLastFiftyGameRecordsNewestFirst() throws {
        var clock = october
        let store = PlayerRecordStore(directory: directory(), now: { clock })
        var names: [String] = []
        for game in 0..<(PlayerRecordStore.maxGameRecords + 3) {
            clock = october.addingTimeInterval(Double(game))
            names.append(try XCTUnwrap(store.keepGameRecord(Data("{\"game\":\(game)}".utf8))))
        }
        let kept = store.gameRecordFiles().map(\.lastPathComponent)
        XCTAssertEqual(kept.count, PlayerRecordStore.maxGameRecords)
        XCTAssertEqual(kept.first, names.last)
        XCTAssertFalse(kept.contains(names[0]))
    }

    func testParsesTheSeededTicket() {
        let id = UUID()
        XCTAssertEqual(PlayerAccount.rankedAITicket(Data(#"{"id":"\#(id.uuidString)","seed":"-4123456789012345678","aiSkill":1}"#.utf8)),
                       PlayerAccount.RankedAITicket(id: id, seed: -4_123_456_789_012_345_678))
        XCTAssertEqual(PlayerAccount.rankedAITicket(Data(#"{"id":"\#(id.uuidString)","seed":"7","aiSkill":3,"aiMistakePercent":8,"aiPower":5.63}"#.utf8)),
                       .init(id: id, seed: 7, ai: .init(skill: 3, mistakePercent: 8, power: 5.63)))
        XCTAssertEqual(PlayerAccount.rankedAITicket(Data(#"{"id":"\#(id.uuidString)","seed":"7","aiSkill":3,"aiMistakePercent":101,"aiPower":5.63}"#.utf8)),
                       .init(id: id, seed: 7))
        XCTAssertNil(PlayerAccount.rankedAITicket(Data(#"{"id":"\#(id.uuidString)","seed":4.5}"#.utf8)))
        XCTAssertNil(PlayerAccount.rankedAITicket(Data(#""\#(id.uuidString)""#.utf8)))
    }

    func testTheTicketMayAskForADeckThatAnswersYours() {
        let id = UUID(), start = #"{"id":"\#(id.uuidString)","seed":"7","aiSkill":3,"aiMistakePercent":8,"aiPower":5.63,"counter":"#
        XCTAssertEqual(PlayerAccount.rankedAITicket(Data((start + "true}").utf8)),
                       .init(id: id, seed: 7, ai: .init(skill: 3, mistakePercent: 8, power: 5.63, counter: true)))
        XCTAssertEqual(PlayerAccount.rankedAITicket(Data((start + #""true"}"#).utf8)),
                       .init(id: id, seed: 7, ai: .init(skill: 3, mistakePercent: 8, power: 5.63)))
    }

    /// counter-cases.json: what a deck leans on, and the AI decks that answer it (RankedParityTest.kt, aiDeckPool.test.ts,
    /// scripts/ranked/test_ranked_model.py).
    func testAnsweringDecksAsTheCasesSay() throws {
        struct Cases: Decodable {
            struct Card: Decodable { let name: String; let quantity: Int; let section: String; let typeLine: String?; let oracleText: String?; let manaValue: Double?; let unknown: Bool? }
            struct Style: Decodable { let creatures, tokens, gear, cheap, counterspells: Int
                var value: DeckStyle { DeckStyle(creatures: creatures, tokens: tokens, gear: gear, cheap: cheap, counterspells: counterspells) } }
            struct Counted: Decodable { let cards: [Card]; let expect: Style }
            struct Foe: Decodable { let id: String; let commander: String; let bracket: Int; let power: Double }
            struct Weight: Decodable { let deck: String; let style: Style; let expect: Double }
            struct Pick: Decodable { let name: String; let target: Double; let maxBracket: Int; let avoid: String?; let recent: [String]; let closest: Int; let style: Style?; let roll: Int; let expect: String }
            let style: Counted; let counter: DeckPowerData.Counter; let decks: [Foe]; let harder: [Weight]; let picks: [Pick]
        }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("../android/core/src/test/resources/parity/counter-cases.json").standardizedFileURL
        let cases = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: url))

        let deck = DeckList(name: "", commander: nil, entries: cases.style.cards.map { DeckEntry(cardName: $0.name, quantity: $0.quantity, section: $0.section) })
        let style = DeckStyle.of(deck) { name in
            cases.style.cards.first { $0.name == name && $0.unknown != true }.map {
                .init(name: name, typeLine: $0.typeLine, types: nil, oracleText: $0.oracleText, manaValue: $0.manaValue, manaCost: nil, colors: nil,
                      colorIdentity: nil, setCodes: [], roles: [])
            }
        }
        XCTAssertEqual(style, cases.style.expect.value)
        for item in cases.harder { XCTAssertEqual(cases.counter.harder(item.deck, against: item.style.value), item.expect, accuracy: 1e-8, item.deck) }
        let decks = cases.decks.map {
            AIDeck(id: $0.id, name: "", subtitle: "", colors: "", commander: $0.commander, bracket: CommanderBracket(clamping: $0.bracket),
                   deckList: DeckList(name: "", commander: nil, entries: []), power: $0.power)
        }
        for item in cases.picks {
            let pick = AIDeckPool.pick(targetPower: item.target, maxBracket: item.maxBracket, avoidingCommander: item.avoid, recent: item.recent, in: decks,
                                       closest: item.closest, style: item.style?.value, counter: cases.counter) { _ in item.roll }
            XCTAssertEqual(pick?.id, item.expect, item.name)
        }
    }

    /// game-facts-cases.json: how a game ended, who went first and mulligans (RankedStandingTest.kt, gameFacts.test.ts).
    func testGameFactsAsTheCasesSay() throws {
        struct Cases: Decodable {
            struct Loser: Decodable { let life, poison, commanderDamage, library: Int; let gone: Bool }
            struct Ending: Decodable { let name: String; let outcome: RankOutcome; let left, conceded, inCombat: Bool; let loser: Loser?; let expect: String? }
            struct Note: Decodable { let game: String; let turn: Int; let viewerActive: Bool?; let hand: String? }
            struct Watch: Decodable { let name: String; let notes: [Note]; let wentFirst: Bool?; let mulligans: Int? }
            let endings: [Ending]; let watch: [Watch]
        }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("../android/core/src/test/resources/parity/game-facts-cases.json").standardizedFileURL
        let cases = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: url))
        for item in cases.endings {
            let loser = item.loser.map { GameFacts.Loser(life: $0.life, poison: $0.poison, commanderDamage: $0.commanderDamage, library: $0.library, gone: $0.gone) }
            XCTAssertEqual(GameFacts.ending(outcome: item.outcome, left: item.left, conceded: item.conceded, inCombat: item.inCombat, loser: loser)?.rawValue, item.expect, item.name)
        }
        for item in cases.watch {
            let watch = GameWatch()
            for note in item.notes { watch.note(game: note.game, turn: note.turn, viewerActive: note.viewerActive, hand: note.hand) }
            XCTAssertEqual(watch.wentFirst, item.wentFirst, item.name)
            XCTAssertEqual(watch.mulligans, item.mulligans, item.name)
        }
    }

    func testAGamesFactsGoWithItAndNameNothingElse() throws {
        var match = MatchRecord(date: october, mode: .quick, opponents: [.init(name: "Grave Danger", commander: nil, isAI: true)], opponentBracket: 2, aiSkill: 3, deckID: "d",
                                deckName: "Secret name", commander: "Krenko, Mob Boss", colors: ["R"], deckBracket: 3, outcome: .loss, turns: 12, rankChange: nil, season: nil)
        XCTAssertNil(GameFacts.report(match))
        match.facts = GameFacts(build: 91, level: "easy", ended: .drain, life: 0, style: DeckStyle(creatures: 30, tokens: 4, gear: 1, cheap: 20, counterspells: 0))
        XCTAssertEqual(try JSONDecoder().decode(MatchRecord.self, from: JSONEncoder().encode(match)).facts, match.facts)
        let report = try XCTUnwrap(GameFacts.report(match)), row = try XCTUnwrap(report["p_facts"] as? [String: Any])
        XCTAssertEqual(row["level"] as? String, "easy"); XCTAssertEqual(row["creatures"] as? Int, 30); XCTAssertNil(row["wentFirst"]); XCTAssertEqual(report["p_build"] as? Int, 91)
        let text = String(decoding: try JSONSerialization.data(withJSONObject: report), as: UTF8.self)
        XCTAssertFalse(text.contains("Secret name")); XCTAssertLessThan(text.count, 600)
    }

    func testADeckStyleIsKeptUntilTheDeckChanges() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "DeckStyle-\(UUID().uuidString)"))
        func deck(_ forests: Int) -> DeckList { DeckList(name: "", commander: nil, entries: [DeckEntry(cardName: "Forest", quantity: forests, section: "deck")]) }
        let style = DeckStyle(creatures: 1, tokens: 2, gear: 3, cheap: 4, counterspells: 5)
        DeckStyleStore.keep(style, for: deck(30), in: defaults)
        XCTAssertEqual(DeckStyleStore.kept(deck(30), in: defaults), style)
        XCTAssertNil(DeckStyleStore.kept(deck(31), in: defaults))
    }

    func testQuickMatchLevelsFromTheServer() {
        let config = AppConfig.parse(Data(#"{"quickMatch":{"easy":{"power":3.5,"skill":2},"hard":{"power":40,"skill":5},"medium":"no"}}"#.utf8))
        XCTAssertEqual(config?.quickMatch, ["easy": .init(power: 3.5, skill: 2)])
    }

    func testTheShippedDecksSayWhatTheyAnswer() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MagicMobile/Resources/ai-decks.json")
        let power = try XCTUnwrap(AIDeckPool.decodePower(Data(contentsOf: url)))
        XCTAssertEqual(Set(try XCTUnwrap(power.counter).decks.keys), Set(power.decks.keys))
    }

    /// mm_ranked_leaderboard's reply (supabase/migrations/20261016180000_ranked_leaderboard.sql).
    func testLeaderboardParsesAndPinsYourRowOffTheList() throws {
        let json = #"{"season":"2026-10","scope":"everyone","total":3,"online":1,"entries":[{"position":1,"username":"Dahlia_Rose","title":"Mythic Legend","commander":"Ayula, Queen Among Bears","points":87,"step":20,"pips":7,"peakStep":20,"wins":28,"losses":11,"online":true,"you":false},{"position":2,"username":"ManaFiend","title":null,"commander":null,"points":71,"step":17,"pips":3,"peakStep":17,"wins":25,"losses":10,"online":false,"you":false}],"me":{"position":3,"username":"CalebM","title":"Contender","commander":"Edgar Markov","points":42,"step":10,"pips":2,"peakStep":11,"wins":14,"losses":9,"online":true,"you":true}}"#
        let board = try RankedLeaderboard.parse(Data(json.utf8))
        XCTAssertEqual(board.entries.map(\.username), ["Dahlia_Rose", "ManaFiend"])
        XCTAssertEqual(board.entries[0].rank.tier, .mythic)
        XCTAssertNil(board.entries[1].title)
        XCTAssertEqual(board.pinnedMe?.username, "CalebM", "your row is pinned when it's not among the shown entries")
        let empty = try RankedLeaderboard.parse(Data(#"{"season":"2026-10","scope":"friends","total":0,"online":0,"entries":[],"me":null}"#.utf8))
        XCTAssertTrue(empty.entries.isEmpty)
        XCTAssertNil(empty.pinnedMe)
    }

    /// The 2026-10-27 reply adds streaks and last season's champions (20261027000000_leaderboard_streaks_champions.sql).
    func testLeaderboardReadsStreaksChampionsAndTheCountdown() throws {
        let json = #"{"season":"2026-11","seasonEnds":"2027-02-01T00:00:00+00:00","scope":"everyone","total":1,"online":0,"entries":[{"position":1,"username":"254DADDY","title":null,"commander":"Magus Lucea Kane","points":51,"step":12,"pips":3,"peakStep":13,"wins":37,"losses":22,"streak":3,"online":false,"you":false}],"me":null,"champions":{"season":"2026-10","entries":[{"position":1,"username":"254DADDY","step":12,"pips":3,"wins":37,"losses":22,"commander":"Magus Lucea Kane","you":false}]}}"#
        let board = try RankedLeaderboard.parse(Data(json.utf8))
        XCTAssertEqual(board.entries[0].streak, 3)
        XCTAssertEqual(board.entries[0].winRate, 63)
        XCTAssertEqual(board.champions?.season, "2026-10")
        XCTAssertEqual(board.champions?.entries.first?.row.rank.title, RankPosition.published(step: 12, pips: 3).title)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let midJanuary = utc.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 12))!
        XCTAssertEqual(RankLadder.seasonCountdown("2026-11", now: midJanuary), "ends in 17 days")
        XCTAssertEqual(RankLadder.seasonCountdown("2026-11", now: utc.date(from: DateComponents(year: 2027, month: 1, day: 31, hour: 20))!), "ends today")
        XCTAssertNil(RankLadder.seasonCountdown("2026-10", now: midJanuary))
    }

    /// The fixture leaderboard follows the server's visibility rules.
    func testFixtureLeaderboardHidesPrivateAndNonFriendRows() {
        let everyone = SocialFixtures.leaderboard(.everyone, own: "CalebM")
        let names = everyone.entries.map(\.username)
        XCTAssertFalse(names.contains("DaPrivate"))
        XCTAssertFalse(names.contains("Dagger99"), "friends-only and not a friend")
        XCTAssertEqual(names.first, "Dahlia_Rose")
        XCTAssertEqual(everyone.entries.map(\.position), Array(1...everyone.entries.count))
        XCTAssertEqual(everyone.me?.username, "CalebM")
        let top = SocialFixtures.leaderboard(.everyone, own: "CalebM", limit: 3)
        XCTAssertEqual(top.entries.count, 3, "the limit caps the rows, like the server")
        XCTAssertEqual(top.pinnedMe?.username, "CalebM")
        let friends = SocialFixtures.leaderboard(.friends, own: "CalebM")
        XCTAssertEqual(Set(friends.entries.map(\.username)), ["Aria_Blade", "ManaFiend", "DarkMoonDan", "CalebM"])
    }

    /// Ranked always rolls for the first turn; the other modes keep the player's "Who goes first?" choice.
    /// RankedParityTest.kt checks Android the same way.
    func testRankedAlwaysRollsForFirstTurn() {
        for preference in ["choose", "roll"] {
            XCTAssertEqual(PlayMode.ranked.startingPlayerMode(preference: preference), "roll")
            XCTAssertEqual(PlayMode.quick.startingPlayerMode(preference: preference), preference)
            XCTAssertEqual(PlayMode.casual.startingPlayerMode(preference: preference), preference)
        }
    }
}
