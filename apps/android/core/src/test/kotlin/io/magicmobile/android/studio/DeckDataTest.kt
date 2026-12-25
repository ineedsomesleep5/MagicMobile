package io.magicmobile.android.studio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The builder's combos and prices against the shipped files: a port of apps/web test/deckData.test.ts. */
class DeckDataTest {
    private val resources = File(System.getProperty("magicmobile.repo") ?: generateSequence(File("").absoluteFile) { it.parentFile }
        .first { File(it, "apps/android").isDirectory }.path, "apps/ios/MagicMobile/Resources")
    private val combos = ComboIndex(File(resources, "deck-combos.json").readText())
    private val prices = CardPrices(File(resources, "card-prices.json").readText())

    @Test fun findsATwoCardComboAndWhatItDoes() {
        val found = combos.find(listOf("Thassa's Oracle", "Demonic Consultation", "Island", "Sol Ring")).complete
        val oracle = found.firstOrNull { "Thassa's Oracle" in it.cards && "Demonic Consultation" in it.cards }
        assertNotNull(oracle)
        assertEquals(2, oracle!!.cards.size)
        assertTrue(Regex("Win the game|Each opponent loses").containsMatchIn(oracle.results[0]))
        assertTrue(ComboIndex.link(oracle).startsWith("https://commanderspellbook.com/combo/"))
    }

    @Test fun namesTheOneMissingCardWithinWhatTheDeckMayAdd() {
        val found = combos.find(listOf("Isochron Scepter"))
        assertTrue(found.complete.isEmpty())
        assertTrue(found.near.any { it.missing == "Dramatic Reversal" })
        assertFalse(combos.find(listOf("Isochron Scepter"), { it != "Dramatic Reversal" }).near.any { it.missing == "Dramatic Reversal" })
    }

    @Test fun dropsABiggerComboThatRepeatsASmallerOne() {
        val deck = listOf("Isochron Scepter", "Dramatic Reversal", "Sol Ring", "Arcane Signet", "Mind Stone", "Thought Vessel", "Fellwar Stone")
        val complete = combos.find(deck).complete
        assertTrue(complete.isNotEmpty())
        for (combo in complete) assertFalse(complete.any { other -> other !== combo && other.cards.size < combo.cards.size &&
            combo.cards.containsAll(other.cards) && other.results.firstOrNull() == combo.results.firstOrNull() })
    }

    @Test fun pricesADeckWithBasicsFreeAndUnknownCardsApart() {
        val ring = prices.card("Sol Ring")
        assertTrue((ring ?: 0) > 0)
        val estimate = prices.deck(listOf("Sol Ring" to 1, "Forest" to 30, "Not A Real Card" to 2))
        assertEquals(ring, estimate.cents)
        assertEquals(2, estimate.unpriced)
        assertTrue(Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(prices.asOf))
    }

    @Test fun readsWholeDollarsAndTheDate() {
        assertEquals("$1,235", DeckDataText.dollars(123456))
        assertEquals("$1", DeckDataText.dollars(50))
        assertEquals("Dec 2", DeckDataText.priceDate("2026-12-02"))
    }

    @Test fun budgetsDropDecksWithoutAnEstimate() {
        assertTrue(DeckStudioDeckFacts.withinBudget(null, null))
        assertTrue(DeckStudioDeckFacts.withinBudget(4_999, 5_000))
        assertTrue(DeckStudioDeckFacts.withinBudget(5_000, 5_000))
        assertFalse(DeckStudioDeckFacts.withinBudget(5_001, 5_000))
        assertFalse(DeckStudioDeckFacts.withinBudget(null, 5_000))
        val draft = NativeDeckDraft("Test", listOf(NativeDeckRow(cardName = "Sol Ring"), NativeDeckRow(cardName = "Arcane Signet", section = "maybeboard")))
        assertEquals(prices.card("Sol Ring"), DeckStudioDeckFacts.priceCents(draft, prices))
        assertEquals(null, DeckStudioDeckFacts.priceCents(draft, null))
    }

    @Test fun deckFactsKeepNearCardsToTheCommandersColours() {
        val card = { name: String -> io.magicmobile.android.core.CardInfo(name, "T", "1", "Artifact", null, null,
            if (name == "Dramatic Reversal") listOf("U") else emptyList()) }
        val draft = NativeDeckDraft("Test", listOf(NativeDeckRow(cardName = "Isochron Scepter"), NativeDeckRow(cardName = "Forest", quantity = 3)))
        val colorless = DeckStudioDeckFacts.make(draft, card, emptyList(), combos, prices)
        assertFalse(colorless.near.any { it.missing == "Dramatic Reversal" })
        val blue = DeckStudioDeckFacts.make(draft, card, listOf("U"), combos, prices)
        assertTrue(blue.near.any { it.missing == "Dramatic Reversal" })
        assertEquals(prices.card("Isochron Scepter"), blue.priceCents)
    }
}
