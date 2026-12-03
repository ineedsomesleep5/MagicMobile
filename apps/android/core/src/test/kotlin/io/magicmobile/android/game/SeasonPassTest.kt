package io.magicmobile.android.game

import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Test

/** The season pass (SeasonPass.kt): the same numbers as web test/seasonPass.test.ts. */
class SeasonPassTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(day: Int) = LocalDateTime.of(2026, 12, day, 12, 0).atZone(zone).toInstant().toEpochMilli()
    private fun game(id: String, millis: Long) = MatchRecord(id = id, date = millis, mode = PlayMode.QUICK, opponents = emptyList(),
        deckID = "d", deckName = "D", deckBracket = 2, outcome = RankOutcome.WIN, turns = 8)

    @Test fun countsThisSeasonsGamesOnceEachWeekendTwice() {
        val wednesday = at(2); val saturday = at(5)
        val matches = listOf(game("a", wednesday), game("a", wednesday), game("b", saturday))
        val progress = SeasonPass.progress(matches, saturday, doubleWeekends = true, zone = zone)
        assertEquals(2, progress.games); assertEquals(1, progress.weekendGames); assertEquals(3, progress.points)
        assertEquals(2, SeasonPass.progress(matches, saturday, doubleWeekends = false, zone = zone).points)
    }

    @Test fun keepsRewardsAndASleevePerSeason() {
        val ten = (1..10).map { game("g$it", at(2)) }
        val progress = SeasonPass.progress(ten, at(2), true, zone)
        assertEquals(listOf(SeasonPass.Reward.SLEEVE), progress.reached)
        val kept = SeasonPass.kept(emptyMap(), progress)
        assertEquals(listOf(progress.season), SeasonPass.sleeves(kept))
        assertEquals(listOf(10, 25, 50), SeasonPass.steps.map { it.at })
    }
}
