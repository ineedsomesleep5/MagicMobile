package io.magicmobile.android.studio

import io.magicmobile.android.core.CardInfo
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.math.ln
import kotlin.math.ln1p
import kotlin.math.min
import kotlin.math.sqrt

/**
 * What to put in a deck, best first, worked out on the phone from its commanders, the plan chosen and the cards already in it
 * (iOS DeckRecommender.swift, web recommend.ts). The reading of rules text is done at build time:
 * scripts/decks/build_recommendations.py writes deck-recommendations.json and explains the scoring; its `Recommender` is the
 * reference, and parity/recommend-cases.json checks every port against it.
 */
class DeckRecommender(text: String, private val card: (String) -> CardInfo?, private val combos: ComboIndex) {
    data class Theme(val id: String, val label: String)
    data class Pick(val card: CardInfo, val score: Double)
    data class Input(
        val commanders: List<String>, val deck: List<String> = emptyList(),
        /** Theme ids of the plan chosen ("drain", "counter"). */
        val plan: List<String> = emptyList(),
        /** Below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3). */
        val popular: Double = 1.0,
        val excluded: Set<String> = emptySet(),
        /** Also scores the cards already in the deck. */
        val held: Boolean = false,
        /** False ranks without combos (Fill, where the bracket has none). */
        val combos: Boolean = true,
    )
    /** A card in the deck and up to three that do its job and suit the deck better. */
    data class Upgrade(val card: CardInfo, val better: List<CardInfo>)
    /** What the player asks the list for: every part must hold. */
    data class Filter(
        val text: String = "", val costs: Set<Int> = emptySet(), val colours: Set<String> = emptySet(),
        val wants: List<String> = emptyList(), val fresh: Boolean = false, val gems: Boolean = false,
    )

    private class Template(val lands: Int, val special: List<Int>, val least: Map<String, Int>, val most: Map<String, Int>, val five: Int, val six: Int, val basics: Map<String, String>)
    data class FillAdd(val name: String, val quantity: Int)
    private class Feature(val id: String, val label: String, val rarity: Double)
    private class Lead(val themes: List<Int>, val asks: List<Pair<Int, Double>>)
    private class Row(val name: String, val features: IntArray, val lead: Lead?, val colours: String, val tapped: Boolean)

    private val weights: Map<String, Double>
    private val features: List<Feature>
    private val rows: List<Row>
    private val place = HashMap<String, Int>()
    private val usual: IntArray
    /** Each row's card, found once. */
    private val cards: List<CardInfo?>
    /** How much a card's colours hold its popularity down: -ln of the share of decks that could play it. */
    private val reach: DoubleArray
    /** Rows of cards first printed in the last six months. */
    private val fresh: Set<Int>
    /** What a filled deck is made of (Fill to 100). */
    private val template: Template

    init {
        val file = Json.parseToJsonElement(text).jsonObject
        require(file["schemaVersion"]?.jsonPrimitive?.int == 2) { "Invalid deck-recommendations.json" }
        weights = file.getValue("weights").jsonObject.mapValues { it.value.jsonPrimitive.double }
        features = file.getValue("features").jsonArray.map { it.jsonArray }.map { Feature(it[0].jsonPrimitive.content, it[1].jsonPrimitive.content, it[2].jsonPrimitive.double) }
        rows = file.getValue("cards").jsonArray.map { element ->
            val row = element.jsonArray
            val extra = row.getOrNull(2)?.jsonArray
            val land = extra?.get(0) as? JsonPrimitive
            Row(row[0].jsonPrimitive.content, ints(row[1].jsonArray).toIntArray(),
                if (extra == null || land != null) null else Lead(ints(extra[0].jsonArray), extra[1].jsonArray.map { it.jsonArray[0].jsonPrimitive.int to it.jsonArray[1].jsonPrimitive.double }),
                land?.content.orEmpty(), land != null && extra[1].jsonPrimitive.boolean)
        }
        usual = IntArray(features.size)
        rows.forEachIndexed { index, row -> place[frontOf(row.name)] = index; for (feature in row.features) usual[feature]++ }
        cards = rows.map { card(it.name) }
        fresh = file.getValue("fresh").jsonArray.mapTo(HashSet()) { it.jsonPrimitive.int }
        template = file.getValue("fill").jsonObject.let { fill ->
            fun counts(key: String) = fill.getValue(key).jsonObject.mapValues { it.value.jsonPrimitive.int }
            Template(fill.getValue("lands").jsonPrimitive.int, ints(fill.getValue("special").jsonArray), counts("least"), counts("most"), fill.getValue("five").jsonPrimitive.int,
                fill.getValue("six").jsonPrimitive.int, fill.getValue("basics").jsonObject.mapValues { it.value.jsonPrimitive.content })
        }
        val byColours = file.getValue("reach").jsonObject.mapValues { it.value.jsonPrimitive.double }
        reach = DoubleArray(rows.size) { index -> byColours["WUBRG".filter { it.toString() in cards[index]?.identity.orEmpty() }] ?: 0.0 }
    }

