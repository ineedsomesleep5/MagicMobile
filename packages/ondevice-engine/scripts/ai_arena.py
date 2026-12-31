#!/usr/bin/env python3
"""The AI arena on GitHub's machines (.github/workflows/ai-arena.yml, docs/AI_ARENA.md): what to play, what a game needs, and what
came of it.

    ai_arena.py plan                     # shards=<json> from tools/ai-calibration/arena.json
    ai_arena.py classpath                # every file a game needs, for tar
    ai_arena.py report DIR --out ALL.csv # all games in one CSV, and a table a person can read
"""
import argparse, csv, json, math, os, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLAN = ROOT / 'tools/ai-calibration/arena.json'


def plan(path: Path = PLAN) -> list:
    """Each run is split over its shards: the same pairings under another seed, so every machine's games are its own."""
    shards = []
    for run in json.loads(path.read_text())['runs']:
        count = run.get('shards', 1)
        if run.get('everyDeck'):
            # Each machine takes its own decks and plays each against every reference, `perPair` games a pair.
            decks, against = every_deck(), run['against']
            for i in range(count):
                mine = decks[i::count]
                games = sum(d != r for d in mine for r in against) * run['perPair']
                shards.append({'name': f"{run['name']}-{i + 1}",
                               'args': f"{run['args']} --pool {','.join(mine)} --against {','.join(against)} --games {games}"})
            continue
        for i in range(count):
            args = f"{run['args']} --games {run['games'] // count} --seed {run.get('seed', 20261231) + i * 7919}"
            shards.append({'name': f"{run['name']}-{i + 1}", 'args': args})
    if len({s['name'] for s in shards}) != len(shards):
        raise SystemExit('Two shards have one name')
    if not 0 < len(shards) <= 200:
        raise SystemExit(f'{len(shards)} shards: GitHub takes 1 to 256')
    return shards


def every_deck() -> list:
    sys.path.insert(0, str(ROOT / 'scripts'))
    import ai_calibration
    return [d['id'] for d in ai_calibration.ranked_decks()]


def classpath() -> list:
    entries = (ROOT / 'build/runtime-classpath.txt').read_text().strip().split(os.pathsep)
    needed = [str(Path(e).resolve()) for e in entries if Path(e).exists()]
    return sorted(set(needed + [str(ROOT / 'build/runtime-classpath.txt'), str(ROOT / 'build/ai-calibration')]))


def wilson(wins: float, games: int) -> tuple:
    if not games:
        return 0.0, 1.0
    p, z = wins / games, 1.96
    middle, spread = p + z * z / (2 * games), z * math.sqrt(p * (1 - p) / games + z * z / (4 * games * games))
    return (middle - spread) / (1 + z * z / games), (middle + spread) / (1 + z * z / games)


def report(folder: Path, out: Path) -> str:
    rows, bad = [], 0
    for path in sorted(folder.rglob('*.csv')):
        run = path.relative_to(folder).parts[0].removeprefix('games-').rsplit('-', 1)[0]
        for row in csv.DictReader(path.open()):
            if row['end'] not in ('ended', 'turn-limit', 'time-limit'):
                bad += 1
                continue
            rows.append({'run': run, **row})
    if not rows:
        return 'No games were played.'
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with out.open('w', newline='') as stream:
        writer = csv.DictWriter(stream, fields)
        writer.writeheader()
        writer.writerows(rows)
    lines = [f'# AI arena: {len(rows)} games', '', f'{bad} more failed in the harness and are left out.', '',
             '| Run | Skill A | Skill B | Games | A won | 95% | Draws | Turns | Minutes a game |', '|---|---|---|---|---|---|---|---|---|']
    groups = defaultdict(list)
    for r in rows:
        groups[(r['run'], r['skill_a'] + tag(r, 'a'), r['skill_b'] + tag(r, 'b'))].append(r)
    for (run, a, b), games in sorted(groups.items()):
        wins, draws = sum(g['winner'] == 'A' for g in games), sum(g['winner'] == 'draw' for g in games)
        low, high = wilson(wins, len(games) - draws)
        lines.append(f"| {run} | {a} | {b} | {len(games)} | {wins / max(1, len(games) - draws):.0%} | {low:.0%} to {high:.0%} | {draws} | "
                     f"{sum(int(g['turns']) for g in games) / len(games):.1f} | {sum(float(g['seconds']) for g in games) / len(games) / 60:.1f} |")
    decks = defaultdict(lambda: [0, 0])
    for r in rows:
        if r['winner'] in 'AB':
            for side in 'ab':
                decks[r[f'deck_{side}']][0] += r['winner'] == side.upper()
                decks[r[f'deck_{side}']][1] += 1
    lines += ['', '| Deck | Games | Won | 95% |', '|---|---|---|---|']
    for deck, (wins, games) in sorted(decks.items(), key=lambda kv: -kv[1][0] / kv[1][1]):
        low, high = wilson(wins, games)
        lines.append(f'| {deck} | {games} | {wins / games:.0%} | {low:.0%} to {high:.0%} |')
    return '\n'.join(lines)


def tag(row: dict, side: str) -> str:
    extra = [f"{name} {row[key]}" for name, key in (('depth', f'depth_{side}'), ('mistakes', f'mistake_{side}')) if row.get(key)]
    return f" ({', '.join(extra)})" if extra else ''


def main() -> None:
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest='command', required=True)
    sub.add_parser('plan')
    sub.add_parser('classpath')
    r = sub.add_parser('report')
    r.add_argument('folder', type=Path)
    r.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    if a.command == 'plan':
        print('shards=' + json.dumps(plan()))
    elif a.command == 'classpath':
        print('\n'.join(classpath()))
    else:
        print(report(a.folder, a.out))


if __name__ == '__main__':
    main()
