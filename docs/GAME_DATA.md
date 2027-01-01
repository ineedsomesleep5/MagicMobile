# Game data

What a finished game tells the server, so Ranked, Quick Match and the AI's decks can be tuned from real games. Caleb, 2026-12-31: "i need a lot of game data in the
game so that it can handle decisions like this, so the game setup and ranked system and quick match also can be optimized better over time".

**Nothing here is live.** The server part waits in `supabase/pending/`, the apps send nothing until the switch `gameFacts` is on, and it may not go on before the
privacy page that describes it is.

## One row a game: `game_facts`

Every finished game, any mode, won or lost, about 300 bytes. Sent by the app the way it sends the game for the profile (`GameUploader`: tried again until the server
has it), or filled in once from older games (`source = 'backfill'`).

| Field | What | Why: the decision it feeds |
|---|---|---|
| `platform`, `build` | iPhone, Android or web, and the build | was it a release that changed the numbers? |
| `mode`, `level` | Ranked, Quick or custom; Quick Match's Easy, Medium, Hard | each is tuned apart |
| `result`, `turns`, `seconds` | | win rates; which decks end games too fast or never |
| `went_first`, `mulligans` | | is going first worth too much? do decks lose to their own hands? |
| `ended` | combat, drain, commander, poison, decked, effect, conceded, left | giving up early is a sign of an unfair or dull opponent, which a win rate hides |
| `life`, `foe_life` | at the end | was it close? |
| `opponents`, `against_person` | | only one-on-one games against the AI tune anything |
| `ai_deck`, `deck_file`, `ai_power` | the AI's deck, its file's revision and its Power | does a deck play as its Power says? |
| `ai_skill`, `ai_mistakes` | | what a skill step is worth against people |
| `eased`, `countered` | the ticket after two losses, or after fast wins | do those rules work? |
| `commander`, `bracket` | the player's deck | which commanders are too strong or can't win |
| `creatures`, `tokens`, `gear`, `cheap`, `counterspells` | how many of each the deck holds | which AI decks answer which player decks |
| `ticket`, `tier`, `checked` | the ranked ticket, its row in the tuning table, and whether the server checked the result | then the AI's numbers are the server's own |

How it ended is read from the last board: the loser's poison, commander damage, life and library in that order. "Combat" means the game stopped in a combat step, so a
drain on an attack counts as combat. "Effect" is what is left over. A game left through the menu is only recorded in Ranked, as before.

**Who can read it:** nobody through the apps, not even the player. Only the SQL editor and the server's key. **How long:** a player's newest 2,000 games, gone with the
profile. **What keeps it clean:** the server takes only the names above, drops any value out of bounds, and takes 100 games an hour a player.

The full record of a ranked game against the AI (`ranked_ai_records`: both decks, every choice) is kept for every win, as before, and with `gameFacts` on for a player's
newest 20 losses. The apps already sent losses; the server threw them away.

## Reading it

```sql
select * from public.game_facts_by_place order by mode, place;              -- win rate by tier and by Quick Match level, going first and second
select * from public.game_facts_by_ai_deck where games >= 30 order by won;  -- by AI deck; `low` to `high` holds the true rate 95 times in 100
select * from public.game_facts_by_shape order by games desc;               -- what the player's deck leans on against what the AI's deck has most of
select * from public.game_facts_endings order by mode, games desc;          -- how games end
```

A small number says little: 30 games give a win rate ±18 points, 200 give ±7. And strong players meet the hard decks, so a plain win rate by deck misleads.
`joint_fit.py` allows for who was playing. Feed it a new export:

```bash
python3 scripts/ranked/game_data.py export    # prints the query; players are numbered, no names
# save its answer as docs/cloud/ranked-results/<date>.csv, remove the older file and docs/cloud/ranked-live/deck-totals-*.csv
python3 scripts/ranked/joint_fit.py fit
```

## The weekly step: `mm_tune`

