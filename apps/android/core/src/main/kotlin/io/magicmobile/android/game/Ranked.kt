package io.magicmobile.android.game

import io.magicmobile.android.core.CardEntry
import io.magicmobile.android.core.Deck
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant
import java.time.YearMonth
import java.time.ZoneOffset
import java.time.format.TextStyle
import java.util.Locale
import java.util.UUID

// Ports of Ranked/*.swift: Commander brackets, the ranked ladder and seasons, the AI deck pools,
// the profile's stats and achievements, and the ranked queue. parity/ranked-cases.json checks both.

/** Wizards' Commander Brackets, as updated on December 14, 2026, checked from a decklist (CommanderBrackets.swift). */
enum class CommanderBracket(val level: Int, val label: String, /** Wizards' guide to how long a game lasts here. */ val blurb: String) {
    EXHIBITION(1, "Exhibition", "About nine turns before anyone loses"),
    BATTLECRUISER(2, "Battlecruiser", "About eight turns before anyone loses"),
    CLASH(3, "Clash", "About seven turns before anyone loses"),
    HIGH_POWER(4, "High-Power", "About five turns before anyone loses"),
    UNLIMITED(5, "Unlimited", "Play to win, cEDH included");

    /** "Bracket 3 · Clash" */
    val title: String get() = "Bracket $level · $label"

    companion object {
        fun of(level: Int): CommanderBracket? = entries.firstOrNull { it.level == level }
        fun clamping(level: Int): CommanderBracket = of(level.coerceIn(1, 5)) ?: BATTLECRUISER
    }
}

/** What one bracket allows; null is no limit. */
@Serializable
data class BracketLimits(
    val level: Int, val maxGameChangers: Int?, val maxFastMana: Int?, val maxExtraTurns: Int?, val combos: Boolean, val massLandDenial: Boolean,
) {
    fun allows(report: BracketReport): Boolean =
        report.gameChangers.size <= (maxGameChangers ?: Int.MAX_VALUE) && report.fastMana.size <= (maxFastMana ?: Int.MAX_VALUE) &&
            report.extraTurns.size <= (maxExtraTurns ?: Int.MAX_VALUE) && (combos || report.combos.isEmpty()) &&
            (massLandDenial || report.massLandDenial.isEmpty())
}

/** The card lists the bracket check reads: commander-brackets.json (scripts/ranked/build_bracket_rules.py). */
@Serializable
class BracketRules(
    val brackets: List<BracketLimits>, val gameChangers: Set<String>, /** The Game Changers that are Permanent Fast Mana. */ val fastMana: Set<String>,
    val massLandDenial: Set<String>, val extraTurns: Set<String>, val combos: List<List<String>>,
) {
    fun limits(bracket: CommanderBracket): BracketLimits? = brackets.firstOrNull { it.level == bracket.level }

    private fun names(cards: List<String>): Set<String> = buildSet {
        for (card in cards) {
            add(card)
            val front = card.substringBefore(" // ")
            if (front != card) add(front)
        }
    }

    fun evaluate(cardNames: List<String>): BracketReport {
        val cards = names(cardNames)
        fun among(list: Set<String>) = cards.filter { it in list }.sorted()
        val report = BracketReport(CommanderBracket.BATTLECRUISER, among(gameChangers), among(fastMana), among(massLandDenial),
            among(extraTurns), combos.filter { cards.containsAll(it) })
        val fit = brackets.firstOrNull { it.level > 1 && it.allows(report) } ?: return report
        return report.copy(minimum = CommanderBracket.clamping(fit.level))
    }

    /** The deck as played: commander and main deck (sideboard and maybeboard stay out). */
    fun evaluate(deck: Deck): BracketReport =
        evaluate(deck.entries.filter { it.section == "deck" || it.section == "commanders" }.map { it.name })

    /** Cards that would push a deck holding `report` past `bracket`: what suggestions and Fill leave out. */
    fun blocked(bracket: CommanderBracket, report: BracketReport, deck: Collection<String>): Set<String> {
        val limits = limits(bracket) ?: return emptySet()
        val out = HashSet<String>()
        fun full(count: Int, most: Int?) = most != null && count >= most
        if (!limits.massLandDenial) out += massLandDenial
        if (full(report.gameChangers.size, limits.maxGameChangers)) out += gameChangers
        if (full(report.fastMana.size, limits.maxFastMana)) out += fastMana
        if (full(report.extraTurns.size, limits.maxExtraTurns)) out += extraTurns
        if (!limits.combos) {
            val have = names(deck.toList())
            for (combo in combos) combo.filter { it !in have }.singleOrNull()?.let { out += it }
        }
        return out
    }

    /** The fewest cards to take out so the deck fits `bracket`, never one of `keeping` (its commanders) unless a combo is made only of them. */
    fun cardsOver(bracket: CommanderBracket, report: BracketReport, keeping: Set<String> = emptySet()): List<String> {
        val limits = limits(bracket) ?: return emptyList()
        val out = mutableListOf<String>()
        fun trim(cards: List<String>, most: Int?) {
            if (most == null) return
            val left = cards - out.toSet()
            out += left.filter { it !in keeping }.takeLast(maxOf(0, left.size - most))
        }
        if (!limits.massLandDenial) trim(report.massLandDenial, 0)
        trim(report.fastMana, limits.maxFastMana)
        if (!limits.combos) for (combo in report.combos) if (combo.none { it in out }) combo.lastOrNull { it !in keeping }?.let { out += it }
        trim(report.gameChangers, limits.maxGameChangers)
        trim(report.extraTurns, limits.maxExtraTurns)
        return out
    }

    companion object {
        val EMPTY = BracketRules(emptyList(), emptySet(), emptySet(), emptySet(), emptySet(), emptyList())
        private val json = Json { ignoreUnknownKeys = true }

        fun parse(text: String): BracketRules = json.decodeFromString(serializer(), text)
    }
}

data class BracketReport(
    val minimum: CommanderBracket, val gameChangers: List<String>, val fastMana: List<String>, val massLandDenial: List<String>,
    val extraTurns: List<String>, val combos: List<List<String>>,
) {
    /** One line per reason the deck sits above Battlecruiser. */
    val reasons: List<String> get() = buildList {
        if (gameChangers.isNotEmpty()) add("${gameChangers.size} Game Changers: ${gameChangers.joinToString(", ")}")
        if (fastMana.isNotEmpty()) add("Fast mana: ${fastMana.joinToString(", ")}")
        if (massLandDenial.isNotEmpty()) add("Mass land denial: ${massLandDenial.joinToString(", ")}")
        if (extraTurns.size > 1) add("Extra turns: ${extraTurns.joinToString(", ")}")
        combos.forEach { add("Two-card combo: ${it.joinToString(" + ")}") }
    }
}

/** The player's own label for a deck: it may raise the bracket, or lower a Battlecruiser list to Exhibition. */
object DeckBracketPreference {
    const val KEY = "magicmobile.ranked.deckBrackets"

    fun effective(minimum: CommanderBracket, declared: CommanderBracket?): CommanderBracket = when {
        declared == null -> minimum
        declared == CommanderBracket.EXHIBITION && minimum == CommanderBracket.BATTLECRUISER -> CommanderBracket.EXHIBITION
        else -> maxOf(declared, minimum)
    }

    fun choices(minimum: CommanderBracket): List<CommanderBracket> =
        CommanderBracket.entries.filter { it >= minimum || (it == CommanderBracket.EXHIBITION && minimum == CommanderBracket.BATTLECRUISER) }
}

// MARK: - Ladder (RankLadder.swift)

/**
 * Bracket 1 is never asked for: the Exhibition AI decks are tribal lists no weaker than Battlecruiser, so Bronze plays
 * precons instead. AI skill (AIDifficulty.java): Bronze to Gold look fewer moves ahead and make deliberate mistakes,
 * Platinum plays upstream's full strength, Diamond and Mythic play as experts (combat planner). It thinks skill × 3 s.
 * Mythic stops at 6: skill 7 means 21 s turns on a phone.
 */
