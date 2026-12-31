package io.magicmobile.android.studio

import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import io.magicmobile.android.core.WebParity

/**
 * Fill to 100 and the need counts (web deckStudio/fill.ts, iOS DeckFill.swift; docs/DECK_HELPER.md): the choosing is
 * [DeckRecommender.fill]; this reads the draft and counts what a deck needs. [card] looks a name up in the catalogue
 * (NativeDeckMetadataCatalogue.card). Checked by DeckFillTest.
 */
object DeckFill {
    /** The template the needs count against (the Deck Helper's, a one-opponent table). */
    enum class Need(val key: String, val label: String, val target: Int) {
        LANDS("lands", "Lands", 37), RAMP("ramp", "Ramp", 10), CARD_FLOW("cardFlow", "Card draw", 10),
        INTERACTION("interaction", "Removal", 10), BOARD_WIPE("boardWipe", "Wipes", 2);
    }

    data class NeedCount(val need: Need, val have: Int) { val target: Int get() = need.target }

    private val roles = listOf(Need.RAMP, Need.CARD_FLOW, Need.INTERACTION, Need.BOARD_WIPE)

    private fun isCommanderRow(row: NativeDeckRow) = row.isPrimaryCommander || row.section.trim().lowercase() in setOf("commander", "commanders")
    private fun isMain(section: String) = section.trim().lowercase() in setOf("main", "deck", "")
    private fun isLand(card: CardInfo?) = card?.types?.contains("LAND") == true

    /** How many cards the deck lacks to reach 100 (its commanders and main deck). */
    fun room(draft: NativeDeckDraft): Int = 100 - draft.rows.filter { isMain(it.section) || isCommanderRow(it) }.sumOf { it.quantity }

    /** What to add so the deck reaches 100: nothing without a commander the catalogue knows, or when it is already full. */
    fun fill(draft: NativeDeckDraft, card: (String) -> CardInfo?, recommender: DeckRecommender, rules: io.magicmobile.android.game.BracketRules,
             bracket: io.magicmobile.android.game.CommanderBracket): List<DeckRecommender.FillAdd> {
        val commanders = draft.rows.filter(::isCommanderRow).mapNotNull { card(it.cardName)?.name }
        if (commanders.isEmpty() || room(draft) <= 0) return emptyList()
        return recommender.fill(DeckRecommender.Input(commanders, held(draft, card)), rules, bracket)
    }

    /** Every copy in the main deck, by the catalogue's name. */
    private fun held(draft: NativeDeckDraft, card: (String) -> CardInfo?) =
        draft.rows.filter { isMain(it.section) && !isCommanderRow(it) }.flatMap { row -> List(row.quantity) { card(row.cardName)?.name ?: row.cardName } }

    /**
     * Cards to suggest for a deck with a commander, best first, narrowed to one [need] when asked (lands for Lands, else
     * nonlands); nothing that would push the deck past [bracket], and no basics. Empty without a commander.
     */
    fun suggest(draft: NativeDeckDraft, card: (String) -> CardInfo?, recommender: DeckRecommender, rules: io.magicmobile.android.game.BracketRules,
                bracket: io.magicmobile.android.game.CommanderBracket, need: Need? = null, limit: Int = 60): List<CardInfo> {
        val commanders = draft.rows.filter(::isCommanderRow).mapNotNull { card(it.cardName)?.name }
        if (commanders.isEmpty()) return emptyList()
        val deck = held(draft, card); val all = commanders + deck
        val input = DeckRecommender.Input(commanders, deck, popular = if (need == null) .3 else 1.0, excluded = rules.blocked(bracket, rules.evaluate(all), all) + basics)
        return recommender.recommend(input).asSequence().map { it.card }
            .filter { info -> when (need) { null -> !isLand(info); Need.LANDS -> isLand(info); else -> !isLand(info) && info.roles.orEmpty().contains(need.key) } }
            .take(limit).toList()
    }
    private val basics = setOf("Plains", "Island", "Swamp", "Mountain", "Forest", "Wastes")

    /** The deck's lands and roles against the template: the builder's need chips. */
    fun needs(draft: NativeDeckDraft, card: (String) -> CardInfo?): List<NeedCount> {
        val have = Need.entries.associateWith { 0 }.toMutableMap()
        for (row in draft.rows) {
            if (!isMain(row.section) || isCommanderRow(row)) continue
            val info = card(row.cardName)
            if (isLand(info)) have[Need.LANDS] = have.getValue(Need.LANDS) + row.quantity
            for (role in roles) if (info?.roles?.contains(role.key) == true) have[role] = have.getValue(role) + row.quantity
        }
        return Need.entries.map { NeedCount(it, have.getValue(it)) }
    }

    /** The commanders the app's decks lead with, most used first: the commander picker's list. */
    fun leaders(curated: List<Deck>, card: (String) -> CardInfo?): List<String> {
        val seen = LinkedHashMap<String, Int>()
        for (list in curated) for (entry in list.entries) {
            if (entry.section != "commanders") continue
            val name = card(entry.name)?.name ?: entry.name
            seen[name] = (seen[name] ?: 0) + 1
        }
        return seen.entries.sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenComparing({ it.key }, WebParity.localeOrder))
            .map { it.key }
    }
}
