package io.magicmobile.android.ranked

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.magicmobile.android.game.Achievement
import io.magicmobile.android.game.AIDeck
import io.magicmobile.android.game.MatchOpponent
import io.magicmobile.android.game.MatchRecord
import io.magicmobile.android.game.PlayMode
import io.magicmobile.android.game.PlayerRecordFile
import io.magicmobile.android.game.PlayerStats
import io.magicmobile.android.game.RankChange
import io.magicmobile.android.game.RankLadder
import io.magicmobile.android.game.RankOutcome
import io.magicmobile.android.game.RankPosition
import io.magicmobile.android.game.RankState
import io.magicmobile.android.game.RankTier
import io.magicmobile.android.ui.LaunchEnvironment
import java.io.File

/**
 * PlayerRecordStore (PlayerRecord.swift): the profile on this phone, in files/Profile/player-record.json.
 * With a profile name the server keeps the ranked standing: the phone counts each result at once, then adopts the server's.
 */
class PlayerRecordStore(context: Context, private val now: () -> Long = System::currentTimeMillis) {
    private val file_ = File(context.filesDir, "Profile/player-record.json")
    /** Game records, one JSON file per finished game (the engine's `record`), private to this phone (no backups). */
    val gameRecordsDir = File(context.filesDir, "Profile/GameRecords")
    var file by mutableStateOf(load()); private set
    /** Set by the root to share ranked results with friends. */
    var publish: ((RankState, Achievement?, String?) -> Unit)? = null
    /** Set by the root to send each finished game to the profile server. */
    var didRecord: ((MatchRecord) -> Unit)? = null

    init {
        val rolled = file.copy(rank = RankLadder.rollover(file.rank, RankLadder.season(now())))
        if (rolled != file) { file = rolled; save() }
        applyUITestSeed(LaunchEnvironment.values)
    }

    private fun load(): PlayerRecordFile = runCatching {
        PlayerRecordFile.json.decodeFromString(PlayerRecordFile.serializer(), file_.readText())
    }.getOrElse { PlayerRecordFile(RankState.newPlayer(RankLadder.season(now()))) }

    val shownCommander: String? get() = file.favoriteCommander ?: PlayerStats(file.matches).commanders.firstOrNull()?.label

    fun refreshSeason() {
        val season = RankLadder.season(now())
        if (season == file.rank.season) return
        file = file.copy(rank = RankLadder.rollover(file.rank, season)); save()
    }

    fun setTitle(title: Achievement?) { file = file.copy(title = title); save() }
    fun setFavoriteCommander(name: String?) { file = file.copy(favoriteCommander = name); save() }

    /** Records a finished game; a ranked game moves the ladder and returns how. */
    fun record(mode: PlayMode, outcome: RankOutcome, opponents: List<MatchOpponent>, opponentBracket: Int?, aiSkill: Int?, deckID: String,
               deckName: String, commander: String?, colors: List<String>, deckBracket: Int, turns: Int, aiDeckID: String? = null,
               engineMatchID: String? = null, gameRecordFile: String? = null, durationSeconds: Int? = null,
               facts: io.magicmobile.android.game.GameFacts? = null): RankChange? {
        val (next, change) = file.recording(now(), mode, outcome, opponents, opponentBracket, aiSkill, deckID, deckName, commander, colors,
            deckBracket, turns, aiDeckID, engineMatchID, gameRecordFile, durationSeconds, facts)
        file = next; save()
        if (mode == PlayMode.RANKED) publish?.invoke(file.rank, file.title, shownCommander)
        // The finished game goes to the profile server too (when there is a profile): never blocks play.
        next.matches.firstOrNull()?.let { didRecord?.invoke(it) }
        return change
    }

    /** A ranked AI game began; `ticket` is the server's (null offline: that game counts on this phone only). */
    fun beginRankedAIGame(ticket: String?, seeded: Boolean = false) {
        val isSeeded = ticket != null && seeded
        if (file.rankedTicket == ticket && file.rankedTicketSeeded == isSeeded) return
        file = file.copy(rankedTicket = ticket, rankedTicketSeeded = isSeeded); save()
    }

    /** Keeps a finished game's record (the engine's JSON) and returns its file name; the oldest go past [MAX_GAME_RECORDS]. */
    fun keepGameRecord(data: ByteArray): String? = runCatching {
        gameRecordsDir.mkdirs()
        val name = "game-${now()}-${java.util.UUID.randomUUID().toString().take(8)}.json"
        val temp = File(gameRecordsDir, "$name.tmp")
        temp.writeBytes(data)
        check(temp.renameTo(File(gameRecordsDir, name)))
        gameRecordFiles().drop(MAX_GAME_RECORDS).forEach { it.delete() }
        name
    }.getOrNull()

