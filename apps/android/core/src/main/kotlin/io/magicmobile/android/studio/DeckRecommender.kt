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
    )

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

    init {
        val file = Json.parseToJsonElement(text).jsonObject
        require(file["schemaVersion"]?.jsonPrimitive?.int == 1) { "Invalid deck-recommendations.json" }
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
    }

    private fun ints(array: JsonArray) = array.map { it.jsonPrimitive.int }
    private fun row(name: String): Row? = place[frontOf(name)]?.let(rows::get)
    private fun identity(commanders: List<String>): Set<String> = commanders.flatMapTo(HashSet()) { card(it)?.identity.orEmpty() }
    private fun isLand(card: CardInfo?) = card?.types?.contains("LAND") == true
    private fun planFeatures(plan: List<String>) = plan.map { id -> features.indexOfFirst { it.id == id } }.filter { it >= 0 }

    /** The commander's own themes, most telling first: what its plans are made from. */
    fun themes(commanders: List<String>): List<Theme> = commanders.flatMapTo(HashSet()) { row(it)?.lead?.themes.orEmpty() }
        .sortedWith(compareByDescending<Int> { features[it].rarity }.thenBy { it }).map { Theme(features[it].id, features[it].label) }

    /** What the deck so far does more than most cards do, once it has ten nonland cards; empty before that. */
    private fun lean(deck: List<String>): Map<Int, Double> {
        val played = deck.mapNotNull { place[frontOf(it)] }.filterNot { isLand(cards[it]) }
        if (played.size < 10) return emptyMap()
        val count = HashMap<Int, Int>()
        for (index in played) for (feature in rows[index].features) count[feature] = (count[feature] ?: 0) + 1
        return count.mapValues { (feature, n) -> ln((n + 1) / (played.size.toDouble() * usual[feature] / rows.size + 1)) }.filterValues { it > .4 }
    }

    fun recommend(input: Input): List<Pick> {
        val identity = identity(input.commanders)
        val isTheme = BooleanArray(features.size); val asked = DoubleArray(features.size); val leaning = DoubleArray(features.size)
        for (feature in planFeatures(input.plan)) isTheme[feature] = true
        for (lead in input.commanders.mapNotNull { row(it)?.lead }) {
            for (feature in lead.themes) isTheme[feature] = true
            for ((feature, weight) in lead.asks) asked[feature] = maxOf(asked[feature], weight)
        }
        val lean = lean(input.deck)
        for ((feature, lift) in lean) leaning[feature] = lift
        val leads = input.commanders.mapTo(HashSet(), ::frontOf); val have = leads + input.deck.map(::frontOf)
        val combo = HashMap<String, Double>(); val near = HashMap<String, Double>()
        for (name in have) { val into = if (name in leads) combo else near; for ((other, value) in combos.partners(name)) into[other] = (into[other] ?: 0.0) + value }
        val w = { key: String -> weights[key] ?: 0.0 }
        val theme = w("theme"); val colours = w("colours"); val fixing = w("fixing"); val oneColour = w("oneColour"); val tapped = w("tapped")
        val comboWeight = w("combo"); val deckCombo = w("deckCombo"); val deckWeight = w("deck")
        val out = ArrayList<Pick>()
        rows.forEachIndexed { index, row ->
            val card = cards[index]; val own = card?.identity; val name = frontOf(row.name)
            if (card == null || own == null || !identity.containsAll(own) || name in have || row.name in input.excluded || name in input.excluded) return@forEachIndexed
            var shared = 0.0; var themed = 0; var ask = 0.0; var lift = 0.0
            for (feature in row.features) {
                val rarity = features[feature].rarity
                if (rarity != 0.0) themed++
                if (isTheme[feature]) shared += rarity
                ask += asked[feature]; lift += leaning[feature]
            }
            var score = -ln(index + 1.0) * input.popular + theme * shared / sqrt(4.0 + themed) + min(5.0, ask)
            if (isLand(card)) {
                val made = row.colours.count { it.toString() in identity }
                if (row.colours.isNotEmpty() && made == 0) score += oneColour
                else if (identity.size > 1) score += if (made > 1) fixing * made / identity.size else oneColour
                if (row.tapped) score += tapped
            } else if (own.size > 1) score += colours * own.size / identity.size
            score += comboWeight * ln1p(combo[name] ?: 0.0) + deckCombo * ln1p(near[name] ?: 0.0)
            if (lean.isNotEmpty()) score += deckWeight * lift / sqrt(4.0 + row.features.size)
            out += Pick(card, Math.round(score * 1e6) / 1e6)
        }
        return out.sortedWith(compareByDescending<Pick> { it.score }.thenBy { it.card.name })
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
        fun say(feature: Int) = features[feature].label.ifEmpty { "One of your ${features[feature].id.drop(5)} cards" }
        if (said != null && want >= 3) return say(said)
        ROLES.firstOrNull { card.roles.orEmpty().contains(it.first) }?.let { return it.second }
        return if (said != null && want >= 1) say(said) else "Fits your colors"
    }

    private fun IntArray?.orEmpty(): List<Int> = this?.toList() ?: emptyList()

    private companion object {
        val ROLES = listOf("boardWipe" to "Clears the table", "interaction" to "Answers a threat", "ramp" to "Gets you mana sooner",
            "cardFlow" to "Finds more cards", "protection" to "Keeps your team safe")
    }
}
