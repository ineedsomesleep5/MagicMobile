package io.magicmobile.android.draft

import io.magicmobile.android.core.CardEntry
import io.magicmobile.android.core.CardInfo
import io.magicmobile.android.core.Deck
import io.magicmobile.android.core.WebParity
import io.magicmobile.android.studio.DeckStudioBuilderSearch
import io.magicmobile.android.studio.colorIdentity
import io.magicmobile.android.studio.manaCost
import io.magicmobile.android.studio.typeLine
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.math.floor

/**
 * Commander Draft (docs/COMMANDER_DRAFT.md), a port of apps/web core/draft/commanderDraft.ts: Commander Legends' limited
 * format against seven AI drafters, with no network. Every drafter opens three 20-card packs, two of them commanders, and
 * takes two cards a pick, passing left, right, left: 60 picks each. Each then builds one commander and at least 59 more cards
 * in its colours, copies allowed and basic lands free; the engine checks that as the "draft" deck format. Packs come from the
 * cards the app's own decks play. The same seed and picks give the same draft as on the web: the random numbers, the AI's
 * scores and its tie-breaks follow the web's exactly (WebParity). Checked by CommanderDraftTest (web commanderDraft.test.ts).
 *
 * [card] looks a name up in the catalogue (NativeDeckMetadataCatalogue.card).
 */
object CommanderDraft {
    const val DRAFTERS = 8
    const val PACKS = 3
    const val PACK_SIZE = 20
    const val COMMANDERS_PER_PACK = 2
    const val PICKS_PER_TURN = 2
    /** The deck: its commander and at least this many more cards (60 in all). */
    const val DECK_MAIN = 59
    /** The engine deck key for the format (packages/ondevice-engine/docs/PROTOCOL.md). */
    const val FORMAT = "draft"
    val BASICS = linkedMapOf("W" to "Plains", "U" to "Island", "B" to "Swamp", "R" to "Mountain", "G" to "Forest")

    /** The cards packs are made from: what the app's decks play, how many of them, and which can lead a deck. */
    data class Pool(val cards: List<String>, val commanders: List<String>, val played: Map<String, Int>)

    data class State(
        val seed: Long,
        /** 0 to PACKS; PACKS once the draft is over. */
        val round: Int,
        /** packs[drafter]: the pack in front of each drafter this round. */
        val packs: List<List<String>>,
        /** picks[drafter], in pick order; drafter 0 is you. */
        val picks: List<List<String>>,
        /** Packs not yet opened: unopened[round - 1][drafter]. */
        val unopened: List<List<List<String>>>,
    ) {
        val over: Boolean get() = round >= PACKS
        /** "Pack 2 · Pick 3", from 1. */
        val packNumber: Int get() = minOf(PACKS, round + 1)
        val pickNumber: Int get() = (PACK_SIZE - (packs.firstOrNull()?.size ?: 0)) / PICKS_PER_TURN + 1
        /** How many cards this pick takes. */
        val need: Int get() = minOf(PICKS_PER_TURN, packs.firstOrNull()?.size ?: 0)
    }

    /** A drafted deck: its commander, the drafted cards it plays (with copies) and its basic lands. */
    data class DraftDeck(val commander: String, val cards: List<String>, val basics: Map<String, Int>) {
        val size: Int get() = 1 + cards.size + basics.values.sum()
    }

    class PickError(message: String) : IllegalArgumentException(message)

    private fun isCommander(card: CardInfo) = DeckStudioBuilderSearch.isCommanderCandidate(card)

    fun pool(curated: List<Deck>, card: (String) -> CardInfo?): Pool {
        val played = LinkedHashMap<String, Int>()
        val basic = Regex("\\bBasic\\b")
        for (list in curated) {
            for (name in list.entries.map { it.name }.distinct()) {
                val found = card(name) ?: continue
                if (found.types == null || found.colorIdentity == null || basic.containsMatchIn(found.typeLine ?: "")) continue
                played[found.name] = (played[found.name] ?: 0) + 1
            }
        }
        // JavaScript's default sort: UTF-16 code units, as String.compareTo.
        val names = played.keys.sorted()
        val commanders = names.filter { isCommander(card(it)!!) }
        val leaders = commanders.toHashSet()
        return Pool(names.filter { it !in leaders }, commanders, played)
    }

    /** Opens a draft: every pack is made now, from the seed. */
    fun start(pool: Pool, seed: Long): State {
        val random = WebParity.seededRandom(seed)
        fun take(from: List<String>, n: Int): List<String> {
            val out = LinkedHashSet<String>()
            while (out.size < minOf(n, from.size)) out += from[floor(random() * from.size).toInt()]
            return out.toList()
        }
        fun pack() = take(pool.commanders, COMMANDERS_PER_PACK) + take(pool.cards, PACK_SIZE - COMMANDERS_PER_PACK)
        val rounds = List(PACKS) { List(DRAFTERS) { pack() } }
        return State(seed, 0, rounds[0], List(DRAFTERS) { emptyList() }, rounds.drop(1))
    }

