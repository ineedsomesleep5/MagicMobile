#!/usr/bin/env python3
"""SQL for the game's own data (docs/GAME_DATA.md). It prints; somebody with the server's key runs it.

    game_data.py decks                      which AI deck is which: ai_deck_facts and deck_style_norms, after every change to the decks
    game_data.py backfill                   fills game_facts once from player_games, ranked_ai_games and ranked_ai_records
    game_data.py player-decks               the query for the player decks those records hold; save its one value as a JSON file, then
    game_data.py shapes --decks FILE.json   the creatures, tokens, gear, cheap cards and counterspells of those decks, as updates
    game_data.py export                     the query joint_fit.py reads people's games from; save it as docs/cloud/ranked-results/<date>.csv"""
from __future__ import annotations
import argparse, json, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import deck_power as dp  # noqa: E402
import matchups as mu  # noqa: E402


def text(value) -> str:
    return 'null' if value is None else "'" + str(value).replace("'", "''") + "'"


def decks_sql() -> str:
    power = json.loads(mu.DECKS.read_text())['power']
    counter = power['counter']
    if counter['answers'] != list(mu.ANSWERS):
        raise SystemExit('ai-decks.json answers changed: run matchups.py --write')
    rows = [f"  ({text(d['id'])}, {text(d['name'])}, {text(d['commander'])}, {d['bracket']}, {power['decks'].get(d['id'], 'null')}, "
            f"{', '.join(map(str, counter['decks'][d['id']]))})" for d in dp.load_decks()]
    styles = [f"  ({text(n)}, {s['mean']}, {s['spread']})" for n, s in counter['styles'].items()]
    return '\n'.join([
        '-- Printed by scripts/ranked/game_data.py decks. Safe to run again.',
        'insert into public.ai_deck_facts (ai_deck, name, commander, bracket, power, removal, wipes, counterspells, speed) values',
        ',\n'.join(rows),
        'on conflict (ai_deck) do update set name = excluded.name, commander = excluded.commander, bracket = excluded.bracket, power = excluded.power,',
        '  removal = excluded.removal, wipes = excluded.wipes, counterspells = excluded.counterspells, speed = excluded.speed;',
        'insert into public.deck_style_norms (style, mean, spread) values', ',\n'.join(styles),
        'on conflict (style) do update set mean = excluded.mean, spread = excluded.spread;'])


BACKFILL = """-- Printed by scripts/ranked/game_data.py backfill, for after game_data.py decks. Run it once; running it again adds nothing.
-- Games against one AI, from player_games. A ranked one finds its ticket by player, result and time (each ticket and each game once), and
-- the ticket's record, if it was kept, gives the final life totals. What nobody wrote down then stays empty: the app and build,
-- Quick Match's level, who went first, mulligans, how it ended, and the deck's shape until game_data.py shapes.
with near as (
  select g.id as game, r.id as ticket, abs(extract(epoch from r.settled_at - g.played_at)) as apart
    from public.player_games g join public.ranked_ai_games r on r.user_id = g.user_id and r.result = g.result
     and r.settled_at between g.played_at - interval '10 minutes' and g.played_at + interval '10 minutes'
   where g.mode = 'ranked'),
pairs as (
  select n.game, n.ticket from (select *, row_number() over (partition by game order by apart, ticket) as a, row_number() over (partition by ticket order by apart, game) as b from near) n
   where n.a = 1 and n.b = 1),
lives as (
  select k.game_id, max((s->>'life')::int) filter (where s->>'seatId' = seat.human) as human, max((s->>'life')::int) filter (where s->>'seatId' = seat.ai) as ai
    from public.ranked_ai_records k
    cross join lateral (select max(p->>'seatId') filter (where p->>'controller' = 'human') as human, max(p->>'seatId') filter (where p->>'controller' = 'ai') as ai
                          from jsonb_array_elements((k.record->>'setup')::jsonb->'seats') p) seat
    cross join lateral jsonb_array_elements((k.record->>'end')::jsonb->'seats') s
   where k.record->>'setup' is not null and k.record->>'end' is not null
   group by k.game_id)
insert into public.game_facts (user_id, client_id, played_at, source, mode, result, turns, seconds, life, foe_life, ai_deck, ai_power, ai_skill, ai_mistakes, eased,
                               countered, commander, bracket, ticket, tier, checked)
select g.user_id, g.client_id, g.played_at, 'backfill', g.mode, g.result, coalesce(r.turns, g.turns), g.duration_seconds, l.human, coalesce(l.ai, r.ai_life_left),
       d.ai_deck, d.power, r.ai_skill, r.ai_mistakes, r.eased, r.countered, g.commanders[1], r.deck_bracket, r.id,
       -- Older tickets don't name their row: the ladder tier the player stood in then.
       coalesce(r.fair_tier, (select least(public.mm_rank_points_step(x.points_before) / 4, 5) from public.ranked_results x where x.ai_game = r.id limit 1)),
       coalesce(r.settlement = 'counted', false)
  from public.player_games g
  left join pairs p on p.game = g.id
  left join public.ranked_ai_games r on r.id = p.ticket
  left join lives l on l.game_id = r.id
  left join public.ai_deck_facts d on d.name = g.opponents->0->>'name'
 where jsonb_array_length(g.opponents) = 1 and (g.opponents->0->>'ai')::boolean
   and not exists (select 1 from public.game_facts f where f.ticket = r.id)
on conflict (user_id, client_id) do nothing;
"""