    private fun ints(array: JsonArray) = array.map { it.jsonPrimitive.int }
    private fun row(name: String): Row? = place[frontOf(name)]?.let(rows::get)
    private fun identity(commanders: List<String>): Set<String> = commanders.flatMapTo(HashSet()) { card(it)?.identity.orEmpty() }
    private fun isLand(card: CardInfo?) = card?.types?.contains("LAND") == true
    private fun planFeatures(plan: List<String>) = plan.map { id -> features.indexOfFirst { it.id == id } }.filter { it >= 0 }

    /** The commander's own themes, most telling first: what its plans are made from. A community tag has no name to show, so it is never a plan. */
    fun themes(commanders: List<String>): List<Theme> = commanders.flatMapTo(HashSet()) { row(it)?.lead?.themes.orEmpty() }.filter { features[it].label.isNotEmpty() }
        .sortedWith(compareByDescending<Int> { features[it].rarity }.thenBy { it }).map { Theme(features[it].id, features[it].label) }

    /** What the deck so far does more than most cards do, once it has ten nonland cards; empty before that. */
    private fun lean(deck: List<String>): Pair<Map<Int, Double>, Int> {
        val played = deck.mapNotNull { place[frontOf(it)] }.filterNot { isLand(cards[it]) }
        if (played.size < 10) return emptyMap<Int, Double>() to 0
        val count = HashMap<Int, Int>()
        for (index in played) for (feature in rows[index].features) count[feature] = (count[feature] ?: 0) + 1
        return count.mapValues { (feature, n) -> ln((n + 1) / (played.size.toDouble() * usual[feature] / rows.size + 1)) }.filterValues { it > .4 } to played.size
    }

    fun recommend(input: Input): List<Pick> {
        val identity = identity(input.commanders)
        val isTheme = BooleanArray(features.size); val asked = DoubleArray(features.size); val leaning = DoubleArray(features.size)
        for (feature in planFeatures(input.plan)) isTheme[feature] = true
        for (lead in input.commanders.mapNotNull { row(it)?.lead }) {
            for (feature in lead.themes) isTheme[feature] = true
            for ((feature, weight) in lead.asks) asked[feature] = maxOf(asked[feature], weight)
        }
        val (lean, played) = lean(input.deck)
        for ((feature, lift) in lean) leaning[feature] = lift
        val leads = input.commanders.mapTo(HashSet(), ::frontOf); val have = leads + input.deck.map(::frontOf)
        val combo = HashMap<String, Double>(); val near = HashMap<String, Double>()
        for (name in have) {
            val into = if (name in leads) combo else near; val partners = combos.partners(name)
            // A card in hundreds of combos says little about any one partner, so each deck card has one vote to share out.
            val votes = if (name in leads) 1.0 else 1 + partners.values.sum()
            for ((other, value) in partners) into[other] = (into[other] ?: 0.0) + value / votes
        }
        val w = { key: String -> weights[key] ?: 0.0 }
        // The fuller the deck, the more it speaks for itself: a deck may ignore what its commander usually does.
        val voice = 1 - w("handover") * min(1.0, played / 60.0)
        val theme = w("theme"); val enough = w("enough"); val beyond = w("beyond"); val fixing = w("fixing"); val oneColour = w("oneColour"); val tapped = w("tapped"); val spare = w("spare")
        val comboWeight = w("combo"); val deckCombo = w("deckCombo"); val deckWeight = w("deck")
        val out = ArrayList<Pick>()
        rows.forEachIndexed { index, row ->
            val card = cards[index]; val own = card?.identity; val name = frontOf(row.name)
            if (card == null || own == null || !identity.containsAll(own) || (name in have && !(input.held && name !in leads)) || row.name in input.excluded || name in input.excluded) return@forEachIndexed
            var shared = 0.0; var themed = 0; var ask = 0.0; var lift = 0.0
            for (feature in row.features) {
                val rarity = features[feature].rarity
                if (rarity != 0.0) themed++
                if (isTheme[feature]) shared += rarity
                ask += asked[feature]; lift += leaning[feature]
            }
            var score = (reach[index] - ln(index + 1.0)) * input.popular +
                voice * (theme * shared / sqrt(4.0 + themed) + min(ask, enough) + beyond * maxOf(0.0, ask - enough))
            if (isLand(card)) {
                val made = row.colours.count { it.toString() in identity }
                if (row.colours.isNotEmpty() && made == 0) score += oneColour
                else if (identity.size > 1) score += if (made > 1) fixing * made / identity.size else oneColour
                // A land for several colours is only a plain land in a deck of one.
                if (identity.size == 1 && row.colours.length > 1) score += spare
                if (row.tapped) score += tapped
            }
            if (input.combos) score += voice * comboWeight * ln1p(combo[name] ?: 0.0) + deckCombo * ln1p(near[name] ?: 0.0)
            if (lean.isNotEmpty()) score += deckWeight * lift / sqrt(4.0 + row.features.size)
            out += Pick(card, Math.round(score * 1e6) / 1e6)
        }
        return out.sortedWith(compareByDescending<Pick> { it.score }.thenBy { it.card.name })
    }

