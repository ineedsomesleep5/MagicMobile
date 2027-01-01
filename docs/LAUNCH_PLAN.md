# Launch plan

Caleb, 2026-12-31: "This is showtime. We're nearing the end of development before mass distribution." The game stays free, unofficial and
without ads. Goal: the one place for everything Commander, polished like a big studio's game, ready for a crowd before the first promotion.
Few people play today only because it has not been promoted, so nothing here is judged by today's player count.

Order of work: **never blank, never broken, then beautiful, then bigger.** Update Status and the Log at the end when a part lands.

| # | Part | Why it comes here | Status |
|---|---|---|---|
| 0 | Card art on Scryfall's new pictures | Old sizes stop after 2027-01-01 | Web and site live 2026-12-31; TestFlight 91 and Android 61 going out |
| 1 | The look | Everything after it is built in it | Six styles (three 2D, three 3D menus): Homes done, deck building and boards in work |
| 2 | Quality: the real app tested in the cloud | Finds bugs before players do | Running (`ios-screens.yml`) |
| 3 | Drafts that live on, 3D packs | Caleb's pick; a reason to come back | Rules and tests built; screens next |
| 4 | Home: the one-stop shop | First impression | After the look |
| 5 | Ranked, AI and Power for a crowd | Must hold before promotion | Ranked: simulated, fairer opponents live since 2026-12-31. AI: data being collected |
| 6 | XMage pipeline | New sets the week they appear | Designed below |
| 7 | More to do: Twist, daily puzzle, paper table | Reasons to open the app every day | Designed below |
| 8 | Campaign | Caleb: later | Outline only |

## 0. Card art (urgent)