PLAYER_DECKS = """select jsonb_agg(jsonb_build_object('ticket', f.ticket, 'cards', (
         select jsonb_agg(jsonb_build_object('name', c->>'name', 'quantity', coalesce((c->>'quantity')::int, (c->>'count')::int, 1)))
           from jsonb_array_elements((k.record->>'setup')::jsonb->'seats') s,
                jsonb_array_elements(coalesce(s->'deck'->'main', '[]'::jsonb) || coalesce(s->'deck'->'commanders', '[]'::jsonb)) c
          where s->>'controller' = 'human')))
  from public.game_facts f join public.ranked_ai_records k on k.game_id = f.ticket where f.creatures is null;
"""

EXPORT = """-- People are numbered, so the file names nobody.
with p as (select user_id, 'player' || dense_rank() over (order by min(played_at), user_id) as label from public.game_facts group by user_id)
select p.label as player, f.mode, coalesce(f.commander, '?') as human_commander, d.name as ai_deck, f.ai_skill, f.ai_mistakes,
       count(*) filter (where f.result = 'win') as human_wins, count(*) filter (where f.result = 'loss') as ai_wins, count(*) filter (where f.result = 'draw') as draws
  from public.game_facts f join p using (user_id) join public.ai_deck_facts d using (ai_deck)
 where f.opponents = 1 and not f.against_person
 group by 1, 2, 3, 4, 5, 6 order by 1, 2, 3, 4, 5, 6;
"""


def shapes_sql(decks: list[dict]) -> str:
    """One update a deck, from the same counts the apps make. A card the catalogue doesn't know counts as nothing, as in the apps."""
    cards, rows, unknown = dp.Cards(), [], set()
    for deck in decks:
        found = []
        for c in deck['cards'] or []:
            try:
                m = cards.card(c['name'])
            except SystemExit:
                unknown.add(c['name'])
                continue
            found.append((c['quantity'], m.get('typeLine'), m.get('oracleText'), m.get('manaValue'), ()))
        n = mu.counts(found)
        rows.append(f"  ({text(deck['ticket'])}::uuid, {', '.join(str(n[s]) for s in mu.STYLES)})")
    if unknown:
        print(f'{len(unknown)} cards are not in the catalogue: {", ".join(sorted(unknown)[:10])}', file=sys.stderr)
    return (f"update public.game_facts f set {', '.join(f'{s} = v.{s}' for s in mu.STYLES)}\n  from (values\n" + ',\n'.join(rows)
            + f"\n) v(ticket, {', '.join(mu.STYLES)}) where f.ticket = v.ticket;")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('command', choices=['decks', 'backfill', 'player-decks', 'shapes', 'export'])
    p.add_argument('--decks', type=Path)
    a = p.parse_args()
    if a.command == 'shapes':
        if not a.decks:
            p.error('shapes needs --decks')
        print(shapes_sql(json.loads(a.decks.read_text()) or []))
    else:
        print({'decks': decks_sql, 'backfill': lambda: BACKFILL, 'player-decks': lambda: PLAYER_DECKS, 'export': lambda: EXPORT}[a.command](), end='')


if __name__ == '__main__':
    main()
