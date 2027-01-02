# Server controls

What changes on the server (Supabase project `pbspondpyvrjcnvwhtim`) without an app build, and how. Every change here is
live for iOS, Android and the web at once. Run the SQL in the Supabase SQL editor or through the Supabase connector.

## The app config (`mm_app_config`, 2026-10-27)

Every app reads it at launch once the profile is ready and keeps the last copy, so it applies offline too. Apps from
before TestFlight 64 / Android 42 don't read it.

| Key | What it does | Example |
| --- | --- | --- |
| `notice` | A banner on the main menu, shown once per `id` until the player closes it. `platforms` limits it to `ios`, `android`, `web`; `maxBuild` shows it only to builds at or below a number (to ask older builds to update). `null` shows nothing. | below |
| `event` | The Home event card with a live countdown (web and iOS, 2026-12-03; migration `20261203130000_table_browser.sql`). The card needs `id`, `title` and `ends` (ISO time, in the future). It can also take `kicker` (default "Event"), `starts` (shows "Starts in" until then) and `play` (`quick`, `ranked`, `draft` or `custom`: what the card opens). Malformed or ended events are dropped by the server. With no event, the card counts down to the next double XP weekend while `doubleWeekends` is on. | below |
| `name_fixes` | Deck-import name fixes: the name a deck site sends → the app's card name. Used only when that card is in the app's catalogue, after the app's own matching (exact name, plain letters, front of a two-part name). | `{"Some Archidekt Name": "Engine Name"}` |
| `ai_decks` | A newer AI deck file for each card catalogue, so decks and their Power change without a build. Apps from TestFlight 73 / Android 51 read it. See below. `{}` sends every app back to its own decks. | `{"<catalogue hash>": {"revision": 2, "url": "https://...", "sha256": "..."}}` |
| `switches` | Turns newer features off without a build. A switch that isn't named is on, except `voiceChat`. `leaveVote`: the vote to go on without a player who is away (a player who leaves is still conceded). `stackAutoTuck`: the stack card tucking itself while you pick a target. `voiceChat`: the mic at online tables (docs/VOICE_CHAT.md), off unless named on. `worldMotion`, `worldMotionHalf`, `worldMotionTest`: how much Arena worlds move, below. `doubleWeekends` (web 2026-12-01, iOS and the pass trophy 2026-12-03): Saturday and Sunday games count twice on the season pass. `webFunnel` (web): new-visitor steps, off until named on (Web drop-off, below). `rankedFair`, `rankedWiden`, `rankedUnderdogToGold`, `rankedCounter`: ranked opponents (docs/RANKED_MODEL.md). `gameFacts`, `quickFair`, `autoTune`: what each game says, Quick Match's levels from the server, and the weekly step (docs/GAME_DATA.md). These seven are off until named on. | `{"leaveVote": true, "stackAutoTuck": true, "voiceChat": true}` (voice on since 2026-10-27) |

```sql
-- A notice for iPhones on build 63 or older and Android on 41 or older.
update public.app_settings set value = '{"id": "update-64", "text": "Update to the newest build for the new table rules.",
  "platforms": ["ios", "android"], "maxBuild": {"ios": 63, "android": 41}}', updated_at = now() where key = 'notice';
-- No notice.
update public.app_settings set value = 'null', updated_at = now() where key = 'notice';
-- A name fix (merge into what is there).
update public.app_settings set value = value || '{"Name A Site Sends": "App Card Name"}', updated_at = now() where key = 'name_fixes';
-- Turn the table vote off.
update public.app_settings set value = value || '{"leaveVote": false}', updated_at = now() where key = 'switches';
-- A draft weekend on the Home event card (insert once, then update).
insert into public.app_settings(key, value) values ('event', '{"id": "draft-weekend-1", "kicker": "Event", "title": "Draft Weekend",
  "starts": "2026-12-12T00:00:00Z", "ends": "2026-12-14T23:59:00Z", "play": "draft"}')
  on conflict (key) do update set value = excluded.value, updated_at = now();
-- No event card (back to the double XP weekend countdown).
delete from public.app_settings where key = 'event';
-- What an app sees.
select public.mm_app_config('ios', 63);
```

A notice's `id` decides whether players who closed it see it again: give a new notice a new id.

## AI decks and their Power

Change the decks with `scripts/ranked/build_ai_decks.py` or the ratings with `deck_power.py rate --write`, then:

```bash
python3 scripts/ranked/publish_ai_decks.py --upload
```

It checks the file (every card in the catalogue, every shipped deck still there), raises `revision`, puts the file on a
GitHub release and prints the SQL to run. Commit the raised revision and redeploy the web, which bundles the file.