enum class RankTier(val label: String, val opponentBrackets: IntRange, val aiSkill: Int) {
    BRONZE("Bronze", 2..2, 1), SILVER("Silver", 2..2, 2), GOLD("Gold", 2..3, 3),
    PLATINUM("Platinum", 3..3, 4), DIAMOND("Diamond", 3..4, 5), MYTHIC("Mythic", 4..4, 6);

    /** Bronze AI opponents play only the official precons, the gentlest decks in the pool. */
    val preconOpponentsOnly: Boolean get() = this == BRONZE

    val key: String get() = name.lowercase()
    /** The strongest deck you may queue with here; Diamond and Mythic take any. */
    val maxDeckBracket: Int get() = if (this >= DIAMOND) CommanderBracket.UNLIMITED.level else opponentBrackets.last
    /** Pips a ranked win earns here (Arena's Bo1 steps; ladder option B, Caleb 2026-10-15): two up to Gold, one from Platinum. */
    val winPips: Int get() = if (this <= GOLD) 2 else 1
    /** Pips a ranked loss costs here: none in Bronze. */
    val lossPips: Int get() = if (this == BRONZE) 0 else 1
    /** The badge art: tavern_rank_<tier> (from the iOS asset catalogue). */
    val drawableName: String get() = "tavern_rank_$key"

    companion object { fun of(key: String): RankTier? = entries.firstOrNull { it.key == key } }
}

@Serializable
data class RankPosition(val tier: RankTier, val division: Int, val pips: Int) : Comparable<RankPosition> {
    val step: Int get() = if (tier == RankTier.MYTHIC) MYTHIC_STEP else tier.ordinal * DIVISIONS + (DIVISIONS - division)
    val points: Int get() = step * PIPS_PER_DIVISION + pips
    val divisionNumeral: String get() = listOf("", "I", "II", "III", "IV")[division.coerceIn(0, 4)]
    val title: String get() = if (tier == RankTier.MYTHIC) tier.label else "${tier.label} $divisionNumeral"
    /** The AI's bracket here: the tier's lower bracket in divisions IV–III, the upper in II–I. */
    val opponentBracket: Int get() = if (division >= 3) tier.opponentBrackets.first else tier.opponentBrackets.last

    override fun compareTo(other: RankPosition) = points.compareTo(other.points)

    companion object {
        const val PIPS_PER_DIVISION = 4
        const val DIVISIONS = 4
        const val MYTHIC_STEP = 20
        val START = make(RankTier.BRONZE, 4, 0)

        fun make(tier: RankTier, division: Int, pips: Int) = RankPosition(tier,
            if (tier == RankTier.MYTHIC) 0 else division.coerceIn(1, 4),
            maxOf(0, if (tier == RankTier.MYTHIC) pips else pips.coerceAtMost(PIPS_PER_DIVISION - 1)))

        fun ofPoints(points: Int): RankPosition {
            val p = maxOf(0, points); val step = p / PIPS_PER_DIVISION
            return if (step >= MYTHIC_STEP) make(RankTier.MYTHIC, 0, p - MYTHIC_STEP * PIPS_PER_DIVISION)
            else make(RankTier.entries[step / DIVISIONS], DIVISIONS - step % DIVISIONS, p % PIPS_PER_DIVISION)
        }

        fun atStep(step: Int) = ofPoints(step.coerceIn(0, MYTHIC_STEP) * PIPS_PER_DIVISION)

        /** A standing as the profile server keeps it. */
        fun published(step: Int, pips: Int): RankPosition { val base = atStep(step); return make(base.tier, base.division, pips) }
    }
}

enum class RankOutcome(val raw: String) { WIN("win"), LOSS("loss"), DRAW("draw") }

enum class RankBonus(val raw: String) { STREAK("streak"), UNDERDOG("underdog") }

enum class RankChangeKind(val raw: String) { NONE("none"), PIP_UP("pipUp"), PIP_DOWN("pipDown"), DIVISION_UP("divisionUp"),
    DIVISION_DOWN("divisionDown"), TIER_UP("tierUp"), TIER_DOWN("tierDown"), PLACING("placing"), PLACED("placed") }

@Serializable
data class RankChange(val outcome: RankOutcome, val before: RankPosition, val after: RankPosition, val bonuses: List<RankBonus>,
                      /** A placement match: the placements still to play after it. */
                      val placementLeft: Int? = null) {
    val pipDelta: Int get() = after.points - before.points
    /** What the game did on the ladder itself: placements don't move you pip by pip. */
    val ladderDelta: Int? get() = if (placementLeft == null) pipDelta else null
    /** "Placement 3 of 5", counting the game just played, while the climb stays hidden; null on the last game, when the rank shows. */
    val placementTitle: String? get() = placementLeft?.takeIf { it > 0 }?.let { "Placement ${RankLadder.PLACEMENT_MATCHES - it} of ${RankLadder.PLACEMENT_MATCHES}" }
    val kind: RankChangeKind get() = when {
        placementLeft != null -> if (placementLeft == 0) RankChangeKind.PLACED else RankChangeKind.PLACING
        after.tier != before.tier -> if (after.tier > before.tier) RankChangeKind.TIER_UP else RankChangeKind.TIER_DOWN
        after.division != before.division -> if (after.division < before.division) RankChangeKind.DIVISION_UP else RankChangeKind.DIVISION_DOWN
        after.pips != before.pips -> if (after.pips > before.pips) RankChangeKind.PIP_UP else RankChangeKind.PIP_DOWN
        else -> RankChangeKind.NONE
    }
    val isMilestone: Boolean get() = kind in setOf(RankChangeKind.DIVISION_UP, RankChangeKind.DIVISION_DOWN, RankChangeKind.TIER_UP, RankChangeKind.TIER_DOWN, RankChangeKind.PLACED)
}

@Serializable
data class SeasonRecord(val season: String, val final: RankPosition, val peak: RankPosition, val wins: Int, val losses: Int)

@Serializable
data class RankState(
    val season: String, val position: RankPosition, val peak: RankPosition,
    val wins: Int = 0, val losses: Int = 0, val draws: Int = 0, val winStreak: Int = 0,
    val history: List<SeasonRecord> = emptyList(),
    /** Placement matches still to play. Optional because profiles saved before placements have no such field. */
    val placementGames: Int? = null,
) {
    val placementLeft: Int get() = placementGames ?: 0
    val isPlacing: Boolean get() = placementLeft > 0
    /** The rank to show: while placing, the climb stays hidden until the last game. */
    val shownPosition: RankPosition get() = if (isPlacing) RankPosition.START else position
    /** "Placement 2 of 5", counting the game about to be played, or the rank's own title. */
    val shownTitle: String get() =
        if (isPlacing) "Placement ${RankLadder.PLACEMENT_MATCHES - placementLeft + 1} of ${RankLadder.PLACEMENT_MATCHES}" else position.title
    /** The tier whose deck limit applies. Placements start low, so they take decks up to the highest place they can reach. */
    val deckLimitTier: RankTier get() = if (isPlacing) RankLadder.PLACEMENT_TIER else position.tier

    companion object {
        fun fresh(season: String) = RankState(season, RankPosition.START, RankPosition.START)
        /** A new player's first season starts with placements too. */
        fun newPlayer(season: String) = fresh(season).copy(placementGames = RankLadder.PLACEMENT_MATCHES)
    }
}

object RankLadder {
    /**
     * The first quarterly season (Caleb, 2026-10-26): October 2026 was a month; from November 2026 a season is three months,
     * named by its first: "2026-11" runs November to January. RankLadder.swift; server mm_season_for.
     */
    val FIRST_QUARTER: YearMonth = YearMonth.of(2026, 11)

