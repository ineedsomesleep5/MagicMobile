package io.magicmobile.android.studio

import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import io.magicmobile.android.core.WebParity

/**
 * The suggestion half of Fill to 100 (apps/web deckStudio/fill.ts `deckNeeds`, `suggestCards`, `commanderPlan`, `onPlan`;
 * docs/DECK_DATA.md): cards from the curated decks the app ships (the precons and the bracket AI decks), ranked by how many of
 * them play the card, whether it shares the commander's plan, and less for costly cards. No network and no outside ratings.
 * [card] looks a name up in the catalogue (NativeDeckMetadataCatalogue.card). Checked by DeckFillTest (web deckSuggest.test.ts).
 */
object DeckFill {
    /** The template the needs count against (the Deck Helper's, a one-opponent table). */
    enum class Need(val key: String, val label: String, val target: Int) {
        LANDS("lands", "Lands", 37), RAMP("ramp", "Ramp", 10), CARD_FLOW("cardFlow", "Card draw", 10),
        INTERACTION("interaction", "Removal", 10), BOARD_WIPE("boardWipe", "Wipes", 2);
    }

    data class NeedCount(val need: Need, val have: Int) { val target: Int get() = need.target }

    data class Plan(val tribes: Set<String>, val themes: Set<String>)

    private val roles = listOf(Need.RAMP, Need.CARD_FLOW, Need.INTERACTION, Need.BOARD_WIPE)
    val basicLandNames = listOf("Plains", "Island", "Swamp", "Mountain", "Forest", "Wastes")

    /** Words a commander's text can share with a card's to say they want the same game. */
    private val themes: List<Pair<String, Regex>> = listOf(
        "tokens" to """\btokens?\b""", "counters" to """\+1/\+1 counters?|\bproliferate\b|counters? on""", "life" to """\bgain(s)? .*life|\blifelink\b""",
        "sacrifice" to """\bsacrifice\b""", "graveyard" to """\bgraveyard\b""", "artifacts" to """\bartifacts?\b""",
        "enchantments" to """\benchantments?\b""", "spells" to """\binstant or sorcery\b|\bnoncreature spell\b""", "attack" to """\battacks?\b""",
        "draw" to """\bdraws? (a|two|three|that many) cards?\b""", "flying" to """\bflying\b""", "landfall" to """\blandfall\b|\ba land enters\b""",
    ).map { (theme, pattern) -> theme to Regex(pattern, RegexOption.IGNORE_CASE) }

    private const val KEYWORDS = "flying|vigilance|deathtouch|lifelink|haste|trample|reach|first strike|double strike|menace|hexproof|indestructible|defender|flash|partner|ward \\S+"
    private val keywordLine = Regex("^($KEYWORDS)(, ($KEYWORDS))*\\.?$", RegexOption.IGNORE_CASE)
    private val namedTribe = Regex("""\b([A-Z][a-z]+)s you control\b""")

    private fun isCommanderRow(row: NativeDeckRow) = row.isPrimaryCommander || row.section.trim().lowercase() in setOf("commander", "commanders")
    private fun isMain(section: String) = section.trim().lowercase() in setOf("main", "deck", "")
    private fun isLand(card: CardInfo?) = card?.types?.contains("LAND") == true
    private fun subtypes(card: CardInfo): List<String> =
        (card.typeLine ?: "").split(" — ").getOrElse(1) { "" }.split(Regex("\\s+")).filter { it.isNotEmpty() }

    /** The commander's creature types and the themes of its text: what "on plan" means for this deck. */
    fun commanderPlan(commanders: List<CardInfo>): Plan {
        val tribes = LinkedHashSet<String>(); val found = LinkedHashSet<String>()
        for (card in commanders) {
            if (card.types?.contains("CREATURE") == true) tribes += subtypes(card)
            // Its own keywords ("Flying, vigilance, lifelink") describe the card, not the deck it wants.
            val text = (card.oracleText ?: "").split("\n").filterNot { keywordLine.matches(it.trim()) }.joinToString("\n")
            for ((theme, pattern) in themes) if (pattern.containsMatchIn(text)) found += theme
            // A commander that names a creature type ("Goblins you control") cares about it even when it isn't one.
            for (match in namedTribe.findAll(text)) tribes += match.groupValues[1]
        }
        return Plan(tribes, found)
    }

    fun onPlan(card: CardInfo, plan: Plan): Boolean {
        if (subtypes(card).any { it in plan.tribes }) return true
        val text = card.oracleText ?: ""
        if (plan.tribes.any { tribe -> Regex("\\b${Regex.escape(tribe)}s?\\b").containsMatchIn(text) }) return true
        return themes.any { (theme, pattern) -> theme in plan.themes && pattern.containsMatchIn(text) }
    }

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

    /** How many of the curated decks play each card (their main decks), by catalogue name, in first-seen order. */
    fun played(curated: List<Deck>, card: (String) -> CardInfo?): LinkedHashMap<String, Int> {
        val played = LinkedHashMap<String, Int>()
        for (list in curated) {
            for (name in list.entries.filter { isMain(it.section) || it.section == "deck" }.map { it.name }.distinct()) {
                val found = card(name) ?: continue
                played[found.name] = (played[found.name] ?: 0) + 1
            }
        }
        return played
    }

    /** Fill to 100's leave-outs, so a filled or suggested deck stays Battlecruiser or below: Game Changers, mass land denial, extra turns. */
    fun excluded(rules: io.magicmobile.android.game.BracketRules): Set<String> = rules.gameChangers + rules.massLandDenial + rules.extraTurns

    /**
     * Cards to suggest for a deck with a commander, best first: played by the app's decks, on the commander's plan, not too
     * costly; narrowed to one [need] when asked (lands for Lands, else nonlands). Empty without a commander.
     */
    fun suggest(draft: NativeDeckDraft, card: (String) -> CardInfo?, curated: List<Deck>, excluded: Set<String>, need: Need? = null,
                limit: Int = 60): List<CardInfo> {
        val commanders = draft.rows.filter(::isCommanderRow).mapNotNull { card(it.cardName) }
        if (commanders.isEmpty()) return emptyList()
        val identity = commanders.flatMap { it.colorIdentity ?: emptyList() }.toSet()
        val inDeck = draft.rows.mapTo(HashSet()) { card(it.cardName)?.name ?: it.cardName }
        val played = played(curated, card)
        val plan = commanderPlan(commanders)
        fun wanted(info: CardInfo) = when (need) {
            null -> !isLand(info)
            Need.LANDS -> isLand(info)
            else -> !isLand(info) && info.roles?.contains(need.key) == true
        }
        fun score(info: CardInfo) = (played[info.name] ?: 0) + (if (onPlan(info, plan)) 4 else 0) - maxOf(0.0, (info.manaValue ?: 0.0) - 4) * 0.5
        return played.keys.mapNotNull(card)
            .filter { info ->
                info.colorIdentity?.all { it in identity } == true && info.name !in inDeck && info.name !in excluded &&
                    info.name !in basicLandNames && info.types != null && wanted(info)
            }
            .sortedWith(compareByDescending<CardInfo> { score(it) }.thenComparing({ it.name }, WebParity.localeOrder))
            .take(limit)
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