A phone downloads the file at launch once the profile is ready, checks its SHA-256 and shape, and plays with it from the
next launch. It ignores a bad file and keeps the decks it has. It drops its copy when the server names none, or when an
app update ships the same revision or a newer one. To undo a publish, set `ai_decks` to `{}`. A deck can't be removed
once shipped, because saved games name it: drop its Power instead and Ranked and Quick Match stop picking it.

`power.rankedClosest` in the file sets how many decks each tier picks among (Mythic 5, the rest 3; `closest` in each
tier of `deck-power-weights.json`). A new card catalogue needs its own entry, so an engine release still ships its own
file.

## Awards

Medals on a player's profile (tables `awards`, `player_awards`; apps from TestFlight 73 / Android 51 and the web). An award
is a row and its art a URL, so a new one needs no build. An unseen award opens with a ceremony on the menu, once across a
player's devices, then sits on their profile. A profile that can't be opened doesn't show its awards.

| Column | What it does |
| --- | --- |
| `id` | Lowercase letters, numbers, dashes. Don't reuse one. |
| `name`, `description` | What the medal says (40 and 160 characters). |
| `image_url` | https only: a square transparent PNG, about 512 px. Without it, or if it can't load, a star medal in `tint`. |
| `tint` | `#RRGGBB`: the glow, the name's colour and the star medal. |
| `rarity` | 1 plain, 2 a soft glow, 3 a strong glow and a gold ring. |
| `title` | Optional. The player's title, shown everywhere titles show, even on old apps. It replaces the title they picked; the highest rarity wins, then the oldest. |
| `rule` | Optional. Hands it out by itself as ranked standings move: `{"kind": "peak_step", "step": 20}`, `{"kind": "season_wins", "count": 100}` or `{"kind": "win_streak", "count": 10}`; add `"first": 1` to stop after that many players. Steps: Diamond 16, Mythic 20. Another kind needs a migration. |
| `active` | `false` hides it everywhere and keeps who earned it. |

Art goes in `design/awards/` on `main`, then `https://raw.githubusercontent.com/ineedsomesleep5/MagicMobile/main/design/awards/<name>.png`. Run `scripts/brand/award_small.sh` first: it
makes the 192 px copy in `design/awards/small/` that shelves show, about 25 KB against 500. The rows keep the big URL, and apps from TestFlight 79 / Android 56 find the small copy from it, falling
back to the big one.

Those apps keep badges on the phone: they fill them in after launch, ask the server again at most every six hours, and download a file again only if it changed, so a replaced file reaches
them within six hours of their next launch.

```sql
-- A new award with a rule, then give it to everyone who has already earned it, in the order they did.
insert into public.awards (id, name, description, tint, rarity, rule)
values ('first-gold', 'First to Gold', 'The first player ever to reach Gold.', '#FFCC5C', 2, '{"kind": "peak_step", "step": 8, "first": 1}');
select public.mm_awards_backfill('first-gold');
-- By hand. The note shows under the description.
select public.mm_award_give('PlayerName', 'season-1-champion', 'October 2026');
-- New art, a new word: every app has it on its next read.
update public.awards set image_url = 'https://...', description = '...' where id = 'first-mythic';
-- Take one back. A title it gave stays until the player's app next publishes, so clear it.
delete from public.player_awards where award_id = 'mythic' and user_id = (select id from public.profiles where username = 'PlayerName');
update public.ranked_profiles set title = null where user_id = (select id from public.profiles where username = 'PlayerName');
```

### Trophies

A trophy is an award with `shelf` set. It stands on the profile's Trophies shelf after the built-in coins, dark until earned, and
`shelf_order` places it (lower first). It opens with the same ceremony, and needs no build (the shelf itself needs TestFlight 77 /
Android 54). A plain award stays in the Awards row, and an old app shows every trophy there once earned.

The 13 built-in coins load their art the same way, from `design/awards/classic-<id>.png` on `main`, with the brass coin as the fallback. Replacing a file there changes the art with no build. Whether they're earned is still worked out on the device.

Rules for trophies run after every game a player reports, ranked or not, as well as when standings move:

| Rule | Earned by |
| --- | --- |
| `{"kind": "games", "count": 10}` | That many games matching its filters. |
| `{"kind": "commanders", "count": 5}` | Winning with that many different commanders. |
| `{"kind": "placement_wins", "count": 5}` | That many placement wins in one season. |
| `{"kind": "pass_xp", "count": 100, "from": "2026-11-01T00:00:00Z", "to": "2027-02-01T00:00:00Z"}` | That much season pass XP from games in [`from`, `to`): 2 a win, 1 otherwise, twice that Friday 12:00 to Monday 12:00 UTC while the `doubleWeekends` switch is on. |