    /** The season holding a time, in UTC: "2026-10", then "2026-11", "2027-02", … */
    fun season(millis: Long): String {
        val month = YearMonth.from(Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC))
        if (month < FIRST_QUARTER) return month.toString()
        val months = java.time.temporal.ChronoUnit.MONTHS.between(FIRST_QUARTER, month)
        return FIRST_QUARTER.plusMonths(months / 3 * 3).toString()
    }

    /** How many months a season lasts. */
    fun seasonMonths(season: String): Long? = runCatching { if (YearMonth.parse(season) < FIRST_QUARTER) 1L else 3L }.getOrNull()

    fun seasonEnd(season: String): Long? = runCatching {
        YearMonth.parse(season).plusMonths(seasonMonths(season)!!).atDay(1).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    }.getOrNull()

    /** "ends in 34 days", "ends today"; null once the season is over (the leaderboard's live strip; iOS seasonCountdown). */
    fun seasonCountdown(season: String, now: Long): String? {
        val end = seasonEnd(season) ?: return null
        if (end <= now) return null
        val days = kotlin.math.ceil((end - now) / 86_400_000.0).toInt()
        return if (days <= 1) "ends today" else "ends in $days days"
    }

    /** "October 2026", or a quarter's span: "Nov 2026 – Jan 2027". */
    fun seasonName(season: String): String = runCatching {
        val month = YearMonth.parse(season)
        if (seasonMonths(season) == 3L) {
            val last = month.plusMonths(2)
            "${month.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())} ${month.year} – ${last.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())} ${last.year}"
        } else "${month.month.getDisplayName(TextStyle.FULL, Locale.getDefault())} ${month.year}"
    }.getOrDefault(season)

    /** Season numbers for badges: October 2026 is Season 1, the first quarter (November 2026) Season 2, and so on. */
    fun seasonNumber(season: String): Int? = runCatching {
        val months = java.time.temporal.ChronoUnit.MONTHS.between(FIRST_QUARTER, YearMonth.parse(season))
        when { months >= 0 -> 2 + (months / 3).toInt(); months == -1L -> 1; else -> null }
    }.getOrNull()

    /**
     * Placement matches open every season (Caleb, 2026-11-01). A win climbs two divisions and a loss or draw changes nothing,
     * so five wins reach Gold II. Making Mythic starts you two divisions higher, so five wins reach Platinum IV. Opponents
     * follow your climb. Server: mm_ranked_apply.
     */
    const val PLACEMENT_MATCHES = 5
    const val PLACEMENT_WIN_PIPS = 2 * RankPosition.PIPS_PER_DIVISION
    val PLACEMENT_TIER = RankTier.GOLD

    /** A new season: last season goes into history and you start your placements. */
    fun rollover(state: RankState, season: String): RankState {
        if (state.season == season) return state
        val played = state.wins + state.losses + state.draws > 0
        val history = (if (played) listOf(SeasonRecord(state.season, state.position, state.peak, state.wins, state.losses)) else emptyList()) + state.history
        val position = if (state.peak.tier == RankTier.MYTHIC) RankPosition.ofPoints(PLACEMENT_WIN_PIPS) else RankPosition.START
        return RankState(season, position, position, history = history.take(24), placementGames = PLACEMENT_MATCHES)
    }

    fun apply(outcome: RankOutcome, state: RankState, deckBracket: Int): Pair<RankState, RankChange> {
        if (state.isPlacing) {
            val left = state.placementLeft - 1
            val position = RankPosition.ofPoints(state.position.points + if (outcome == RankOutcome.WIN) PLACEMENT_WIN_PIPS else 0)
            val next = state.copy(position = position, peak = maxOf(state.peak, position), placementGames = left,
                wins = state.wins + if (outcome == RankOutcome.WIN) 1 else 0,
                losses = state.losses + if (outcome == RankOutcome.LOSS) 1 else 0,
                draws = state.draws + if (outcome == RankOutcome.DRAW) 1 else 0,
                winStreak = if (outcome == RankOutcome.WIN) state.winStreak + 1 else 0)
            return next to RankChange(outcome, state.position, position, emptyList(), placementLeft = left)
        }
        val bonuses = mutableListOf<RankBonus>()
        var delta = 0
        var wins = state.wins; var losses = state.losses; var draws = state.draws; var streak = state.winStreak
        when (outcome) {
            RankOutcome.WIN -> {
                wins++; streak++; delta = state.position.tier.winPips
                if (deckBracket < state.position.tier.opponentBrackets.first) { delta++; bonuses += RankBonus.UNDERDOG }
            }
            RankOutcome.LOSS -> { losses++; streak = 0; delta = -state.position.tier.lossPips }
            RankOutcome.DRAW -> { draws++; streak = 0 }
        }
        // A loss never takes you out of your tier (Mythic can fall back to Diamond, never below Diamond IV).
        val floor = minOf(state.position.tier, RankTier.DIAMOND).ordinal * RankPosition.DIVISIONS * RankPosition.PIPS_PER_DIVISION
        val position = RankPosition.ofPoints(maxOf(state.position.points + delta, floor))
        val next = state.copy(position = position, peak = maxOf(state.peak, position), wins = wins, losses = losses, draws = draws, winStreak = streak)
        return next to RankChange(outcome, state.position, position, bonuses)
    }
}

/**
 * A season's badge (Caleb, 2026-10-26): the tier the player peaked at that season. Season 1 (October 2026, the first)
 * carries a founder ribbon. The season in play shows too, still being earned. RankLadder.swift.
 */
data class SeasonBadge(val season: String, val peak: RankPosition, val inProgress: Boolean = false) {
    val tier: RankTier get() = peak.tier
    val founder: Boolean get() = season == FOUNDING_SEASON
    val number: Int? get() = RankLadder.seasonNumber(season)

    companion object {
        const val FOUNDING_SEASON = "2026-10"

        /** Newest first: the season in play when ranked games were played in it, then each finished season at its peak. */
        fun earned(rank: RankState): List<SeasonBadge> {
            val current = if (rank.wins + rank.losses + rank.draws > 0) listOf(SeasonBadge(rank.season, rank.peak, inProgress = true)) else emptyList()
            return current + rank.history.map { SeasonBadge(it.season, it.peak) }
        }

        /** The best finished badge: the highest peak, the newest of equals. */
        fun best(badges: List<SeasonBadge>): SeasonBadge? =
            badges.filter { !it.inProgress }.maxWithOrNull(compareBy<SeasonBadge>({ it.peak.points }, { it.season }))
    }
}

// MARK: - AI decks (AIDeckPool.swift)

data class AIDeck(val id: String, val name: String, val subtitle: String, val colors: String, val commander: String,
                  val bracket: CommanderBracket, val deck: Deck,
                  /** Hidden deck Power, 1-10 (ai-decks.json `power`, scripts/ranked/deck_power.py); null when unrated. */
                  val power: Double? = null) {
    /** The setup screen's deck ID when a player picks one of these decks for themselves. */
    val playerDeckID: String get() = "included:$id"
    /** An official precon; ai-decks.json IDs all start with "ai-". */
    val isPrecon: Boolean get() = !id.startsWith("ai-")
}

/** A Quick Match level: the AI deck's target Power and the AI's skill. */
data class QuickLevel(val power: Double, val skill: Int)

/** ai-decks.json's `power` block (DeckPowerData in AIDeckPool.swift): each deck's Power, Ranked's bands, Quick Match's levels. */
data class DeckPowerData(val closest: Int, val rankedTiers: List<Pair<Double, Double>>, val quickMatch: Map<String, QuickLevel>,
                         val decks: Map<String, Double>,
                         /** How many decks each tier picks among, Bronze to Mythic; [closest] for a tier it leaves out. */
                         val rankedClosest: List<Int>? = null,
                         /** Which decks answer which style; null in files from before 2027. */
                         val counter: DeckCounterData? = null,
                         /** Which edition of the deck file this is. */
                         val revision: Int? = null) {
    /** How many of the nearest decks a tier picks among. */
    fun closest(tier: Int): Int = rankedClosest?.getOrNull(tier) ?: closest
}

/**
 * ai-decks.json's `power.counter` (scripts/ranked/matchups.py --write; DeckPowerData.Counter on iOS): how the AI's decks do
 * against each style of player deck. [most]: a deck further from the average than this many spreads counts as this far.
 */
