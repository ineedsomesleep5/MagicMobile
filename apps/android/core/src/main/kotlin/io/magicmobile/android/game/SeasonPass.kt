package io.magicmobile.android.game

import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneId

/**
 * The free season pass (Caleb, 2026-12-01: "a reason to come back"): every game you finish this season moves it on, games
 * on a Saturday or Sunday twice while the server's `doubleWeekends` switch is on (on unless named off). Rewards, yours for
 * good once reached: 10 games, the season's sleeve on your library; 25, a gilded foil on your commander; 50, choosing your
 * table. Web: seasonPass.ts; iOS: SeasonPass.swift (the same numbers).
 */
object SeasonPass {
    enum class Reward(val id: String) { SLEEVE("sleeve"), GILDED("gilded"), TABLES("tables") }
    data class Step(val at: Int, val reward: Reward, val title: String)
    val steps = listOf(Step(10, Reward.SLEEVE, "Season Sleeve"), Step(25, Reward.GILDED, "Gilded Foil"), Step(50, Reward.TABLES, "Choose Your Table"))
    const val LENGTH = 50

    data class Progress(val season: String, val points: Int, val games: Int, val weekendGames: Int) {
        val reached: List<Reward> get() = steps.filter { points >= it.at }.map { it.reward }
    }

    fun isWeekend(millis: Long, zone: ZoneId = ZoneId.systemDefault()): Boolean =
        Instant.ofEpochMilli(millis).atZone(zone).dayOfWeek.let { it == DayOfWeek.SATURDAY || it == DayOfWeek.SUNDAY }

    /** This season's games, once each by id, weekend games twice when `doubleWeekends`. */
    fun progress(matches: List<MatchRecord>, now: Long, doubleWeekends: Boolean, zone: ZoneId = ZoneId.systemDefault()): Progress {
        val season = RankLadder.season(now)
        val seen = HashSet<String>()
        var games = 0; var weekend = 0
        for (match in matches) {
            if (!seen.add(match.id) || RankLadder.season(match.date) != season) continue
            games++
            if (isWeekend(match.date, zone)) weekend++
        }
        return Progress(season, games + if (doubleWeekends) weekend else 0, games, weekend)
    }

    /** The rewards kept so far ("sleeve:<season>", "gilded", "tables" to the season reached) plus what `progress` reached. */
    fun kept(stored: Map<String, String>, progress: Progress): Map<String, String> {
        val next = stored.toMutableMap()
        for (reward in progress.reached) next.putIfAbsent(if (reward == Reward.SLEEVE) "sleeve:${progress.season}" else reward.id, progress.season)
        return next
    }

    fun sleeves(stored: Map<String, String>): List<String> = stored.keys.filter { it.startsWith("sleeve:") }.map { it.removePrefix("sleeve:") }.sortedDescending()

    /** The sleeve's edge and glow colours (ARGB) by the season's quarter, so each season's looks its own. */
    fun sleeveColours(season: String): Pair<Long, Long> {
        val month = season.substringAfterLast('-').toIntOrNull() ?: 1
        return when (((month + 1) % 12) / 3) {
            0 -> 0xFFD9A441 to 0xFFFFB84D
            1 -> 0xFF6FC3A0 to 0xFF6FC3A0
            2 -> 0xFFE0674F to 0xFFFF785A
            else -> 0xFF7F8BE0 to 0xFF8C96FF
        }
    }
}