    /**
     * Fill to 100: the rest of the deck ([Input.deck] names every copy it holds). The cards are ranked once, from the commander
     * and what the player chose: ranking again after each pick lets Fill learn from itself, and it runs away. They are taken best
     * first inside the template: at least so many of each job, never too many, not too many costly ones, and within the bracket.
     */
    fun fill(input: Input, rules: io.magicmobile.android.game.BracketRules, bracket: io.magicmobile.android.game.CommanderBracket): List<FillAdd> {
        val basics = template.basics.values + "Wastes"; val held = (input.commanders + input.deck).toMutableList()
        fun landed(name: String) = name in basics || isLand(card(name))
        val own = identity(input.commanders); val colours = "WUBRG".map { it.toString() }.filter { it in own }
        val have = HashMap<String, Int>()
        fun has(key: String) = have[key] ?: 0
        fun plus(key: String) { have[key] = has(key) + 1 }
        fun count(name: String) {
            if (landed(name)) { plus("lands"); if (name !in basics) plus("special"); return }
            val info = card(name) ?: return; val mana = info.manaValue ?: 0.0
            for (job in JOBS) if (info.roles.orEmpty().contains(job)) plus(job)
            if (mana == 5.0) plus("five")
            if (mana >= 6) plus("six")
        }
        input.deck.forEach(::count)
        val wanted = input.plan.toMutableSet()
        for (lead in input.commanders.mapNotNull { row(it)?.lead }) for (feature in lead.themes + lead.asks.map { it.first }) wanted += features[feature].id
        val big = wanted.any { id -> id == "cheat" || id.startsWith("stat:mv>=") || id.startsWith("stat:cmv>=") || id.startsWith("stat:pow>=") }
        val walkers = "pw" in wanted || "is:PLANESWALKER" in wanted
        // Where the bracket has no two-card combos, a deck that chases longer ones isn't in its spirit either.
        val ranked = recommend(input.copy(popular = 1.0, held = false, excluded = emptySet(), combos = rules.limits(bracket)?.combos ?: true)).map { it.card }; val out = ArrayList<FillAdd>()
        var stop = rules.blocked(bracket, rules.evaluate(held), held)
        fun stopped(name: String) = name in stop || frontOf(name) in stop
        fun take(name: String) { out += FillAdd(name, 1); held += name; count(name); stop = rules.blocked(bracket, rules.evaluate(held), held) }
        var room = 100 - held.size; var spells = room - maxOf(0, template.lands - has("lands"))
        for (info in ranked) {
            if (spells <= 0) break
            if (landed(info.name) || stopped(info.name) || (info.types.orEmpty().contains("PLANESWALKER") && !walkers)) continue
            val jobs = JOBS.filter { info.roles.orEmpty().contains(it) }; val mana = info.manaValue ?: 0.0
            val short = JOBS.filter { has(it) < template.least.getValue(it) }
            if (spells <= short.sumOf { template.least.getValue(it) - has(it) } && jobs.none { it in short }) continue
            if (jobs.any { has(it) >= template.most.getValue(it) }) continue
            if (!big && ((mana >= 6 && has("six") >= template.six) || (mana == 5.0 && has("five") >= template.five))) continue
            take(info.name); spells--
        }
        room -= out.size
        for (info in ranked) {
            if (room <= 0 || has("lands") >= template.lands || has("special") >= template.special[colours.size]) break
            if (landed(info.name) && info.name !in basics && !stopped(info.name)) { take(info.name); room-- }
        }
        if (room <= 0) return out
        if (colours.isEmpty()) return out + FillAdd("Wastes", room)
        // The rest are basics, split by the coloured pips of every card in the deck; the largest remainders take what rounding left.
        val costs = held.map { card(it)?.cost.orEmpty() }
        val weight = colours.map { colour -> maxOf(1, costs.sumOf { cost -> cost.count { it.toString() == colour } }) }; val total = weight.sum()
        val counts = weight.map { room * it / total }.toMutableList()
        val order = weight.indices.sortedWith(compareByDescending<Int> { room * weight[it] / total.toDouble() - counts[it] }.thenBy { it })
        for (index in 0 until room - counts.sum()) counts[order[index % order.size]]++
        return out + colours.indices.filter { counts[it] > 0 }.map { FillAdd(template.basics.getValue(colours[it]), counts[it]) }
    }