data class DeckCounterData(val most: Double, val styles: Map<String, Style>,
                           /** Each AI deck's removal, wipes, counterspells and speed, in spreads from the average. */
                           val decks: Map<String, List<Double>>) {
    /** [against]: Power points a spread by a spread, one per answer; positive is harder for the player. */
    data class Style(val mean: Double, val spread: Double, val against: List<Double>)

    /** How much stronger, in Power points, an AI deck plays against a deck of this style. */
    fun harder(deck: String, style: DeckStyle): Double {
        val answers = decks[deck] ?: return 0.0
        var total = 0.0
        for ((name, count) in style.counts) {
            val norm = styles[name]?.takeIf { it.spread > 0 } ?: continue
            val lean = ((count - norm.mean) / norm.spread).coerceIn(-most, most)
            norm.against.zip(answers).forEach { (weight, has) -> total += lean * weight * has }
        }
        return total
    }
}

/**
 * What the player's deck leans on, for a ranked ticket that asks for a deck that answers it. Plain word searches, the same on
 * iOS (AIDeckPool.swift), web (aiDeckPool.ts) and in scripts/ranked/matchups.py; parity/counter-cases.json checks all four.
 */
@Serializable
data class DeckStyle(val creatures: Int = 0, val tokens: Int = 0, val gear: Int = 0, val cheap: Int = 0, val counterspells: Int = 0) {
    /** Always in this order, so every platform adds up the same numbers. */
    val counts: List<Pair<String, Int>> get() =
        listOf("creatures" to creatures, "tokens" to tokens, "gear" to gear, "cheap" to cheap, "counterspells" to counterspells)

    fun adding(quantity: Int, typeLine: String?, rules: String?, manaValue: Double?): DeckStyle {
        val type = typeLine.orEmpty()
        val text = rules.orEmpty().lowercase()
        if ("Land" in type) return this
        fun n(yes: Boolean) = if (yes) quantity else 0
        return DeckStyle(creatures + n("Creature" in type), tokens + n("creature token" in text), gear + n("Equipment" in type || "Aura" in type),
            cheap + n(manaValue != null && manaValue <= 2), counterspells + n("counter target" in text && "spell" in text))
    }

    companion object {
        /** The deck as played: the commander and the main deck. A card the catalogue doesn't know counts as nothing. */
        fun of(deck: Deck, find: (String) -> io.magicmobile.android.core.CardInfo?): DeckStyle =
            deck.entries.filter { it.section in setOf("deck", "main", "commander", "commanders") }.fold(DeckStyle()) { style, entry ->
                find(entry.name)?.let { style.adding(entry.quantity, it.type, it.rules, it.manaValue) } ?: style
            }
    }
}

object AIDeckPool {
    /** A countered pick is one of this many decks, so it isn't the same one every time. */
    const val COUNTER_CHOICES = 3

    /** The `power` block of ai-decks.json, or null when the file has none. */
    fun parsePower(text: String): DeckPowerData? {
        val root = Json.parseToJsonElement(text).jsonObject
        val block = root["power"]?.jsonObject ?: return null
        return DeckPowerData(block["closest"]!!.jsonPrimitive.int,
            block["rankedTiers"]!!.jsonArray.map { val band = it.jsonArray; band[0].jsonPrimitive.double to band[1].jsonPrimitive.double },
            block["quickMatch"]!!.jsonObject.mapValues { (_, v) -> QuickLevel(v.jsonObject["power"]!!.jsonPrimitive.double, v.jsonObject["skill"]!!.jsonPrimitive.int) },
            block["decks"]!!.jsonObject.mapValues { (_, v) -> v.jsonPrimitive.double },
            block["rankedClosest"]?.jsonArray?.map { it.jsonPrimitive.int },
            block["counter"]?.jsonObject?.let(::parseCounter), root["revision"]?.jsonPrimitive?.int)
    }

    fun parseCounter(block: JsonObject): DeckCounterData = DeckCounterData(block["most"]!!.jsonPrimitive.double,
        block["styles"]!!.jsonObject.mapValues { (_, v) ->
            val style = v.jsonObject
            DeckCounterData.Style(style["mean"]!!.jsonPrimitive.double, style["spread"]!!.jsonPrimitive.double, style["against"]!!.jsonArray.map { it.jsonPrimitive.double })
        },
        block["decks"]!!.jsonObject.mapValues { (_, v) -> v.jsonArray.map { it.jsonPrimitive.double } })

    /**
     * Ranked's target Power (docs/DECK_POWER.md): the tier's band split in four divisions, IV low to I high; Mythic
     * (division 0) aims at the middle of its band.
     */
    fun rankedTarget(tier: Int, division: Int, tiers: List<Pair<Double, Double>>): Double {
        val (low, high) = tiers[tier.coerceIn(0, tiers.size - 1)]
        if (division <= 0) return (low + high) / 2
        return low + (high - low) * (4 - minOf(4, division) + 0.5) / 4
    }

    /**
     * An AI deck by Power (pickByPower in AIDeckPool.swift): decks with a Power and a bracket at most `maxBracket` (null:
     * any), never your commander and not a recent deck while others remain, then the `closest` nearest the target (ties
     * by id), `roll` picking among them. With the player's `style` and the file's `counter` numbers, a deck that answers that
     * style counts as nearer by as much Power as its answers are worth, and one of the best three is taken. Null when no
     * deck qualifies. Checked against parity/power-cases.json and counter-cases.json.
     */
    fun pickByPower(target: Double, maxBracket: Int?, avoidingCommander: String?, recent: List<String>, decks: List<AIDeck>,
                    closest: Int = 3, style: DeckStyle? = null, counter: DeckCounterData? = null,
                    roll: (Int) -> Int = { (0 until it).random() }): AIDeck? {
        var candidates = decks.filter { it.power != null && (maxBracket == null || it.bracket.level <= maxBracket) }
        if (avoidingCommander != null && candidates.any { it.commander != avoidingCommander }) candidates = candidates.filter { it.commander != avoidingCommander }
        val fresh = candidates.filter { it.id !in recent }
        if (fresh.isNotEmpty()) candidates = fresh
        val answering = style != null && counter != null
        fun distance(deck: AIDeck) = kotlin.math.abs(deck.power!! - target) - (if (style != null && counter != null) counter.harder(deck.id, style) else 0.0)
        val near = candidates.sortedWith(compareBy<AIDeck>({ distance(it) }, { it.id })).take(if (answering) minOf(closest, COUNTER_CHOICES) else closest)
        if (near.isEmpty()) return null
        return near[roll(near.size).coerceIn(0, near.size - 1)]
    }

    /** ai-decks.json (scripts/ranked/build_ai_decks.py), each deck with its Power from the file's `power` block. */
    fun parse(text: String): List<AIDeck> {
        val power = parsePower(text)?.decks ?: emptyMap()
        return parseDecks(text).map { it.copy(power = power[it.id]) }
    }

    /**
     * official-precons.json (scripts/decks/build_official_precons.py): Wizards' precons XMage can play, newest first, for
     * players only (the AI keeps its own decks). Web: aiDeckPool.ts `officialPrecons`; iOS: OfficialPrecons.swift.
     */
    fun parseOfficial(text: String): List<AIDeck> = runCatching { parseDecks(text) }.getOrDefault(emptyList())
    fun officialDeckID(deck: AIDeck) = "official:${deck.id}"
    /** The years the official precons came out, newest first (each subtitle ends with its year). */
    fun officialYears(decks: List<AIDeck>) = decks.map { it.subtitle.takeLast(4) }.distinct()

    private fun parseDecks(text: String): List<AIDeck> = Json.parseToJsonElement(text).jsonObject["decks"]!!.jsonArray.map { item ->
        val row = item.jsonObject
        fun s(key: String) = row[key]!!.jsonPrimitive.content
        AIDeck(s("id"), s("name"), s("subtitle"), s("colors"), s("commander"), CommanderBracket.clamping(row["bracket"]!!.jsonPrimitive.int),
            Deck(s("name"), row["entries"]!!.jsonArray.map {
                val e = it.jsonObject
                CardEntry(e["name"]!!.jsonPrimitive.content, e["quantity"]!!.jsonPrimitive.int,
                    if (e["section"]!!.jsonPrimitive.content.startsWith("commander")) "commanders" else "deck")
            }))
    }