One function for Ranked (`ranked_fair_tuning`) and Quick Match (`quick_fair_tuning`). It moves the AI's Power half of the way to the win rate wanted.

| Quick Match | Power now | AI skill | People should win |
|---|---|---|---|
| Easy | 3.5 | 2 | 75% |
| Medium | 5.5 | 3 | 60% |
| Hard | 7.5 | 5 | 45% |

The targets are my proposal; `update public.quick_fair_tuning set target = 0.70 where level = 'easy'` changes one. With the switch `quickFair` on, the app config carries the
levels and the apps use them instead of their own.

```sql
select * from public.mm_tune(false);                       -- what it would do, and why not where it wouldn't
select * from public.mm_tune(true);                        -- do it (only with the switch autoTune on)
select * from public.tuning_steps order by id desc;        -- every change: games, players, result, before and after
update public.tuning_steps set released = true where id = (select max(id) from public.tuning_steps where what = 'quick' and key = 'hard');  -- start a stopped row again
```

| Guard | |
|---|---|
| 200 games of the last seven days, from 10 players or more | `few games` |
| a player counts with their newest 30 games a row | nobody tunes the game for everyone |
| one Power at most, once in six days | `this week` |
| games made harder on purpose (`countered`) are left out | |
| Bronze to Mythic and Easy to Hard stay in order | `lifted` |
| two steps in a row left the result further off than before | `stopped`, until somebody looks |

**Ranked reads the server's own tickets, not `game_facts`.** They cover every app version, they exist while `gameFacts` is off, and a modified app can't invent them. Quick
Match has no tickets, so it reads `game_facts`; the 30-game limit and the 10 players keep one liar from moving it far.

**With today's handful of players it will answer `few games` everywhere.** That is right: they can't tune it for a crowd.

**Running it by itself.** Calling it daily is safe, because each row moves at most once in six days. Not installed; pick one when `mm_tune(false)` has looked right for a few weeks:

1. `pg_cron`, if it is enabled for the news anyway (docs/NEWS.md): `select cron.schedule('tune', '23 5 * * 1', 'select public.mm_tune(true)');`. Recommended: nothing new to keep secret.
2. A scheduled job that calls `rpc/mm_tune` with the server's key (the function is granted to `service_role`).

`autoTune` off stops it at once, whatever calls it.

## Switching it on

| Step | |
|---|---|
| 1 | Publish `apps/site/public/privacy/index.html` from this branch, with the date it goes live. |
| 2 | Apply `ranked_counter.sql`, then `game_facts.sql`, then `ai_deck_facts.sql`. All switches are off. |
| 3 | Run `python3 scripts/ranked/game_data.py backfill` and its SQL, then `player-decks` and `shapes` for the deck counts. |
| 4 | Turn on `gameFacts`. Apps older than this branch send nothing. |
| 5 | Turn on `quickFair`: the same numbers as before, now from the server. |
| 6 | Look at `mm_tune(false)` weekly. Turn on `autoTune` when it makes sense. |

```sql
update public.app_settings set value = value || '{"gameFacts": true}', updated_at = now() where key = 'switches';
```

After every change to the AI decks: `matchups.py --write`, then `game_data.py decks` and its SQL.

**Room.** A row is small: a million games are about 400 MB with indexes. The full records are not: tens of kilobytes each, kept for every win. At a crowd's
pace they fill the database first. Before the promotion, keep only a player's newest 50 or so; the facts stay.

## Where

| | |
|---|---|
| Server | `supabase/pending/game_facts.sql`, `ai_deck_facts.sql`; tests `supabase/tests/game_facts.sql`, `game_facts_backfill.sql` (`npm run test:ranked --prefix supabase/tests`) |
| iPhone, Android, web | `GameFacts` and `GameWatch` in `Ranked/GameUploader.swift`, `GameUploader.kt`, `core/gameFacts.ts`; shared cases `parity/game-facts-cases.json` |
| Tools | `scripts/ranked/game_data.py`, `joint_fit.py`, `matchups.py` |