    /** How much sharing a feature makes two cards alike. */
    private fun heft(feature: Int): Double {
        val known = features[feature]
        return if (known.rarity != 0.0) known.rarity else if (known.id.startsWith("type:") || known.id.startsWith("is:")) .8 else if (known.id.startsWith("kw:")) .6 else 0.0
    }

    /** What a filter can ask for: every theme with a name, the commander's own first. */
    fun wants(commanders: List<String>): List<Theme> {
        val own = themes(commanders); val known = own.mapTo(HashSet()) { it.id }
        return own + features.filter { it.label.isNotEmpty() && !it.id.startsWith("stat:") && it.id !in known }.map { Theme(it.id, it.label) }
    }

    /** Whether a card is what the player asked for. Typed words must all be in its name, type or text. */
    fun allows(card: CardInfo, filter: Filter): Boolean {
        val index = place[frontOf(card.name)]; val own = card.identity.orEmpty()
        if (filter.costs.isNotEmpty() && (isLand(card) || min(7, (card.manaValue ?: 0.0).toInt()) !in filter.costs)) return false
        if (filter.colours.isNotEmpty() && filter.colours.none { if (it == "C") own.isEmpty() else it in own }) return false
        if (filter.fresh && (index == null || index !in fresh)) return false
        if (filter.gems && (index ?: 0) < GEMS_AFTER) return false
        if (filter.wants.isNotEmpty() && (index == null || !planFeatures(filter.wants).all { it in rows[index].features })) return false
        val all = "${card.name} ${card.type.orEmpty()} ${card.rules.orEmpty()}".lowercase()
        return filter.text.lowercase().split(' ', '\n', '\t').filter { it.isNotEmpty() }.all { it in all }
    }

    /**
     * For each card in the deck, up to three that do the same job and suit this deck better, the clearest gain first: same
     * first job, both creatures or neither, at most one mana dearer, and alike in what they do. Being played more is never enough
     * by itself: the new card must suit the commander at least as well, do every job the old one does, and something it doesn't
     * or for less mana.
     */
    fun upgrades(input: Input): List<Upgrade> {
        val kept = (input.deck + input.commanders).mapTo(HashSet(), ::frontOf)
        val least = weights["swapGain"] ?: 0.0; val close = weights["swapAlike"] ?: 1.0
        fun kind(card: CardInfo) = (ROLES.firstOrNull { card.roles.orEmpty().contains(it.first) }?.first ?: if ("tutor" in card.roles.orEmpty()) "cardFlow" else null) to card.types.orEmpty().contains("CREATURE")
        fun size(own: IntArray) = sqrt(own.sumOf { heft(it) * heft(it) }).let { if (it == 0.0) 1.0 else it }
        // How well each card suits the commander and the plan alone, whatever the deck holds and however many people play it.
        val bond = recommend(input.copy(deck = emptyList(), popular = 0.0, held = false, excluded = emptySet())).associate { frontOf(it.card.name) to it.score }
        fun coloured(card: CardInfo) = "ramp" in card.roles.orEmpty() && COLOURED.containsMatchIn(card.rules.orEmpty())
        val score = HashMap<String, Pick>(); val byKind = HashMap<Pair<String?, Boolean>, MutableList<Pick>>()
        for (pick in recommend(input.copy(popular = 1.0, held = true, excluded = emptySet()))) {
            if (isLand(pick.card)) continue
            val name = frontOf(pick.card.name); score[name] = pick
            if (name !in kept && pick.card.name !in input.excluded && name !in input.excluded) byKind.getOrPut(kind(pick.card)) { ArrayList() } += pick
        }
        val out = ArrayList<Pair<Double, Upgrade>>()
        for (name in input.deck.mapTo(LinkedHashSet(), ::frontOf)) {
            val old = score[name] ?: continue; val own = row(name)?.features ?: continue
            val mine = own.toHashSet(); val length = size(own); val found = ArrayList<Pair<Double, CardInfo>>()
            for (pick in byKind[kind(old.card)].orEmpty()) {
                val gain = pick.score - old.score
                if (gain < least) break // best first, so nothing after this gains enough
                val price = pick.card.manaValue ?: 0.0; val cost = old.card.manaValue ?: 0.0
                if (price > cost + 1 || (bond[frontOf(pick.card.name)] ?: 0.0) < (bond[name] ?: 0.0) || !pick.card.roles.orEmpty().containsAll(old.card.roles.orEmpty()) || (coloured(old.card) && !coloured(pick.card))) continue
                val theirs = row(pick.card.name)?.features ?: continue
                if (price >= cost && theirs.all { it in mine || features[it].rarity == 0.0 }) continue
                val alike = theirs.sumOf { if (it in mine) heft(it) * heft(it) else 0.0 } / length / size(theirs)
                if (alike >= close) found += Math.round(gain * alike * 1e6) / 1e6 to pick.card
            }
            found.sortWith(compareByDescending<Pair<Double, CardInfo>> { it.first }.thenBy { it.second.name })
            found.firstOrNull()?.let { best -> out += best.first to Upgrade(old.card, found.take(3).map { it.second }) }
        }
        return out.sortedWith(compareByDescending<Pair<Double, Upgrade>> { it.first }.thenBy { it.second.card.name }).map { it.second }
    }