Each season gets its own pass trophy (`pass-<season>`, the season's first month). The next one, before February 1, 2027:

```sql
insert into public.awards (id, name, description, image_url, tint, rarity, rule, shelf, shelf_order)
values ('pass-2027-02', '<Season> Pass', 'Reach 100 XP on the <Season> season pass.',
        'https://raw.githubusercontent.com/ineedsomesleep5/MagicMobile/main/design/awards/pass-2027-02.png', '#E8B955', 3,
        '{"kind": "pass_xp", "count": 100, "from": "2027-02-01T00:00:00Z", "to": "2027-05-01T00:00:00Z"}', true, 6);
```

Turning `doubleWeekends` off stops double XP in the apps and in the trophy's count at once.

### Season pass (live 2027-01-01, `20270102051747_season_pass_server.sql`)

The server counts each player's pass XP from their saved games (`mm_award_pass_xp`, the trophy's rule) and adds what was given by
hand (`pass_grants`, one row a player and season). The iPhone app (TestFlight 95) asks for it with the awards (`mm_my_pass`) and shows
whichever is higher, its own count or the server's, so a new phone finds the pass and the looks it gave again. An older app ignores it.

```sql
select public.mm_pass_grant('<username>', 100, 'why');               -- this season; returns the player's XP now
select public.mm_pass_grant('<username>', 20, 'why', '2027-02');     -- another season; a second gift for a season replaces the first
```

It gives the season's trophy at once when the XP reaches it. Only the server can call it. Caleb has 46 on top of 54 (2026-11), for every look.

Filters for `games`, all optional: `mode` (`quick`, `ranked`, `casual`), `result` (`win`, `loss`, `draw`), `maxTurns`, `minTurns`,
`maxSeconds`, `minColors`, `human` (`true` for games against people only).

```sql
-- Art first, on main. Then the row, then give it to everyone who has already earned it.
insert into public.awards (id, name, description, image_url, tint, rarity, rule, shelf, shelf_order)
values ('quick-draw', 'Quick Draw', 'Win a game by turn 6.', 'https://raw.githubusercontent.com/ineedsomesleep5/MagicMobile/main/design/awards/quick-draw.png',
        '#FFE36B', 3, '{"kind": "games", "count": 1, "result": "win", "maxTurns": 6}', true, 170);
select public.mm_awards_backfill('quick-draw');
-- Backfilled players get the ceremony on their next launch. To skip it for a trophy they earned long ago:
update public.player_awards set seen_at = now() where award_id = 'quick-draw' and seen_at is null;
```

## Heat reports

Every game of a minute or more on an iPhone or Android phone sends one row to `game_heat` once it ends, on the terms a game record goes up: when the
app is open and online, retried until the server has it, once each. A game the app never got to end (heat, memory, a force quit) goes up to its last
saved minute, marked `interrupted`. Apps from TestFlight 79 / Android 56 send them. The web can't read heat, so it sends none.

Each row has the platform, build, phone model, system version, mode, AI skill, board, table, motion and effects, then `stats`:

| Number | What it is |
| --- | --- |
| `minutes`, `turns` | Time the app was awake for the game, and turns. |
| `hottest`, `startThermal` | 0 nominal, 1 fair, 2 serious, 3 critical. iPhones say only this, never degrees. |
| `warmMinutes`, `hotMinutes` | Minutes at fair or above, and at serious or above. |
| `secondsToWarm`, `secondsToHot` | Awake seconds until the first reading at that level. |
| `cpu`, `cpuBoard`, `cpuUpdates`, `cpuAI` | Percent of one core: all of it, the main thread, the rest, and the engine's `AI-` search threads. |
| `slowFrames` | Percent of frames late, timed three seconds a minute while the board is awake. |
| `batteryUsed` | Percent, left out on a charger. iPhones report it in 5% steps. |
| `tempStart`, `tempPeak` | The battery's °C, Android only. |
| `peakMB`, `lowestHeadroomMB`, `memoryWarnings` | Memory. |
| `charging`, `lowPower`, `interrupted` | Flags. |

The graphics chip isn't measured: no phone says how much it works for one app. A world's cost shows in heat, not in `cpu`. Compare tables, or use the test below.

Only the database reads the table: no RLS policy, no grants. Read `game_heat_summary` first. It keeps real games (three minutes or more, not charging, not already
serious at the start) by build, table and motion.