    /** The pool for a bracket. An empty bracket borrows its nearest neighbour. */
    fun pool(bracket: Int, decks: List<AIDeck>): List<AIDeck> {
        val wanted = bracket.coerceIn(1, 5)
        for (distance in 0..4) for (candidate in listOf(wanted - distance, wanted + distance)) {
            if (candidate !in 1..5) continue
            val found = decks.filter { it.bracket.level == candidate }
            if (found.isNotEmpty()) return found
        }
        return decks
    }

    /**
     * The softest precons in the AI's hands, for Bronze ranked (AIDeckPool.gentlestPrecons in AIDeckPool.swift): an
     * equal-skill round-robin (C3, 2026-10-15, 200 games) put Chaos Incarnate 36%, Grave Danger 45%, Token Triumph 50%,
     * First Flight 56% and Draconic Destruction 62%.
     */
    val gentlestPrecons: Set<String> = setOf("chaos-incarnate", "grave-danger", "token-triumph")

    /** `preconsOnly` keeps to the official precons; `onlyPrecons` narrows them further when any of those are present. */
    fun pick(bracket: Int, avoidingCommander: String?, recent: List<String>, decks: List<AIDeck>, preconsOnly: Boolean = false,
             onlyPrecons: Set<String>? = null, roll: (Int) -> Int = { (0 until it).random() }): AIDeck? {
        val allPrecons = decks.filter { it.isPrecon }
        val precons = if (onlyPrecons != null && allPrecons.any { it.id in onlyPrecons }) allPrecons.filter { it.id in onlyPrecons } else allPrecons
        var candidates = pool(bracket, if (preconsOnly && precons.isNotEmpty()) precons else decks)
        if (avoidingCommander != null && candidates.any { it.commander != avoidingCommander }) candidates = candidates.filter { it.commander != avoidingCommander }
        val fresh = candidates.filter { it.id !in recent }
        if (fresh.isNotEmpty()) candidates = fresh
        if (candidates.isEmpty()) return null
        return candidates[roll(candidates.size).coerceIn(0, candidates.size - 1)]
    }
}

/**
 * A newer ai-decks.json than the app's own, so AI decks and their Power change without a build (AIDeckUpdates in
 * AIDeckPool.swift; docs/SERVER_CONTROLS.md). The server names a file for this card catalogue; the phone checks it, keeps
 * it, and plays with it from the next launch. A missing or bad file leaves the app's own, and the server naming none goes
 * back to it.
 */
object AIDeckUpdates {
    const val MAX_BYTES = 5_000_000

    sealed interface Step {
        data object Keep : Step
        data object Remove : Step
        data class Download(val file: AppConfig.DeckFile) : Step
    }

    private fun header(file: String) = Json.parseToJsonElement(file).jsonObject

    fun catalogue(file: String): String = header(file)["catalogueHash"]!!.jsonPrimitive.content
    fun revision(file: String): Int = header(file)["revision"]?.jsonPrimitive?.int ?: 0

    /**
     * Saved games and deck choices name decks by ID, so a newer file keeps every deck of the app's own (to retire one, drop
     * its Power). The publish script checks the card names against the catalogue.
     */
    fun isUsable(file: String, bundled: String): Boolean = runCatching {
        val power = AIDeckPool.parsePower(file) ?: return false
        val decks = AIDeckPool.parse(file)
        val ids = decks.map { it.id }
        header(file)["schemaVersion"] == header(bundled)["schemaVersion"] && catalogue(file) == catalogue(bundled) &&
            revision(file) > revision(bundled) && power.closest > 0 && power.rankedTiers.size == 6 && power.quickMatch.size == 3 &&
            ids.size == ids.toSet().size && ids.containsAll(AIDeckPool.parse(bundled).map { it.id }) &&
            decks.all { deck ->
                deck.id.startsWith("ai-") && deck.deck.entries.count { it.section == "commanders" } == 1 && deck.deck.entries.sumOf { it.quantity } == 100
            }
    }.getOrDefault(false)

    fun step(offered: AppConfig.DeckFile?, installedRevision: Int?, bundledRevision: Int): Step {
        if (offered == null || offered.revision <= bundledRevision) return if (installedRevision == null) Step.Keep else Step.Remove
        return if (offered.revision == installedRevision) Step.Keep else Step.Download(offered)
    }
}

// MARK: - Profile (PlayerRecord.swift)

enum class PlayMode(val raw: String) {
    QUICK("quick"), RANKED("ranked"), CASUAL("casual");

    /** Who goes first in this mode: Ranked always rolls, since picking yourself would be an edge on the ladder.
     *  The other modes use the player's own "Who goes first?" choice ("choose" or "roll"). */
    fun startingPlayerMode(preference: String): String = if (this == RANKED) "roll" else preference
}

@Serializable
data class MatchOpponent(val name: String, val commander: String? = null, val isAI: Boolean)

@Serializable
data class MatchRecord(
    val id: String = UUID.randomUUID().toString(), val date: Long, val mode: PlayMode, val opponents: List<MatchOpponent>,
    val opponentBracket: Int? = null, val aiSkill: Int? = null, val deckID: String, val deckName: String, val commander: String? = null,
    val colors: List<String> = emptyList(), val deckBracket: Int, val outcome: RankOutcome, val turns: Int,
    val rankChange: RankChange? = null, val season: String? = null,
    /** The engine's id for the game: finds its detailed record (Deck Studio's saved game history). Earlier games have none. */
    val engineMatchID: String? = null,
    /** A ranked AI game's server ticket, so the server's answer finds this game. */
    val rankedTicket: String? = null,
    /** How the server counted it (counted, too_soon, capped, unverified) and, for an unverified win, why. */
    val settlement: String? = null,
    val settlementCheck: String? = null,
    /** How long the game ran, in seconds; null for games from before 2026-10-26. */
    val durationSeconds: Int? = null,
    /** What the game says about how it plays (GameFacts); null while the server doesn't collect them. */
    val facts: GameFacts? = null,
) {
    val vsHuman: Boolean get() = opponents.any { !it.isAI }
    /** Why a ranked win left the ladder alone, as the player reads it; null when it counted. */
    val rankNote: String? get() = RankSettlement.note(settlement, settlementCheck, deckBracket)
}

/** The server's word on a ranked AI result (mm_ranked_ai_settle; RankSettlement in RankLadder.swift). */
object RankSettlement {
    /** A win the server held back from the ladder. */
    fun held(settlement: String?): Boolean = settlement in setOf("too_soon", "capped", "unverified")

    fun note(settlement: String?, check: String?, deckBracket: Int): String? = when (settlement) {
        "too_soon" -> "Not ranked: the game ended too quickly"
        "capped" -> "Not ranked: 12 ranked wins a day"
        "unverified" -> when (check) {
            "too_short" -> "Not ranked: wins before turn ${if (deckBracket >= 5) 3 else 5} don't count"
            "too_fast" -> "Not ranked: the game ended too quickly"
            else -> "Not ranked: this win couldn't be checked"
        }
        else -> null
    }

    /** "Gold II: 3 → 5 pips" within a division, "Gold II → Gold I" across one (ProfileGame.rankLine on iOS). */
    fun line(change: RankChange): String = change.placementTitle ?:
        if (change.before.title == change.after.title && change.after.tier != RankTier.MYTHIC)
            "${change.after.title}: ${change.before.pips} → ${change.after.pips} pips"
        else "${change.before.title} → ${change.after.title}"
}

data class StatsLine(val id: String, val label: String, val detail: String?, val games: Int, val wins: Int) {
    val winRate: Double get() = if (games == 0) 0.0 else wins.toDouble() / games
}

