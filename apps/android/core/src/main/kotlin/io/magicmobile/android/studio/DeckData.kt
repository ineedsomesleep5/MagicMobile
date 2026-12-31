package io.magicmobile.android.studio

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * The deck builder's offline data (apps/web deckData.ts, docs/DECK_DATA.md): the combos a deck holds, the ones it is one card
 * away from, and what it costs. Both files ship with the app (scripts/decks/build_deck_data.py), so nothing is looked up
 * while you build.
 */
data class DeckCombo(val id: String, val cards: List<String>, val results: List<String>, val manaValue: Double)

/** A combo missing one card the deck could add. */
data class NearCombo(val combo: DeckCombo, val missing: String)

/** "Prepare // Fight" and its front face both find a card. */
internal fun frontOf(name: String): String = name.substringBefore(" // ")

/** deck-combos.json: Commander Spellbook's combos of named cards only (2 to 4), legal in Commander, most played first. */
class ComboIndex(text: String) {
    data class Found(val complete: List<DeckCombo>, val near: List<NearCombo>)

    private val combos: List<DeckCombo>
    private val byCard = HashMap<String, MutableList<Int>>()

    init {
        val wire = Json.parseToJsonElement(text).jsonObject
        require(wire["schemaVersion"]?.jsonPrimitive?.int == 1) { "Invalid deck-combos.json" }
        val cards = wire.getValue("cards").jsonArray.map { it.jsonPrimitive.content }
        val results = wire.getValue("results").jsonArray.map { it.jsonPrimitive.content }
        combos = wire.getValue("combos").jsonArray.map { element ->
            val row = element.jsonArray
            DeckCombo(row[0].jsonPrimitive.content, row[1].jsonArray.map { cards[it.jsonPrimitive.int] },
                row[2].jsonArray.map { results[it.jsonPrimitive.int] }, row[3].jsonPrimitive.double)
        }
        combos.forEachIndexed { index, combo -> for (card in combo.cards) byCard.getOrPut(frontOf(card)) { ArrayList() } += index }
    }

    /** Each card this one combos with, and how much: combos more decks play count for more (DeckRecommender). */
    fun partners(name: String): Map<String, Double> {
        val out = HashMap<String, Double>()
        for (index in byCard[name].orEmpty()) for (card in combos[index].cards) {
            val other = frontOf(card)
            if (other != name) out[other] = (out[other] ?: 0.0) + 1 / (1 + index / 3000.0)
        }
        return out
    }

    /**
     * The combos in a deck (every card present) and the ones one card short, most played first. [allowed] keeps the missing
     * card to ones the deck may add (its commander's colours); [limit] caps the near list.
     */
    fun find(names: Iterable<String>, allowed: (String) -> Boolean = { true }, limit: Int = 12): Found {
        val have = names.mapTo(HashSet(), ::frontOf)
        val touched = sortedSetOf<Int>()
        for (name in have) byCard[name]?.let(touched::addAll)
        val complete = ArrayList<DeckCombo>(); val near = ArrayList<NearCombo>()
        // Indexes are in popularity order, so ascending keeps the most played first.
        for (index in touched) {
            val combo = combos[index]
            val missing = combo.cards.filter { frontOf(it) !in have }
            if (missing.isEmpty()) complete += combo
            else if (missing.size == 1 && near.size < limit && allowed(missing[0])) near += NearCombo(combo, missing[0])
        }
        // A bigger combo that only repeats a smaller one's cards adds nothing to the list.
        val shown = complete.filter { combo ->
            complete.none { other -> other !== combo && other.cards.size < combo.cards.size && combo.cards.containsAll(other.cards) &&
                other.results.firstOrNull() == combo.results.firstOrNull() }
        }
        return Found(shown, near)
    }

    companion object {
        /** Its page on Commander Spellbook, with the steps. */
        fun link(combo: DeckCombo): String =
            "https://commanderspellbook.com/combo/" + java.net.URLEncoder.encode(combo.id, "UTF-8").replace("+", "%20") + "/"
    }
}

