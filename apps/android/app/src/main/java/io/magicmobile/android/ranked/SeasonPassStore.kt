package io.magicmobile.android.ranked

import io.magicmobile.android.game.AppConfigState
import io.magicmobile.android.game.MatchRecord
import io.magicmobile.android.game.SeasonPass
import io.magicmobile.android.ui.AppPreferences
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** The season pass on this phone (SeasonPass): progress from the games, and the rewards kept for good once reached. */
object SeasonPassStore {
    private const val KEY = "magicmobile.pass.rewards"
    const val SLEEVE_KEY = "magicmobile.pass.sleeve"
    const val GILDED_KEY = "magicmobile.pass.gilded"

    private fun stored(): Map<String, String> = runCatching {
        Json.parseToJsonElement(AppPreferences.string(KEY, "{}").value).jsonObject.mapValues { it.value.jsonPrimitive.content }
    }.getOrDefault(emptyMap())

    /** This season's progress; a reward reached for the first time is kept at once. */
    fun progress(matches: List<MatchRecord>): SeasonPass.Progress {
        val progress = SeasonPass.progress(matches, System.currentTimeMillis(), AppConfigState.current.isOn("doubleWeekends"))
        val before = stored()
        val after = SeasonPass.kept(before, progress)
        if (after != before) AppPreferences.string(KEY, "{}").value = JsonObject(after.mapValues { JsonPrimitive(it.value) }).toString()
        return progress
    }

    /** Your newest sleeve's season, unless switched off. */
    fun shownSleeve(): String? = if (!AppPreferences.boolean(SLEEVE_KEY, true).value) null else SeasonPass.sleeves(stored()).firstOrNull()
    fun gilded(): Boolean = stored().containsKey(SeasonPass.Reward.GILDED.id) && AppPreferences.boolean(GILDED_KEY, true).value
    fun tables(): Boolean = stored().containsKey(SeasonPass.Reward.TABLES.id)
}
