#!/usr/bin/env python3
"""The ranked rules as plain functions: today's, and the proposed ones (docs/RANKED_MODEL.md). No files, no randomness of its own.

season_sim.py plays them, test_ranked_model.py checks them, and the migration
supabase/migrations/*_ranked_fair_match.sql is the same arithmetic in SQL: change one, change the other.

Strengths are log-odds: a person of strength 1.0 beats an AI of difficulty 0.0 in 73% of games (sigmoid(1.0)).
"""
from __future__ import annotations
import math
from bisect import bisect_left, bisect_right

TIERS = ('Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond', 'Mythic')
MYTHIC = 80
# mm_ranked_apply, 20261101120000
WIN_PIPS = (2, 2, 2, 1, 1, 1)
LOSS_PIPS = (0, 1, 1, 1, 1, 1)
CRUSH_PIPS = (0, 2, 2, 1, 2, 2)  # mm_ranked_ai_settle: Platinum's crushing loss costs one
MIN_BRACKET = (2, 2, 2, 3, 3, 4)  # mm_rank_min_bracket: a deck below it earns the underdog pip
MAX_BRACKET = (2, 2, 3, 3, 5, 5)  # RankTier.maxDeckBracket
PLACEMENTS, PLACEMENT_WIN = 5, 8
# ranked_ai_tuning as last written down (docs/DECK_POWER.md): Power low, high, mistakes at IV, at I, skill
TODAY = ((3, 4, 15, 15, 1), (4, 5, 15, 15, 2), (6, 7, 5, 2, 3), (6.75, 7.75, 2, 0, 4), (8, 9, 0, 0, 6), (8.75, 9.75, 0, 0, 6))
CLOSEST = (3, 3, 3, 3, 3, 5)
RECENT = 4  # PlayerRecordStore.recentAIDecks

POINT = 0.27  # log-odds of one point of deck Power

# The proposal: today's table with new numbers, a row for placements, and an easier AI after two straight losses.
TARGET = (0.65, 0.65, 0.60, 0.55, 0.55, 0.50)
PLACEMENT_TARGET = 0.60
# It starts from today's numbers, because people's results say nothing better yet; `retune` moves them week by week.
PROPOSED = (*TODAY, (8.0, 8.0, 15, 15, 2))  # the last row is placements
EASE_AFTER, EASE = 2, 1.3  # two straight losses: the next AI brings a deck this much weaker (about 8 points of win chance)
RETUNE_GAMES, RETUNE_MOST = 200, 1.0

# The personal choice, simulated and not proposed: an AI picked for this one player's hidden strength.
LEVELS = ((1, 15), (2, 15), (3, 10), (4, 0), (6, 0))  # AI skill, mistake chance: the steps whose strength is measured
LEVEL_RANGE = ((0, 1), (0, 2), (1, 3), (2, 4), (3, 4), (3, 4))  # which of them a tier may use
WINDOW = 0.10  # opponents this near the wanted difficulty are equal; one is taken at random
CHOICES = 3  # widen the window until this many different decks are in it
START_SPREAD = 0.7  # how far a new player may stand from the average before any game
STEP_FLOOR = 0.10  # a rating never moves by less than this times the surprise, so it follows a player who improves
FAVOURITE = 0.45  # a win expected less often than this pays one pip more


def sigmoid(x: float) -> float:
    return 1 / (1 + math.exp(-x))


def logit(p: float) -> float:
    return math.log(p / (1 - p))


