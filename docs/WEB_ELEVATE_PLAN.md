# Web and website polish: what is left (handoff, 2026-12-01)

Caleb's bar for the web app and the website is MTG Arena and Manafold; the iPhone app is the starting line, not the bar.
Everything below continues PR 291 (`claude/web-elevate`). Read `docs/BOARD_FX_ROADMAP.md` row 19 and its last two log
entries first, then `docs/LESSONS.md` "Website" (the 2026-12-01 entries).

## How to look at your work

- `web-live` (`.claude/launch.json`, port 5175) serves the real engine from `apps/web/.vercel-deploy/engine`. A fresh visit
  shows the name screen with Play now; `?debug` skips it in development.
- `?preview=<fixture>&table=<slug>` shows a recorded game with no engine. Fixtures: 2p-attackers, 2p-battlefield, 2p-combat,
  2p-mana, 2p-priority, 2p-stack. Reaching the board takes clicks (Quick Match, Custom, Online table, Set Up Table, code
  ABC234, Join Table, Ready up, Roll D20): script them.
- In development `window.mmVfx.play([...])` plays sample effects, `window.mmWorld.react({kind})` plays a world reaction and
  `window.__mm.table.concede()` ends a game.
- A real game through the board: `zsh scripts/dev/heavy.sh "web autoplay" -- node apps/web/scripts/play.mjs --url
  "http://127.0.0.1:5175/?debug" --me token-triumph --ai grave-danger --games 1 --turns 12 --out <dir>`.
- Judge at 1920 x 1080, 1440 x 900 and 1366 x 768 (`resize_window`), never at the Browser pane's own small square.
- `site` (port 5190) runs the website.

## 1. Website (apps/site): items 1 to 3 done on 2026-12-01 (Play now, the Worlds cut, quarterly seasons)

The site is Caleb's chosen design (the Hall and the cuts). Keep it; add to it.

1. **Play now in the hero.** Under the hero's fact line, one orange pill: "Play now" to `releases.web.url` on a desktop,
   the visitor's own platform on a phone (`mine` in `main.tsx`). Today the only way in is the small pill in the bar.
2. **A "Worlds." cut after "Attack."** Four real board screenshots are ready in `public/site/shots/world-{volcano,
   radio-night,halloween,utopia}.webp` (1760 x 810, taken from the new three.js board). Show them as one screen that
   crossfades through the four, with the word "Worlds." and a short fact. Follow the existing `cut cut--shot` markup, give
   each image real alt text, and stop the crossfade under Reduced Motion.
3. **Stale facts.** Ranked says "A new season every month": seasons are quarterly. Check every exhibit's points against the
   app as it is now.
4. Later, and only with Caleb's go-ahead: public precon pages, a trailer, making the web app indexable (`noindex` is in
   `apps/web/index.html` on purpose).

## 2. Board (apps/web/src/ui/arena)

1. **Cast plate, shipped and seen in a live game** (`Moments.tsx`; real names and states were right): under the stack card, who is casting and each player's state.
   Still to do: check it in a live game (in the fixture the caster wasn't matched to a player, so the kicker read
   "Opponent" and the caster's row read "Waiting"); make sure it never covers the stack's tuck tab or the phase track on
   a 440-point board; hide it while a target arc is being read if it collides.
2. **Action strip, shipped and seen in a live game**, now in the top-left corner with short wording (`stripText`): the opponent's latest log line under their hand for 3.6 s. See it
   in a live game; make sure it doesn't sit on the caption or the turn banner (`Y(ARENA.captionY)`), and that it stays
   quiet during a combo loop (`session.state.comboRun`).
3. **Unseen so far:** the victory version of `world/ResultFx.tsx`, the commander foil on a tile, the fade-in on entering a
   game. Win a game with the driver (or pass a fake winner in development) and look at each.
4. **Effects in real play.** One game ran clean, but nobody has judged whether spell sigils are too big or too frequent
   over ten turns. Watch a game at Standard speed; tune `BoardVfx.ts` sizes and alphas, not the scheduler's times.
5. **World sounds.** iOS plays a sound bed per world; the web's worlds are silent. Find how iOS names them
   (`ArenaWorldLife.swift`, "sound") and whether the files are already in `apps/web/public/generated/audio`; play through
   `gameAudio` and respect its mute.
6. **Hand cards as objects.** Tilt and sheen are in; next is a sleeve (card back) choice and a dealt-in animation for the
   opening hand.

## 3. Menus (apps/web/src/ui/menus)

1. Home, the top bar and the Decks shelf have their desktop pass. Ranked has its desktop layout (2026-12-01). Learn still reads as a phone screen scaled up
   at 1440 x 900: give each a two-column desktop layout behind the same media query used in `menus.css` (min-width 1000px
   and min-height 560px).
2. The Play panel slides in as a narrow phone-width column on a PC. Consider a wider panel with the deck on the left.
3. Deck Studio wording: replace engineering phrases ("Parsed · syntax accepted", "compiled gameplay identity",
   "Passed the installed XMage Commander validator") with plain ones. The same strings exist on iOS and Android and in
   parity cases; change the web only if the cases allow it, otherwise change all three together.
4. Menu sounds on hover are deliberately not added; clicks already have them.

## 4. Before merging PR 291

- `cd apps/web && npx vitest run && npx tsc -b && npx vite build` (426 tests pass today).
- One more driver game with no console errors.
- Update `docs/BOARD_FX_ROADMAP.md` (Status row 19 and Log) and add a `docs/LESSONS.md` entry for any trap.
- Commit with explicit paths. Never add `design/`, `all.json` or `new.json`. Caleb merges; the live site deploy needs his yes.

## 5. The "six things" pass (2026-12-01): done, and what waits on Caleb

Done on PR 291: world sounds; the commander foil, victory light and two-line action strip checked; a recorded engine game
watched with the worlds drawn and the flash toned down; 62 public deck pages on the site with Play it now (`?deck=`);
Deck Studio's commander choice and Fill to 100; new-visitor drop-off steps (off); ranked trust fixes (web side); the free
season pass with double weekends.

Waiting on Caleb's yes:
- Apply `supabase/migrations/20261202130000_ranked_trust.sql` (safe for older apps).
- Apply `supabase/migrations/20261202120000_web_funnel.sql`, add the privacy line, turn `webFunnel` on.
- Make the web app public (remove `noindex` in `apps/web/index.html`) and deploy the site and web.
- More precons: another EDHREC-average pull through `scripts/ranked/build_ai_decks.py`, then Power from games.
- AI fixes (instant-speed play, mistakes that look like bugs): engine work in `packages/ondevice-engine`, its own release.
- A launch video and posting it.

Own sessions (start from the desktop app):
- **Android speed**: Android games use about 71% CPU against about 20% on iPhone (game_heat). Measure, profile the Compose
  board (recomposition per poll, infinite animations, image and poll decoding; compare iOS PR 201 and 273), fix app-side,
  PR with before/after numbers. 8 GB Mac: guarded Android build script, never emulator and simulator together.
- **iPhone gets the web's effects**: port `apps/web/src/ui/arena/world/BoardVfx.ts`, `ResultFx.tsx`, the cast plate and
  action strip (`Moments.tsx`), the commander foil and the season pass to iOS, in Core Animation and small Metal patches
  like `ArenaWorldLife`, within the heat budget. Then Android follows (docs/ANDROID_PARITY.md).
- Known flake: `test/soloFlow.test.ts` "rolls for the starting player" can time out under a full parallel run on this Mac
  (its roll runs on real timers); it passes alone and on most full runs.