    /** Colours a drafter is in: its first commander's identity, else none yet. */
    private fun drafterColors(picks: List<String>, card: (String) -> CardInfo?): Set<String>? =
        picks.asSequence().mapNotNull(card).firstOrNull(::isCommander)?.let { (it.colorIdentity ?: emptyList()).toSet() }

    /** How much an AI drafter wants a card: how often the app's decks play it, and whether it fits the colours it's in. */
    fun cardScore(name: String, picks: List<String>, pool: Pool, card: (String) -> CardInfo?): Double {
        val info = card(name) ?: return 0.0
        val colors = drafterColors(picks, card)
        val identity = info.colorIdentity ?: emptyList()
        val base = WebParity.log2(1.0 + (pool.played[name] ?: 0))
        if (isCommander(info)) {
            // The first commander sets the plan; another is worth taking only in the same colours.
            if (colors == null) return base + 6
            return if (identity.all { it in colors }) base + 1 else base * 0.3
        }
        if (colors == null) return base + if (identity.size <= 1) 0.5 else 0.0
        return if (identity.all { it in colors }) base + 2 else base * 0.25
    }

    /**
     * One turn: you take [mine] (two cards from your pack), each AI drafter takes its best two, and the packs pass (left on
     * packs 1 and 3, right on 2). An empty pack opens the next round.
     */
    fun pick(state: State, mine: List<String>, pool: Pool, card: (String) -> CardInfo?): State {
        if (state.over) throw PickError("The draft is over")
        val need = state.need
        if (mine.size != need || mine.toSet().size != need || !mine.all { it in state.packs[0] }) {
            throw PickError("Pick $need ${if (need == 1) "card" else "cards"} from your pack")
        }
        val picks = state.picks.map { it.toMutableList() }
        val packs = state.packs.mapIndexed { drafter, pack ->
            val chosen = if (drafter == 0) mine else {
                val scores = pack.associateWith { cardScore(it, picks[drafter], pool, card) }
                pack.sortedWith(compareByDescending<String> { scores.getValue(it) }.then(WebParity.localeOrder)).take(need)
            }
            picks[drafter] += chosen
            pack.filter { it !in chosen }
        }
        val direction = if (state.round == 1) -1 else 1
        val passed = List(DRAFTERS) { drafter -> packs[(drafter - direction + DRAFTERS) % DRAFTERS] }
        if (passed[0].isNotEmpty()) return state.copy(packs = passed, picks = picks)
        return state.copy(round = state.round + 1, packs = state.unopened.firstOrNull() ?: emptyList(), picks = picks, unopened = state.unopened.drop(1))
    }

    /** Replays a saved draft (its seed and your picks); null when a pick no longer fits, so a new draft starts. */
    fun replay(seed: Long, turns: List<List<String>>, pool: Pool, card: (String) -> CardInfo?): State? {
        var state = start(pool, seed)
        for (turn in turns) state = runCatching { pick(state, turn, pool, card) }.getOrElse { return null }
        return state
    }

    /** What keeps a deck from the table, or nothing: the same three rules the engine checks. */
    fun problems(deck: DraftDeck, card: (String) -> CardInfo?): List<String> {
        val problems = ArrayList<String>()
        val lead = card(deck.commander)
        if (lead == null || !isCommander(lead)) problems += "Choose a commander"
        val identity = (lead?.colorIdentity ?: emptyList()).toSet()
        val outside = deck.cards.distinct().filter { name -> !(card(name)?.colorIdentity ?: listOf("?")).all { it in identity } }
        if (outside.isNotEmpty()) problems += "Outside your colors: ${outside.joinToString(", ")}"
        for ((basic, count) in deck.basics) {
            val color = BASICS.entries.firstOrNull { it.value == basic }?.key
            if (count > 0 && basic != "Wastes" && (color == null || color !in identity)) problems += "$basic is outside your colors"
        }
        val short = DECK_MAIN + 1 - deck.size
        if (short > 0) problems += "$short more ${if (short == 1) "card" else "cards"} to 60"
        return problems
    }

    /** The commanders a drafter could lead with, best first: the one most of its picks can join. */
    fun commanderOptions(picks: List<String>, card: (String) -> CardInfo?): List<String> {
        fun fits(lead: CardInfo) = picks.count { name -> (card(name)?.colorIdentity ?: listOf("?")).all { lead.colorIdentity?.contains(it) == true } }
        return picks.distinct().mapNotNull(card).filter(::isCommander)
            .sortedWith(compareByDescending<CardInfo> { fits(it) }.thenComparing({ it.name }, WebParity.localeOrder)).map { it.name }
    }

