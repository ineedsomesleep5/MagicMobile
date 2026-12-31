#!/usr/bin/env python3
"""A ranked season with 10,000 invented players on the real ladder rules (docs/RANKED_MODEL.md).

    python3 scripts/ranked/season_sim.py                  # check against real games, then today against the proposal (under a minute)
    python3 scripts/ranked/season_sim.py --rules          # every rule set side by side
    python3 scripts/ranked/season_sim.py --cases          # bad Power numbers, crowds, farming, smurfs, quitters
    python3 scripts/ranked/season_sim.py --crowds         # how sure is it? other guesses about who turns up
    python3 scripts/ranked/season_sim.py --queue          # person against person: waiting time and fairness by crowd size

The true deck strengths are drawn from the joint fit's uncertainty (scripts/ranked/ranked-model.json), while each rule only
sees its own belief: the Power the apps ship, or for a personal choice the fit's best guess. So a rule is punished for numbers
that are wrong. One seed is one world: the same command prints the same numbers. Standard library only.
"""
from __future__ import annotations
import argparse, collections, json, math, random, statistics, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import ranked_model as rm  # noqa: E402

MODEL = json.loads((HERE / 'ranked-model.json').read_text())
REFERENCES = ('first-flight', 'token-triumph', 'grave-danger')  # Power 6
MARKS = (5, 10, 20, 40, 80, 160, 320)  # games after which a player's place is noted
DAYS = 92  # November to January
SEED = 20261231

# Who plays. share, games a day, chance of playing on a day, lose-three-and-leave chance. Guesses: nothing of this is known yet.
GROUPS = {
    'casual': (0.45, 1.5, 0.5, 0.0),  # five games, then never again
    'regular': (0.33, 2.0, 0.45, 0.02),
    'grinder': (0.07, 8.0, 0.8, 0.0),
    'quitter': (0.10, 3.0, 0.5, 0.25),  # stops for the day after three straight losses, one time in four for good
    'many decks': (0.05, 2.0, 0.5, 0.02),
}
POPULATION = {'mean': 1.0, 'spread': 0.6, 'deck': 0.35, 'arriving': 0.4}
START = 0.75  # what a personal choice thinks of a new player


def crush_chance(x: float) -> float:
    """How often a loss is a crushing one (the AI kept 30 life): more often for the weaker side. Set so that a player with even
    odds loses 60% of losses that way, as 23 of 37 of one player's Platinum losses were."""
    return rm.sigmoid(0.4 - 0.8 * x)


class World:
    """The truth no rule can see: deck and level strengths."""

    def __init__(self, seed: int, extra_error: float = 0.0, level_scale: float = 1.0):
        rng = random.Random(seed)
        self.decks = MODEL['decks']
        self.deck = [d['strength'] + d['se'] * rng.gauss(0, 1) for d in self.decks]
        self.level = {(l['skill'], l['mistakes']): level_scale * (l['strength'] + l['se'] * rng.gauss(0, 1)) for l in MODEL['levels']}
        self.first = MODEL['first']
        # What the rules believe. `extra_error` spoils it (log-odds).
        self.power = [d['power'] + extra_error / 0.27 * rng.gauss(0, 1) if d['power'] else None for d in self.decks]
        self.belief = [d['strength'] + extra_error * rng.gauss(0, 1) for d in self.decks]
        self.levels = [l['strength'] for l in MODEL['levels']]
        # The fit's guess on the apps' Power scale, as deck_power.py would ship it.
        zero = statistics.fmean(d['strength'] for d in self.decks if d['id'] in REFERENCES)
        self.fitted = [min(max(round(6 + (b - zero) / rm.POINT, 1), 1.0), 10.0) for b in self.belief]

    def level_strength(self, skill: int, mistakes: int) -> float:
        """Mistake chances between the measured steps, at the fit's 0.13 a 10%."""
        for (s, m), v in self.level.items():
            if s == skill:
                return v + 0.013 * (m - mistakes)
        return self.level[(4, 0)]