class PlayerStats(matches: List<MatchRecord>) {
    var games = 0; private set
    var wins = 0; private set
    var losses = 0; private set
    var draws = 0; private set
    var averageTurns: Double? = null; private set
    var currentStreak = 0; private set
    var bestStreak = 0; private set
    val decks: List<StatsLine>
    val commanders: List<StatsLine>
    val colors: List<StatsLine>
    val winRate: Double get() = if (games == 0) 0.0 else wins.toDouble() / games

    init {
        data class Tally(val label: String, val detail: String?, var games: Int = 0, var wins: Int = 0)
        val deckTally = LinkedHashMap<String, Tally>(); val commanderTally = LinkedHashMap<String, Tally>(); val colorTally = LinkedHashMap<String, Tally>()
        var turnTotal = 0; var turnGames = 0; var streak = 0
        // The record keeps the newest game first; streaks read oldest first.
        for (match in matches.asReversed()) {
            games++
            val won = match.outcome == RankOutcome.WIN
            when (match.outcome) {
                RankOutcome.WIN -> { wins++; streak++; bestStreak = maxOf(bestStreak, streak) }
                RankOutcome.LOSS -> { losses++; streak = 0 }
                RankOutcome.DRAW -> { draws++; streak = 0 }
            }
            if (match.turns > 0) { turnTotal += match.turns; turnGames++ }
            deckTally.getOrPut(match.deckID) { Tally(match.deckName, match.commander) }.also { it.games++; if (won) it.wins++ }
            match.commander?.let { c -> commanderTally.getOrPut(c) { Tally(c, null) }.also { it.games++; if (won) it.wins++ } }
            match.colors.forEach { c -> colorTally.getOrPut(c) { Tally(colorName(c), null) }.also { it.games++; if (won) it.wins++ } }
        }
        currentStreak = streak
        averageTurns = if (turnGames == 0) null else turnTotal.toDouble() / turnGames
        val order = compareByDescending<StatsLine> { it.games }.thenBy { it.label }
        decks = deckTally.map { (k, t) -> StatsLine(k, t.label, t.detail, t.games, t.wins) }.sortedWith(order)
        commanders = commanderTally.map { (k, t) -> StatsLine(k, t.label, null, t.games, t.wins) }.sortedWith(order)
        colors = listOf("W", "U", "B", "R", "G").mapNotNull { c -> colorTally[c]?.let { StatsLine(c, it.label, null, it.games, it.wins) } }
    }

    companion object {
        fun colorName(symbol: String) = when (symbol) { "W" -> "White"; "U" -> "Blue"; "B" -> "Black"; "R" -> "Red"; "G" -> "Green"; else -> symbol }

        /** A commander's colors from its mana cost ("{2}{R}{R}" -> [R]), hybrid symbols included. */
        fun colors(manaCost: String?): List<String> {
            if (manaCost == null) return emptyList()
            val found = manaCost.uppercase().filter { it in "WUBRG" }.map { it.toString() }.toSet()
            return listOf("W", "U", "B", "R", "G").filter { it in found }
        }
    }
}

enum class Achievement(val title: String, val detail: String) {
    FIRST_WIN("Rising Star", "Win your first game."),
    FIRST_RANKED_WIN("Contender", "Win a ranked match."),
    SILVER("Silver Blade", "Reach Silver."),
    GOLD("Gold Champion", "Reach Gold."),
    PLATINUM("Platinum Warden", "Reach Platinum."),
    DIAMOND("Diamond Duelist", "Reach Diamond."),
    MYTHIC("Mythic Legend", "Reach Mythic."),
    STREAK5("Unstoppable", "Win five games in a row."),
    VETERAN("Tavern Veteran", "Play 50 games."),
    PRISMATIC("Prismatic", "Win with a commander of each color."),
    GIANT_SLAYER("Giant Slayer", "Win a ranked match with a deck below the tier's bracket."),
    QUICK_DRAW("Quick Draw", "Win 10 Quick Matches."),
    HUMAN_WIN("Duelist", "Beat another player online.");

    /** Its painted coin, served like the server trophies' art. The brass coin stands in until it loads. */
    val artUrl: String get() {
        val slug = name.lowercase().split('_').mapIndexed { i, word -> if (i == 0) word else word.replaceFirstChar(Char::uppercase) }.joinToString("")
        return "https://raw.githubusercontent.com/ineedsomesleep5/MagicMobile/main/design/awards/classic-$slug.png"
    }

    companion object {
        fun unlocked(matches: List<MatchRecord>, rank: RankState): Set<Achievement> = buildSet {
            val wins = matches.filter { it.outcome == RankOutcome.WIN }
            if (wins.isNotEmpty()) add(FIRST_WIN)
            if (wins.any { it.mode == PlayMode.RANKED }) add(FIRST_RANKED_WIN)
            if (wins.any { it.mode != PlayMode.QUICK && it.vsHuman }) add(HUMAN_WIN)
            val best = (listOf(rank.peak) + rank.history.map { it.peak }).max()
            listOf(RankTier.SILVER to SILVER, RankTier.GOLD to GOLD, RankTier.PLATINUM to PLATINUM, RankTier.DIAMOND to DIAMOND, RankTier.MYTHIC to MYTHIC)
                .forEach { (tier, a) -> if (best.tier >= tier) add(a) }
            if (PlayerStats(matches).bestStreak >= 5) add(STREAK5)
            if (matches.size >= 50) add(VETERAN)
            if (wins.flatMap { it.colors }.toSet().containsAll(listOf("W", "U", "B", "R", "G"))) add(PRISMATIC)
            if (wins.any { it.rankChange?.bonuses?.contains(RankBonus.UNDERDOG) == true }) add(GIANT_SLAYER)
            if (wins.count { it.mode == PlayMode.QUICK } >= 10) add(QUICK_DRAW)
        }
    }
}

/**
 * The ladder as the server keeps it (mm_ranked_standing, RankedStanding in RankLadder.swift; Caleb 2026-10-14). Once the
 * player has a profile the server decides rank: the phone shows its own result at once, then takes this.
 */
data class RankedStanding(
    /** False only for a new server standing that has never counted a result: the phone may seed it once. */
    val seeded: Boolean,
    /** Matches this player reported that the other side hasn't yet. */
    val unsettled: Int,
    val season: String, val points: Int, val peakPoints: Int, val wins: Int, val losses: Int, val draws: Int, val winStreak: Int,
    val history: List<Season> = emptyList(),
    /** How the result just sent counted (mm_ranked_ai_result): counted, too_soon, capped, unverified or abandoned. */
    val settlement: String? = null,
    /** The server's move on the ladder for that result (null when it didn't count, or was already settled). */
    val change: Change? = null,
    /** Why a win settled unverified: too_short, too_fast, no_record, … */
    val check: String? = null,
    /** Placement matches still to play; null from a server before placements. */
    val placementLeft: Int? = null,
) {
    data class Season(val season: String, val finalPoints: Int, val peakPoints: Int, val wins: Int, val losses: Int)
    data class Change(val pointsBefore: Int, val pointsAfter: Int, val bonuses: List<String>, val placementLeft: Int? = null)

    companion object {
        fun parse(value: JsonObject): RankedStanding {
            fun i(o: JsonObject, key: String) = o[key]?.jsonPrimitive?.int ?: 0
            return RankedStanding(value["seeded"]?.jsonPrimitive?.boolean ?: true, i(value, "unsettled"),
                value["season"]?.jsonPrimitive?.content ?: "", i(value, "points"), i(value, "peakPoints"), i(value, "wins"),
                i(value, "losses"), i(value, "draws"), i(value, "winStreak"),
                (value["history"] as? JsonArray).orEmpty().mapNotNull { row ->
                    (row as? JsonObject)?.let { Season(it["season"]?.jsonPrimitive?.content ?: return@let null, i(it, "finalPoints"),
                        i(it, "peakPoints"), i(it, "wins"), i(it, "losses")) }
                },
                value["settlement"]?.jsonPrimitive?.takeIf { it.isString }?.content,
                (value["change"] as? JsonObject)?.takeIf { it["pointsBefore"] != null && it["pointsAfter"] != null }?.let { c ->
                    Change(i(c, "pointsBefore"), i(c, "pointsAfter"),
                        (c["bonuses"] as? JsonArray).orEmpty().mapNotNull { b -> b.jsonPrimitive.takeIf { it.isString }?.content },
                        c["placementLeft"]?.jsonPrimitive?.content?.toIntOrNull())
                },
                value["check"]?.jsonPrimitive?.takeIf { it.isString }?.content,
                value["placementLeft"]?.jsonPrimitive?.content?.toIntOrNull())
        }
    }
}

