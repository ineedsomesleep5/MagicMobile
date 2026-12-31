#!/usr/bin/env python3
"""One fit of deck strength, AI level and people's results, with how certain every number is (docs/RANKED_MODEL.md).

All numbers are log-odds. An AI-vs-AI game and a game against a person share the deck strengths:

  AI against AI:       deck_a + level_a - deck_b - level_b + first
  person against AI:   person + person's deck - (carry * deck + shift[deck])

`deck` is a deck's strength in the AI's hands. `shift` is how much stronger or weaker it is against people, `carry` how
much of the AI-vs-AI strength carries over to people at all. Each has a prior, and the priors' widths are chosen by the
data (`study`). The answer comes with the full covariance, so a range counts what one unknown does to the others.

  fit       the table of decks and AI levels with their ranges, and the games each deck still needs
  study     which prior widths explain the games best: is `shift` real, does AI-vs-AI strength carry over to people?
  arena     write the next arena.json: only the games that narrow a deck Ranked uses (proposal, starts nothing)
  export    the numbers season_sim.py and the migration use (scripts/ranked/ranked-model.json)

A finished arena run drops in with `--arena arena.csv`, or by saving it under docs/cloud/arena-results/.
Standard library only. A fit takes about 5 seconds, `study` about two minutes.
"""
from __future__ import annotations
import argparse, collections, csv, json, math, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import deck_power as dp  # noqa: E402

REPO = dp.REPO
ARENA_RESULTS = REPO / 'docs/cloud/arena-results'
LIVE = REPO / 'docs/cloud/ranked-live'
ARENA_PLAN = REPO / 'packages/ondevice-engine/tools/ai-calibration/arena.json'
MODEL = HERE / 'ranked-model.json'
AI_ROOTS = [*dp.RESULTS, REPO / 'docs/cloud/skill-results', REPO / 'docs/cloud/release-c-ai-memory', ARENA_RESULTS]
DEFAULT_MISTAKES = {1: 15, 2: 15, 3: 10}  # AIDifficulty.java: skills 1 to 3 when a game sets no chance of its own
C2_MISTAKES = {1: 15, 2: 10, 3: 5}  # the same before C3's calibration (docs/cloud/c3-results/c2*)
BASE_SKILL = 4  # level 0 is skill 4 without mistakes, Platinum's AI

# Prior widths (log-odds). `study` compares them; docs/RANKED_MODEL.md has the table.
# The export of games against people doesn't say which AI they met. Most were on the way up to Platinum: a little easier than skill 4.
UNKNOWN_LEVEL = (-0.25, 0.25)
PRIORS = {'formula': 0.53, 'shift': 0.5, 'carry': 1.0, 'person': 1.0, 'commander': 0.5, 'level': 1.0, 'mistakes': 0.5}
POINT = 0.27  # log-odds of one Power point (deck-power-weights.json `scale`)


def sigmoid(x: float) -> float:
    return 1 / (1 + math.exp(-x)) if x > -700 else 0.0


# A sparse Bayesian logistic regression: rows of (features, wins, losses), Gaussian priors, Laplace's approximation.

def cholesky(a: list[list[float]]) -> list[list[float]]:
    n = len(a)
    low = [[0.0] * (i + 1) for i in range(n)]
    for i in range(n):
        ri = low[i]
        for j in range(i + 1):
            rj = low[j]
            s = a[i][j] - sum(map(float.__mul__, ri[:j], rj[:j]))
            if i == j:
                if s <= 0:
                    raise ValueError('not positive definite')
                ri[i] = math.sqrt(s)
            else:
                ri[j] = s / rj[j]
    return low


def solve(low: list[list[float]], b: list[float]) -> list[float]:
    n = len(low)
    y = [0.0] * n
    for i in range(n):
        row = low[i]
        y[i] = (b[i] - sum(map(float.__mul__, row[:i], y[:i]))) / row[i]
    for i in reversed(range(n)):
        y[i] /= low[i][i]
        v = y[i]
        row = low[i]
        for j in range(i):
            y[j] -= row[j] * v
    return y