def tier_of(points: int) -> int:
    return min(points // 16, 5)


UNDERDOG_TO = 5, 2  # the highest tier (Mythic, Gold) whose wins can earn the underdog pip: today, proposed


def apply(points: int, placing: int, won: bool, *, bracket: int = 3, crushed: bool = False, bonus: int = 0,
          underdog_to: int = UNDERDOG_TO[0]) -> tuple[int, int]:
    """One counted game: (points, placement games left) after it. mm_ranked_apply without draws. `bonus` is an extra pip some
    simulated rules pay for beating a favourite; it and the underdog pip don't add up."""
    if placing > 0:
        return points + (PLACEMENT_WIN if won else 0), placing - 1
    tier = tier_of(points)
    if won:
        points += WIN_PIPS[tier] + max(1 if bracket < MIN_BRACKET[tier] and tier <= underdog_to else 0, bonus)
    else:
        points -= CRUSH_PIPS[tier] if crushed else LOSS_PIPS[tier]
    return max(points, min(tier, 4) * 16), 0


def ticket(points: int, table=TODAY, *, placing: int = 0, losses: int = 0) -> tuple[float, int, int]:
    """(deck Power aimed at, AI skill, mistake chance) of a ranked ticket: mm_ranked_ai_tuning_for. With the proposal's table,
    placements have their own row and `losses` straight losses make the deck weaker."""
    step = min(points // 4, 20)
    own = placing > 0 and len(table) > 6
    low, high, first, last, skill = table[6 if own else step // 4]
    if own or step >= 20:
        power, mistakes = (low + high) / 2, first
    else:
        power, mistakes = low + (high - low) * (step % 4 + 0.5) / 4, round(first + (last - first) * (step % 4) / 3)
    if len(table) > 6 and losses >= EASE_AFTER:
        power -= EASE
    return max(power, 1.0), skill, mistakes


def nearest(decks, target: float, max_bracket: int, recent, closest: int) -> list:
    """The apps' pick (AIDeckPool.pick): the `closest` decks to a Power, of those a tier allows and not faced lately. `decks`
    is (id, bracket, Power)."""
    allowed = [d for d in decks if d[1] <= max_bracket]
    fresh = [d for d in allowed if d[0] not in recent] or allowed
    return sorted(fresh, key=lambda d: (abs(d[2] - target), d[0]))[:closest]


def win_chance(person: float, deck: float, ai_deck: float, ai_level: float, first: float = 0.0, person_first: bool | None = None) -> float:
    """The one model: player + player's deck against the AI's deck + the AI's level, and who goes first. An opponent is
    chosen before the coin is flipped, so without `person_first` it is the average of both."""
    x = person + deck - ai_deck - ai_level
    if person_first is not None:
        return sigmoid(x + (first if person_first else -first))
    return (sigmoid(x + first) + sigmoid(x - first)) / 2


def rate(strength: float, games: float, chance: float, won: bool) -> tuple[float, float]:
    """A player's hidden strength after a game they were expected to win with `chance`. `games` is how much is known (the
    sum of chance * (1 - chance)); the more, the smaller the step."""
    known = games + chance * (1 - chance)
    step = max(1 / (START_SPREAD ** -2 + known), STEP_FLOOR)
    return strength + step * ((1.0 if won else 0.0) - chance), known


class Opponents:
    """The AI decks a tier may bring at each level, by difficulty. `decks` is (id, bracket, strength); `levels` the strengths
    of LEVELS."""

    def __init__(self, decks, levels):
        self.by_tier = []
        for tier in range(6):
            low, high = LEVEL_RANGE[tier]
            options = sorted((strength + levels[i], deck, i) for deck, bracket, strength in decks if bracket <= MAX_BRACKET[tier]
                             for i in range(low, high + 1))
            self.by_tier.append(([o[0] for o in options], options))

    def choose(self, tier: int, difficulty: float, recent, roll) -> tuple[float, object, int]:
        """(difficulty, deck, level index): one at random of those within WINDOW of the wanted difficulty, never a recent deck,
        widening until CHOICES different decks are in reach. Out of the tier's range it is the nearest end."""
        keys, options = self.by_tier[tier]
        difficulty = min(max(difficulty, keys[0]), keys[-1])
        window = WINDOW
        while True:
            near = [o for o in options[bisect_left(keys, difficulty - window):bisect_right(keys, difficulty + window)] if o[1] not in recent]
            if len({o[1] for o in near}) >= CHOICES or window > 8:
                return near[int(roll() * len(near))]
            window += WINDOW


def retune(table, results) -> tuple:
    """The weekly step. `results` is (people's wins, games against the AI) of the last week for each tier and then for placements.
    A tier's Power band moves half of the way to its target win rate, by RETUNE_MOST at most, and only on RETUNE_GAMES games or
    more. A tier's band never starts below the one under it, and stays within 1 to 10."""
    new = [list(row) for row in table]
    for i, (won, games) in enumerate(results[:len(table)]):
        if games >= RETUNE_GAMES:
            seen = min(max(won / games, 0.05), 0.95)
            off = (logit(seen) - logit(PLACEMENT_TARGET if i == 6 else TARGET[i])) / POINT / 2
            shift = min(max(off, -RETUNE_MOST), RETUNE_MOST)
            new[i][0], new[i][1] = new[i][0] + shift, new[i][1] + shift
        if 0 < i < 6 and new[i][0] < new[i - 1][0]:
            new[i][1] += new[i - 1][0] - new[i][0]
            new[i][0] = new[i - 1][0]
        width = new[i][1] - new[i][0]
        new[i][0] = round(min(max(new[i][0], 1.0), 10 - width), 2)
        new[i][1] = round(new[i][0] + width, 2)
    return tuple(tuple(row) for row in new)


def pair_window(waited: float) -> tuple[int, int]:
    """Person against person: how many ladder steps (4 a tier) and brackets apart two players may be after waiting this
    many seconds (the longer wait of the two counts)."""
    return (2, 1) if waited < 6 else (4, 1) if waited < 12 else (6, 2) if waited < 18 else (8, 5)


def may_pair(step_a: int, step_b: int, bracket_a: int, bracket_b: int, waited: float) -> bool:
    steps, brackets = pair_window(waited)
    return abs(step_a - step_b) <= steps and abs(bracket_a - bracket_b) <= brackets