```sql
select * from public.game_heat_summary order by build desc, serious_pct desc;
-- By phone.
select device, count(*), round(avg((stats ->> 'cpu')::numeric)) as cpu,
       count(*) filter (where (stats ->> 'hottest')::numeric >= 2) as serious
  from public.game_heat where build >= 79 group by device order by count(*) desc;
```

### World motion

Three switches change how much a world moves, with no build (iOS, since Android and the web have no moving worlds):

| Switch | Does |
| --- | --- |
| `worldMotion: false` | Stills every world. |
| `worldMotionHalf: true` | Runs them at the rate a hot phone uses, half. |
| `worldMotionTest: true` | Stills the world in half of all games, chosen from the match ID. |

`worldMotionTest` is the clean answer to whether motion heats phones: same players, same tables, and the summary splits `full` from `off`. Leave it on for a day or two
of games, then turn it off.

```sql
update public.app_settings set value = value || '{"worldMotionTest": true}', updated_at = now() where key = 'switches';
-- Off again: drop the name rather than setting it false.
update public.app_settings set value = value - 'worldMotionTest', updated_at = now() where key = 'switches';
```

## Feedback

Players send a bug or a feature idea from Options (Send feedback) and from About, on iOS, Android and the web.
`mm_send_feedback` stores it in `feedback`. The apps cannot read the table: no policy, and anon and authenticated have no
privileges. A player needs the anonymous account every install makes once it has been online. A username is not required.
Someone with no session yet is refused (`not_signed_in`), the same as a freeze report. Five notes an hour, 4,000 characters,
and the contact is optional and at most 120. The row is the note, the contact, the platform, the version, the build and the
device. Deck lists are not stored.

Apply `supabase/migrations/20261117180000_feedback.sql` in the SQL editor when you want notes to start arriving. Until then
the apps say feedback isn't on the server yet.

### Monday check-in (read only)

Use the SQL editor, which runs as the database owner, or call the summary as `service_role`. Do not grant `authenticated` or
`anon` any read. `mm_feedback_summary` is already revoked from those roles.

```sql
-- Last seven days: counts by kind, platform and version, then the newest 40 notes.
select public.mm_feedback_summary();
-- A chosen window. p_since is the start.
select public.mm_feedback_summary(now() - interval '7 days');
```

The same numbers, as SQL, if you are reading as the owner:

```sql
select kind, platform, app_version, count(*) as n
  from public.feedback
 where created_at >= now() - interval '7 days'
 group by kind, platform, app_version
 order by n desc, kind, platform, app_version;

select created_at, kind, platform, app_version, build, device, contact, message
  from public.feedback
 where created_at >= now() - interval '7 days'
 order by created_at desc
 limit 40;
```

A separate read-only role, if you want one that is not `service_role` and not a client role. It has no login until you give
it one, and it is never granted to the app:

```sql
create role feedback_reader nologin;
grant usage on schema public to feedback_reader;
grant select on public.feedback to feedback_reader;
-- Then, in a session that may set the role:
set role feedback_reader;
select kind, platform, app_version, count(*) from public.feedback
 where created_at >= now() - interval '7 days' group by 1, 2, 3;
```

## Web drop-off (`web_funnel`, built 2026-12-01, not live)

How far new browser visitors get: each browser that arrives without a profile name sends each step once (`landed`,
`engine_ready`, `play_pressed`, `game_started`, `turn_three`, `game_finished`, `named`, `second_game`), keyed by its anonymous
account, with where it came from on the first step (`deck` for a website deck page, `site`, `direct`, `other`). No device,
place or address. The web sends nothing while the `webFunnel` switch is off, and the migration adds it off.

To turn it on: apply `supabase/migrations/20261202120000_web_funnel.sql`, add a line about it to the privacy page
(`apps/site/public/privacy/index.html`, "The browser game tells MagicMobile's own database how far a new visitor gets..."),
then:

```sql
update public.app_settings set value = value || '{"webFunnel": true}', updated_at = now() where key = 'switches';
```

The report, last 30 days by entry:

```sql
select l.entry, f.step, count(*) as visitors
  from public.web_funnel f join public.web_funnel l on l.user_id = f.user_id and l.step = 'landed'
 where l.created_at > now() - interval '30 days'
 group by 1, 2
 order by 1, array_position(array['landed','engine_ready','play_pressed','game_started','turn_three','game_finished','named','second_game'], f.step);
```

## Voice chat

The `agora-token` edge function mints voice tokens; it needs the Supabase secret `AGORA_APP_CERTIFICATE` (Caleb sets it in
Edge Functions → Secrets). Then `voiceChat: true` in the switches turns the mic on for builds that have it
(docs/VOICE_CHAT.md).

## Ranked

