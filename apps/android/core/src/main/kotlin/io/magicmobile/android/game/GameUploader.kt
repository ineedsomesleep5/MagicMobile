package io.magicmobile.android.game

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

/** What sending a finished game to the profile server came to (iOS GameUploadResult). */
enum class GameUploadResult {
    /** Stored, or already there. */
    SENT,
    /** Offline, rate limited or not signed in: try again later. */
    RETRY_LATER,
    /** The server refused this game for good; sending it again would fail the same way. */
    REJECTED,
    /** The server doesn't record games yet, or there is no profile name: nothing to retry now. */
    UNAVAILABLE,
}

/**
 * Sends this phone's finished games to the profile server (mm_record_game), so other players can see them on the profile
 * (GameUploader.swift). The phone's own record is the source of truth: a game counts as sent once the server confirmed it, and any
 * recent game that is not yet confirmed is tried again whenever the app is open and online. That covers going offline mid-session, a
 * server that does not record games yet (the migration comes separately) and the games played before there was a profile name.
 * Sending never blocks play and never throws.
 */
class GameUploader(private val file: File?) {
    private val sent: MutableList<String> = file?.let { runCatching { Json.decodeFromString(ListSerializer(String.serializer()), it.readText()) }.getOrNull() }
        ?.toMutableList() ?: mutableListOf()
    private val running = AtomicBoolean(false)

    /** The recent games the server hasn't confirmed, oldest first. `matches` is newest first, like the record. */
    @Synchronized fun pending(matches: List<MatchRecord>): List<MatchRecord> {
        val confirmed = sent.toSet()
        return matches.take(WINDOW).filter { it.id !in confirmed }.asReversed()
    }

    /** Sends what is pending, oldest first, and stops at the first game that could not be sent for now. Returns how many the
     *  server confirmed. A pass already running makes this one a no-op. */
    suspend fun flush(matches: List<MatchRecord>, send: suspend (MatchRecord) -> GameUploadResult): Int {
        if (!running.compareAndSet(false, true)) return 0
        try {
            var confirmed = 0
            for (match in pending(matches).take(PER_PASS)) {
                when (send(match)) {
                    GameUploadResult.SENT -> { remember(match); confirmed++ }
                    GameUploadResult.REJECTED -> remember(match)
                    GameUploadResult.RETRY_LATER, GameUploadResult.UNAVAILABLE -> { save(); return confirmed }
                }
            }
            save()
            return confirmed
        } finally { running.set(false) }
    }

    @Synchronized private fun remember(match: MatchRecord) { sent.add(match.id) }

    @Synchronized private fun save() {
        if (sent.size > KEEP) repeat(sent.size - KEEP) { sent.removeAt(0) }
        val target = file ?: return
        // A failed save only means a few games are sent again; the server stores each once.
        runCatching {
            target.parentFile?.mkdirs()
            val temp = File(target.parentFile, target.name + ".tmp")
            temp.writeText(Json.encodeToString(ListSerializer(String.serializer()), sent))
            temp.renameTo(target)
        }
    }

    companion object {
        /** The newest games considered each time: older ones stay on the phone. */
        const val WINDOW = 60
        /** At most this many go in one pass (the server allows 100 an hour). */
        const val PER_PASS = 40
        private const val KEEP = 400
    }
}

/**
 * What one finished game says about how the game plays (mm_game_facts; docs/GAME_DATA.md): the AI it met, how it ended and what
 * the player's deck leans on, so Ranked and Quick Match can be tuned from real games. No card names but the commander's, no deck
 * list, nobody's name. Kept with the game only while the server's `gameFacts` switch is on. iOS: GameUploader.swift; web: gameFacts.ts.
 */