/**
 * The season leaderboard from the server's standings (mm_ranked_leaderboard; RankedLeaderboard in RankLadder.swift): everyone
 * or friends, private profiles and blocked players already left out by the server, plus the caller's own row.
 */
data class RankedLeaderboard(val season: String, val scope: String, val total: Int, val online: Int, val entries: List<Entry>, val me: Entry?,
                             /** Last season's top three; null from a server before 2026-10-27. */
                             val champions: Champions? = null) {
    enum class Scope(val raw: String) { EVERYONE("everyone"), FRIENDS("friends") }

    data class Entry(val position: Int, val username: String, val title: String?, val commander: String?, val points: Int,
                     val wins: Int, val losses: Int, val online: Boolean, val you: Boolean,
                     /** Straight wins right now; null from a server before 2026-10-27. */
                     val streak: Int? = null) {
        val rank: RankPosition get() = RankPosition.ofPoints(points)
        val winRate: Int? get() = if (wins + losses == 0) null else Math.round(wins * 100.0 / (wins + losses)).toInt()
    }

    /** Last season's top three (the champions), by where they finished. */
    data class Champions(val season: String, val entries: List<Entry>)

    /** The caller's row is pinned at the foot when it isn't among the shown entries. */
    val pinnedMe: Entry? get() = me?.takeIf { mine -> entries.none { it.username == mine.username } }

    companion object {
        fun parse(value: JsonObject): RankedLeaderboard {
            fun entry(o: JsonObject?): Entry? {
                o ?: return null
                fun s(key: String) = o[key]?.jsonPrimitive?.takeIf { it.isString }?.content
                fun i(key: String) = o[key]?.jsonPrimitive?.content?.toIntOrNull() ?: 0
                // A champion's row has its step and pips instead of points.
                val points = o["points"]?.jsonPrimitive?.content?.toIntOrNull()
                    ?: o["step"]?.jsonPrimitive?.content?.toIntOrNull()?.let { RankPosition.published(it, i("pips")).points } ?: 0
                return Entry(i("position"), s("username") ?: return null, s("title"), s("commander"), points, i("wins"), i("losses"),
                    o["online"]?.jsonPrimitive?.content == "true", o["you"]?.jsonPrimitive?.content == "true",
                    o["streak"]?.jsonPrimitive?.content?.toIntOrNull())
            }
            val champions = (value["champions"] as? JsonObject)?.let { c ->
                Champions(c["season"]?.jsonPrimitive?.content ?: "", (c["entries"] as? JsonArray).orEmpty().mapNotNull { entry(it as? JsonObject) })
            }
            return RankedLeaderboard(value["season"]?.jsonPrimitive?.content ?: "", value["scope"]?.jsonPrimitive?.content ?: "everyone",
                value["total"]?.jsonPrimitive?.content?.toIntOrNull() ?: 0, value["online"]?.jsonPrimitive?.content?.toIntOrNull() ?: 0,
                (value["entries"] as? JsonArray).orEmpty().mapNotNull { entry(it as? JsonObject) }, entry(value["me"] as? JsonObject), champions)
        }
    }
}

/** A ranked game against the AI whose result the server hasn't confirmed yet (mm_ranked_ai_result). */
@Serializable
data class PendingRankedResult(val ticket: String, val outcome: RankOutcome, val date: Long,
                               /** The ticket carried a server seed (mm_ranked_ai_start2): the result goes with the game record. */
                               val seeded: Boolean = false,
                               /** The game record's file in GameRecords, when the engine kept one. */
                               val recordFile: String? = null)

/** The server's ticket for a ranked AI game and the seed the engine plays it with (mm_ranked_ai_start2). */
data class RankedAITicket(val id: String, val seed: Long, val ai: RankedAITuning? = null) {
    companion object {
        /**
         * `{"id": uuid, "seed": "<64-bit decimal>", "aiSkill": 3, "aiMistakePercent": 8, "aiPower": 5.63}` (the seed is
         * text: JSON numbers lose precision past 2^53). The AI fields count only together and in the engine's ranges.
         */
        fun parse(text: String): RankedAITicket? = runCatching {
            val value = kotlinx.serialization.json.Json.parseToJsonElement(text) as JsonObject
            val id = value["id"]!!.jsonPrimitive.also { require(it.isString) }.content
            val seed = value["seed"]!!.jsonPrimitive.also { require(it.isString) }.content.toLong()
            RankedAITicket(java.util.UUID.fromString(id).toString(), seed, RankedAITuning.parse(value))
        }.getOrNull()
    }
}

/**
 * The AI the server tuned for one ranked game (ranked_ai_tuning, mm_ranked_ai_start2): its skill, deliberate-mistake chance
 * and the AI deck's Power target. Absent from servers before that tuning, when the tier's bundled values apply.
 */
data class RankedAITuning(val skill: Int, val mistakePercent: Int, val power: Double,
                          /** The player has been winning very fast: bring a deck that answers theirs (docs/RANKED_MODEL.md, "Fast decks"). */
                          val counter: Boolean = false) {
    companion object {
        fun parse(value: JsonObject): RankedAITuning? = runCatching {
            val skill = value["aiSkill"]!!.jsonPrimitive.content.toInt()
            val mistakes = value["aiMistakePercent"]!!.jsonPrimitive.content.toInt()
            val power = value["aiPower"]!!.jsonPrimitive.also { require(!it.isString) }.content.toDouble()
            require(skill in 1..10 && mistakes in 0..100 && power.isFinite())
            RankedAITuning(skill, mistakes, power, counter = (value["counter"] as? JsonPrimitive)?.let { !it.isString && it.content == "true" } == true)
        }.getOrNull()
    }
}