/** card-prices.json: one USD price per card from Scryfall, in cents, dated. */
class CardPrices(text: String) {
    data class Estimate(val cents: Long, val unpriced: Int)

    val asOf: String
    private val cents: Map<String, Long>

    init {
        val wire = Json.parseToJsonElement(text).jsonObject
        require(wire["schemaVersion"]?.jsonPrimitive?.int == 1 && wire["currency"]?.jsonPrimitive?.contentOrNull == "USD" &&
            wire["cents"] is JsonObject) { "Invalid card-prices.json" }
        asOf = wire.getValue("pricesAsOf").jsonPrimitive.content
        cents = wire.getValue("cents").jsonObject.mapValues { it.value.jsonPrimitive.long }
    }

    /** One copy's price in cents, or null when Scryfall had none. */
    fun card(name: String): Long? = cents[name] ?: cents[frontOf(name)]

    /** A deck's estimate: the cards with a price, and how many copies had none. Basic lands count as free. */
    fun deck(entries: Iterable<Pair<String, Int>>): Estimate {
        var total = 0L; var unpriced = 0
        for ((name, quantity) in entries) {
            val price = card(name)
            if (price == null) { if (!BASIC.matches(name)) unpriced += quantity } else total += price * quantity
        }
        return Estimate(total, unpriced)
    }

    private companion object {
        val BASIC = Regex("^(Snow-Covered )?(Plains|Island|Swamp|Mountain|Forest|Wastes)$")
    }
}

object DeckDataText {
    /** The Decks page's budget steps, in cents. */
    val BUDGETS = listOf(5_000L, 10_000L, 25_000L, 50_000L, 100_000L)

    /** "$1,234": whole dollars, as an estimate reads (half a dollar rounds up, as in JavaScript). */
    fun dollars(cents: Long): String = "$" + String.format(Locale.US, "%,d", Math.round(cents / 100.0))

    /** "Dec 2" for the prices' date; the date itself when it doesn't read. */
    fun priceDate(iso: String): String =
        runCatching { LocalDate.parse(iso).format(DateTimeFormatter.ofPattern("MMM d", Locale.US)) }.getOrDefault(iso)
}

/**
 * What the data says about one draft (web DeckStudio.tsx `found` and `price`): the combos its commanders and main deck hold,
 * the ones one card away (a card the commander's colours allow, or any card before there is a commander), and its estimate.
 */
data class DeckStudioDeckFacts(val combos: List<DeckCombo> = emptyList(), val near: List<NearCombo> = emptyList(),
                               val price: CardPrices.Estimate? = null, val pricesAsOf: String? = null) {
    /** The header's estimate, shown only when the deck has a priced card. */
    val priceCents: Long? get() = price?.cents?.takeIf { it > 0 }

    companion object {
        private fun playing(draft: NativeDeckDraft) = draft.rows.filter { DeckStudioDraftPresentation.section(it) in setOf("deck", "commanders") }

        /** The Decks page's estimate for a deck (its commanders and main deck), in cents; null without prices. */
        fun priceCents(draft: NativeDeckDraft, prices: CardPrices?): Long? = prices?.deck(playing(draft).map { it.cardName to it.quantity })?.cents

        /** The Decks page's budget: at most [budget] cents; a deck with no estimate drops out once one is set. */
        fun withinBudget(cents: Long?, budget: Long?): Boolean = budget == null || (cents != null && cents <= budget)

        fun make(draft: NativeDeckDraft, card: (String) -> io.magicmobile.android.core.CardInfo?, colors: List<String>?,
                 combos: ComboIndex?, prices: CardPrices?): DeckStudioDeckFacts {
            val playing = playing(draft)
            val found = combos?.let { index ->
                val identity = colors?.toSet()
                index.find(playing.map { it.cardName }, { name -> identity == null || (card(name)?.identity ?: listOf("?")).all { it in identity } })
            }
            return DeckStudioDeckFacts(found?.complete ?: emptyList(), found?.near ?: emptyList(),
                prices?.deck(playing.map { it.cardName to it.quantity }), prices?.asOf)
        }
    }
}