def laplace(rows, prior: dict, steps: int = 40) -> dict:
    """rows: (((key, coefficient), ...), wins, losses). prior: key -> (mean, sd). Returns the mode `x`, a `cov(k)` column
    function and the log evidence (how well these priors explain the games, for comparing prior widths)."""
    keys = sorted(prior)
    at = {k: i for i, k in enumerate(keys)}
    rows = [(tuple((at[k], float(c)) for k, c in f), w, l) for f, w, l in rows]
    mean = [float(prior[k][0]) for k in keys]
    pull = [prior[k][1] ** -2 for k in keys]
    x = list(mean)

    def value(x):
        total = -0.5 * sum(p * (v - m) ** 2 for p, v, m in zip(pull, x, mean))
        for f, w, l in rows:
            z = sum(x[i] * c for i, c in f)
            total -= w * math.log1p(math.exp(-z)) + l * math.log1p(math.exp(z))
        return total

    best = value(x)
    for _ in range(steps):
        grad = [-p * (v - m) for p, v, m in zip(pull, x, mean)]
        hess = [[0.0] * (i + 1) for i in range(len(keys))]
        for i, p in enumerate(pull):
            hess[i][i] = p
        for f, w, l in rows:
            p = sigmoid(sum(x[i] * c for i, c in f))
            g, h = w - (w + l) * p, (w + l) * p * (1 - p)
            for i, c in f:
                grad[i] += g * c
                for j, d in f:
                    if j <= i:
                        hess[i][j] += h * c * d
        low = cholesky(hess)
        step = solve(low, grad)
        scale = 1.0
        while True:
            trial = [v + scale * s for v, s in zip(x, step)]
            new = value(trial)
            if new >= best - 1e-9 or scale < 1e-4:
                break
            scale /= 2
        x, gain, best = trial, new - best, new
        if gain < 1e-7:
            break
    evidence = best + 0.5 * sum(map(math.log, pull)) - sum(math.log(low[i][i]) for i in range(len(keys)))
    cache = {}

    def column(k):
        if k not in cache:
            unit = [0.0] * len(keys)
            unit[at[k]] = 1.0
            cache[k] = solve(low, unit)
        return cache[k]

    return {'x': dict(zip(keys, x)), 'evidence': evidence, 'at': at,
            'cov': lambda a, b: column(a)[at[b]]}


def variance(fit: dict, combo: dict) -> float:
    """Variance of a weighted sum of the unknowns."""
    return sum(c * d * fit['cov'](a, b) for a, c in combo.items() for b, d in combo.items())


# The games

def level_features(skill: int, mistakes: int, sign: float) -> list:
    out = [] if skill == BASE_SKILL else [(('skill', skill), sign)]
    return out + ([(('mistakes',), -sign * mistakes / 10)] if mistakes else [])


def merge(features) -> tuple:
    total = collections.Counter()
    for k, c in features:
        total[k] += c
    return tuple(sorted((k, c) for k, c in total.items() if c))


def ai_rows(known: set[str], roots=AI_ROOTS, extra: list[Path] = ()) -> tuple[list, collections.Counter]:
    """AI-vs-AI games as regression rows (equal games added up), and each deck's number of decided games."""
    tally, played, seen = collections.defaultdict(lambda: [0, 0]), collections.Counter(), set()
    paths = [p for root in roots if root.exists() for p in sorted(root.rglob('*.csv'))] + list(extra)
    for path in paths:
        name = str(path.relative_to(REPO)) if path.is_relative_to(REPO) else str(path)
        defaults = C2_MISTAKES if 'c3-results/c2' in name else DEFAULT_MISTAKES
        with path.open() as stream:
            for g in csv.DictReader(stream):
                if g.get('winner') not in ('A', 'B') or g.get('end') != 'ended' or 'game_seed' not in g:
                    continue  # draconic-skill6 replays a few chosen seeds many times: not a fair sample
                if g['deck_a'] not in known or g['deck_b'] not in known:
                    continue
                skills = int(g['skill_a']), int(g['skill_b'])
                # One seed is one game: a run saved twice (here and with --arena) counts once.
                once = (g['game_seed'], g['deck_a'], g['deck_b'], *skills, g['first'], path.parent.name if 'c3-results' in name or 'release-c' in name else '')
                if once in seen:
                    continue
                seen.add(once)
                f = [(('deck', g['deck_a']), 1.0), (('deck', g['deck_b']), -1.0), (('first',), 1.0 if g['first'] == 'A' else -1.0)]
                # Before the easier skills 1 to 3 (baseline) and before skill 5 and 6 planned combat (c3, c4's first try), a skill was
                # not today's skill: such a file keeps a seat term of its own.
                old = ('c3-results/baseline' in name or 'c4-results/skill' in name
                       or ('c3-results' in name and max(skills) >= 5))
                if old:
                    if skills[0] != skills[1]:
                        f.append((('seat', name), 1.0))
                else:
                    for side, skill, sign in (('a', skills[0], 1.0), ('b', skills[1], -1.0)):
                        chance = g.get(f'mistake_{side}')
                        f += level_features(skill, int(chance) if chance else defaults.get(skill, 0), sign)
                tally[merge(f)][0 if g['winner'] == 'A' else 1] += 1
                played[g['deck_a']] += 1
                played[g['deck_b']] += 1
    return [(f, w, l) for f, (w, l) in tally.items()], played