class Player:
    __slots__ = ('group', 'skill', 'decks', 'arrives', 'left', 'points', 'placing', 'losses', 'wins', 'recent', 'strength', 'known',
                 'games', 'won', 'results', 'history', 'throws', 'climb', 'smurf')

    def __init__(self, group, skill, decks, arrives):
        self.group, self.skill, self.decks, self.arrives = group, skill, decks, arrives
        self.left = False
        self.points = self.games = self.won = self.losses = self.wins = 0
        self.placing = rm.PLACEMENTS
        self.recent = collections.deque(maxlen=rm.RECENT)
        self.strength, self.known = START, 0.0
        self.results = bytearray()
        self.climb, self.history = [None] * 6, []
        self.throws, self.smurf = 0, False

    @property
    def true(self) -> float:
        """How strong the player really is, with the decks they bring on average."""
        return self.skill + statistics.fmean(d for d, _ in self.decks)


def crowd(n: int, seed: int, population: dict = POPULATION, groups: dict = GROUPS) -> list[Player]:
    rng = random.Random(seed + 1)
    names, shares = list(groups), [g[0] for g in groups.values()]
    players = []
    for _ in range(n):
        group = rng.choices(names, shares)[0]
        count = rng.randint(4, 7) if group == 'many decks' else 1
        # A stronger bracket is worth little (declared brackets explain 2 to 3% of results), so 0.1 each.
        decks = []
        for _ in range(count):
            bracket = rng.choices((2, 3, 4, 5), (45, 35, 15, 5))[0]
            decks.append((rng.gauss(0, population['deck']) + 0.1 * (bracket - 2.8), bracket))
        arrives = rng.randrange(DAYS) if rng.random() < population['arriving'] else 0
        players.append(Player(group, rng.gauss(population['mean'], population['spread']), decks, arrives))
    return players


# The rules. Each gives (deck index, AI skill, mistake chance, the win chance it expects), the extra pips a win pays, and may
# change its numbers once a week.

class Ladder:
    """The AI follows the ladder place: the server's ticket names a deck Power, a skill and a mistake chance, and the app brings
    one of the few allowed decks nearest that Power. Today's rules, and the proposal with its own table."""

    def __init__(self, world: World, name='today', table=rm.TODAY, *, power=None, retune=False, ease=True, force_ease=False, underdog=rm.UNDERDOG_TO[0]):
        self.world, self.name, self.table, self.retune, self.ease, self.underdog = world, name, table, retune, ease, underdog
        self.power = power or world.power  # what the apps ship; world.fitted is what the joint fit would ship
        self.orders, self.force_ease = {}, force_ease  # today's table with the proposal's easing

    def opponent(self, p: Player, roll):
        target, skill, mistakes = rm.ticket(p.points, self.table, placing=p.placing, losses=p.losses if self.ease else 0)
        if self.force_ease and p.losses >= rm.EASE_AFTER:
            target = max(target - rm.EASE, 1.0)
        tier = rm.tier_of(p.points)
        cap = rm.MAX_BRACKET[tier]  # in placements too: the apps already sent out go by the hidden climb
        order = self.orders.get((target, cap))
        if order is None:
            decks = [(i, d['bracket'], self.power[i]) for i, d in enumerate(self.world.decks) if self.power[i] is not None]
            order = self.orders[(target, cap)] = [d[0] for d in rm.nearest(decks, target, cap, (), 12)]
        fresh, closest = [], rm.CLOSEST[tier]
        for i in order:
            if i not in p.recent:
                fresh.append(i)
                if len(fresh) == closest:
                    break
        return fresh[int(roll() * len(fresh))], skill, mistakes, 0.6

    def bonus(self, chance: float) -> int:
        return 0

    def week(self, tiers: list) -> None:
        if self.retune:
            self.table = rm.retune(self.table, tiers)
            self.orders = {}


class Personal:
    """The AI is chosen for this one player: the deck and level nearest the tier's target win chance for their hidden strength."""

    def __init__(self, world: World, name='personal', *, favourite=False, underdog=rm.UNDERDOG_TO[0]):
        self.name, self.favourite, self.underdog = name, favourite, underdog
        self.opponents = rm.Opponents([(i, d['bracket'], world.belief[i]) for i, d in enumerate(world.decks)], world.levels)

    def opponent(self, p: Player, roll):
        tier = rm.tier_of(p.points)
        target = rm.PLACEMENT_TARGET if p.placing else rm.TARGET[tier]
        wanted = p.strength - rm.logit(target) - (rm.EASE * rm.POINT if p.losses >= rm.EASE_AFTER else 0)
        got, i, level = self.opponents.choose(2 if p.placing else tier, wanted, p.recent, roll)
        return i, *rm.LEVELS[level], rm.win_chance(p.strength, 0, got, 0, MODEL['first'])

    def bonus(self, chance: float) -> int:
        return 1 if self.favourite and chance < rm.FAVOURITE else 0

    def week(self, tiers: list) -> None:
        pass