@Serializable
data class GameFacts(
    /** The app build that played it. */
    val build: Int? = null,
    /** Quick Match's level; null for Advanced and other modes. */
    val level: String? = null,
    /** combat, drain, commander, poison, decked, effect, conceded or left. */
    val ended: String? = null,
    val wentFirst: Boolean? = null, val mulligans: Int? = null, val life: Int? = null, val foeLife: Int? = null,
    val aiDeck: String? = null,
    /** The revision of the ai-decks.json in play. */
    val deckFile: Int? = null,
    val aiPower: Double? = null, val aiMistakes: Int? = null, val style: DeckStyle? = null,
) {
    /** The side that lost, as the last snapshot shows it. */
    data class Loser(val life: Int, val poison: Int = 0, val commanderDamage: Int = 0, val library: Int, val gone: Boolean = false)

    companion object {
        /** [inCombat]: the game's last step was a combat step. */
        fun ending(outcome: RankOutcome, left: Boolean, conceded: Boolean, inCombat: Boolean, loser: Loser?): String? = when {
            outcome == RankOutcome.DRAW -> null
            outcome == RankOutcome.LOSS && left -> "left"
            outcome == RankOutcome.LOSS && conceded -> "conceded"
            loser == null -> null
            loser.poison >= 10 -> "poison"
            loser.commanderDamage >= 21 -> "commander"
            loser.life <= 0 -> if (inCombat) "combat" else "drain"
            loser.library == 0 -> "decked"
            loser.gone -> "conceded"
            else -> "effect"
        }

        /** mm_game_facts's parameters, or null for a game without facts. */
        fun report(match: MatchRecord): Map<String, JsonElement>? {
            val facts = match.facts ?: return null
            val row = LinkedHashMap<String, JsonElement>()
            fun add(name: String, value: Number?) { if (value != null) row[name] = JsonPrimitive(value) }
            fun add(name: String, value: String?) { if (value != null) row[name] = JsonPrimitive(value) }
            fun add(name: String, value: Boolean?) { if (value != null) row[name] = JsonPrimitive(value) }
            add("opponents", match.opponents.size.coerceIn(1, 3)); add("person", match.vsHuman); add("bracket", match.deckBracket)
            add("turns", match.turns.takeIf { it > 0 }?.coerceAtMost(1000)); add("seconds", match.durationSeconds)
            add("commander", match.commander?.take(160)); add("ticket", match.rankedTicket)
            add("aiSkill", match.aiSkill.takeIf { !match.vsHuman })
            add("level", facts.level); add("ended", facts.ended); add("wentFirst", facts.wentFirst); add("mulligans", facts.mulligans)
            add("life", facts.life); add("foeLife", facts.foeLife); add("aiDeck", facts.aiDeck); add("deckFile", facts.deckFile)
            add("aiPower", facts.aiPower); add("aiMistakes", facts.aiMistakes)
            facts.style?.counts?.forEach { (name, count) -> add(name, count) }
            return mapOf("p_client_id" to JsonPrimitive(match.id), "p_played_at" to JsonPrimitive(java.time.Instant.ofEpochMilli(match.date).toString()),
                "p_platform" to JsonPrimitive("android"), "p_build" to (facts.build?.let { JsonPrimitive(it) } ?: JsonNull), "p_mode" to JsonPrimitive(match.mode.raw),
                "p_result" to JsonPrimitive(match.outcome.raw), "p_facts" to JsonObject(row))
        }
    }
}

/**
 * What a game's facts need from while it is played: who went first, the hands seen and a concession. A game picked up later than its
 * first turn leaves those unknown.
 */
class GameWatch {
    private var gameID = ""
    var wentFirst: Boolean? = null; private set
    private var hands = 0
    private var lastHand: String? = null
    var conceded = false

    val mulligans: Int? get() = if (hands == 0) null else hands - 1

    /**
     * [viewerActive]: whether the active player is the viewer; XMage names the starting player active while the opening hands are
     * kept. [hand]: the open mulligan question, by its prompt.
     */
    fun note(game: String, turn: Int, viewerActive: Boolean?, hand: String?) {
        if (game != gameID) { gameID = game; wentFirst = null; hands = 0; lastHand = null; conceded = false }
        if (turn > 1) return
        if (viewerActive != null) wentFirst = viewerActive
        if (hand != null && hand != lastHand) { lastHand = hand; hands++ }
    }

    fun note(snapshot: GameSnapshot) {
        val prompt = snapshot.promptEnvelopeV2?.takeIf { it.confirmation != null && it.message.contains("mulligan", ignoreCase = true) }
        note(snapshot.id, snapshot.turn, snapshot.activePlayerId?.let(snapshot::isViewer), prompt?.id)
    }

    /** The facts a finished game's last snapshot adds. How it ended and the other side's life are only told for two players. */
    fun facts(snapshot: GameSnapshot?, outcome: RankOutcome, left: Boolean): GameFacts {
        val known = snapshot != null && snapshot.id == gameID
        val me = snapshot?.players?.firstOrNull { snapshot.isViewer(it.playerId) }
        val foe = snapshot?.players?.filter { !snapshot.isViewer(it.playerId) }?.singleOrNull()
        val loser = if (me == null || foe == null) null else {
            val (lost, won) = if (outcome == RankOutcome.WIN) foe to me else me to foe
            val hits = won.commanders.orEmpty().mapNotNull { it.damageToPlayers?.get(lost.playerId) } + (won.commanderDamage?.get(lost.playerId) ?: 0)
            GameFacts.Loser(lost.life, lost.poison, hits.max(), lost.zones.visibleLibraryCount, lost === foe && lost.isOut && lost.isHuman != false)
        }
        val step = "${snapshot?.phase.orEmpty()} ${snapshot?.step.orEmpty()}".lowercase()
        return GameFacts(ended = GameFacts.ending(outcome, left, known && conceded, "combat" in step || "damage" in step, loser),
            wentFirst = if (known) wentFirst else null, mulligans = if (known) mulligans else null, life = me?.life, foeLife = foe?.life)
    }
}