/** The profile file: ranked standing, match history, title and favorite commander (PlayerRecordStore). */
@Serializable
data class PlayerRecordFile(
    val rank: RankState, val matches: List<MatchRecord> = emptyList(), val title: Achievement? = null,
    val favoriteCommander: String? = null, val recentAIDecks: List<String> = emptyList(),
    /** The server's ticket for the ranked AI game being played (mm_ranked_ai_start); kept across a resume. */
    val rankedTicket: String? = null,
    /** That ticket carried a server seed. */
    val rankedTicketSeeded: Boolean = false,
    /** Finished ranked AI games still to send, oldest first. */
    val pendingRankedResults: List<PendingRankedResult> = emptyList(),
) {
    /** Records one finished game; a ranked game moves the ladder. */
    fun recording(now: Long, mode: PlayMode, outcome: RankOutcome, opponents: List<MatchOpponent>, opponentBracket: Int?, aiSkill: Int?,
                  deckID: String, deckName: String, commander: String?, colors: List<String>, deckBracket: Int, turns: Int,
                  aiDeckID: String? = null, engineMatchID: String? = null, gameRecordFile: String? = null,
                  durationSeconds: Int? = null, facts: GameFacts? = null): Pair<PlayerRecordFile, RankChange?> {
        var rank = RankLadder.rollover(rank, RankLadder.season(now))
        var change: RankChange? = null
        if (mode == PlayMode.RANKED) { val (next, c) = RankLadder.apply(outcome, rank, deckBracket); rank = next; change = c }
        val match = MatchRecord(date = now, mode = mode, opponents = opponents, opponentBracket = opponentBracket, aiSkill = aiSkill,
            deckID = deckID, deckName = deckName, commander = commander, colors = colors, deckBracket = deckBracket, outcome = outcome,
            turns = turns, rankChange = change, season = if (mode == PlayMode.RANKED) rank.season else null, engineMatchID = engineMatchID,
            rankedTicket = rankedTicket.takeIf { mode == PlayMode.RANKED && opponents.all { it.isAI } },
            durationSeconds = durationSeconds?.coerceIn(0, 86_400), facts = facts)
        val recent = if (aiDeckID == null) recentAIDecks else (listOf(aiDeckID) + recentAIDecks.filter { it != aiDeckID }).take(4)
        val ticket = rankedTicket.takeIf { mode == PlayMode.RANKED && opponents.all { it.isAI } }
        val pending = if (ticket == null) pendingRankedResults
            else (pendingRankedResults + PendingRankedResult(ticket, outcome, now, rankedTicketSeeded, gameRecordFile)).takeLast(20)
        return copy(rank = rank, matches = (listOf(match) + matches).take(MAX_MATCHES), recentAIDecks = recent,
            rankedTicket = if (ticket == null) rankedTicket else null, rankedTicketSeeded = ticket == null && rankedTicketSeeded,
            pendingRankedResults = pending) to change
    }

    /** The server's answer for a ranked AI game: how it counted, and its own move on the ladder in place of the phone's. */
    /** `points`: the server's standing now, so a win it held back shows where the player really stands. */
    fun settlingRanked(ticket: String, settlement: String?, check: String?, change: RankedStanding.Change?, points: Int? = null): PlayerRecordFile {
        val index = matches.indexOfFirst { it.rankedTicket == ticket }
        if (index < 0) return this
        val match = matches[index]
        val local = match.rankChange
        val rankChange = when {
            change != null -> RankChange(match.outcome, RankPosition.ofPoints(change.pointsBefore), RankPosition.ofPoints(change.pointsAfter),
                change.bonuses.mapNotNull { raw -> RankBonus.entries.firstOrNull { it.raw == raw } }, change.placementLeft)
            // A win held back doesn't use a placement, and the rank stays hidden while they last.
            RankSettlement.held(settlement) && local != null -> (points?.let(RankPosition::ofPoints) ?: local.before).let { stands ->
                RankChange(local.outcome, stands, stands, emptyList(), local.placementLeft?.plus(1)) }
            else -> local
        }
        val settled = match.copy(settlement = settlement, settlementCheck = check, rankChange = rankChange)
        return if (settled == match) this else copy(matches = matches.toMutableList().also { it[index] = settled })
    }

    /**
     * Takes the server's standing. Kept back while a result is still on its way (a friend match the other side hasn't
     * reported, or an AI result not sent yet), so a pip just earned never flickers away.
     */
    fun adopting(standing: RankedStanding): PlayerRecordFile {
        if (standing.unsettled != 0 || pendingRankedResults.isNotEmpty() || standing.season < rank.season) return this
        val base = if (standing.season == rank.season) rank else RankLadder.rollover(rank, standing.season)
        val position = RankPosition.ofPoints(standing.points)
        // The server's past seasons replace the phone's for the same month.
        val history = (base.history.filter { local -> standing.history.none { it.season == local.season } } +
            standing.history.map { SeasonRecord(it.season, RankPosition.ofPoints(it.finalPoints), RankPosition.ofPoints(it.peakPoints), it.wins, it.losses) })
            .sortedByDescending { it.season }.take(24)
        return copy(rank = base.copy(position = position, peak = maxOf(RankPosition.ofPoints(standing.peakPoints), position),
            wins = standing.wins, losses = standing.losses, draws = standing.draws, winStreak = standing.winStreak, history = history,
            placementGames = standing.placementLeft ?: base.placementGames))
    }

    companion object {
        const val MAX_MATCHES = 300
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }
}

// MARK: - Ranked queue (RankedQueue.swift)

data class RankedTicket(val ticket: String?, val status: String, val matchId: String?, val role: String?,
                        val tableCode: String?, val opponent: String?, val opponentStep: Int?) {
    val isMatched: Boolean get() = status == "matched" && matchId != null
    val isHost: Boolean get() = role == "host"

    companion object {
        fun parse(value: JsonObject): RankedTicket {
            fun s(key: String) = value[key]?.jsonPrimitive?.takeIf { it.isString }?.content
            return RankedTicket(s("ticket"), s("status") ?: "cancelled", s("matchId"), s("role"), s("tableCode"), s("opponent"),
                value["opponentStep"]?.jsonPrimitive?.content?.toIntOrNull())
        }
    }
}

interface RankedQueueService {
    suspend fun enqueue(protocol: String, rankStep: Int, deckBracket: Int): RankedTicket
    suspend fun poll(ticket: String): RankedTicket
    suspend fun cancel(ticket: String): RankedTicket
    suspend fun setTable(match: String, code: String)
    suspend fun report(match: String, outcome: RankOutcome)
}

sealed interface RankedSearch {
    data class Human(val ticket: RankedTicket) : RankedSearch
    data object AI : RankedSearch
    data object Cancelled : RankedSearch
}

/** Searches for a person for a while; an AI at your tier takes the seat when nobody is searching. */
class RankedMatchmaker(var service: RankedQueueService?, private val sleep: suspend (Long) -> Unit = { delay(it) },
                       private val clock: () -> Long = System::currentTimeMillis) {
    sealed interface Phase {
        data object Idle : Phase
        data class Searching(val since: Long) : Phase
        data class Matched(val ticket: RankedTicket) : Phase
    }

    var phase: Phase = Phase.Idle; private set
    var onPhase: ((Phase) -> Unit)? = null
    @Volatile private var cancelled = false
    @Volatile private var playAINow = false
    private var ticket: String? = null

    val isSearching: Boolean get() = phase != Phase.Idle

    private fun set(next: Phase) { phase = next; onPhase?.invoke(next) }

    suspend fun search(protocol: String, rankStep: Int, deckBracket: Int): RankedSearch {
        val service = service ?: return RankedSearch.AI
        if (phase != Phase.Idle) return RankedSearch.AI
        cancelled = false; playAINow = false
        val started = clock()
        set(Phase.Searching(started))
        try {
            var current = service.enqueue(protocol, rankStep, deckBracket)
            ticket = current.ticket
            while (!current.isMatched) {
                if (cancelled || playAINow || clock() - started >= SEARCH_MILLIS) {
                    val id = ticket ?: return done(if (cancelled) RankedSearch.Cancelled else RankedSearch.AI)
                    val final = service.cancel(id)
                    if (final.isMatched && !cancelled) { current = final; break }
                    if (final.isMatched) final.matchId?.let { runCatching { service.report(it, RankOutcome.LOSS) } }
                    ticket = null
                    return done(if (cancelled) RankedSearch.Cancelled else RankedSearch.AI)
                }
                sleep(2000)
                current = service.poll(ticket ?: return done(RankedSearch.AI))
            }
            set(Phase.Matched(current))
            if (current.isHost) return RankedSearch.Human(current)
            val waitStarted = clock()
            while (current.tableCode == null) {
                if (cancelled) return done(RankedSearch.Cancelled)
                if (clock() - waitStarted >= TABLE_CODE_MILLIS) return done(RankedSearch.AI)
                sleep(1500)
                current = service.poll(ticket ?: return done(RankedSearch.AI))
                set(Phase.Matched(current))
            }
            return RankedSearch.Human(current)
        } catch (e: CancellationException) {
            set(Phase.Idle); throw e
        } catch (e: Exception) {
            return done(if (cancelled) RankedSearch.Cancelled else RankedSearch.AI)
        }
    }

    private fun done(result: RankedSearch): RankedSearch { set(Phase.Idle); return result }

    fun cancel() { cancelled = true }
    fun skipToAI() { playAINow = true }
    fun finish() { set(Phase.Idle); ticket = null }

    suspend fun shareTable(match: String, code: String) { runCatching { service?.setTable(match, code) } }
    suspend fun report(match: String, outcome: RankOutcome) { runCatching { service?.report(match, outcome) } }

    companion object {
        const val SEARCH_MILLIS = 40_000L
        const val TABLE_CODE_MILLIS = 30_000L
    }
}