def human_records(decks: list[dict]) -> tuple[dict, dict]:
    """(player, commander, deck id, AI skill and mistakes or None) -> [person's wins, AI's wins], and each deck's [AI wins, games] in all.

    The per-player export is the base. A newer total per deck (docs/cloud/ranked-live) adds the games played since, as games
    of one unknown player, because it doesn't say who played them."""
    by_name = {d['name']: d['id'] for d in decks}
    records, totals = collections.defaultdict(lambda: [0, 0]), collections.defaultdict(lambda: [0, 0])
    for path in sorted(dp.HUMAN_RESULTS.glob('*.csv')):
        with path.open() as stream:
            for r in csv.DictReader(stream):
                deck = by_name.get(r['ai_deck'])
                if deck:
                    won, lost = int(r['human_wins']), int(r['ai_wins'])
                    level = (int(r['ai_skill']), int(r['ai_mistakes'] or 0)) if r.get('ai_skill') else None
                    records[(r['player'], r['human_commander'], deck, level)][0] += won
                    records[(r['player'], r['human_commander'], deck, level)][1] += lost
                    totals[deck][0] += lost
                    totals[deck][1] += won + lost
    for path in sorted(LIVE.glob('deck-totals-*.csv'))[-1:]:
        with path.open() as stream:
            for r in csv.DictReader(stream):
                deck = by_name[r['ai_deck']]
                lost = int(r['ai_wins']) - totals[deck][0]
                won = int(r['games']) - totals[deck][1] - lost
                if lost >= 0 and won >= 0 and won + lost:
                    records[('since', '', deck, None)] = [won, lost]
                    totals[deck] = [int(r['ai_wins']), int(r['games'])]
    return dict(records), dict(totals)


def human_rows(records: dict, carry: float) -> list:
    rows = []
    for (player, commander, deck, level), (won, lost) in records.items():
        f = [(('people',), 1.0), (('person', player), 1.0), (('deck', deck), -carry), (('shift', deck), -1.0)]
        if commander:
            f.append((('commander', player, commander), 1.0))
        f += level_features(*level, -1.0) if level else [(('unknown level',), -1.0)]
        rows.append((merge(f), won, lost))
    return rows


def formula_prior(config: dict) -> dict:
    """Each deck's expected strength from its card list alone (deck_power's formula and line)."""
    rated = dp.rate_all(config)
    slope, intercept = dp.slope_fit(rated, dp.bradley_terry(dp.read_games(), 60))
    return {r['id']: slope * r['power'] + intercept for r in rated}


def build(rows: list, formula: dict, widths: dict) -> dict:
    """Priors for every unknown the rows name (and every deck, played or not)."""
    prior = {('deck', d): (m, widths['formula']) for d, m in formula.items()}
    prior[('unknown level',)] = UNKNOWN_LEVEL
    prior |= {('shift', d): (0.0, max(widths['shift'], 1e-3)) for d in formula}
    kinds = {'person': widths['person'], 'commander': widths['commander'], 'skill': widths['level'], 'mistakes': widths['mistakes'],
             'seat': 1.0, 'first': 1.0, 'people': 2.0}
    for f, _, _ in rows:
        for k, _ in f:
            prior.setdefault(k, (0.0, kinds.get(k[0], 1.0)))
    return prior


def load(config: dict, extra: list[Path] = ()) -> dict:
    decks = dp.load_decks()
    known = {d['id'] for d in decks}
    ai, played = ai_rows(known, extra=extra)
    records, totals = human_records(decks)
    return {'decks': decks, 'ai': ai, 'played': played, 'records': records, 'totals': totals, 'formula': formula_prior(config)}


def joint(data: dict, widths: dict = PRIORS) -> dict:
    rows = data['ai'] + human_rows(data['records'], widths['carry'])
    return laplace(rows, build(rows, data['formula'], widths))