    /**
     * Builds a 60-card deck from picks: the best commander, its on-colour drafted cards (17 lands' room kept, the cheapest and
     * most played first once there are too many), then basics split by the colours' mana symbols.
     */
    fun build(picks: List<String>, pool: Pool, card: (String) -> CardInfo?, commander: String? = commanderOptions(picks, card).firstOrNull()): DraftDeck? {
        val lead = commander?.let(card) ?: return null
        val identity = lead.colorIdentity ?: emptyList()
        val rest = picks.toMutableList()
        // splice(indexOf(...), 1): a missing commander (-1) drops the last pick, as on the web.
        rest.indexOf(lead.name).let { if (it < 0) rest.size - 1 else it }.takeIf { it >= 0 }?.let(rest::removeAt)
        val fit = rest.filter { name -> (card(name)?.colorIdentity ?: listOf("?")).all { it in identity } }
        fun isLand(name: String) = card(name)?.types?.contains("LAND") == true
        fun key(name: String) = (pool.played[name] ?: 0) - if ((card(name)?.manaValue ?: 0.0) > 5) 1 else 0
        val lands = fit.filter(::isLand)
        val spells = fit.filterNot(::isLand).sortedWith(compareByDescending<String> { key(it) }.then(WebParity.localeOrder)).take(DECK_MAIN - 17)
        val cards = spells + lands.take(maxOf(0, DECK_MAIN - spells.size))
        return DraftDeck(lead.name, cards, splitBasics(DECK_MAIN - cards.size, identity, cards, card))
    }

    /** Basic lands for the room left, shared by how many of each colour's symbols the cards show; colourless gets Wastes. */
    fun splitBasics(room: Int, identity: List<String>, cards: List<String>, card: (String) -> CardInfo?): Map<String, Int> {
        val colors = identity.filter { it in BASICS }
        if (room <= 0) return emptyMap()
        if (colors.isEmpty()) return mapOf("Wastes" to room)
        val weight = colors.associateWithTo(LinkedHashMap()) { 1 }
        for (name in cards) for (symbol in Regex("[WUBRG]").findAll(card(name)?.manaCost ?: "")) weight.computeIfPresent(symbol.value) { _, n -> n + 1 }
        val total = colors.sumOf { weight.getValue(it) }
        val out = LinkedHashMap<String, Int>()
        var given = 0
        colors.forEachIndexed { i, c ->
            val n = if (i == colors.size - 1) room - given else Math.round(room.toDouble() * weight.getValue(c) / total).toInt()
            out[BASICS.getValue(c)] = n; given += n
        }
        return out
    }

    /** The deck to play: the commander, then each drafted card with its copies, then the basics. */
    fun deck(draft: DraftDeck, name: String): Deck {
        val counts = LinkedHashMap<String, Int>()
        for (card in draft.cards) counts[card] = (counts[card] ?: 0) + 1
        for ((basic, n) in draft.basics) if (n > 0) counts[basic] = (counts[basic] ?: 0) + n
        return Deck(name.take(300), listOf(CardEntry(draft.commander, 1, "commanders")) + counts.map { (card, quantity) -> CardEntry(card, quantity, "deck") })
    }

    /** A commander for a drafter that took none: one nobody drafted, picked from the seed. */
    fun spareCommander(state: State, pool: Pool): String? {
        val taken = state.picks.flatten().toHashSet()
        val free = pool.commanders.filter { it !in taken }
        return if (free.isEmpty()) null else free[floor(WebParity.seededRandom(state.seed + 7)() * free.size).toInt()]
    }

    /** A draft under way, as the phone keeps it: its seed and your picks (web DraftScreen's mm.web.draft.v1). */
    data class Saved(val seed: Long, val turns: List<List<String>>) {
        fun encode(): String = JsonObject(mapOf("seed" to JsonPrimitive(seed),
            "turns" to JsonArray(turns.map { turn -> JsonArray(turn.map(::JsonPrimitive)) }))).toString()

        companion object {
            const val KEY = "magicmobile.draft.v1"
            fun decode(text: String): Saved? = runCatching {
                val wire = Json.parseToJsonElement(text).jsonObject
                Saved(wire.getValue("seed").jsonPrimitive.long, wire.getValue("turns").jsonArray.map { turn -> turn.jsonArray.map { it.jsonPrimitive.content } })
            }.getOrNull()
        }
    }

    /**
     * Commander Draft shows only on an engine with the "draft" deck format: the engine pinned at dac400b rejects the key
     * (docs/COMMANDER_DRAFT.md). [forced] shows it anyway, for fixtures and tests (MAGICMOBILE_DRAFT).
     */
    fun available(engineUpstream: String?, forced: Boolean = false): Boolean =
        forced || (engineUpstream != null && engineUpstream.isNotEmpty() && !engineUpstream.startsWith("dac400b"))
}