class Season:
    def __init__(self, world: World, players: list[Player], rules, seed: int, people_share=0.0, upset: bool = False):
        self.world, self.players, self.rules = world, players, rules
        self.rng = random.Random(seed + 2)
        self.people_share, self.upset = people_share, upset  # upset: a pip more for beating someone a tier up
        self.tier = [[0, 0] for _ in range(7)]  # wins, games in each tier; the last row is placements
        self.week = [[0, 0] for _ in range(7)]  # the same against the AI only, since the last retune
        self.person_games = 0
        self.weeks, self.gaps = [], []
        self.bands = collections.defaultdict(lambda: [0, 0])  # (mode, tier) -> people's wins, games against the AI
        self.quits = collections.Counter()

    def pick_deck(self, p: Player) -> tuple[float, int]:
        tier = 2 if p.placing else rm.tier_of(p.points)
        allowed = [d for d in p.decks if d[1] <= rm.MAX_BRACKET[tier]]
        if not allowed:
            return -0.2, 2  # an included deck
        return allowed[int(self.rng.random() * len(allowed))] if len(allowed) > 1 else allowed[0]

    def count(self, p: Player, won: bool, crushed: bool, bracket: int, bonus: int):
        row = self.tier[6 if p.placing else rm.tier_of(p.points)]
        row[0] += won
        row[1] += 1
        p.points, p.placing = rm.apply(p.points, p.placing, won, bracket=bracket, crushed=crushed, bonus=bonus,
                                      underdog_to=self.rules.underdog)
        p.losses = 0 if won else p.losses + 1
        p.games += 1
        p.won += won
        p.results.append(won)
        if p.games in MARKS:
            p.history.append(p.points)
        tier = rm.tier_of(p.points)
        if not p.placing:
            for t in range(tier + 1):
                if p.climb[t] is None:
                    p.climb[t] = p.games

    def against_ai(self, p: Player):
        rng, world = self.rng, self.world
        deck, bracket = self.pick_deck(p)
        i, skill, mistakes, chance = self.rules.opponent(p, rng.random)
        x = p.skill + deck - world.deck[i] - world.level_strength(skill, mistakes) + (world.first if rng.random() < 0.5 else -world.first)
        thrown = p.throws and self.throws(p)
        won = not thrown and rng.random() < rm.sigmoid(x)
        band = self.bands[('placing' if p.placing else 'ranked', rm.tier_of(p.points))]
        band[0] += won
        band[1] += 1
        week = self.week[6 if p.placing else rm.tier_of(p.points)]
        week[0] += won
        week[1] += 1
        bonus = self.rules.bonus(chance) if won else 0
        self.count(p, won, not won and (thrown or rng.random() < crush_chance(x)), bracket, bonus)
        p.recent.append(i)
        p.strength, p.known = rm.rate(p.strength, p.known, chance, won)

    def throws(self, p: Player) -> bool:
        """People who lose on purpose. `sink`: every placement game and the first 15 in Bronze (losses are free there), to look weak.
        `ease`: two quick losses whenever they stand on a tier's floor, where a loss costs nothing."""
        if p.throws == 1:
            return p.games < 20
        return p.points % 16 == 0 and p.losses < 2 and not p.placing and p.points < 80

    def against_person(self, a: Player, b: Player):
        da, ba = self.pick_deck(a)
        db, bb = self.pick_deck(b)
        x = a.skill + da - b.skill - db + (self.world.first if self.rng.random() < 0.5 else -self.world.first)
        won = self.rng.random() < rm.sigmoid(x)
        gap = (b.points - a.points) // 16 if self.upset else 0
        self.gaps.append(rm.sigmoid(a.true - b.true))
        self.count(a, won, False, ba, int(gap >= 1))
        self.count(b, not won, False, bb, int(gap <= -1))
        self.person_games += 2

    def run(self) -> 'Season':
        rng, share = self.rng, self.people_share
        for day in range(DAYS):
            slots = []
            for p in self.players:
                if p.left or p.arrives > day:
                    continue
                _, games, shows, _ = GROUPS[p.group]
                if rng.random() < shows:
                    n = min(poisson(games, rng), 30)
                    if p.group == 'casual':
                        n = min(max(n, 1), 5 - p.games)
                        p.left = p.games + n >= 5
                    slots += [p] * n
            waiting = [None] * 21
            stopped = set()
            if share:
                rng.shuffle(slots)
            for p in slots:
                if id(p) in stopped:
                    continue
                if share and rng.random() < (share(day) if callable(share) else share):
                    step = min(p.points // 4, 20)
                    other = next((s for d in (0, 1, -1, 2, -2, 3, -3, 4, -4) if 0 <= (s := step + d) <= 20 and waiting[s] not in (None, p)), None)
                    if other is None:
                        waiting[step] = p
                        continue  # met by the next player to come along, or by nobody today
                    q, waiting[other] = waiting[other], None
                    self.against_person(q, p)
                else:
                    self.against_ai(p)
                if p.losses >= 3 and p.losses % 3 == 0:
                    chance = GROUPS[p.group][3]
                    if chance:
                        stopped.add(id(p))
                        if rng.random() < chance:
                            p.left = True
                            self.quits[p.group] += 1
            if day % 7 == 6 or day == DAYS - 1:
                placed = [rm.tier_of(p.points) for p in self.players if p.games and not p.placing]
                self.weeks.append([placed.count(t) / max(1, len(placed)) for t in range(6)])
                self.rules.week(self.week)
                self.week = [[0, 0] for _ in range(7)]
        return self

    # What came of it

    def report(self) -> dict:
        full = [p for p in self.players if p.games >= 20 and not p.throws and not p.smurf]
        ranked, even = [p for p in full if p.games >= 30], [p for p in full if 40 <= p.games <= 80]
        rates = sorted(p.won / p.games for p in full)
        streak = lambda n: sum(b'\0' * n in bytes(p.results) for p in full) / max(1, len(full))
        starts = {n: sum(runs(p.results, n) for p in full) / max(1, sum(p.games for p in full)) * 100 for n in (4, 5)}
        return {
            'tiers': self.weeks, 'rate': [w / g if g else None for w, g in self.tier], 'games': [g for _, g in self.tier],
            'overall': sum(w for w, _ in self.tier) / max(1, sum(g for _, g in self.tier)),
            'streak4': streak(4), 'streak5': streak(5), 'per100': starts,
            'spread': (rates[len(rates) // 10], rates[-len(rates) // 10 - 1]) if len(rates) > 20 else (0, 0),
            'order': spearman([p.points for p in ranked], [p.true for p in ranked]),
            # Of players with about as many games: does the ladder still sort them by strength?
            'order even': spearman([p.points for p in even], [p.true for p in even]),
            'by games': spearman([p.points for p in ranked], [p.games for p in ranked]),
            'quits': sum(self.quits.values()), 'person games': self.person_games / max(1, sum(g for _, g in self.tier)),
        }


def poisson(mean: float, rng) -> int:
    limit, n, x = math.exp(-mean), 0, rng.random()
    while x > limit:
        n += 1
        x *= rng.random()
    return n


def runs(results, n: int) -> int:
    """How many losing streaks reached n."""
    count = streak = 0
    for won in results:
        streak = 0 if won else streak + 1
        count += streak == n
    return count


def spearman(xs, ys) -> float:
    """Rank correlation with shared ranks for ties (many players share a rank floor)."""
    def ranks(v):
        order, out, i = sorted(range(len(v)), key=v.__getitem__), [0.0] * len(v), 0
        while i < len(v):
            j = i
            while j + 1 < len(v) and v[order[j + 1]] == v[order[i]]:
                j += 1
            for k in range(i, j + 1):
                out[order[k]] = (i + j) / 2
            i = j + 1
        return out
    if len(xs) < 3:
        return 0.0
    a, b = ranks(xs), ranks(ys)
    ma, mb = statistics.fmean(a), statistics.fmean(b)
    top = sum((x - ma) * (y - mb) for x, y in zip(a, b))
    low = math.sqrt(sum((x - ma) ** 2 for x in a) * sum((y - mb) ** 2 for y in b))
    return top / low if low else 0.0


# The rule sets

def today(world):
    return Ladder(world)


def proposal(world):
    return Ladder(world, 'proposal', rm.PROPOSED, retune=True, underdog=rm.UNDERDOG_TO[1])


RULES = {
    'today': today,
    'today, bands retuned weekly': lambda w: Ladder(w, retune=True),
    '+ easier after two losses': lambda w: Ladder(w, table=rm.TODAY, retune=True, force_ease=True),
    '+ placements of their own': lambda w: Ladder(w, table=rm.PROPOSED, retune=True),
    '+ underdog pip to Gold only (proposal)': proposal,
    'the proposal with the joint fit as Power': lambda w: Ladder(w, table=rm.PROPOSED, power=w.fitted, retune=True, underdog=rm.UNDERDOG_TO[1]),
    'personal: nearest the target for this player': lambda w: Personal(w, underdog=2),
    'personal, more pay for beating a favourite': lambda w: Personal(w, favourite=True, underdog=2),
}


def play(rules, *, players=10000, seed=SEED, population=POPULATION, world=None, change=None, **season) -> Season:
    world = world or World(seed)
    people = crowd(players, seed, population)
    if change:
        change(people, random.Random(seed + 3))
    return Season(world, people, rules(world), seed, **season).run()


# Tables

def pct(x, digits=0) -> str:
    return '–' if x is None else f'{100 * x:.{digits}f}%'


def table(head: list[str], rows: list[list]) -> str:
    return '\n'.join(['| ' + ' | '.join(head) + ' |', '|' + '---|' * len(head), *('| ' + ' | '.join(map(str, r)) + ' |' for r in rows)])


def summary(named: dict[str, Season]) -> str:
    """One line a rule set."""
    rows = []
    for name, s in named.items():
        r = s.report()
        rows.append([name, *(pct(x) for x in r['rate'][:6]), pct(r['rate'][6]), pct(r['streak4']), pct(r['streak5']),
                     f"{pct(r['spread'][0])} to {pct(r['spread'][1])}", f"{r['order']:.2f}", f"{r['order even']:.2f}"])
    return table(['Rules', *rm.TIERS, 'Placements', 'Lost 4 in a row', 'Lost 5', 'Players\' win rates', 'Rank follows strength', 'same, 40–80 games'], rows)


def shares(named: dict[str, Season]) -> str:
    rows = [[name, week, *(pct(x) for x in s.weeks[min(week, len(s.weeks)) - 1])] for name, s in named.items() for week in (1, 2, 4, 8, 14)]
    return table(['Rules', 'Week', *rm.TIERS], rows)


def settling(named: dict[str, Season]) -> str:
    """How well the ladder orders players by strength after so many games, among those who played that many."""
    rows = []
    for name, s in named.items():
        cells = []
        for i, n in enumerate(MARKS):
            some = [p for p in s.players if len(p.history) > i and not p.smurf and not p.throws]
            cells.append(f'{spearman([p.history[i] for p in some], [p.true for p in some]):.2f}' if len(some) > 50 else '–')
        rows.append([name, *cells])
    return table(['Rules', *(f'{n} games' for n in MARKS)], rows)


def by_strength(s: Season) -> str:
    """Fifths of the players by true strength: where they end and how many games that took."""
    some = sorted((p for p in s.players if p.games >= 30 and not p.smurf and not p.throws), key=lambda p: p.true)
    rows = []
    for i, name in enumerate(('weakest fifth', 'second', 'middle', 'fourth', 'strongest fifth')):
        part = some[len(some) * i // 5:len(some) * (i + 1) // 5]
        end = [rm.tier_of(p.points) for p in part]
        took = [p.climb[t] for p, t in zip(part, end) if p.climb[t] is not None]
        rows.append([name, pct(sum(p.won for p in part) / sum(p.games for p in part)), rm.TIERS[int(statistics.median(end))],
                     pct(sum(t >= 4 for t in end) / len(end)), pct(sum(t == 5 for t in end) / len(end)), int(statistics.median(took))])
    return table(['Players', 'Win rate', 'Usual end', 'Diamond or Mythic', 'Mythic', 'Games to get there (median)'], rows)


def by_group(s: Season) -> str:
    rows = []
    for g in GROUPS:
        part = [p for p in s.players if p.group == g and p.games]
        placed = [rm.tier_of(p.points) for p in part if not p.placing]
        rows.append([g, len(part), int(statistics.median(p.games for p in part)), pct(sum(p.won for p in part) / sum(p.games for p in part)),
                     rm.TIERS[int(statistics.median(placed))], pct(sum(t >= 4 for t in placed) / len(placed)), pct(s.quits[g] / len(part))])
    return table(['Group', 'Players', 'Games (median)', 'Win rate', 'Usual end', 'Diamond or Mythic', 'Left on a losing streak'], rows)


def by_bracket(named: dict[str, Season]) -> str:
    """The underdog pip: players of one deck and at least 40 games, by the deck's bracket."""
    rows = []
    for name, s in named.items():
        for bracket in (2, 3, 4):
            part = [p for p in s.players if p.games >= 40 and len(p.decks) == 1 and p.decks[0][1] == bracket and not p.throws]
            rows.append([name, bracket, pct(sum(p.won for p in part) / sum(p.games for p in part)), f"{statistics.fmean(p.true for p in part):+.2f}",
                         pct(sum(p.points >= 80 for p in part) / len(part))])
    return table(['Rules', 'Deck bracket', 'Win rate', 'True strength', 'In Mythic at the end'], rows)


# The check against real games

REAL = {3: (98, 0.55, 'Power 7, skill 4'), 4: (100, 0.63, 'Power 8, skill 6'), 5: (10, 0.90, 'Power 9, skill 6')}  # docs/cloud/ranked-live
REAL_OVERALL = 0.67


def check(stronger: float = 0.0, worlds: int = 250) -> str:
    """Today's rules with four players as strong as the joint fit says today's players are, many times over: does what really
    happened fall inside what the simulator gives? Each band is sampled at the size of the real sample."""
    seen = collections.defaultdict(list)
    rising = 0
    for k in range(worlds):
        world, rng = World(1000 + k), random.Random(k)
        level = stronger + MODEL['people'] + MODEL['peopleSE'] * rng.gauss(0, 1)
        people = [Player('grinder' if i == 0 else 'regular', level + rng.gauss(0, 0.35),
                         [(rng.gauss(0, POPULATION['deck']), b) for b in (2, 2, 3, 4)], 0) for i in range(4)]
        s = Season(world, people, today(world), k).run()
        row = {}
        for tier, (n, _, _) in REAL.items():
            won, games = s.bands[('ranked', tier)]
            if games >= 10:
                row[tier] = sum(rng.random() < won / games for _ in range(n)) / n
                seen[tier].append(row[tier])
        rising += len(row) == 3 and row[3] < row[4] < row[5]
        seen['all'].append(sum(w for w, _ in s.tier) / sum(g for _, g in s.tier))
    rows = []
    for key, real, label in [(t, r, l) for t, (_, r, l) in REAL.items()] + [('all', REAL_OVERALL, 'every ranked game')]:
        v = sorted(seen[key])
        rows.append([label, pct(real), pct(v[len(v) // 2]), f'{pct(v[len(v) // 20])} to {pct(v[-len(v) // 20 - 1])}', pct(sum(x >= real for x in v) / len(v))])
    return table(['Games', 'People really won', 'Simulated', '90% of simulations', 'Simulations this high'], rows) + \
        f'\n\nWin rate rising from Platinum to Diamond to Mythic, as in the real games: {pct(rising / max(1, len(seen[5])))} of the {len(seen[5])} seasons that reach Mythic.'


# When it goes wrong

def smurfs(people, rng):
    for p in rng.sample(people, len(people) // 50):
        p.smurf, p.group, p.skill, p.arrives, p.left = True, 'regular', 2.5, rng.randrange(60), False


def farmers(kind):
    def change(people, rng):
        for p in rng.sample([p for p in people if p.group == 'regular' and p.arrives < 14], len(people) // 40):
            p.throws = kind
    return change


def late_crowd(people, rng):
    """Nine in ten arrive in one week in the middle of the season, and they are weaker."""
    for p in people:
        p.arrives = 0
        if rng.random() < 0.9:
            p.arrives, p.skill = 45 + rng.randrange(7), p.skill - 0.7


def quitters(people, rng):
    for p in people:
        if p.group in ('regular', 'grinder') and rng.random() < 0.6:
            p.group = 'quitter'


def cases(players: int) -> str:
    out = []
    sets = {'today': today, 'proposal': proposal, 'personal': RULES['personal: nearest the target for this player']}
    for title, options in {
        'As planned': {},
        'Bad Power numbers (every deck off by about 2 points more)': {'extra_error': 0.54},
        'Power numbers that mean nothing (off by about 4)': {'extra_error': 1.08},
        '100 players': {'players': 100},
        'A weaker crowd arrives in week 7': {'change': late_crowd},
        'Half the games against people': {'people_share': 0.5},
        'Half against people, a pip more for beating someone a tier up': {'people_share': 0.5, 'upset': True},
        'Most players leave on losing streaks': {'change': quitters},
    }.items():
        options = dict(options)
        error = options.pop('extra_error', 0.0)
        options.setdefault('players', players)
        named = {name: play(r, world=World(SEED, error), **options) for name, r in sets.items()}
        out += [f'\n### {title}\n', summary(named)]
        if 'quitters' in str(options.get('change')):
            out.append('\nLeft: ' + ', '.join(f"{n} {sum(s.quits.values())}" for n, s in named.items()))
    out.append('\n### People who play the system\n')
    rows = []
    for title, change, who in (('Honest regular players', None, lambda p: p.group == 'regular' and p.arrives < 14),
                               ('Lose their first 20 games on purpose', farmers(1), lambda p: p.throws == 1),
                               ('Lose twice whenever a loss is free', farmers(2), lambda p: p.throws == 2),
                               ('Smurfs (a very strong player, new account)', smurfs, lambda p: p.smurf)):
        for name, r in sets.items():
            s = play(r, players=players, change=change)
            part = [p for p in s.players if who(p) and p.games >= 30]
            took = sorted(p.climb[4] for p in part if p.climb[4])
            rows.append([title, name, len(part), pct(sum(p.won for p in part) / sum(p.games for p in part)), f'{statistics.fmean(min(p.points, 96) for p in part):.0f}',
                         pct(sum(p.points >= 80 for p in part) / len(part)), took[len(took) // 2] if len(took) > len(part) // 2 else 'most never'])
    out.append(table(['Who', 'Rules', 'Players', 'Win rate', 'Points at the end', 'Mythic', 'Games to Diamond'], rows))
    return '\n'.join(out)


def crowds(players: int) -> str:
    """The same comparison for other guesses about who turns up, and other worlds."""
    rows = []
    for title, population, world in (
            ('the default', {}, {}), ('much weaker players', {'mean': 0.0}, {}), ('weaker', {'mean': 0.5}, {}), ('stronger', {'mean': 1.5}, {}),
            ('everyone alike', {'spread': 0.3}, {}), ('very different', {'spread': 1.0}, {}), ('decks matter more', {'deck': 0.8}, {}),
            ('AI skill makes no difference to people', {}, {'level_scale': 0.0}), ('AI skill counts double', {}, {'level_scale': 2.0}),
            ('another draw of the decks', {}, {'seed': 7}), ('and another', {}, {'seed': 8})):
        for name, r in {'today': today, 'proposal': proposal, 'personal': RULES['personal: nearest the target for this player']}.items():
            s = play(r, players=players, population={**POPULATION, **population}, world=World(**{'seed': SEED, **world}))
            o = s.report()
            rows.append([title, name, *(pct(x) for x in o['rate'][:6]), pct(o['streak5']), f"{o['order']:.2f}", f'{off_target(s):.1f}'])
    return table(['Crowd', 'Rules', *rm.TIERS, 'Lost 5', 'Rank follows strength', 'Points off target'], rows)


def off_target(s: Season) -> float:
    """How far the tiers' win rates are from their targets, in points, weighted by games."""
    total = sum(g for _, g in s.tier[:6])
    return 100 * sum(abs(w / g - rm.TARGET[i]) * g for i, (w, g) in enumerate(s.tier[:6]) if g) / max(1, total)


# Person against person, second by second

def queue(per_minute: float, rule: str, minutes: int, seed: int = SEED) -> dict:
    """Players join the queue at random moments, with a ladder step and a bracket. `today`: 40 seconds, within a tier and a bracket,
    paired only when somebody joins. `widening`: rm.may_pair, 20 seconds, looked at every two seconds as the phones poll."""
    rng = random.Random(f'{seed}{per_minute}')
    limit, joins, t = 40 if rule == 'today' else 20, [], 0.0
    while t < minutes * 60:
        t += rng.expovariate(per_minute / 60)
        skill = rng.gauss(0, POPULATION['spread'])
        # Rank follows strength at about 0.8 (above); most players stand in Silver to Platinum.
        step = min(max(round(9 + 4.5 * (0.8 * skill / POPULATION['spread'] + 0.6 * rng.gauss(0, 1))), 0), 20)
        joins.append((t, skill, step, rng.choices((2, 3, 4, 5), (45, 35, 15, 5))[0]))
    waiting, waits, gaps, clock, i = [], [], [], 0.0, 0
    while i < len(joins) or waiting:
        clock = joins[i][0] if not waiting or (rule == 'today' and i < len(joins)) else clock + 2
        for w in [w for w in waiting if clock - w[0] >= limit]:
            waiting.remove(w)
            waits.append(limit)
        while i < len(joins) and joins[i][0] <= clock:
            waiting.append(joins[i])
            i += 1
        k = 0
        while k < len(waiting):
            a = waiting[k]
            fits = [b for b in waiting[:k] if (abs(a[2] - b[2]) <= 4 and abs(a[3] - b[3]) <= 1 if rule == 'today'
                                               else rm.may_pair(a[2], b[2], a[3], b[3], clock - b[0]))]
            if not fits:
                k += 1
                continue
            b = min(fits, key=lambda b: (abs(a[2] - b[2]), b[0]))
            waiting.remove(a)
            waiting.remove(b)
            waits += [clock - a[0], clock - b[0]]
            gaps.append(rm.sigmoid(abs(a[1] - b[1])))
            k -= 1
    return {'people': 2 * len(gaps) / len(joins), 'wait': statistics.fmean(waits), 'stronger': statistics.fmean(gaps) if gaps else None}


def queue_table() -> str:
    rows = []
    for per_minute in (0.1, 0.5, 2, 10, 60):
        for rule in ('today', 'widening'):
            q = queue(per_minute, rule, max(60, int(6000 / per_minute)))
            rows.append([per_minute, rule, pct(q['people']), f"{q['wait']:.0f} s", pct(q['stronger'])])
    return table(['Players joining a minute', 'Rule', 'Meet a person', 'Average wait', 'Stronger side wins (average)'], rows)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--players', type=int, default=10000)
    p.add_argument('--seed', type=int, default=SEED)
    for name in ('rules', 'cases', 'crowds', 'queue'):
        p.add_argument(f'--{name}', action='store_true')
    a = p.parse_args()
    started = time.time()
    if a.cases:
        print(cases(min(a.players, 5000)))
    elif a.crowds:
        print(crowds(min(a.players, 4000)))
    elif a.queue:
        print(queue_table())
    elif a.rules:
        named = {name: play(r, players=a.players, seed=a.seed) for name, r in RULES.items()}
        print(summary(named))
    else:
        print('## Against real games (today\'s rules, four strong players)\n')
        print(check() + '\n\nThe same four, stronger by 0.6 (what "67% overall" asks for):\n\n' + check(0.6))
        named = {'today': play(today, players=a.players, seed=a.seed), 'proposal': play(proposal, players=a.players, seed=a.seed)}
        print('\n## Win rate by tier, losing streaks, and whether rank follows strength\n\n' + summary(named))
        print('\n## Where players stand\n\n' + shares(named))
        print('\n## How soon rank follows strength\n\n' + settling(named))
        print('\n## The underdog pip\n\n' + by_bracket(named))
        for name, s in named.items():
            print(f'\n## By strength: {name}\n\n{by_strength(s)}\n\n## By group: {name}\n\n{by_group(s)}')
    print(f'\n{time.time() - started:.0f} seconds', file=sys.stderr)


if __name__ == '__main__':
    main()