    /** The kept game records, newest first. */
    fun gameRecordFiles(): List<File> =
        gameRecordsDir.listFiles { file -> file.name.endsWith(".json") }.orEmpty().sortedByDescending { it.name }

    /** A kept record by file name, for the ranked upload. */
    fun gameRecord(name: String): ByteArray? =
        if ('/' in name) null else runCatching { File(gameRecordsDir, name).readBytes() }.getOrNull()

    /** Whether the named record is still on the phone (readable or not). */
    fun gameRecordIsKept(name: String): Boolean = '/' !in name && File(gameRecordsDir, name).exists()

    /** The server's answer for a ranked AI game (PlayerRecordFile.settlingRanked). */
    fun settleRanked(ticket: String, standing: io.magicmobile.android.game.RankedStanding) {
        val next = file.settlingRanked(ticket, standing.settlement, standing.check, standing.change, standing.points)
        if (next != file) { file = next; save() }
    }

    /** The server answered for this ticket (or never will). */
    fun resolvePendingRankedResult(ticket: String) {
        if (file.pendingRankedResults.none { it.ticket == ticket }) return
        file = file.copy(pendingRankedResults = file.pendingRankedResults.filter { it.ticket != ticket }); save()
    }

    /** Takes the server's standing (PlayerRecordFile.adopting keeps it back while a result is on its way). */
    fun adopt(standing: io.magicmobile.android.game.RankedStanding) {
        val next = file.adopting(standing)
        if (next != file) { file = next; save() }
    }

    private fun save() {
        runCatching {
            file_.parentFile?.mkdirs()
            val temp = File(file_.parentFile, file_.name + ".tmp")
            temp.writeText(PlayerRecordFile.json.encodeToString(PlayerRecordFile.serializer(), file))
            temp.renameTo(file_)
        }
        // The profile is a convenience: a failed save never interrupts play.
    }

    /** Debug intent extras (as on iOS): MAGICMOBILE_UI_TEST_RANK=<tier>-<division>-<pips> and MAGICMOBILE_UI_TEST_MATCHES=<n>. */
    private fun applyUITestSeed(values: Map<String, String>) {
        if (SocialFixtures.isActive) {
            val (matches, rank) = SocialFixtures.matches(now(), RankLadder.season(now()))
            file = file.copy(matches = matches, rank = rank, favoriteCommander = null)
            return
        }
        values["MAGICMOBILE_UI_TEST_RANK"]?.split("-")?.let { parts ->
            val tier = parts.getOrNull(0)?.let(RankTier::of) ?: return@let
            val position = RankPosition.make(tier, parts.getOrNull(1)?.toIntOrNull() ?: 4, parts.getOrNull(2)?.toIntOrNull() ?: 0)
            file = file.copy(rank = file.rank.copy(position = position, peak = maxOf(file.rank.peak, position), placementGames = null))
        }
        val count = values["MAGICMOBILE_UI_TEST_MATCHES"]?.toIntOrNull() ?: 0
        if (count > 0 && file.matches.isEmpty()) {
            val sample = (0 until count).map { index ->
                MatchRecord(date = now() - index * 3_600_000L, mode = if (index % 3 == 0) PlayMode.RANKED else PlayMode.QUICK,
                    opponents = listOf(MatchOpponent("Opponent ${index + 1}", null, true)), opponentBracket = 2, aiSkill = 3,
                    deckID = "precon:token-triumph", deckName = "Token Triumph", commander = "Emmara, Soul of the Accord",
                    colors = listOf("W", "G"), deckBracket = 2, outcome = if (index % 3 == 1) RankOutcome.LOSS else RankOutcome.WIN, turns = 7 + index % 5)
            }
            file = file.copy(matches = sample)
        }
    }

    companion object {
        /** Engine game records kept on this phone (docs/cloud/game-record.md): the last games, newest first. */
        const val MAX_GAME_RECORDS = 50
        @Volatile private var shared: PlayerRecordStore? = null
        fun shared(context: Context): PlayerRecordStore = shared ?: synchronized(this) {
            shared ?: PlayerRecordStore(context.applicationContext).also { shared = it }
        }
    }
}

/** The AI deck pool on this phone: the precons (Battlecruiser) plus ai-decks.json, each with its Power when rated. */
fun aiPool(precons: List<io.magicmobile.android.ondevice.PreconDeck>, bracketDecks: List<AIDeck>,
           power: io.magicmobile.android.game.DeckPowerData? = null): List<AIDeck> =
    precons.map { AIDeck(it.id, it.name, "", "", it.commander ?: "", io.magicmobile.android.game.CommanderBracket.BATTLECRUISER, it.deck, power?.decks?.get(it.id)) } +
        bracketDecks