def study(data: dict) -> str:
    """Log evidence of the games against people for each prior width, against today's choice. +3 is clear, +1 is a hint."""
    lines = ['| Unknown | Widths tried | Log evidence against the best |', '|---|---|---|']
    tried = {'shift': (0.0, 0.25, 0.5, 0.75, 1.0), 'carry': (0.0, 0.25, 0.5, 0.75, 1.0, 1.5), 'commander': (0.0, 0.25, 0.5, 0.75, 1.0),
             'person': (0.1, 0.3, 0.6, 1.0)}
    for name, values in tried.items():
        got = [joint(data, {**PRIORS, name: max(v, 1e-3) if name != 'carry' else v})['evidence'] for v in values]
        top = max(got)
        lines.append(f"| {name} | {', '.join(map(str, values))} | {', '.join(f'{g - top:+.1f}' for g in got)} |")
        print(lines[-1], file=sys.stderr, flush=True)
    return '\n'.join(lines)


# What the fit says

def anchor(fit: dict, config: dict) -> float:
    refs = config['scale']['referenceDecks']
    return sum(fit['x'][('deck', d)] for d in refs) / len(refs)


def level_combo(skill: int, mistakes: int) -> dict:
    combo = {('mistakes',): -mistakes / 10} if mistakes else {}
    return combo | ({} if skill == BASE_SKILL else {('skill', skill): 1.0})


def deck_table(data: dict, fit: dict, config: dict, widths: dict = PRIORS) -> list[dict]:
    """Every deck: strength in the AI's hands and against people, each with its standard error."""
    zero, out = anchor(fit, config), []
    for deck in data['decks']:
        d = deck['id']
        ai, people = {('deck', d): 1.0}, {('deck', d): widths['carry'], ('shift', d): 1.0}
        value = lambda combo: sum(c * fit['x'][k] for k, c in combo.items())
        lost, games = data['totals'].get(d, (0, 0))
        out.append({'id': d, 'name': deck['name'], 'commander': deck['commander'], 'bracket': deck['bracket'],
                    'ai': value(ai), 'aiSE': variance(fit, ai) ** 0.5, 'people': value(people), 'peopleSE': variance(fit, people) ** 0.5,
                    'power': 6 + (value(people) - zero) / POINT, 'powerSE': variance(fit, people) ** 0.5 / POINT,
                    'aiGames': data['played'][d], 'peopleGames': games, 'aiWins': lost})
    return sorted(out, key=lambda r: -r['people'])


def games_needed(se: float, target: float, information: float = 0.22) -> int:
    """More games until a strength's standard error is `target`. One game against a known opponent near its own strength adds
    p(1-p), about 0.22, of information."""
    return 0 if se <= target else math.ceil((target ** -2 - se ** -2) / information)


AI_TARGET = 0.20  # an AI-vs-AI standard error (±1.5 Power at 95%) after which only games against people help much
PEOPLE_TARGET = 0.30  # what the opponent choice wants to know


def ceiling(ai_se: float, shift: float = PRIORS['shift']) -> float:
    """The best standard error against people that AI-vs-AI games alone can reach, given how far the two may differ."""
    return math.sqrt(ai_se ** 2 + shift ** 2)