    /** One short line on why a card is here: a combo first, then what the commander wants, then its job. */
    fun reason(card: CardInfo, input: Input): String {
        val near = (input.commanders + input.deck).mapTo(HashSet(), ::frontOf)
        combos.partners(frontOf(card.name)).entries.filter { it.key in near && it.value >= .4 }
            .sortedWith(compareByDescending<Map.Entry<String, Double>> { it.value }.thenBy { it.key }).firstOrNull()?.let { return "Combos with ${it.key.substringBefore(",")}" }
        val row = row(card.name)
        if (isLand(card)) {
            val identity = identity(input.commanders); val made = row?.colours.orEmpty().count { it.toString() in identity }
            return if (identity.size > 1 && made == identity.size) "Makes all your colors" else if (made > 1) "Makes two of your colors" else "A land that does more"
        }
        val wants = HashMap<Int, Double>()
        for (lead in input.commanders.mapNotNull { row(it)?.lead }) {
            for (feature in lead.themes) wants[feature] = maxOf(wants[feature] ?: 0.0, features[feature].rarity)
            for ((feature, weight) in lead.asks) wants[feature] = (wants[feature] ?: 0.0) + 3 * weight
        }
        for (feature in planFeatures(input.plan)) wants[feature] = (wants[feature] ?: 0.0) + 6
        val said = row?.features.orEmpty().filter { it in wants && (features[it].label.isNotEmpty() || features[it].id.startsWith("type:")) }
            .sortedWith(compareByDescending<Int> { wants.getValue(it) }.thenBy { it }).firstOrNull()
        val want = said?.let(wants::getValue) ?: 0.0
        fun say(feature: Int) = features[feature].label.ifEmpty { "On theme: ${features[feature].id.drop(5)}" }
        if (said != null && want >= 3) return say(said)
        ROLES.firstOrNull { card.roles.orEmpty().contains(it.first) }?.let { return it.second }
        return if (said != null && want >= 1) say(said) else "Fits your colors"
    }

    private fun IntArray?.orEmpty(): List<Int> = this?.toList() ?: emptyList()

    private companion object {
        /** Mana in colours is never given up for mana without. */
        private val COLOURED = Regex("""\badds? [^.]*(?:\{[WUBRG]\}|any (?:one )?color|any type)""", RegexOption.IGNORE_CASE)
        /** "Hidden gems" are past this many places in the popularity order. */
        const val GEMS_AFTER = 1500
        val JOBS = listOf("ramp", "cardFlow", "interaction", "boardWipe")
        val ROLES = listOf("boardWipe" to "Clears the table", "interaction" to "Answers a threat", "ramp" to "Gets you mana sooner",
            "cardFlow" to "Finds more cards", "protection" to "Keeps your team safe")
    }
}
