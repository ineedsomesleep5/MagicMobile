#!/usr/bin/env python3
"""Which AI decks answer which kind of deck? (docs/RANKED_MODEL.md, "Fast decks")

    python3 scripts/ranked/matchups.py            what the AI-vs-AI games say, and what the pick would do with it
    python3 scripts/ranked/matchups.py --write    save it as `power.counter` in ai-decks.json, for the apps' AIDeckPool

A player's deck is five counts (STYLES), an AI deck four (ANSWERS), all read from the card catalogue. The fit is joint_fit's, with one more unknown for
each pairing of a style with an answer: how much better or worse a deck one spread above average in the style does against a deck one spread
above average in the answer, once both decks' own strengths are allowed for. Every unknown is pulled toward zero by WIDTH, the
width that explains the games best, so a pairing the games don't show stays near nothing. Ten seconds, standard library only."""
from __future__ import annotations
import argparse, json, math, statistics, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import deck_power as dp  # noqa: E402
import joint_fit as jf  # noqa: E402

STYLES = ('creatures', 'tokens', 'gear', 'cheap', 'counterspells')
ANSWERS = ('removal', 'wipes', 'counterspells', 'speed')
WIDTH = 0.035
MOST = 2.5  # a deck further out than this counts as this far out: the games hold no such decks
CHOICES = 3  # a countered pick is one of this many
DECKS = dp.RESOURCES / 'ai-decks.json'


def counts(cards) -> dict:
    """`cards`: (quantity, type line, rules text, mana value, roles). The styles are what the apps count too (DeckStyle): plain word
    searches, so three languages can't disagree. The answers use the catalogue's role tags and are only counted here."""
    c = dict.fromkeys((*STYLES, 'removal', 'wipes', 'speed'), 0)
    for quantity, kind, rules, value, roles in cards:
        kind, rules = kind or '', (rules or '').lower()
        if 'Land' in kind:
            continue
        c['creatures'] += quantity * ('Creature' in kind)
        c['tokens'] += quantity * ('creature token' in rules)
        c['gear'] += quantity * ('Equipment' in kind or 'Aura' in kind)
        c['cheap'] += quantity * (value is not None and value <= 2)
        c['counterspells'] += quantity * ('counter target' in rules and 'spell' in rules)
        c['wipes'] += quantity * ('boardWipe' in roles)
        c['removal'] += quantity * ('interaction' in roles and 'boardWipe' not in roles)
    c['speed'] = c['cheap']
    return c


def deck_counts(decks: list[dict], cards: dp.Cards) -> dict:
    row = lambda name, n: (lambda m: (n, m.get('typeLine'), m.get('oracleText'), m.get('manaValue'), m.get('roles') or ()))(cards.card(name))
    return {d['id']: counts(row(name, n) for name, n in d['cards']) for d in decks}


def norms(found: dict, names) -> dict:
    """Mean and spread over the AI's decks."""
    return {n: (statistics.fmean(c[n] for c in found.values()), statistics.pstdev(c[n] for c in found.values()) or 1.0) for n in names}


def far(value: float, norm) -> float:
    return min(max((value - norm[0]) / norm[1], -MOST), MOST)


def fit(rows: list, found: dict, width: float) -> dict:
    """joint_fit's AI-vs-AI fit with the pairings. Both ways round: my style against your answers, less yours against mine."""
    style, answer = norms(found, STYLES), norms(found, ANSWERS)
    s = {d: [far(c[n], style[n]) for n in STYLES] for d, c in found.items()}
    a = {d: [far(c[n], answer[n]) for n in ANSWERS] for d, c in found.items()}
    out = []
    for f, won, lost in rows:
        one = next(k[1] for k, v in f if k[0] == 'deck' and v > 0)
        two = next(k[1] for k, v in f if k[0] == 'deck' and v < 0)
        pairs = tuple(((('pair', p, q), s[one][i] * a[two][j] - s[two][i] * a[one][j]) for i, p in enumerate(STYLES) for j, q in enumerate(ANSWERS)))
        out.append(((*f, *(x for x in pairs if x[1])), won, lost))
    kinds = {'deck': 0.8, 'skill': 1.0, 'mistakes': 0.5, 'seat': 1.0, 'first': 1.0, 'pair': width}
    prior = {k: (0.0, kinds[k[0]]) for f, _, _ in out for k, _ in f}
    prior |= {('pair', p, q): (0.0, width) for p in STYLES for q in ANSWERS}
    return jf.laplace(out, prior)


def block(found: dict, x: dict) -> dict:
    """`power.counter` in ai-decks.json. `against` is in Power points a spread by a spread: positive is harder for the player."""
    style, answer = norms(found, STYLES), norms(found, ANSWERS)
    return {
        'source': 'scripts/ranked/matchups.py --write (docs/RANKED_MODEL.md)',
        'most': MOST,
        'answers': list(ANSWERS),
        'styles': {p: {'mean': round(style[p][0], 2), 'spread': round(style[p][1], 2),
                       'against': [round(-x[('pair', p, q)] / jf.POINT, 3) + 0.0 for q in ANSWERS]} for p in STYLES},
        'decks': {d: [round(far(found[d][q], answer[q]), 2) + 0.0 for q in ANSWERS] for d in sorted(found)},
    }


