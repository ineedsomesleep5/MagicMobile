package io.magicmobile.android.studio

import io.magicmobile.android.core.CardEntry
import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import org.junit.Assert.assertEquals
import org.junit.Test

/** Need counts and leaders (apps/web test/deckFill.test.ts); DeckRecommenderTest checks Fill itself. */
class DeckFillTest {
    private fun card(name: String, identity: List<String> = emptyList(), types: List<String> = listOf("CREATURE"), typeLine: String? = null,
                     oracle: String? = null, roles: List<String> = emptyList()) =
        CardInfo(name, "TST", "1", typeLine, oracle, null, identity, manaValue = 2.0, roles = roles, types = types)
    private val cards = listOf(
        card("Goblin Boss", listOf("R"), typeLine = "Legendary Creature — Goblin", oracle = "Goblins you control get +1/+0."),
        card("Goblin Raider", listOf("R"), typeLine = "Creature — Goblin"),
        card("Arcane Signet", types = listOf("ARTIFACT"), roles = listOf("ramp")),
        card("Lightning Bolt", listOf("R"), types = listOf("INSTANT"), roles = listOf("interaction")),
        card("Counterspell", listOf("U"), types = listOf("INSTANT"), roles = listOf("interaction")),
        card("Mountain", types = listOf("LAND"), typeLine = "Basic Land — Mountain"),
        card("Mana Crypt", types = listOf("ARTIFACT"), roles = listOf("ramp")),
    ).associateBy { it.name }
    private val lookup = { name: String -> cards[name] }
    private val draft = DeckStudioEditorOperations.startWithCommander(NativeDeckDraft(), "Goblin Boss")
    private val withSignet = DeckStudioEditorOperations.addCopies(draft, "Arcane Signet", "deck", 1)

    @Test fun countsNeedsAgainstTheTemplate() {
        val needs = DeckFill.needs(withSignet, lookup).associate { it.need.key to "${it.have}/${it.target}" }
        assertEquals(mapOf("lands" to "0/37", "ramp" to "1/10", "cardFlow" to "0/10", "interaction" to "0/10", "boardWipe" to "0/2"), needs)
    }

    @Test fun leadersAreTheCuratedCommandersMostUsedFirst() {
        val decks = listOf(Deck("A", listOf(CardEntry("Goblin Boss", 1, "commanders"))), Deck("B", listOf(CardEntry("Goblin Boss", 1, "commanders"))),
            Deck("C", listOf(CardEntry("Atraxa", 1, "commanders"))))
        assertEquals(listOf("Goblin Boss", "Atraxa"), DeckFill.leaders(decks, lookup))
    }
}