- **AI difficulty per tier**: `ranked_ai_tuning` (deck Power band, mistake % by division, and `ai_skill`: null keeps the
  ladder's skill, Diamond is 6 since 2026-10-29); docs/DECK_POWER.md has the SQL.
  Apps from TestFlight 63 / Android 41 and the web follow it.
- **Ladder rules** (pips per win and loss, the crushing-loss threshold, tier floors), **seasons** (`mm_season_for`), the
  **ranked AI win check** (turn minimums) and **rate limits** are SQL functions: a migration changes them for everyone.
- **Fixing a game by hand** (crediting a win the server held back, backfilling a missing game in `player_games`): SQL, as
  on 2026-10-26 for 254DADDY's wins and the Kudo games.
- **Leaderboard** contents and order (`mm_ranked_leaderboard`): streaks, the season's end and last season's champions
  come from the server.
- **Trust (built 2026-12-01, not live)**: `supabase/migrations/20261202130000_ranked_trust.sql`. The underdog pip uses
  the higher of the claimed bracket and the bracket the win's game record shows (`ranked_bracket_cards`,
  `ranked_bracket_combos`, kept in step with `commander-brackets.json`), and a ranked game the app marked begun
  (`mm_ranked_ai_begin`; the web from this change, the phones once they call it) with no result 30 minutes on counts as
  a crushing loss at the player's next ranked start (`settlement = 'abandoned'`). Late tickets are never begun, so they
  never count. Apply it whenever; apps that don't call `mm_ranked_ai_begin` are unaffected.

## News (built 2026-12-31, not live)

Hide, pin or add an item, or switch a source off: `docs/NEWS.md`.

## Table browser (2026-12-03, web and iOS)

The Play panel's Tables tab (after Caleb's Manafold screenshots, in our own look) shows how many players are online and
a card for each public game table or draft room with a seat open: its host, who sits there, the open seats, the
bracket, the house rules, how long it has waited, and Join. Host a table opens its own page (on Android and the web still the blade beside the list): 2–4 players, Public or
code only, and house rules. Migration: `20261203130000_table_browser.sql`. Test: `supabase/tests/table_browser.sql`, run by
`verify-ranked.mjs`.

- **Listing.** A host who makes a room Public lists it with `mm_table_publish(code, kind, seats, open_seats, bracket,
  rules, players)`. `players` are the other seated players' names (at most 3); the lobby shows only names that are
  real usernames. `listed_at` keeps the time a code was first listed, so the lobby's `since` (seconds waiting) survives
  the 30 s refreshes. It sends this again every 30 s while seats are open, and calls `mm_table_unpublish()` when the room starts,
  fills, closes or goes back to code only.
- **What the lobby shows.** `mm_lobby()` returns:
  - players seen in the last 2 minutes (the heartbeat writes `presence` every 45 s);
  - up to 40 listings that were updated in the last 90 s, have a seat open and aren't the caller's own.

  A closed browser or a sleeping phone drops off the list by itself.
- **Terms (2026-12-30, `20261230180000_table_tags.sql`).** The host also sends `tags` (a fixed list: casual, highPower,
  cedh, precons, newPlayers, noRush, voice), the lowest and highest deck bracket the table takes, and their commander's
  name, which the lobby only looks up for the table's art. The joiner's app checks the deck against the brackets and
  "Precons only", when joining and again at Ready. It is a check in the app: someone typing the code into an older build
  can still bring any deck. Those arguments have defaults, so older builds publish as before. `mm_table_publish` must stay
  one function: PostgREST can't choose between two that both fit an older build's call.
- **Waiting (iOS).** A host can play the AI while seats fill. The table stays open on the relay and stays listed; when the
  last seat is taken the game shows "Your table is full" with the way back to it.
- **Rules.**
  - Only players with a username can list a table.
  - One listing per player.
  - `rules` are house-rule ids from the draft's six.
  - `open_tables` can't be read directly. Every call needs a signed-in player.

```sql
-- What is listed right now.
select t.code, t.kind, t.seats, t.open_seats, t.rules, p.username, t.updated_at
  from public.open_tables t join public.profiles p on p.id = t.host_id order by t.updated_at desc;
-- Take a listing down (a bad name, say).
delete from public.open_tables where code = 'ABC234';
```

## Social

Profiles, friends, friend challenges, messages, blocks and reports, profile privacy and game history are Supabase RPCs
(docs/RANKED.md, the social migrations).

## Not on the server

Anything on a screen's layout, the card catalogue (which cards exist and their names), the XMage engine and the AI's
play ship inside the apps: they need a build (and the engine its own release).
The web app and the website deploy any time (Vercel).