Scryfall [ends `small`, `large`, `art_crop`, `border_crop` and PNG links after January 1, 2027](https://scryfall.com/blog/new-webp-images-jpeg-deprecations-237).
Apps in people's hands keep the art already saved on the phone; any other card would show no picture. Ship: web first (minutes), TestFlight 91, Android 61, the site.
Scryfall also asks large apps to serve their own copy of the pictures. Before promotion: a cached copy on our own storage (Cloudflare R2), fed by
`/cards/manifest`, with Scryfall as the fallback, so a crowd cannot get us blocked. Cost check with Caleb first.

## 1. The look

Six directions, each with Home, deck building and the board: Hearth (handmade tavern), Gallery (today's modern look, perfected), Fireside (modern
pages in a real room), Observatory, Living Planes, Storybook. All scenes are modelled in Blender, not painted: Hearthstone's boards are 3D models with
painted textures and Arena's tables are full 3D scenes, and real objects can move, cast shadows and be touched.

What real screens teach (store screenshots and galleries of Hearthstone, Arena, Marvel Snap, Clash Royale, Pokémon Pocket, Gwent, Runeterra, Balatro):

- **Home:** one hero over half the screen; at 78 to 86% of the height one strip with the deck, Play and the rank; tabs at the foot; everything pressed often in the lower half.
- **Deck building:** the deck stays in sight, the cards to add sit under it, a tap opens the card's two actions in place, the mana numbers are the filter.
- **Board:** a calm, plain middle; decoration in the outer 10 to 15%; turn button on the right by the seam; numbers at least 17 px; each side has its own light.
- Snap's interface designer: the cards always come first, and the interface exists to show them off.

After Caleb chooses: a style document replaces `ARENA_STYLE.md` for menus, one kit of components (SwiftUI, Compose, CSS), then screens in this order: Home, Play, board,
draft, decks, ranked, profile, the rest. No release mixes old and new pages. Every page is checked by `ScreenTourUITests` upright, sideways and in large text.

## 2. Quality

- **Every UI test and a picture of every page** in a simulator on free GitHub Macs, on each interface pull request and before each release. Any failure or odd picture is fixed before new work.
- **Soak:** AI-vs-AI games in bulk (`ai-arena.yml`, about half a minute a game on nine machines) after each engine change; any stopped, frozen or over-long game is a bug.
- **From players:** freeze reports, card reports and heat reports already arrive; read them each Monday and after every release (`SERVER_CONTROLS.md`).
- **Before promotion:** a load test of the server functions (sign-in, matchmaking, tickets, tables) at 1,000 players at once on a copy, a status notice switch, one
  page of known problems, rate limits on every public function, and a rollback drill for web, Android and the app config.
- **Bar for "ready":** three releases in a row with no crash or freeze report from testers, all UI tests green, 1,000 soak games without a stop, first frame under 2 s, no warm phone in a 20-minute game.

## 3. Drafts that live on (iPhone first)

- Every draft stays on your shelf. Each finished game earns that deck a booster: keep 5 cards after a win, 3 after a loss. The AI drafters you meet have opened as many.
- The result screen drops the booster on the table; its button is **Open it**.
- The pack itself: the tear follows the finger, the foil bends and catches light as you tilt the phone, cards slide out in one stack and turn with weight; best card last. The deck's
  commander gets a finer finish at 3, 6 and 10 boosters.
- Rules and tests: `DeckStudio/Core/DraftShelf.swift`, `DraftShelfTests`.

## 4. Home: the one-stop shop

1. **Next action first:** resume a game, open a booster, else Play with your deck.
2. **One picture for what's on:** event, new set, Twist of the week, your draft. One at a time, never a feed.
3. **News page**, one tap away: our own items first (cards new in the engine, "coming in 36 days", new commanders, changes to brackets and bans), then headlines from others with their
   name and a link. No copied text or pictures.
   Feeds: Scryfall API daily, WotC's YouTube through its API, EDHREC and MTGGoldfish headlines. Wizards forbids scraping, so its links are added by hand. Ask EDHREC, MTGGoldfish and
   Star City Games first (Caleb's step). Runs as a Supabase scheduled function; the app reads one small file at most hourly; each source and item can be switched off from the server.
4. **Play them again:** your last tables, replayed with one tap (lost in the redesign).
5. **Learn** stays on Home until the five lessons are done, then moves to Options.

## 5. Ranked, AI and Power for a crowd

**Keep Power, hidden, beside brackets.** Brackets say what kind of game people want; Power says how strong a deck is in the AI's hands. On
[Playgroup](https://playgroup.gg/commander/power-level) declared brackets explain only 2 to 3% of results. What changes is how Power is made and used:

- **One rating model** for deck, AI skill, player and who goes first (Bradley-Terry), fed by AI games and real games, refreshed weekly by a workflow that proposes numbers for review.
- **Every AI deck re-rated** at the skill it plays with. About 134 games a deck gives ±59 points; the cloud plays that for all decks in a few hours, free. A deck the AI cannot pilot leaves the ranked pool.
- **What a simulated season of 10,000 players showed** ([RANKED_MODEL.md](RANKED_MODEL.md)): choosing each AI to suit the one player it meets, as this plan first proposed, breaks the ladder (rank follows
  strength at 0.45 instead of 0.77) and can be cheated. The simple rule wins: the AI follows the ladder place as today, each tier's Power is moved weekly toward its target
  win rate, the AI eases after two straight losses, and placements get opponents of their own.

| Tier | Target | Today, simulated | With the change |
|---|---|---|---|
| Bronze, Silver | 65% | | |
| Gold | 60% | 49% | 57% |
| Platinum, Diamond | 55% | Diamond 46% | Diamond 54% |
| Mythic | 50% | the AI cannot be hard enough: people must be the opponents | |

  Players who ever lose five in a row fall from 52% to 34%. The simulator's own win rates are too low against real games, so compare the rules, not the numbers.
- **On since 2026-12-31:** `rankedFair` and `rankedWiden` (person against person, wider the longer you wait). **Ready to switch on:** `rankedCounter`. A player who keeps winning by turn 5
  meets a stronger AI deck that answers theirs, and every win still pays in full (paying nothing was turned down). It makes those games harder; it doesn't stop the climb (docs/RANKED_MODEL.md, "Fast decks"). **With the next season (February 1):** the extra pip for a weaker deck stops at Gold; it is the ladder's biggest leak.
- **Data of our own** (docs/GAME_DATA.md): a small row for every finished game, Quick Match's levels on the server, and a weekly step for both that stops itself. Built, off; the privacy page goes first.
- **Honest:** an AI is always shown as an AI. Hidden bots cost Clash Royale trust, and Blizzard took its bots back out of ranked.

**A better AI** (engine release, only with proof from the arena):

| Step | Change | Passes when |
|---|---|---|
| 1 | A board score fitted to thousands of our own games instead of hand-set numbers (today a card in hand is worth 5 and a 2/2 about 1,600) | it predicts winners better on decks it never saw |
| 2 | Shuffle cards the AI should not know before it thinks | no loss of strength; no peeking |
| 3 | Fitted score against today's AI, seats and shuffles swapped | at least 52.4% of 1,700 games, thinking time up 10% at most |
| 4 | Act at the opponent's end step (flash, instants, card draw); hold up answers | same bar, and set positions solved |
| 5 | Four-player sense: attack the leader, not the person; keep a board wipe for when it matters | people's games: the human is attacked no more than their share |

Google Colab is not needed: XMage uses processor cores, not graphics cards, and GitHub's free machines already play a game every few seconds.

## 6. XMage pipeline

Nightly, on free runners, nothing released by itself:

1. Fetch upstream; check every patch still applies and our pinned commit is contained. One issue on conflict.
2. List new and changed cards, and open upstream pull requests worth carrying (Star Trek came that way).
3. Build the engine; run upstream's tests (about 8 minutes) and ours.
4. Play AI games with each new card in the opening hand; a stop or freeze fails the night.
5. Keep one draft pull request up to date with the card list and the "playable now" news items.
6. A person approves: web first, then the long iPhone and Android engine builds about monthly and at each set release.

Cards cannot be sent to phones without an app update (compiled code, Apple's rule 2.5.2). Forge's text scripts are GPL and would bind the whole app, so we stay with XMage.

## 7. More to do

| Idea | From | What it is here | Size |
|---|---|---|---|
| **Twist of the week** | Hearthstone's Tavern Brawl | One rule for everyone, changed weekly from the server: start at 20 life, everyone's creatures have haste, a random plane. XMage already takes shared emblem cards, starting life, hand size and Planechase | M, engine option |
| **Daily puzzle** | EDH Spark, MTG Carlo | Win this turn. The engine judges; share the result without spoilers | M |
| **Paper table** | Playgroup | Life, commander damage, timer and winner at a real table, on one phone, saved to the same decks and profile | M |
| **A leaver never ends the game** | Arena, MTGO complaints | The AI takes the seat, the player can come back, the host can leave | L, engine and server |
| **Find a game that always starts** | MTG Carlo | Wait, then offer AI seats; tables set for later with a reminder | M |
| **Quests** | Hearthstone | Three small goals a week toward the season pass | S |
| **Board toys** | Hearthstone | Things on each table that answer a tap | S per world |
| **Undo by vote** online | Manafold | The engine part works against the AI already | M |
| **Combo warning, one-tap attack split** | Manafold | "Mirelle can win with this" before it resolves; split tokens over players | M |
| **Deck record and recap** | Playgroup | Win rate, best card, turn length; a year in Commander to share | S |

## 8. Campaign (later)

A road across worlds with a Commander deck that grows: choose one of the included decks, face AI pods with odd rules, take a card or a relic after each win, meet a boss at each
world's end. Losses cost time, not progress. Reuses the table worlds, drafts, AI decks and Twist rules. Runeterra's producer said 70 to 80% of its players were in this kind of mode. Difficulty comes from
rule twists, not deeper thinking, so phones stay cool.

## Log

- 2026-12-31 (Claude): the ranked model for section 5 (docs/RANKED_MODEL.md). The simulator speaks against choosing each AI for the one player and against extra pay for beating a
  favourite; it speaks for a weekly retune, an easier AI after two losses, placements of their own, and an underdog pip that stops at Gold. Migration waits in `supabase/pending`, switches off.
- 2026-12-31 (Claude): research on rivals, AI, ranking, news and the engine pipeline; layout study from real screens; art fix (PR 311); draft shelf rules; both cloud workflows; six looks started.
