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
        return CardInfo(name, "", "", row["typeLine"]?.jsonPrimitive?.contentOrNull, null, null, list("colorIdentity"), roles = list("roles"), types = list("types"))
    }
    private val recommender = DeckRecommender(File(resources, "deck-recommendations.json").readText(), ::card,
        ComboIndex(File(resources, "deck-combos.json").readText()))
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
            assertEquals(name, item.names("picks"), recommender.recommend(input.copy(popular = .3)).take(24).map { it.card.name })
        }
    }

    @Test fun leavesOutWhatItIsTold() {
        val krenko = listOf("Krenko, Mob Boss")
        assertFalse(recommender.recommend(DeckRecommender.Input(krenko, excluded = setOf("Sol Ring"))).any { it.card.name == "Sol Ring" })
        assertTrue(recommender.themes(krenko).any { it.id == "token" })
    }
}
