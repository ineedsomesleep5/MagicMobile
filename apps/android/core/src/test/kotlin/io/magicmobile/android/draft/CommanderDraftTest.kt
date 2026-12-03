package io.magicmobile.android.draft

import io.magicmobile.android.core.CardEntry
import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * A port of apps/web test/commanderDraft.test.ts, plus a golden from the web itself (draft/commander-draft-web.json, made by
 * running commanderDraft.ts on this same catalogue for seeds 7, 42 and 20261203, taking the first two cards each pick): every
 * pack, every drafter's picks and every built deck must match, so a draft is the same on the web and Android.
 */
class CommanderDraftTest {
    private val cards = buildList {
        for (c in listOf("W", "U", "B", "R", "G")) {
            for (i in 0 until 4) add(CardInfo("$c Leader $i", "TST", "1", "Legendary Creature — Human", null, "{2}{$c}", listOf(c), manaValue = 3.0, roles = emptyList(), types = listOf("CREATURE")))
            for (i in 0 until 40) add(CardInfo("$c Spell $i", "TST", "1", "Instant", null, "{1}{$c}", listOf(c), manaValue = 2.0 + i % 5, roles = emptyList(), types = listOf("INSTANT")))
        }
        for (i in 0 until 30) add(CardInfo("Relic $i", "TST", "1", "Artifact", null, "{2}", emptyList(), manaValue = 2.0, roles = emptyList(), types = listOf("ARTIFACT")))
        add(CardInfo("Mountain", "TST", "1", "Basic Land — Mountain", null, null, listOf("R"), roles = emptyList(), types = listOf("LAND")))
    }
    private val byName = cards.associateBy { it.name }
    private val card = { name: String -> byName[name] }
    private val curated = listOf(
        Deck("One", cards.mapIndexed { i, c -> CardEntry(c.name, 1, if (i % 3 != 0) "deck" else "commanders") }),
        Deck("Two", cards.filter { "Spell 1" in it.name }.map { CardEntry(it.name, 1, "deck") }),
    )
    private val pool = CommanderDraft.pool(curated, card)

    private fun play(state0: CommanderDraft.State): Pair<CommanderDraft.State, Int> {
        var state = state0; var turns = 0
        while (!state.over) { state = CommanderDraft.pick(state, state.packs[0].take(2), pool, card); turns++ }
        return state to turns
    }

    @Test fun poolComesFromTheAppsDecksWithoutBasicsCommandersApart() {
        assertEquals(20, pool.commanders.size)
        assertFalse("Mountain" in pool.cards)
        assertEquals(230, pool.cards.size)
    }

    @Test fun opensEightPacksWithTwoCommandersSameForTheSameSeed() {
        val state = CommanderDraft.start(pool, 42)
        assertEquals(CommanderDraft.DRAFTERS, state.packs.size)
        for (pack in state.packs) {
            assertEquals(CommanderDraft.PACK_SIZE, pack.size)
            assertEquals(CommanderDraft.PACK_SIZE, pack.toSet().size)
            assertEquals(2, pack.count { "Leader" in it })
        }
        assertEquals(state, CommanderDraft.start(pool, 42))
        assertNotEquals(state.packs, CommanderDraft.start(pool, 43).packs)
    }

    @Test fun takesTwoAPickRefusesOthersAndEndsWithSixtyEach() {
        val state = CommanderDraft.start(pool, 7)
        for (bad in listOf(listOf(state.packs[0][0]), listOf("Nope", state.packs[0][0]))) {
            try { CommanderDraft.pick(state, bad, pool, card); fail("Accepted $bad") } catch (_: CommanderDraft.PickError) {}
        }
        assertEquals(1 to 1, state.packNumber to state.pickNumber)
        val (end, turns) = play(state)
        assertEquals(CommanderDraft.PACKS * CommanderDraft.PACK_SIZE / 2, turns)
        for (picks in end.picks) assertEquals(60, picks.size)
        for (picks in end.picks.drop(1)) {
            val deck = CommanderDraft.build(picks, pool, card)!!
            assertEquals(CommanderDraft.DECK_MAIN + 1, deck.size)
            assertEquals(emptyList<String>(), CommanderDraft.problems(deck, card))
            assertTrue(deck.cards.size >= 30)
        }
    }

    @Test fun passesLeftFirst() {
        val state = CommanderDraft.start(pool, 3)
        val next = CommanderDraft.pick(state, state.packs[0].take(2), pool, card)
        assertTrue(next.packs[0].all { it in state.packs[CommanderDraft.DRAFTERS - 1] })
    }

