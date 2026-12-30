package io.magicmobile.android.studio

import io.magicmobile.android.core.CardInfo
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** parity/recommend-cases.json: the same picks, order and reasons on every platform (iOS DeckRecommenderTests, web recommend.test.ts). */
class DeckRecommenderTest {
    private val repo = File(System.getProperty("magicmobile.repo") ?: generateSequence(File("").absoluteFile) { it.parentFile }
        .first { File(it, "apps/android").isDirectory }.path)
    private val resources = File(repo, "apps/ios/MagicMobile/Resources")
    private val catalogue = Json.parseToJsonElement(File(resources, "ondevice-catalogue.json").readText()).jsonObject
    private val metadata = catalogue.getValue("cardMetadata").jsonObject
    private fun card(name: String): CardInfo? {
        val row = metadata[name]?.jsonObject ?: return catalogue.getValue("nameAliases").jsonObject[name]?.let { card(it.jsonPrimitive.content) }
        fun list(key: String) = row[key]?.jsonArray?.map { it.jsonPrimitive.content }
        return CardInfo(name, "", "", row["typeLine"]?.jsonPrimitive?.contentOrNull, row["oracleText"]?.jsonPrimitive?.contentOrNull, row["manaCost"]?.jsonPrimitive?.contentOrNull, list("colorIdentity"),
            manaValue = row["manaValue"]?.jsonPrimitive?.double, roles = list("roles"), types = list("types"))
    }
    private val recommender = DeckRecommender(File(resources, "deck-recommendations.json").readText(), ::card,
        ComboIndex(File(resources, "deck-combos.json").readText()))
    private val rules = io.magicmobile.android.game.BracketRules.parse(File(resources, "commander-brackets.json").readText())
    private fun JsonObject.names(key: String) = getValue(key).jsonArray.map { it.jsonPrimitive.content }

    @Test fun matchesTheReferenceOnEveryCase() {
        val cases = Json.parseToJsonElement(File(repo, "apps/android/core/src/test/resources/parity/recommend-cases.json").readText()).jsonArray
        for (item in cases.map { it.jsonObject }) {
            val input = DeckRecommender.Input(item.names("commanders"), item.names("deck"), item.names("plan")); val name = "${input.commanders}"
            val all = recommender.recommend(input)
            assertEquals(name, item.names("top"), all.take(40).map { it.card.name })
            assertEquals(name, item.getValue("score").jsonPrimitive.double, all[0].score, .001)
            assertEquals(name, item.names("lands"), all.filter { "LAND" in it.card.types.orEmpty() }.take(12).map { it.card.name })
            assertEquals(name, item.names("reasons"), all.take(40).map { recommender.reason(it.card, input) })
            for ((key, bracket) in listOf("fill" to io.magicmobile.android.game.CommanderBracket.BATTLECRUISER, "fillHigh" to io.magicmobile.android.game.CommanderBracket.HIGH_POWER)) {
                assertEquals("$name $key", item.getValue(key).jsonArray.map { it.jsonArray }.map { (card, copies) -> card.jsonPrimitive.content to copies.jsonPrimitive.content.toInt() },
                    recommender.fill(input, rules, bracket).map { it.name to it.quantity })
            }
            val swaps = item.getValue("upgrades").jsonArray.map { it.jsonArray }.map { (old, better) -> old.jsonPrimitive.content to better.jsonArray.map { it.jsonPrimitive.content } }
            if (swaps.isNotEmpty()) assertEquals(name, swaps, recommender.upgrades(input).take(12).map { swap -> swap.card.name to swap.better.map { it.name } })
            assertEquals(name, item.names("picks"), recommender.recommend(input.copy(popular = .3)).take(24).map { it.card.name })
        }
    }

    @Test fun keepsToWhatThePlayerAsksFor() {
        val krenko = listOf("Krenko, Mob Boss"); val all = recommender.recommend(DeckRecommender.Input(krenko)).map { it.card }
        fun ask(filter: DeckRecommender.Filter) = all.filter { recommender.allows(it, filter) }.take(30)
        assertTrue(ask(DeckRecommender.Filter(costs = setOf(7))).all { it.manaValue!! >= 7 })
        assertTrue(ask(DeckRecommender.Filter(text = "goblin haste")).all { "haste" in it.rules!!.lowercase() })
        assertTrue(ask(DeckRecommender.Filter(wants = listOf("treasure"))).all { "Treasure" in it.rules!! })
        assertFalse(ask(DeckRecommender.Filter(gems = true)).any { it.name == "Sol Ring" })
        assertEquals(30, ask(DeckRecommender.Filter(fresh = true)).size)
        assertTrue(recommender.themes(krenko).all { it.label.isNotEmpty() })
    }

    @Test fun leavesOutWhatItIsTold() {
        val krenko = listOf("Krenko, Mob Boss")
        assertFalse(recommender.recommend(DeckRecommender.Input(krenko, excluded = setOf("Sol Ring"))).any { it.card.name == "Sol Ring" })
        assertTrue(recommender.themes(krenko).any { it.id == "token" })
    }
}