def next_arena(rows: list[dict], seed: int, per_shard: int = 260, planned: dict | None = None, target: float = AI_TARGET,
               references=('token-triumph', 'ai-the-ur-dragon-core', 'ai-gishath-suns-avatar-core', 'grave-danger')) -> dict:
    """The next arena.json: each deck's missing games, against references known well and spread over the range. Whole blocks of
    four games a pair (both seats of both decks). `planned` counts games already ordered, so nothing is played twice."""
    planned, groups = planned or {}, collections.defaultdict(list)
    for r in rows:
        if r['id'] in references:
            continue
        need = games_needed(r['aiSE'], target) - planned.get(r['id'], 0)
        blocks = math.ceil(need / (4 * len(references)))
        if blocks > 0:
            groups[min(blocks, 8)].append(r['id'])
    runs = []
    for blocks, decks in sorted(groups.items(), reverse=True):
        # One run a shard, each with its own decks: ai_calibration's --games counts over all of a run's pairs.
        size = max(1, per_shard // (blocks * 4 * len(references)))
        for i in range(0, len(decks), size):
            part = decks[i:i + size]
            runs.append({'name': f'need-{blocks * 4 * len(references)}-{i // size + 1}',
                         'args': f"--skill-a 4 --skill-b 4 --pool {','.join(part)} --against {','.join(references)}",
                         'games': blocks * 4 * len(references) * len(part), 'shards': 1, 'seed': seed})
    return {'runs': runs}


def planned_games(path: Path, decks: list[dict]) -> dict:
    """Games per deck that an arena.json orders for every deck (runs over a pool are split evenly and left out)."""
    out = collections.Counter()
    for run in json.loads(path.read_text())['runs']:
        if run.get('everyDeck'):
            for d in decks:
                out[d['id']] += run['perPair'] * sum(r != d['id'] for r in run['against'])
    return dict(out)


def model(data: dict, fit: dict, config: dict) -> dict:
    """What the simulator and the server need. Difficulty 0 is an average AI deck played at skill 4."""
    import ranked_model as rm
    shipped = json.loads((dp.RESOURCES / 'ai-decks.json').read_text())['power']['decks']
    value = lambda combo: sum(c * fit['x'][k] for k, c in combo.items())
    levels = [{'skill': s, 'mistakes': m, 'strength': round(value(level_combo(s, m)), 3),
               'se': round(variance(fit, level_combo(s, m)) ** 0.5, 3)} for s, m in rm.LEVELS]
    commanders = [fit['x'][k] for k in fit['x'] if k[0] == 'commander']
    return {'source': 'scripts/ranked/joint_fit.py export (docs/RANKED_MODEL.md)', 'first': round(fit['x'][('first',)], 3),
            'people': round(fit['x'][('people',)], 3), 'peopleSE': round(fit['cov'](('people',), ('people',)) ** 0.5, 3),
            'commanderSpread': round((sum(c * c for c in commanders) / len(commanders)) ** 0.5, 3), 'levels': levels,
            'decks': [{'id': r['id'], 'commander': r['commander'], 'bracket': r['bracket'], 'strength': round(r['people'], 3),
                       'se': round(r['peopleSE'], 3), 'power': shipped.get(r['id'])} for r in deck_table(data, fit, config)]}


def fit_report(data: dict, fit: dict, config: dict) -> str:
    rows = deck_table(data, fit, config)
    lines = [f"{sum(w + l for _, w, l in data['ai'])} AI games, {sum(sum(v) for v in data['records'].values())} games against people.", '',
             '| AI level | Strength against skill 4 (95%) |', '|---|---|']
    import ranked_model as rm
    for s, m in rm.LEVELS:
        combo = level_combo(s, m)
        v = sum(c * fit['x'][k] for k, c in combo.items())
        lines.append(f"| skill {s}, {m}% mistakes | {v:+.2f} ± {1.96 * variance(fit, combo) ** 0.5:.2f} |")
    lines += ['', '| Deck | Bracket | Power against people (95%) | In the AI\'s hands (95%) | AI games | People: AI won | More AI games | Games against people |',
              '|---|---|---|---|---|---|---|---|']
    zero = anchor(fit, config)
    for r in rows:
        lines.append(f"| {r['id']} | {r['bracket']} | {r['power']:.1f} ± {1.96 * r['powerSE']:.1f} | {6 + (r['ai'] - zero) / POINT:.1f} ± "
                     f"{1.96 * r['aiSE'] / POINT:.1f} | {r['aiGames']} | {r['aiWins']} of {r['peopleGames']} | {games_needed(r['aiSE'], AI_TARGET)} | "
                     f"{games_needed(r['peopleSE'], PEOPLE_TARGET, 0.17)} |")
    return '\n'.join(lines)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('command', choices=['fit', 'study', 'arena', 'export'])
    p.add_argument('--arena', type=Path, action='append', default=[], help='an arena.csv to add to the games in the repository')
    p.add_argument('--planned', type=Path, help='arena: an arena.json whose games are already on their way')
    p.add_argument('--seed', type=int, default=20270107, help='arena: a new seed each week, or the games repeat')
    p.add_argument('--out', type=Path, help='arena, export: where to write (default: print; export: ranked-model.json)')
    a = p.parse_args()
    config = json.loads(dp.WEIGHTS.read_text())
    data = load(config, a.arena)
    if a.command == 'study':
        print(study(data))
        return
    fit = joint(data)
    if a.command == 'fit':
        print(fit_report(data, fit, config))
    elif a.command == 'export':
        out = a.out or MODEL
        out.write_text(json.dumps(model(data, fit, config), indent=1) + '\n')
        print(f'wrote {out}')
    else:
        planned = planned_games(a.planned, data['decks']) if a.planned else None
        plan = next_arena(deck_table(data, fit, config), a.seed, planned=planned)
        text = json.dumps(plan, indent=2) + '\n'
        a.out.write_text(text) if a.out else print(text, end='')
        print(f"{sum(r['games'] for r in plan['runs'])} games in {len(plan['runs'])} runs", file=sys.stderr)


if __name__ == '__main__':
    main()