def harder(counter: dict, player: dict, deck: str) -> float:
    """How much stronger, in Power points, this AI deck plays against a deck with these counts. The apps' DeckPowerData.harder."""
    total = 0.0
    for name in STYLES:  # the same order everywhere, so the sum is the same number
        s = counter['styles'][name]
        lean = min(max((player[name] - s['mean']) / s['spread'], -counter['most']), counter['most'])
        for weight, has in zip(s['against'], counter['decks'].get(deck, [])):
            total += lean * weight * has
    return total


def pick(decks, target: float, cap: int, commander: str | None, recent, closest: int = 3, counter: dict | None = None, player: dict | None = None) -> list:
    """The apps' pick (AIDeckPool.pick) before the roll. `decks`: (id, commander, bracket, Power)."""
    some = [d for d in decks if d[2] <= cap and d[1] != commander]
    some = [d for d in some if d[0] not in recent] or some
    gain = {d[0]: harder(counter, player, d[0]) if counter and player else 0.0 for d in some}
    return sorted(some, key=lambda d: (abs(d[3] - target) - gain[d[0]], d[0]))[:min(closest, CHOICES) if counter and player else closest]


def practice(decks: list[dict], found: dict, counter: dict, power: dict) -> dict:
    """For every AI deck as the player's: how much harder the countered pick is than the usual one a Power higher up, in Power points, averaged
    over the tiers' middles from Gold up."""
    pool = [(d['id'], d['commander'], d['bracket'], power[d['id']]) for d in decks]
    at, out = {d[0]: d[3] for d in pool}, {}
    for d in decks:
        gains, off = [], []
        for target, cap, closest in ((7.5, 3, 3), (8.25, 3, 3), (9.5, 5, 3), (10.0, 5, 5)):  # the aimed Power with the ticket's 1 more
            plain = pick(pool, target, cap, d['commander'], (), closest)
            aimed = pick(pool, target, cap, d['commander'], (), closest, counter, found[d['id']])
            worth = lambda some: statistics.fmean(at[x[0]] + harder(counter, found[d['id']], x[0]) for x in some)
            gains.append(worth(aimed) - worth(plain))
            off.append(statistics.fmean(at[x[0]] for x in aimed) - statistics.fmean(at[x[0]] for x in plain))
        out[d['id']] = statistics.fmean(gains), statistics.fmean(off)
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--write', action='store_true')
    a = p.parse_args()
    decks = dp.load_decks()
    found = deck_counts(decks, dp.Cards())
    rows, _ = jf.ai_rows(set(found))
    result = fit(rows, found, WIDTH)
    counter = block(found, result['x'])
    data = json.loads(DECKS.read_text())
    if a.write:
        data['power']['counter'] = counter
        DECKS.write_text(json.dumps(data, indent=1, ensure_ascii=False) + '\n')
        print(f'wrote power.counter of {DECKS.relative_to(dp.REPO)}')
        return
    print(f"{sum(w + l for _, w, l in rows)} AI games, {len(decks)} decks\n\n| Pull to zero (width) | Log evidence against no pairings |\n|---|---|")
    none = fit(rows, found, 1e-4)['evidence']
    for width in (0.02, 0.035, 0.05, 0.075, 0.1, 0.2):
        print(f"| {width} | {fit(rows, found, width)['evidence'] - none:+.1f} |")
    print('\n| Player\'s deck | AI deck | Log-odds for the player, a spread by a spread | Sigma |\n|---|---|---|---|')
    pairs = [(p_, q, result['x'][('pair', p_, q)], jf.variance(result, {('pair', p_, q): 1.0}) ** 0.5) for p_ in STYLES for q in ANSWERS]
    for p_, q, m, se in sorted(pairs, key=lambda r: -abs(r[2] / r[3])):
        print(f'| more {p_} | more {q} | {m:+.3f} ± {se:.3f} | {m / se:+.1f} |')
    gains = practice(decks, found, counter, data['power']['decks'])
    order = sorted(gains, key=lambda d: -gains[d][0])
    print(f"\nThe pick, if each AI deck were the player's: typically {statistics.median(g for g, _ in gains.values()):.1f} Power harder than the usual pick"
          f" ({statistics.median(g for g, _ in gains.values()) * jf.POINT:.2f} log-odds).\n\n| Deck | Harder by | Its answers' own Power against the usual pick's |\n|---|---|---|")
    for d in order[:8] + order[-3:]:
        print(f'| {d} | {gains[d][0]:+.1f} | {gains[d][1]:+.1f} |')


if __name__ == '__main__':
    main()
