package io.magicmobile.android.game

import io.magicmobile.android.core.Deck
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** ranked-cases.json: the ladder, seasons, brackets and AI pools (iOS RankedParityTests.swift). */
class RankedParityTest {
    private val repo = generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "apps/android").isDirectory }
    private val root = Json.parseToJsonElement(File(repo, "apps/android/core/src/test/resources/parity/ranked-cases.json").readText()).jsonObject
    private val rules = BracketRules.parse(File(repo, "apps/ios/MagicMobile/Resources/commander-brackets.json").readText())
    private val bracketDecks = AIDeckPool.parse(File(repo, "apps/ios/MagicMobile/Resources/ai-decks.json").readText())
    /** The five precons are Core AI decks too (PreconCatalog.swift; the app reads them from precons.json). */
    private val pool = Regex("""id:\s*"([^"]+)"""").findAll(File(repo, "apps/ios/MagicMobile/PreconCatalog.swift").readText())
        .map { AIDeck(it.groupValues[1], it.groupValues[1], "", "", "", CommanderBracket.BATTLECRUISER, Deck(it.groupValues[1], emptyList())) }.toList() + bracketDecks

    private fun rows(key: String) = root[key]!!.jsonArray.map { it.jsonObject }
    private fun int(o: JsonObject, key: String) = o[key]!!.jsonPrimitive.int
    private fun str(o: JsonObject, key: String) = o[key]!!.jsonPrimitive.content
    private fun position(value: Any?): RankPosition {
        val o = value as JsonObject
        return RankPosition.make(RankTier.of(str(o, "tier"))!!, int(o, "division"), int(o, "pips"))
    }

    @Test fun ladder() {
        assertEquals(int(root, "pipsPerDivision"), RankPosition.PIPS_PER_DIVISION)
        for (item in rows("ladder")) {
            val name = str(item, "name")
            val start = RankState.fresh("2026-10").let { it.copy(position = position(item["before"]), peak = position(item["before"]), winStreak = int(item, "streak")) }
            val outcome = RankOutcome.entries.first { it.raw == str(item, "outcome") }
            val (state, change) = RankLadder.apply(outcome, start, int(item, "deckBracket"))
            assertEquals(name, position(item["after"]), state.position)
            assertEquals(name, int(item, "streakAfter"), state.winStreak)
            assertEquals(name, int(item, "delta"), change.pipDelta)
            assertEquals(name, item["bonuses"]!!.jsonArray.map { it.jsonPrimitive.content }, change.bonuses.map { it.raw })
            assertEquals(name, str(item, "kind"), change.kind.raw)
        }
    }

    @Test fun positionsAndTiers() {
        for (item in rows("positions")) {
            val p = RankPosition.ofPoints(int(item, "points"))
            assertEquals("$item", int(item, "step"), p.step)
            assertEquals(str(item, "title"), p.title)
            assertEquals(int(item, "pips"), p.pips)
            assertEquals(int(item, "opponentBracket"), p.opponentBracket)
            assertEquals(int(item, "points"), p.points)
        }
        for (item in rows("tiers")) {
            val tier = RankTier.of(str(item, "tier"))!!
            assertEquals(item["opponentBrackets"]!!.jsonArray.map { it.jsonPrimitive.int }, listOf(tier.opponentBrackets.first, tier.opponentBrackets.last))
            assertEquals(int(item, "maxDeckBracket"), tier.maxDeckBracket)
            assertEquals(int(item, "aiSkill"), tier.aiSkill)
        }
    }

    @Test fun seasons() {
        for (item in rows("seasons")) assertEquals(str(item, "season"), RankLadder.season(item["millis"]!!.jsonPrimitive.long))
        for (item in rows("seasonEnds")) assertEquals(item["millis"]!!.jsonPrimitive.long, RankLadder.seasonEnd(str(item, "season")))
        for (item in rows("rollover")) {
            val name = str(item, "name")
            val state = RankState.fresh(str(item, "season")).copy(position = position(item["position"]), peak = position(item["peak"]),
                wins = int(item, "wins"), losses = int(item, "losses"))
            val next = RankLadder.rollover(state, str(item, "to"))
            assertEquals(name, position(item["after"]), next.position)
            val history = item["history"]!!.jsonArray.map { it.jsonObject }
            assertEquals(name, history.size, next.history.size)
            next.history.zip(history).forEach { (record, expected) ->
                assertEquals(name, str(expected, "season"), record.season)
                assertEquals(name, position(expected["final"]), record.final)
                assertEquals(name, position(expected["peak"]), record.peak)
                assertEquals(name, int(expected, "wins"), record.wins)
                assertEquals(name, int(expected, "losses"), record.losses)
            }
            if (str(item, "to") != str(item, "season")) {
                assertEquals(name, 0, next.wins + next.losses)
                assertEquals(name, next.position, next.peak)
                assertEquals(name, RankLadder.PLACEMENT_MATCHES, next.placementLeft)
            }
        }
    }

    @Test fun placements() {
        for (item in rows("placements")) {
            val name = str(item, "name")
            val start = position(item["start"])
            var state = RankState.newPlayer("2026-11").copy(position = start, peak = start)
            var last: RankChange? = null
            for (result in item["results"]!!.jsonArray) {
                val outcome = RankOutcome.entries.first { it.raw == result.jsonPrimitive.content }
                // A low bracket earns no underdog pip while placing; afterwards it would, so the ladder row plays a tier's own.
                val (next, change) = RankLadder.apply(outcome, state, if (state.isPlacing) 1 else 2)
                state = next; last = change
            }
            assertEquals(name, position(item["after"]), state.position)
            assertEquals(name, int(item, "left"), state.placementLeft)
            assertEquals(name, str(item, "kind"), last!!.kind.raw)
            assertTrue(name, last.bonuses.isEmpty())
        }
    }

    @Test fun placementsShowTheirTitleNotTheClimb() {
        var state = RankState.newPlayer("2026-11")
        assertEquals("Placement 1 of 5", state.shownTitle)
        assertEquals(RankTier.GOLD, state.deckLimitTier)
        val titles = (1..4).map {
            val (next, change) = RankLadder.apply(RankOutcome.WIN, state, 2)
            state = next
            assertEquals(RankPosition.START, state.shownPosition)
            assertEquals("Ranked", ArenaGameResult.rankLine(change))
            assertEquals("no pip delta in the history", null, change.ladderDelta)
            assertEquals(change.placementTitle, RankSettlement.line(change))
            change.placementTitle
        }
        assertEquals(listOf("Placement 1 of 5", "Placement 2 of 5", "Placement 3 of 5", "Placement 4 of 5"), titles)
        assertEquals("Placement 5 of 5", state.shownTitle)
        val (placed, last) = RankLadder.apply(RankOutcome.WIN, state, 2)
        assertEquals("the last game shows the rank", null, last.placementTitle)
        assertEquals(RankChangeKind.PLACED, last.kind)
        assertTrue(last.isMilestone)
        assertEquals("Placed", ArenaGameResult.rankLine(last))
        assertEquals("Gold II", placed.shownTitle)
        assertEquals(RankTier.GOLD, placed.deckLimitTier)
    }

    @Test fun aProfileSavedBeforePlacementsStillLoads() {
        val saved = """{"rank":{"season":"2026-11","position":{"tier":"GOLD","division":2,"pips":1},"peak":{"tier":"GOLD","division":2,"pips":1}},"matches":[]}"""
        val file = PlayerRecordFile.json.decodeFromString(PlayerRecordFile.serializer(), saved)
        assertFalse(file.rank.isPlacing)
        assertEquals("Gold II", file.rank.shownTitle)
    }

    @Test fun theServerSaysHowManyPlacementsAreLeft() {
        val answer = Json.parseToJsonElement("""{"season":"2026-11","points":16,"peakPoints":16,"placementLeft":3,"change":{"pointsBefore":8,"pointsAfter":16,"bonuses":[],"placementLeft":3}}""").jsonObject
        val standing = RankedStanding.parse(answer)
        assertEquals(3, standing.placementLeft)
        assertEquals(3, standing.change?.placementLeft)
        val file = PlayerRecordFile(RankState.newPlayer("2026-11")).adopting(standing)
        assertEquals(3, file.rank.placementLeft)
        val older = RankedStanding.parse(Json.parseToJsonElement("""{"season":"2026-11","points":16,"peakPoints":16}""").jsonObject)
        assertEquals("an older server leaves them", 5, PlayerRecordFile(RankState.newPlayer("2026-11")).adopting(older).rank.placementLeft)
    }

    @Test fun aHeldPlacementWinUsesNoGameAndHidesTheRank() {
        val ticket = "11111111-1111-1111-1111-111111111111"
        val start = PlayerRecordFile(RankState.newPlayer(RankLadder.season(0)).copy(placementGames = 1), rankedTicket = ticket)
        val (played, change) = start.recording(0, PlayMode.RANKED, RankOutcome.WIN, listOf(MatchOpponent("AI", null, true)), 2, 3, "d", "Deck", null,
            emptyList(), 2, 9)
        assertEquals(RankChangeKind.PLACED, change!!.kind)
        val held = played.settlingRanked(ticket, "too_soon", null, null, 0).matches.first().rankChange!!
        assertEquals(RankChangeKind.PLACING, held.kind)
        assertEquals("Placement 4 of 5", held.placementTitle)
    }

    /** Season badges (Caleb, 2026-10-26): numbering from October 2026, the season in play first, the best finished peak. */
    @Test fun seasonBadges() {
        for (item in rows("seasonNumbers")) {
            val number = item["number"]!!.jsonPrimitive.takeIf { it !is JsonNull }?.int
            assertEquals(str(item, "season"), number, RankLadder.seasonNumber(str(item, "season")))
        }
        val cases = root["seasonBadges"]!!.jsonObject
        val rank = cases["rank"]!!.jsonObject
        val peak = RankPosition.ofPoints(int(rank, "peakPoints"))
        val state = RankState.fresh(str(rank, "season")).copy(peak = peak,
            wins = if (rank["played"]?.jsonPrimitive?.content == "true") 1 else 0,
            history = rank["history"]!!.jsonArray.map { it.jsonObject }.map {
                val seasonPeak = RankPosition.ofPoints(int(it, "peakPoints"))
                SeasonRecord(str(it, "season"), seasonPeak, seasonPeak, 1, 0)
            })
        val badges = SeasonBadge.earned(state)
        val expect = cases["expect"]!!.jsonArray.map { it.jsonObject }
        assertEquals(expect.map { str(it, "season") }, badges.map { it.season })
        assertEquals(expect.map { str(it, "tier") }, badges.map { it.tier.key })
        assertEquals(expect.map { str(it, "inProgress") == "true" }, badges.map { it.inProgress })
        assertEquals(expect.map { str(it, "founder") == "true" }, badges.map { it.founder })
        assertEquals(str(cases, "best"), SeasonBadge.best(badges)?.season)
    }

    @Test fun brackets() {
        assertEquals("the December 2026 list", 59, rules.gameChangers.size)
        for (item in rows("brackets")) {
            val name = str(item, "name")
            val report = rules.evaluate(item["cards"]!!.jsonArray.map { it.jsonPrimitive.content })
            assertEquals(name, int(item, "minimum"), report.minimum.level)
            assertEquals(name, item["gameChangers"]!!.jsonArray.map { it.jsonPrimitive.content }, report.gameChangers)
            assertEquals(name, item["massLandDenial"]!!.jsonArray.map { it.jsonPrimitive.content }, report.massLandDenial)
            assertEquals(name, item["extraTurns"]!!.jsonArray.map { it.jsonPrimitive.content }, report.extraTurns)
            assertEquals(name, int(item, "combos"), report.combos.size)
            assertEquals(name, item["fastMana"]!!.jsonArray.map { it.jsonPrimitive.content }, report.fastMana)
            val keeping = item["keeping"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty().toSet()
            for ((bracket, over) in item["over"]?.jsonObject.orEmpty()) {
                assertEquals(name, over.jsonArray.map { it.jsonPrimitive.content },
                    rules.cardsOver(CommanderBracket.of(bracket.toInt())!!, report, keeping))
            }
        }
        for (item in rows("effective")) {
            val declared = item["declared"].takeIf { it != null && it !is JsonNull }?.jsonPrimitive?.int?.let(CommanderBracket::of)
            assertEquals("$item", int(item, "effective"), DeckBracketPreference.effective(CommanderBracket.of(int(item, "minimum"))!!, declared).level)
        }
        for (item in rows("choices")) {
            assertEquals(item["choices"]!!.jsonArray.map { it.jsonPrimitive.int },
                DeckBracketPreference.choices(CommanderBracket.of(int(item, "minimum"))!!).map { it.level })
        }
    }

    @Test fun poolsAndColors() {
        for (item in rows("pools")) {
            val found = AIDeckPool.pool(int(item, "bracket"), pool)
            assertEquals("$item", int(item, "count"), found.size)
            assertEquals("$item", setOf(int(item, "poolBracket")), found.map { it.bracket.level }.toSet())
        }
        for (item in rows("colors")) {
            val cost = item["manaCost"].takeIf { it != null && it !is JsonNull }?.jsonPrimitive?.content
            assertEquals("$item", item["colors"]!!.jsonArray.map { it.jsonPrimitive.content }, PlayerStats.colors(cost))
        }
    }

    @Test fun aiDecksAreHundredsAtTheirBrackets() {
        assertEquals(57, bracketDecks.size)
        val basics = setOf("Plains", "Island", "Swamp", "Mountain", "Forest", "Wastes")
        for (deck in bracketDecks) {
            assertEquals(deck.id, 100, deck.deck.entries.sumOf { it.quantity })
            assertEquals(deck.id, deck.commander, deck.deck.entries.single { it.section == "commanders" }.name)
            assertTrue(deck.id, deck.deck.entries.none { it.quantity > 1 && it.name !in basics })
            assertTrue("${deck.id} lists above its bracket", rules.evaluate(deck.deck).minimum.level <= maxOf(2, deck.bracket.level))
        }
    }

    @Test fun pickAvoidsYourCommanderAndRecentDecks() {
        val three = AIDeckPool.pool(3, pool)
        for (roll in three.indices) {
            val pick = AIDeckPool.pick(3, "Krenko, Mob Boss", emptyList(), pool) { roll }!!
            assertNotEquals("Krenko, Mob Boss", pick.commander)
        }
        val fresh = AIDeckPool.pick(3, null, three.drop(1).map { it.id }, pool) { 0 }!!
        assertEquals(three[0].id, fresh.id)
    }

    /** Bronze (and Quick Match at Battlecruiser or below) meets only the official precons, whatever the bracket asked. */
    @Test fun preconsOnlyPicksAPrecon() {
        assertTrue(RankTier.BRONZE.preconOpponentsOnly)
        assertFalse(RankTier.SILVER.preconOpponentsOnly)
        val precons = pool.filter { !it.id.startsWith("ai-") }.map { it.id }.toSet()
        assertEquals(5, precons.size)
        for (bracket in 1..2) for (roll in 0 until 11) {
            val pick = AIDeckPool.pick(bracket, null, emptyList(), pool, preconsOnly = true) { roll }!!
            assertTrue(pick.id, pick.isPrecon && pick.id in precons)
        }
    }

    @Test fun recordStoreRanksAndRollsOver() {
        val october = 1_791_000_000_000L; val december = 1_797_292_800_000L
        var file = PlayerRecordFile(RankState.fresh(RankLadder.season(october)))
        fun play(now: Long, mode: PlayMode, outcome: RankOutcome, colors: List<String> = listOf("R"), human: Boolean = false): RankChange? {
            val (next, change) = file.recording(now, mode, outcome, listOf(MatchOpponent("Foe", "Edgar Markov", !human)), 2, 3,
                "precon:x", "Goblins", "C-${colors.first()}", colors, 2, 9, "ai-edgar-markov-core")
            file = next; return change
        }
        assertEquals(null, play(october, PlayMode.QUICK, RankOutcome.WIN))
        assertEquals(RankPosition.make(RankTier.BRONZE, 4, 2), play(october, PlayMode.RANKED, RankOutcome.WIN)!!.after)
        play(december, PlayMode.RANKED, RankOutcome.LOSS)
        assertEquals("2026-11", file.rank.season) // quarterly from November 2026
        assertEquals("2026-10", file.rank.history.first().season)
        assertEquals(listOf("ai-edgar-markov-core"), file.recentAIDecks)
        // Round trip through the saved file.
        val text = PlayerRecordFile.json.encodeToString(PlayerRecordFile.serializer(), file)
        assertEquals(file, PlayerRecordFile.json.decodeFromString(PlayerRecordFile.serializer(), text))
        listOf("W", "U", "B", "R", "G").forEach { play(december, PlayMode.QUICK, RankOutcome.WIN, listOf(it)) }
        play(december, PlayMode.RANKED, RankOutcome.WIN, human = true)
        val unlocked = Achievement.unlocked(file.matches, file.rank)
        assertTrue(unlocked.containsAll(listOf(Achievement.FIRST_WIN, Achievement.FIRST_RANKED_WIN, Achievement.STREAK5, Achievement.PRISMATIC, Achievement.HUMAN_WIN)))
        assertFalse(unlocked.contains(Achievement.SILVER))
        assertEquals(9, PlayerStats(file.matches).games)
    }

    private class FakeQueue(var enqueued: RankedTicket) : RankedQueueService {
        val polls = ArrayDeque<RankedTicket>()
        var cancelResult = RankedTicket("t", "cancelled", null, null, null, null, null)
        var fail = false
        override suspend fun enqueue(protocol: String, rankStep: Int, deckBracket: Int): RankedTicket { if (fail) error("offline"); return enqueued }
        override suspend fun poll(ticket: String) = polls.removeFirstOrNull() ?: enqueued
        override suspend fun cancel(ticket: String) = cancelResult
        override suspend fun setTable(match: String, code: String) {}
        override suspend fun report(match: String, outcome: RankOutcome) {}
    }

    private val waiting = RankedTicket("t", "waiting", null, null, null, null, null)
    private fun matched(role: String, code: String? = null) = RankedTicket("t", "matched", "m", role, code, "RankTwo", 8)

    @Test fun matchmaker() = runTest {
        assertEquals(RankedSearch.AI, RankedMatchmaker(null).search("p", 0, 2))
        assertEquals(RankedSearch.Human(matched("host")), RankedMatchmaker(FakeQueue(matched("host")), sleep = {}).search("p", 8, 2))
        val guest = FakeQueue(waiting).apply { polls.addAll(listOf(waiting, matched("guest"), matched("guest", "ABCDEF"))) }
        assertEquals(RankedSearch.Human(matched("guest", "ABCDEF")), RankedMatchmaker(guest, sleep = {}).search("p", 8, 2))
        // Nobody arrives within the search window: an AI game. The clock jumps 41 s per check.
        var now = 0L
        val timeout = RankedMatchmaker(FakeQueue(waiting), sleep = {}, clock = { now.also { now += 41_000 } })
        assertEquals(RankedSearch.AI, timeout.search("p", 8, 2))
        // Server trouble: an AI game.
        assertEquals(RankedSearch.AI, RankedMatchmaker(FakeQueue(waiting).apply { fail = true }, sleep = {}).search("p", 8, 2))
        // Timed out, but matched meanwhile: the person wins.
        now = 0L
        val late = FakeQueue(waiting).apply { cancelResult = matched("guest", "ABCDEF") }
        assertEquals(RankedSearch.Human(matched("guest", "ABCDEF")),
            RankedMatchmaker(late, sleep = {}, clock = { now.also { now += 41_000 } }).search("p", 8, 2))
        // Cancelled by the player during the search.
        val selfCancel = object { lateinit var m: RankedMatchmaker }
        selfCancel.m = RankedMatchmaker(FakeQueue(waiting), sleep = { selfCancel.m.cancel() })
        assertEquals(RankedSearch.Cancelled, selfCancel.m.search("p", 8, 2))
        assertEquals(RankedMatchmaker.Phase.Idle, selfCancel.m.phase)
    }

    /** Ranked always rolls for the first turn; the other modes keep the player's "Who goes first?" choice (iOS RankedStandingTests.testRankedAlwaysRollsForFirstTurn). */
    @Test fun rankedAlwaysRollsForFirstTurn() {
        for (preference in listOf("choose", "roll")) {
            assertEquals("roll", PlayMode.RANKED.startingPlayerMode(preference))
            assertEquals(preference, PlayMode.QUICK.startingPlayerMode(preference))
            assertEquals(preference, PlayMode.CASUAL.startingPlayerMode(preference))
        }
    }

    // power-cases.json: Deck Power picking (aiDeckPool.test.ts, RankedParityTests.swift).
    private val powerCases = Json.parseToJsonElement(File(repo, "apps/android/core/src/test/resources/parity/power-cases.json").readText()).jsonObject

    @Test fun powerPicksAsTheCasesSay() {
        val decks = powerCases["decks"]!!.jsonArray.map { it.jsonObject }.map {
            AIDeck(str(it, "id"), str(it, "id"), "", "", str(it, "commander"), CommanderBracket.clamping(int(it, "bracket")),
                Deck(str(it, "id"), emptyList()), it["power"]!!.jsonPrimitive.doubleOrNull)
        }
        for (item in powerCases["picks"]!!.jsonArray.map { it.jsonObject }) {
            val pick = AIDeckPool.pickByPower(item["target"]!!.jsonPrimitive.double, item["maxBracket"]?.jsonPrimitive?.int,
                item["avoid"]?.jsonPrimitive?.content, item["recent"]?.jsonArray?.map { it.jsonPrimitive.content } ?: emptyList(), decks,
                int(powerCases, "closest")) { int(item, "roll") }
            assertEquals(str(item, "name"), str(item, "expect"), pick?.id)
        }
        val tiers = powerCases["rankedTiers"]!!.jsonArray.map { val b = it.jsonArray; b[0].jsonPrimitive.double to b[1].jsonPrimitive.double }
        val power = DeckPowerData(int(powerCases, "closest"), tiers, emptyMap(), emptyMap(), powerCases["rankedClosest"]!!.jsonArray.map { it.jsonPrimitive.int })
        for (item in powerCases["closestByTier"]!!.jsonArray.map { it.jsonObject }) assertEquals("$item", int(item, "expect"), power.closest(int(item, "tier")))
        for (item in powerCases["targets"]!!.jsonArray.map { it.jsonObject }) {
            assertEquals("$item", item["expect"]!!.jsonPrimitive.double, AIDeckPool.rankedTarget(int(item, "tier"), int(item, "division"), tiers), 1e-9)
        }
    }

    // counter-cases.json: decks that answer the player's (aiDeckPool.test.ts, RankedStandingTests.swift).
    private val counterCases = Json.parseToJsonElement(File(repo, "apps/android/core/src/test/resources/parity/counter-cases.json").readText()).jsonObject

    private fun style(row: JsonObject) = DeckStyle(int(row, "creatures"), int(row, "tokens"), int(row, "gear"), int(row, "cheap"), int(row, "counterspells"))

    @Test fun answeringDecksAsTheCasesSay() {
        val counted = counterCases["style"]!!.jsonObject
        val cards = counted["cards"]!!.jsonArray.map { it.jsonObject }
        val deck = Deck("Style", cards.map { io.magicmobile.android.core.CardEntry(str(it, "name"), int(it, "quantity"), str(it, "section")) })
        val found = DeckStyle.of(deck) { name ->
            cards.firstOrNull { str(it, "name") == name && it["unknown"] == null }?.let {
                io.magicmobile.android.core.CardInfo(name, "", "", it["typeLine"]?.jsonPrimitive?.content, it["oracleText"]?.jsonPrimitive?.content, null, null,
                    manaValue = it["manaValue"]?.jsonPrimitive?.doubleOrNull)
            }
        }
        assertEquals(style(counted["expect"]!!.jsonObject), found)
        val counter = AIDeckPool.parseCounter(counterCases["counter"]!!.jsonObject)
        for (item in counterCases["harder"]!!.jsonArray.map { it.jsonObject }) {
            assertEquals(str(item, "deck"), item["expect"]!!.jsonPrimitive.double, counter.harder(str(item, "deck"), style(item["style"]!!.jsonObject)), 1e-8)
        }
        val decks = counterCases["decks"]!!.jsonArray.map { it.jsonObject }.map {
            AIDeck(str(it, "id"), str(it, "id"), "", "", str(it, "commander"), CommanderBracket.clamping(int(it, "bracket")),
                Deck(str(it, "id"), emptyList()), it["power"]!!.jsonPrimitive.doubleOrNull)
        }
        for (item in counterCases["picks"]!!.jsonArray.map { it.jsonObject }) {
            val pick = AIDeckPool.pickByPower(item["target"]!!.jsonPrimitive.double, int(item, "maxBracket"), item["avoid"]?.jsonPrimitive?.content,
                item["recent"]!!.jsonArray.map { it.jsonPrimitive.content }, decks, int(item, "closest"),
                item["style"]?.jsonObject?.let(::style), counter) { int(item, "roll") }
            assertEquals(str(item, "name"), str(item, "expect"), pick?.id)
        }
    }

    @Test fun everyAIDeckSaysWhatItAnswers() {
        val power = AIDeckPool.parsePower(File(repo, "apps/ios/MagicMobile/Resources/ai-decks.json").readText())!!
        assertEquals(power.decks.keys, power.counter!!.decks.keys)
    }

    @Test fun everyAIDeckShipsAPower() {
        val power = AIDeckPool.parsePower(File(repo, "apps/ios/MagicMobile/Resources/ai-decks.json").readText())!!
        for (deck in pool) assertTrue(deck.id, (power.decks[deck.id] ?: 0.0) >= 1.0)
        assertEquals(6, power.rankedTiers.size)
        assertEquals(setOf("easy", "medium", "hard"), power.quickMatch.keys)
    }

    private fun deckFile(revision: Int? = 2, catalogue: String = "c1", ids: List<String> = listOf("ai-a", "ai-b"), cards: Int = 99, commanders: Int = 1, tiers: Int = 6): String {
        val entries = (0 until commanders).map { """{"name": "Commander $it", "quantity": 1, "section": "commander"}""" } + """{"name": "Swamp", "quantity": $cards, "section": "deck"}"""
        val decks = ids.joinToString { """{"id": "$it", "name": "$it", "subtitle": "", "colors": "B", "commander": "Commander 0", "bracket": 2, "entries": [${entries.joinToString()}]}""" }
        val bands = List(tiers) { "[1.0, 2.0]" }.joinToString()
        val revisionField = revision?.let { """"revision": $it,""" } ?: ""
        return """{"schemaVersion": 1, $revisionField "catalogueHash": "$catalogue", "decks": [$decks], "power": {"closest": 3, "rankedTiers": [$bands], "decks": {},
            "quickMatch": {"easy": {"power": 3.0, "skill": 2}, "medium": {"power": 5.0, "skill": 3}, "hard": {"power": 7.0, "skill": 5}}}}"""
    }

    /** A newer deck file is used only when it is whole and suits this app (RankedParityTests.swift). */
    @Test fun aNewerDeckFileMustBeWholeAndForThisCatalogue() {
        val bundled = deckFile(revision = 1)
        assertTrue(AIDeckUpdates.isUsable(deckFile(), bundled))
        assertTrue(AIDeckUpdates.isUsable(deckFile(ids = listOf("ai-a", "ai-b", "ai-c")), bundled))
        assertFalse("not newer", AIDeckUpdates.isUsable(deckFile(revision = 1), bundled))
        assertFalse("no revision", AIDeckUpdates.isUsable(deckFile(revision = null), bundled))
        assertFalse("another catalogue", AIDeckUpdates.isUsable(deckFile(catalogue = "c2"), bundled))
        assertFalse("lost a deck", AIDeckUpdates.isUsable(deckFile(ids = listOf("ai-a")), bundled))
        assertFalse("repeated deck", AIDeckUpdates.isUsable(deckFile(ids = listOf("ai-a", "ai-b", "ai-a")), bundled))
        assertFalse("not an AI deck ID", AIDeckUpdates.isUsable(deckFile(ids = listOf("ai-a", "ai-b", "x")), bundled))
        assertFalse("99 cards", AIDeckUpdates.isUsable(deckFile(cards = 98), bundled))
        assertFalse("no commander", AIDeckUpdates.isUsable(deckFile(commanders = 0), bundled))
        assertFalse("tiers missing", AIDeckUpdates.isUsable(deckFile(tiers = 5), bundled))
        assertFalse("not a deck file", AIDeckUpdates.isUsable("{}", bundled))
    }

    @Test fun theShippedDeckFileWouldPassAsAnUpdate() {
        val bundled = File(repo, "apps/ios/MagicMobile/Resources/ai-decks.json").readText()
        val raised = bundled.replaceFirst(Regex("\"revision\": \\d+"), "\"revision\": ${AIDeckUpdates.revision(bundled) + 1}")
        assertTrue(AIDeckUpdates.isUsable(raised, bundled))
    }

    @Test fun theServerDecidesWhichDeckFileIsKept() {
        val offered = AppConfig.DeckFile(3, "https://example.com/a.json", "")
        assertEquals(AIDeckUpdates.Step.Download(offered), AIDeckUpdates.step(offered, null, 1))
        assertEquals(AIDeckUpdates.Step.Download(offered), AIDeckUpdates.step(offered, 2, 1))
        assertEquals(AIDeckUpdates.Step.Keep, AIDeckUpdates.step(offered, 3, 1))
        assertEquals("the app has caught up", AIDeckUpdates.Step.Remove, AIDeckUpdates.step(offered, 2, 3))
        assertEquals(AIDeckUpdates.Step.Remove, AIDeckUpdates.step(null, 2, 1))
        assertEquals(AIDeckUpdates.Step.Keep, AIDeckUpdates.step(null, null, 1))
    }
}