    @Test fun checksTheDeckTheWayTheEngineDoes() {
        val problems = CommanderDraft.problems(CommanderDraft.DraftDeck("R Leader 0", listOf("R Spell 1", "R Spell 1", "U Spell 2"), mapOf("Mountain" to 50, "Island" to 1)), card)
        assertTrue("Outside your colors: U Spell 2" in problems)
        assertTrue("Island is outside your colors" in problems)
        assertTrue("5 more cards to 60" in problems)
        assertTrue("Choose a commander" in CommanderDraft.problems(CommanderDraft.DraftDeck("R Spell 1", emptyList(), mapOf("Mountain" to 59)), card))
    }

    @Test fun listsTheDeckWithCopiesAndBasicsCounted() {
        val list = CommanderDraft.deck(CommanderDraft.DraftDeck("R Leader 0", listOf("R Spell 1", "R Spell 1", "Relic 0"), mapOf("Mountain" to 56)), "Draft")
        assertEquals(listOf(CardEntry("R Leader 0", 1, "commanders"), CardEntry("R Spell 1", 2, "deck"), CardEntry("Relic 0", 1, "deck"),
            CardEntry("Mountain", 56, "deck")), list.entries)
    }

    @Test fun replaysASavedDraftAndDropsOneThatNoLongerFits() {
        var state = CommanderDraft.start(pool, 11)
        val turns = ArrayList<List<String>>()
        repeat(5) { val two = state.packs[0].takeLast(2); turns += two; state = CommanderDraft.pick(state, two, pool, card) }
        assertEquals(state, CommanderDraft.replay(11, turns, pool, card))
        assertEquals(null, CommanderDraft.replay(11, listOf(listOf("Nope", "Never")), pool, card))
    }

    @Test fun keepsADraftAsItsSeedAndPicks() {
        val saved = CommanderDraft.Saved(2147483647, listOf(listOf("R Spell 1", "Relic \"0\""), listOf("W Leader 2", "B Spell 3")))
        assertEquals(saved, CommanderDraft.Saved.decode(saved.encode()))
        assertEquals(null, CommanderDraft.Saved.decode(""))
        assertEquals(null, CommanderDraft.Saved.decode("{\"seed\":1}"))
    }

    @Test fun showsOnlyOnAnEngineWithTheDraftFormat() {
        assertFalse(CommanderDraft.available("dac400b1234"))
        assertFalse(CommanderDraft.available(null))
        assertFalse(CommanderDraft.available(""))
        assertTrue(CommanderDraft.available("dac400b1234", forced = true))
        assertTrue(CommanderDraft.available("3094d37abcd"))
    }

    private fun strings(element: JsonElement) = element.jsonArray.map { it.jsonPrimitive.content }

    @Test fun matchesTheWebDraftForTheSameSeedAndPicks() {
        val golden = Json.parseToJsonElement(javaClass.getResource("/draft/commander-draft-web.json")!!.readText()).jsonObject
        assertEquals(strings(golden.getValue("poolCards")), pool.cards)
        assertEquals(strings(golden.getValue("poolCommanders")), pool.commanders)
        val runs = golden.getValue("runs").jsonArray
        assertEquals(3, runs.size)
        for (run in runs.map { it.jsonObject }) {
            val seed = run.getValue("seed").jsonPrimitive.long
            val start = CommanderDraft.start(pool, seed)
            assertEquals("packs, seed $seed", run.getValue("first").jsonArray.map(::strings), start.packs)
            val (end, _) = play(start)
            assertEquals("picks, seed $seed", run.getValue("picks").jsonArray.map(::strings), end.picks)
            assertEquals("options, seed $seed", run.getValue("options").jsonArray.map(::strings), end.picks.map { CommanderDraft.commanderOptions(it, card) })
            val spare = run.getValue("spare").let { if (it is JsonNull) null else it.jsonPrimitive.content }
            assertEquals("spare, seed $seed", spare, CommanderDraft.spareCommander(end, pool))
            run.getValue("decks").jsonArray.forEachIndexed { drafter, element ->
                val built = CommanderDraft.build(end.picks[drafter], pool, card)
                if (element is JsonNull) { assertEquals(null, built); return@forEachIndexed }
                val deck = element.jsonObject
                assertEquals("deck $drafter, seed $seed", CommanderDraft.DraftDeck(deck.getValue("commander").jsonPrimitive.content,
                    strings(deck.getValue("cards")), deck.getValue("basics").jsonObject.mapValues { it.value.jsonPrimitive.int }), built)
            }
        }
    }
}
