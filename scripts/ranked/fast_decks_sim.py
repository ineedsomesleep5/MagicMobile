#!/usr/bin/env python3
"""What should happen to decks that win on turn 4 or 5 every time? (docs/RANKED_MODEL.md, "Fast decks"; about a minute)

    python3 scripts/ranked/fast_decks_sim.py

One regular player in ten brings a deck as good as six Power points: one of them, or three to rotate. The rest are honest regulars with one commander or
two. Every rule plays the same three crowds of 3,000 on the live rules. How much an answering deck is worth comes from matchups.py."""
from __future__ import annotations
import collections, random, statistics, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ranked_model as rm  # noqa: E402
import season_sim as ss  # noqa: E402

TUNED = 1.6  # log-odds: six Power points
# Real ranked wins to 2026-12-31: one tuned deck won by its player's turn 5 in 16 of 26 wins, all other decks in 9 of 303.
FAST_WINS, OTHER_WINS = 0.6, 0.03
KINDS = ('one fast deck', 'three fast decks', 'honest, one commander', 'honest, two decks')
# name: (kind of rule, how much the answering deck is worth in log-odds, Power added)
RULES = {
    'nothing': ('none', 0, 0),
    'change commander after 3 wins in a row': ('swap', 0, 0),
    'the 4th fast win in 10 pays nothing (rejected)': ('unpaid', 0, 0),
    'a harder AI: 1 Power': ('counter', 0, 1),
    '1 Power, and an answer worth what most decks feel (0.03)': ('counter', 0.03, 1),
    '1 Power, and an answer worth what gear decks feel (0.3)': ('counter', 0.3, 1),
    '2 Power, and an answer worth 0.03': ('counter', 0.03, 2),
    '1 Power, and an answer worth 0.5 (first guess)': ('counter', 0.5, 1),
}


class Ladder(ss.Ladder):
    """The live rules; `extra` Power for the next ticket."""
    extra = 0

    def opponent(self, p, roll):
        kept = self.table
        if self.extra:
            self.table = tuple((min(low + self.extra, 10), min(high + self.extra, 10), *rest) for low, high, *rest in kept)
        try:
            return super().opponent(p, roll)
        finally:
            self.table = kept


class Season(ss.Season):
    def __init__(self, *args, rule, kinds):
        super().__init__(*args)
        self.rule, self.answer, self.power = RULES[rule]
        self.kinds, self.playing, self.fast = kinds, {}, collections.defaultdict(lambda: collections.deque(maxlen=10))
        self.countered = collections.Counter()

    def pick_deck(self, p):
        """People stay with a deck; a tuned one is always preferred."""
        cap = rm.MAX_BRACKET[2 if p.placing else rm.tier_of(p.points)]
        allowed = [i for i, d in enumerate(p.decks) if d[1] <= cap]
        now, streak = self.playing.get(id(p), (None, 0))
        if self.rule == 'swap' and streak >= 3:
            allowed = [i for i in allowed if i != now]
        if not allowed:
            self.playing[id(p)] = (-1, 0)
            return -0.2, 2
        tuned = [i for i in allowed if p.decks[i][0] > 1]
        i = now if now in (tuned or allowed) else self.rng.choice(tuned or allowed)
        self.playing[id(p)] = (i, streak if i == now else 0)
        return p.decks[i]

    def against_ai(self, p):
        recent = self.fast[id(p)]
        # Never in placements, and never for someone who just lost twice: they are eased.
        now = self.rule == 'counter' and sum(recent) >= 3 and not p.placing and p.losses < rm.EASE_AFTER
        self.countered[self.kinds.get(id(p)), now] += 1
        self.rules.extra = self.power if now else 0
        p.skill -= self.answer if now else 0
        super().against_ai(p)
        p.skill += self.answer if now else 0
        self.rules.extra = 0

    def count(self, p, won, crushed, bracket, bonus):
        before, placing = p.points, p.placing
        super().count(p, won, crushed, bracket, bonus)
        i, streak = self.playing[id(p)]
        self.playing[id(p)] = (i, streak + 1 if won else 0)
        quick = won and self.rng.random() < (FAST_WINS if i >= 0 and p.decks[i][0] > 1 else OTHER_WINS)
        if self.rule == 'unpaid' and quick and sum(self.fast[id(p)]) >= 3 and not placing:
            p.points = before
        self.fast[id(p)].append(quick)


def people(n: int, seed: int):
    players, rng, kinds = ss.crowd(n, seed), random.Random(seed + 9), {}
    for p in rng.sample([p for p in players if p.group in ('regular', 'grinder')], n // 10):
        kinds[id(p)] = rng.choice(KINDS[:2])
        p.arrives, bracket = min(p.arrives, 20), rng.choice((3, 4))
        p.decks = [(TUNED + rng.gauss(0, 0.1), bracket) for _ in range(1 if kinds[id(p)] == KINDS[0] else 3)] + [(rng.gauss(0, 0.35), 3)]
    for p in players:
        if id(p) not in kinds and p.group in ('regular', 'grinder', 'quitter'):
            two = rng.random() < 0.5
            kinds[id(p)] = KINDS[3 if two else 2]
            p.decks = p.decks + [(rng.gauss(0, 0.35), p.decks[0][1])] if two else p.decks
    return players, kinds


def run(rule: str, seed: int) -> dict:
    world, (players, kinds) = ss.World(seed), people(3000, seed)
    season = Season(world, players, Ladder(world, rule, rm.PROPOSED, retune=True), seed, rule=rule, kinds=kinds)
    season.run()
    out = {}
    for kind in KINDS:
        part = [p for p in players if kinds.get(id(p)) == kind and p.games >= 30]
        out[kind] = (sum(p.points >= 80 for p in part) / len(part), sum(p.won for p in part) / sum(p.games for p in part),
                     season.countered[kind, True] / max(1, season.countered[kind, True] + season.countered[kind, False]))
    full = [p for p in players if p.games >= 30]
    out['order'] = ss.spearman([p.points for p in full], [p.skill for p in full])  # the person, not the deck
    return out


def main():
    rows = []
    for rule in RULES:
        got = [run(rule, seed) for seed in (1, 2, 3)]
        mean = lambda kind, i: statistics.fmean(g[kind][i] for g in got)
        rows.append([rule, *(f'{ss.pct(mean(k, 0))} ({ss.pct(mean(k, 1))} won)' for k in KINDS), ss.pct(mean(KINDS[0], 2)), ss.pct(mean(KINDS[2], 2), 1),
                     f"{statistics.fmean(g['order'] for g in got):.2f}"])
    print(ss.table(['Rule', *(f'Mythic: {k}' for k in KINDS), 'Fast deck: games countered', 'Honest: games countered', 'Rank follows the person'], rows))


if __name__ == '__main__':
    main()
