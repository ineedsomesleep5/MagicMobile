# Arena style

The Arena board mode (`BoardMode.arena`) plays like the reference game, MTG Arena, on our Walnut Tavern table. Caleb's
rule (2026-10-20): **every screen in Arena mode looks like Arena. Nothing in it may be iOS system UI or Hearth-board
leather.** Read this before you build or change anything the Arena board shows. The Hearth board follows
`docs/TAVERN_STYLE.md`; Arena keeps the tavern's table, plaques and coins, and dresses everything else the Arena way.
Arena is the default board on iOS and Android (Caleb, 2026-10-23): `BoardMode.defaultValue` and unknown values resolve
to Arena, and it is listed first. Hearth is the classic mode a player picks in Options. UI tests written against Hearth
pin `-magicmobile.boardMode hearth` (`UITestHarness` does this unless a test passes a mode).

Reference footage and frames: `~/Movies/motion-assets/yt/arena-browsers` (gameplay videos, frame sheets and crops)
and `build_output/arena-amounts-reference.jpg`. When Arena has a screen for something, copy its layout. When we found
no footage, design it in the same language (below) and say so in the PR.

## No boxes in the menus (Caleb, 2026-12-30)

"Don't you think less boxes the more modern it looks?" Only cards, art and buttons have edges. Everything else sits straight
on the page: headings, lists, counts and gauges are kept apart by space, never by a panel, a card or an outline inside
another. Art runs to the page's edges and fades into it. A page that opens over another floats on it, the one behind blurred and dark, with no panel round it (`arenaPanel`, web
`MenuPanel`; edge drawers keep their glass). What is chosen turns gold or white over a short lit bar. The iPhone's menus
all follow this (`arenaCard` draws no fill on a page); web and Android keep their earlier pages until they are ported.
The board's glass (browsers, the stack) stays, because it must stand apart from the table.

- **No small capitals in the menus.** Headings are large serif type (`PlayHead`, `PageSection`), quiet gold lines ordinary
  letters (`ArenaCaps` no longer sets capitals).
- **Text on a phone is at least 13 pt**, tab labels excepted.

## Principles

1. **The table is the interface.** A choice is made on or over the table, never in a sheet, alert, popover or form.
   Short questions sit over the dimmed board; answers about cards on the table are given by tapping those cards.
2. **Cards are the content.** Show the card: the spell being cast, the ability (as an ability card), the permanents
   being chosen, the cards in a pile. Text lists are a last resort.
3. **One decision on screen.** A browser takes the whole table and hides the corner buttons, the board caption and
   the stack card, so nothing competes with it. "View Battlefield" steps it aside, and then the stack card comes back.
4. **Say what to do in one line.** A serif title names the effect ("Scry", "Assign damage", "Choose a pile"), and one
   line of instructions sits under it. XMage's message is the fallback, cleaned of ids and counters.
5. **The source stands beside the choice.** The spell or ability asking (the stack top, or the card the prompt names)
   stands on the right in landscape.
6. **Answers are plaques.** The main answer is an ember (orange) plaque, others are leather. Done is enabled only when
   the choice is legal.
7. **Nothing in a sheet, nothing via `dismiss`.** Panels that must exist (game log, settings, phase stops) open on the
   table in glass (`boardSheet` / `ArenaPanelOverlay`) and close with `boardPanelClose`.
8. **Same answers as Hearth.** An Arena screen sends exactly the commands the Hearth panel sends, so the engine never
   changes for a look.

## Materials and colour

- **Glass:** dark smoked glass in a gold hairline (`ArenaGlass.top/bottom/hairline/text`, `ArenaGlassPanel`,
  `ArenaGlassRow`, `ArenaGlassBackground`). Light text (`ArenaGlass.text`), gold labels
  (`Color(red: 0.98, green: 0.84, blue: 0.52)`).
- **Buttons:** one face for every Arena button, `ArenaButtonFace` in `Menus/ArenaMenuKit.swift`. The call to action is
  **Ember** (Caleb, 2026-12-30, in place of 2026-10-22's flat orange pill): dark glass (`#4a150a` → `#8f2a08`) with fire
  glowing up through it (an ellipse from `#ffe09a` through `#ff9a35` and `#e2500f`, centred just under the foot), a hot
  line along the foot, cream type and a soft glow (`emberFire`, web `--ember-face`). One per screen. The other choice is a dark glass pill
  edged in a pale line; danger is a deep red pill; `cool` is Arena's blue pill (Mulligan beside Keep). No brass,
  rivets, leather or stitching. Styles on top of it: `ArenaButtonStyle` (menus; same options as `TavernButtonStyle`),
  `ArenaPlayButtonStyle` (Play, with a slow shine), `ArenaPlaqueButtonStyle` and `ArenaPillStyle` (the board's corner),
  `ArenaPillButtonStyle` and `BinderPlaque` (chips). `TavernButtonStyle` draws the Arena face wherever
  `\.arenaBoard` is true (the menus, and views both boards share on the Arena board), so the Hearth board keeps its
  plaques and nothing else shows them.
- **Dim:** browsers dim the table to about 0.7 black; questions 0.72; panels 0.55.
- **Counts:** `ArenaCountBadge`, a white number on a dark oval in a thin gold line (piles, the stack's size, the order
  of cards). `TavernCoin` is the Hearth board's.
- **Highlights:** chosen cards rise about 10 pt in a gold glow (`Color(red: 1, green: 0.82, blue: 0.4)`); the next to
  resolve is lit gold. Cards you can't choose dim to about 0.42.
- **The glow border** (`ArenaOutlineGlow`, Caleb's pick from the web board, memory `frame-outline-glow`): light that
  follows the card's own outline, never a box or a coloured line. With Card Frames on it traces the tavern frame, crest
  and corners included; with them off it traces the reference's card or a token's arch; in the hand it traces the
  printed card. Colours: playable cyan `#7ff0ff` (it breathes in the hand; lands you could tap glow softer), a land in hand you can play now
  green `#4dff6b` (Caleb, 2026-12-29), a permanent with a
  usable non-mana ability yellow `#ffe03a` (XMage's canPlayObjects; Caleb, 2026-10-26), target
  `#c6f8ff`, selected `#ffe08f`, attacking `#ff5a2e`, blocking `#ffd38a`, and orange while a payment is open. No badges
  or arrows on playable cards.
- **The modern look, everywhere** (Caleb, 2026-12-30: "no light gradient, too many boxes"): every page, home included,
  stands on the flat `ArenaGlass.ground`; panels over a page are one flat tone with a faint pale edge (`ArenaGlass.hairline`
  is no longer gold); parts of a page have a large heading and room round them, not a box (`PageSection`,
  `DeckStudioPanel`); fields and choices are soft fills with no line. Gold marks what is chosen. A button that is off is the
  quiet pill, dimmed.
- **Menu pages** are along the foot upright (`ArenaBottomBar`), across the top sideways; setting up a game and a table's room
  have the whole screen.
- **Long lists name their parts:** a deck by card type, the Decks page by whose decks they are, and the heading you are under
  stays at the top until the next takes its place.
- **Buttons side by side are one size.**
- **Every card is the showcase face** (`ShowcaseFace`; Caleb, 2026-12-30: "most cards are still showing original printing"):
  deck builder, search, drafts, opening hand, hand, stack, piles and pickers. A chosen printing keeps its own art inside the
  face. The printed card shows only on a card's own page and where the player made their own picture. In the hand the cost
  runs down the left side, the edge a fan always shows, and the cards run down to the front wall's lower line under the
  floating mana.
- **The upright foot of the table** (Caleb, 2026-12-30): under the hand's line, one row: you, library, graveyard, exile, skip and the
  main button, with the phases just over it. Two buttons up: the second one, Undo and the phases lie on the cards' feet, and a
  lifted card or the spread hand clears them. `ArenaCanvas` spaces the corner from the line down, so a short phone fits too, and
  `testNothingUnderTheHandTouches` measures it all on seven screens: add anything new there to that test.
- **Phases:** no glass and no glow behind them on a bright table or over cards; a black outline instead.
- **Piles** name their top card (`ShowcaseFace.Style.named`); the count is at the top corner, off the name.
- **Costs** in the hand always show whole and end above the name: two columns from five symbols, smaller for ten.
- **Button edges** are strokes inset into a round-ended capsule, never `strokeBorder`: it can leave an upright line at each end.
- **Cards on the table** (Card Frames off, the default; Caleb, 2026-12-30): the showcase look. Art to the edges, sinking into
  ink of the card's colour; the name in live white type on top, where a stack of lands or an Aura over it still shows it; a
  thin edge in the colour's accent; power and toughness on a tab of the ink off the corner (gold for a legend, red toughness
  while damaged), a shield for loyalty and defense. Three or more ability icons move up so they clear the stats. No silver
  boxes or name bars. Web `.acard .plain`, iOS `plainFace` and `tileInk`, Android `ArenaPlainCard` and `ArenaCardColor.ink`
  share the same numbers.
- **Tapped:** the tile tilts 12° and greys by a multiply (grayscale 0.75, brightness 0.62, the prototype's), under a
  translucent tap arrow, so dark art still reads.
- **Never:** system blue tint, `.sheet` or `.popover` chrome, `confirmationDialog`, `Form`/`List` look, parchment or
  leather panels, SF symbol rows as the main content.

## Type

Arena's mix (Caleb, 2026-10-22): the serif display face for titles, names on plates, buttons and big numbers; a clean
sans for labels, rows, captions and body.

- `ArenaMenuStyle.font(size, weight)`: from 17 pt up it is the serif title face; below, the system sans.
  `ArenaMenuStyle.title(size, weight)` sets a smaller serif heading on purpose. Use these, not
  `.system(..., design: .serif)`, in anything Arena draws. Deck Studio no longer sets `.fontDesign(.serif)`.
- Titles: serif bold, 22–34 pt, light text with a black shadow.
- Instructions: rare (cut helper text, see Copy below); sans medium 13–14 pt, 0.75 opacity, one line.
- Labels on the board's glass: sans heavy 10–13 pt capitals with tracking (zone names, "RESOLVES NEXT"). Never in the menus.
- Card text stays the card's own (CardTile / ArenaAbilityCard).

## Components

| Need | Component | Where |
|---|---|---|
| Choose an ability, order triggers | `ArenaAbilityBrowser` | `Board/ArenaBoardViews.swift` |
| See the whole stack; choose a target that is on the stack (it opens by itself, `ArenaTargetReach`) | `ArenaStackBrowser` | same |
| Scry, surveil, search, top-N picks, separate piles | `BoardCardChoiceView.arenaStage` | `BoardCardChoiceView.swift` |
| Modes of a modal spell | `ArenaModeBrowser` | `Board/ArenaBoardViews.swift` |
| Yes/no, "you may", two or three answers | `ArenaQuestionStage` + `CompactPromptPopup(stage:)` | same, `Board/CompactPromptPopup.swift` |
| A list of named choices (replacement effects, creature types, colours) | `ArenaChoiceBrowser` | `Board/ArenaBoardViews.swift` |
| Choose a player (who starts, target player lists) | `ArenaPlayerChoice` | same |
| X and other numbers | `ArenaAmountPill` (corner) | same |
| Damage, counters or mana split | `ArenaSplitBrowser` | same |
| Choose a pile | `ArenaPileBrowser` | same |
| Step a choice aside to look at the table, and come back | `ArenaPeekButton` (sets `\.arenaPeeking`) | `Menus/ArenaMenuKit.swift` |
| Read a card | `CardInspector` (its Arena look, `arenaBody`) | `Board/CardInspector.swift` |
| Panels (log, settings, phase stops) | `boardSheet` / `ArenaPanelOverlay` | same |
| A zone (graveyard, exile, command, revealed) | `ArenaZoneBrowser`: cards, an ember plaque under each one you can use, Done | `Board/ArenaBoardViews.swift` |
| A player's life, counters and zones | `ArenaPlayerCard`, opened from their medallion | same |
| Library, graveyard and exile piles | `ArenaPileStack`: leaning, thickness by count, the count always shown, the top card face up without badges | same |
| What a spell or ability targets | `ArenaStackArc` and `ArenaTargetReticle` from the stack card | same |
| Who is casting the stack's top and who the game waits on | `ArenaCastPlate` (under the stack card upright, left of its foot sideways) | `Board/ArenaMoments.swift` |
| The opponent's newest action, for 3.6 s | `ArenaActionStrip` (top left sideways, under their hand upright; two lines at most) | same |
| A menu (the gear's, the skip choices) | `ArenaMenuCard`: glass rows with an icon, a title and a line under it, drawn on the table (never a pop-over) | same |
| The game log | `GameLogDrawer`'s Arena look: a gold serif title, turn dividers, an icon per event, smart pass's lines dimmed, gold card links | `Board/GameLogAndStyles.swift` |
| Buttons in panels (Concede, Start New, Quit…) | `CompactActionButtonStyle`'s Arena look: glass rows, oxblood glass for a destructive one | same |
| Running loop | `ComboLoopOverlay.runningBar` | `ComboLoopViews.swift` |

Every browser sits in `ArenaBrowserFrame` with its answers in `ArenaAnswerRow`. Abilities are drawn as `ArenaAbilityCard` (in the showcase look since 2026-12-31, `ShowcaseAbility`: ink of the source's colour, a rounded foot; light round one is `ArenaAbilityLight`, which follows any look's shape): the source's art crop on top, its name, a type line ("Ability", "Mode 2"),
the text below, and a loyalty badge for planeswalker abilities.

## Game screens (references in `build_output/arena-game-reference/`)

- **Starting roll** (`MultiplayerD20View` with `\.arenaBoard`): the dice roll on the board itself. `D20TableView`'s
  `onBoard` hides the tavern table and renders on a clear background, `StartingRollCover` dims the board to 0.4 instead
  of covering it, and there is one large serif line ("Your roll", "You go first") with Skip at its end, glass seat
  plates and the orange Roll pill. Arena itself has no roll; it names the first player on the mulligan screen, which
  ours does too.
- **Versus** (`VersusIntroOverlay`): everyone's commander fills a leaning slab of the screen (`SlantSlab`), yours at the foot
  (at the left sideways) and larger in a pod, gold light on the cuts, a VS medal on the cut above yours. The commander's
  name is the large line, the player's name and rank emblem under it. About 2.4 s, 2.9 s in a pod; a tap skips it.
- **Your commander arrives** (`ArenaCommanderArrival`): the first time in a game, with full board effects, its art crosses
  the table in the same leaning band and is gone in 1.4 s. Touches pass through.
- **Opening hand** (`OpeningHandOverlay.arenaHand`): "Keep this hand?" over who goes first, the cards as a spread (two arcs
  upright, one sideways) that overlap only by their edges, so every name, cost and text shows, then Mulligan and Keep. A hold
  or a tap opens a card. Caleb turned down one huge card at a time (2026-12-30).
- **Result** (`ArenaGameResultView`): Victory, Defeat or Draw over the card that won it: your card with the most damage, its
  name and its damage. A loss shows the commander who beat you, greyed; otherwise your own. The art runs to the edges and
  sinks into the dark; after a moment or a tap come the rank, the season pass gain, three numbers (turns, biggest hit,
  destroyed), Main menu and New Game. View Battlefield lifts it. Never Arena's Planeswalker sigil (Wizards' mark).
- **Zone browsers:** as many columns as cards (up to three), centred both ways; scroll only when they don't fit. A
  plaque under a card is exactly the card's width.

## Browser anatomy (all full-table screens)

0. **Safe area (Caleb, 2026-10-22):** a full-table layer's dim ignores the safe area, but its content never does.
   - Titles start at `ArenaSafeArea.top(minimum)`: below the camera cutout upright, and below the opponent's medallion
     and plaque in landscape (minimum 50).
   - In landscape the content keeps `ArenaSafeArea.side` on both sides, so cards never slide under the cutout.
   - View Battlefield and Skip sit left of the gear in landscape (trailing 120), padded before they are placed.
   - Use the helper, not fixed numbers.
1. Dim the table to about 0.8 (0.86 under the result); hide the corner buttons, caption and stack card (`browserOpen` in
   `NativeGameView+Arena.swift`). While the player looks at the table (`arenaPeeking`) the stack card shows and opens.
2. Title at the top (portrait: below "View Battlefield"); a line under it only for what the table can't show ("No
   cards", "Choose a card").
3. The cards in the middle: one row in landscape (scrolls sideways), a grid of two or three columns in portrait.
4. Zones when cards go to places (Bottom | Top, Graveyard | Library, Pile 1 | Pile 2): wells in a gold hairline with
   gold capital labels; a tap moves a card across.
5. The source card on the right (landscape).
6. Answers at the bottom: plaques, the primary one ember; counts on the primary ("2 OF 3").
7. "View Battlefield" top right; while you look, a lit "Back to the choice" in the lower right corner. Always
   `ArenaPeekButton`, never a button of the screen's own: a local flag leaves the stack card hidden.
8. Hold any card to read it (`CardInspector`'s Arena look: the card large, glass notes beside it for its live state,
   keyword meanings from `ArenaKeywordGlossary`, rules when the picture can't show them, and attachments).
9. Accessibility: the browser is modal, each card one element with its name, state and a tap action.

## The corner and the hand

- Controls live in one corner: phase strip, primary and secondary plaques, the pass-ahead pill. A number choice (X)
  replaces them with the amount pill: [−5] [−] [Pay X = n] [+] [+5], Cancel under it, as in the reference.
- The hand rests tucked. A tap or a slide pops one card whole; a slide moves one card at a time, each card owning the
  strip of it that shows at the finger's height (`ArenaHandFan.scrubCard`). Carry a card up to play it, starting on
  the popped card itself if you like; hold to read.
- Portrait: a glass ▲ tab at the hand's left lays the hand out in one flat row of whole cards over a soft shade, just
  over the rail (`ArenaHandPosture.spread`); four show at once, and a sideways swipe moves along a bigger hand (a thin
  gold track shows where). Tap a card to pop it, slide it up to play it, hold to read. ▼ (now above the cards), a tap on the table, playing a card or a
  new turn tucks it; a payment, a target or combat puts it aside until it's done.
- A carried card plays anywhere on the table above the hand except the controls corner, once carried up 24 pt or
  80 pt in any direction (`ArenaLayout.drops`), so a short slide puts it back. Over the table, the table's edge lights
  warm; nothing draws a box.

## The stack card

The top of the stack stands on the right, under the opponent's piles and above the corner. A tab on its left edge
opens the whole stack and shows how many objects it holds. An arc runs from the card to each target, a spell's as well
as an ability's, with a reticle on each target while it waits (cyan for yours, red for the opponent's). A spell lands
with a settle, a bloom of its colour behind the card, a shine and a few motes; there are no light rays. The printed card
shows its own power and toughness, so no badges go over it. An opponent's spell is revealed larger toward the middle
without covering their piles.

## Table worlds

The full rules and steps are in `docs/ARENA_WORLDS.md`. A world is a real place, not a mat: the ground itself flattens into the play area, with no rectangle or outline. Build it with
`scripts/brand/arena_world.py` and a file in `scripts/brand/arena_worlds/`, on the table's own cameras.

- **Nothing stands in the card rows,** and no shadow falls across them (`qa.json`).
- **Every resting place sits on one flat surface (Caleb, 2026-10-31):** libraries, graveyards, exile and the opponent's hand
  rest wholly on the floor or wholly on a roof, never across an edge. The UI stays where it is; move the scenery to it.
  `arena_zones.py` `SEATS` lists them, and `qa.json` fails a seat that lands on two surfaces, on uneven ground or on a wall.
- Portrait and landscape keep separate sets, because their cameras see different ground.
- **Portrait needs a front wall:** the hand tucks away at `railTop` (815), where `ArenaFrontRail` redraws the plate over it. A world puts a full-width wall's highest visible point exactly on that line (`front_wall` in its file), so the cards stop at the top of the wall and never overlap it. Walnut's is the table's edge.
- **Bright tables:** `isBright` puts dark glass behind thin controls drawn straight on the table, such as the phase strip.
- **Method (Caleb, 2026-10-31):** Blender fixes the camera, zones and seats; a Codex repaint with the concept as a style image gives the finish. Re-check the zones and the wall line on the painted plate, because the 3D checks can't see it.
- **A theme is the table, not the UI:** `ArenaTableTheme` (`GameBoardTheme.swift`) holds the plate, whether the walnut lamp shows, the light on a card and the shadow under it. Walnut has no card shadow; a world's shadow follows its moon or sun. Each game draws its table (`ArenaTableDraw`), Walnut included, and the only places to pick one are Quick Match's Advanced and a Custom Table (`ArenaTableRow`, on Arena only). Install plates with `scripts/brand/install_arena_world.sh`.

## Timing (the reference's pace)

Measured from Arena gameplay video at 30 fps (`~/Movies/motion-assets/yt/_-awmu2U83w/GAP_ANALYSIS.md` §2) and kept in
`BoardFXScheduler.arenaDuration` (`BoardFXPace.arena`). The Hearth board keeps its slower, centre-stage timings.

| Moment | Arena |
|---|---|
| Your spell onto the stack card | 0.35 s, then it stays readable there; its landing light 0.55 s |
| An opponent's spell | revealed larger toward the middle for ~1.3 s, settles in 0.3 s; smart pass waits 1.6 to 2.8 s by its words, and 0.5 s more when it has a target |
| Ability or trigger to the stack | 0.5 s, with the arc to its target; smart pass waits 1.1 to 2.2 s for an opponent's, 0.6 to 1.1 s for yours, and 0.35 s (yours: none) for the same one again that turn |
| A card arriving (from the stack or hand) | 0.6 s |
| A card leaving | 0.8 s |
| Strikes | 0.45 s each, one after another, 0.38 s apart |
| A board wipe (3+ leaving at once) | one after another, 0.16 s apart, the whole cascade within 1.2 s; the caption names the spell and what went |
| Attack / block marks | 0.25 / 0.3 s; an opponent's attack stands 1.0 to 1.6 s before the hits (0.7 s at someone else), blocks 0.9 s |
| Turn banner | 0.9 s, during the draw |
| Draw | 0.5 s out of the deck, 0.4 s on show, 0.2 s into the hand |
| Hand up / down | 0.22 s / 0.18 s |

Effects never change what XMage is asked or when; they and the reading time (`BoardReading`, which also runs with effects off; Game Speed
scales it) only set how long smart pass waits before passing for you (`BoardPresentationHold`, at most 5 s). Holding a card open to read it holds the pass until you close it (at most a
minute). An opponent's spell that destroys, exiles, bounces or takes your permanents stops for you even when you can't
answer it (Stop for Removal, on by default), and a skip that passes responses stops for it too.

## Gating a new Arena screen

A screen that takes over a prompt must use the same gate as the pop-up or panel it replaces:
`CompactPromptPopup.shouldShow`, not a payment (`InlinePaymentPromptState`, `isManaPaymentPrompt`), not the opening
hand or starting roll, and not another browser's prompt. Add it to `browserOpen`, and filter
`boardDetailChoiceKey` so the glass detail panel doesn't open over it. Hearth keeps its own screens.

## Checklist for an Arena screen

- No `.sheet`, `.popover`, `.alert`, `confirmationDialog`, `Form` or `List`; no system blue.
- Title, one instruction line, cards, plaques, View Battlefield (`ArenaPeekButton`), the source on the right.
- Same command as the Hearth panel; Hearth unchanged.
- Gate as above; corner, caption and stack hidden while open.
- A design fixture (`GameBoardPreviewFixtures`) and a line in an Arena UI test.
- Portrait and landscape screenshots checked.

## Menus (every page outside a game)

Caleb's rule (2026-10-22): **every menu page follows Arena's design and UI, nothing carried over** from the Walnut
Tavern pages. Since 2026-12-30 the pages are art first: a commander's art runs to the screen's top edge and sinks into the
flat `ArenaGlass.ground`, and what the page asks stands on that ground with no box ("No boxes in the menus", above). The
3D tavern room stands behind no page of the shell. The menus are Arena's whatever board the player
chose: `OnDeviceRootView` sets `\.arenaBoard` true over everything, and a game resets it to its own board (the Hearth
board keeps its leather in a game; the starting roll follows the board). This section describes the iPhone; web and
Android still have the 2026-10-22 home and Play blade (docs/ANDROID_PARITY.md). Reference frames:
`build_output/arena-menus-reference/` and `~/Movies/motion-assets/yt/MB2ZTtCtJJA/` (home, Play, deck select, events).

- **Shell:** upright, `ArenaBottomBar` along the foot: Home, Decks, Tables, Ranked, Profile. It has no edge or panel of its
  own; the page's dark rises behind it, and the lit tab is gold in an ember glow. `ArenaTopBar` upright is
  `MenuHeader`: you, your rank, friends and the gear. Play and a table's room leave it out. Sideways it holds every tab (Learn too),
  the rank chip, messages, news, downloads and the gear. Upright, What's new, Downloads and How to Play are in Options and
  in home's news. A page inside the shell draws no backdrop (`\.arenaMenuBackdrop`).
- **Home** (`ArenaHomeView`): you and your rank top left (to the profile), friends and the gear top right (`MenuHeader`, the
  same on Tables). Under them what's on, one large picture at a time to swipe through (`HomeFeatureView`; an event counts
  down, a New one has an X), then the ways in as four picture tiles (`HomeTileView`: Quick Match, Ranked, Tables, Draft), the
  deck you play with Change, Play, and the season pass as a plain bar (`PlainBar`). Nothing scrolls down. Sideways the news is
  at the left, the tiles at the right, and the deck and Play along the foot. Caleb turned down a home that was all one
  commander's art (2026-12-30): too zoomed in, hard to take in at first. **Artwork keeps close to its own shape**, never
  cropped to a strip or blown up to fill a page.
- **Progress is a plain bar.** The swelling gauge (`BracketDial`, `SwellStyle`) belongs to the bracket page alone (Caleb,
  2026-12-30: "that wavelength thing" was on nearly every page).
- **Buttons are painted once** (`ArenaButtonArt`) and stretched. Give a new kind its paint there, not live gradients.
- **Shipped art** (`home-art-*`, `ArenaHomeArt` with a focus point, drawn by `ArenaFocusedArt`) is on the news, the
  ways to play and the Friends tiles. Each is Scryfall's 626 px art crop, upscaled 2× (Real-ESRGAN x4plus at 4×, then
  Lanczos to 1252 px), because a card image's art window is about 408 px and goes soft at 3×: The Ur-Dragon (Jaime Jones,
  CMM 361), Edgar Markov (Volkan Baǵa, INR 234), Y'shtola, Night's Blessed (Magali Villeneuve, FIC 7), Atraxa, Praetors'
  Voice (Victor Adame Minguez, 2XM 190), Krenko, Mob Boss (Lie Setiawan, FDN 204), Miirym, Sentinel Wyrm (Kekai Kotaki,
  CLB 284) and Giada, Font of Hope (Kai Carpenter, FDN 141).
- **Play** (`Menus/PlayPage.swift`): one page on `PlayScaffold`: art, the ways to play, the chosen way's options on the
  page itself, one button at the foot. Upright the art is a band across the top; sideways it is the left of the screen.
  Any new page that sets up a game uses the scaffold too.
  - `PlayDeckTitle` stands on the art: the deck's name, colours, bracket and Change deck. Your decks open over the page
    (`PlayDeckChooser`: yours, played lately, then the rest); a tap brings one and closes.
  - `PlayModeCards`: Quick, Ranked, Custom, Draft (when the engine has it) and Friends as picture cards, all in view. The
    chosen one opens to twice the width in an ember edge; the others stand slim and greyed. Play opens on the way last
    played.
  - Quick: Easy, Medium or Hard, who goes first, and Fine-tune (their bracket, deck, table and skill). Ranked: your emblem
    and record, Season, Leaderboard, and a line only when the deck is over the tier's limit. Custom: the seats as deck
    tiles (× empties one, + adds an AI), AI skill, who goes first and the table, started from this page. Friends: four
    picture tiles (challenge, host, join with a code, Game Center) and no button.
  - Controls are type, not boxes: `PlayRow` (a name, its gold value, one tap), `PlayWords`, `PlayNumbers`,
    `PlayBracketPicker`.
  - A search waits at the foot: "Searching… 0:12", Play the AI now, and Cancel in Play's place; the cards dim. Never a
    centred pop-up.
- **Draft** (`DraftHub`) has the whole screen: no top or foot bar, one thing on each page, one button (Caleb, 2026-12-31: "nice
  visual flow", "too much on the bottom").
  - `DraftLobby`: the scaffold, with three packs fanned over the art; who drafts, the players, what to leave out, the format. A
    draft you left takes the page over with its commander, your cards and Continue. It never opens by itself.
  - Drafting: `DraftBar` along the top (back, the pack and its dots, the players, the timer; More time shows as it runs short)
    and `DraftHaze`, which lights the page in the open pack's colours. Upright, boosters stand down the page beside their names.
  - The deck (`DraftDeckPage`) is one page for every draft: the commander's art in its own shape, the count, curve and opponents,
    the lands, the cards in, the cards left out. The foot's one button says what is next: Add 3 lands, then Play.
- **A game's end** (`ArenaGameResultView`) shows the card that won near its own shape across the top; a card with the player's own
  picture shows all of it. A number that is zero is left out.
- **Tables** (`TablesPage`) is a page and a tab of its own: who is online, the deck you'd sit down with, the filters, each
  open table on its host's commander art with Join (or Pick a deck, when yours doesn't fit), then Enter a code and Host a
  table at the foot. With nobody waiting, one picture and one line.
- **Hosting** has its own page on the scaffold: players, who can join, brackets, mood, house rules, Open the table. **A
  table's room** (`setupContent`) is the scaffold again: your deck's art, then the code, the seats, the terms and Ready.
- **Chips** (`ArenaRuleChip`): solid gold with dark type while on, a quiet fill while off, no outline.
- **Decks are their commander's art** (Caleb, 2026-12-30, in place of the deck boxes): on the Decks page a full-width banner
  (`DeckBanner`) with the name, record, colours and bracket on the art; the chosen one stands taller in a warm glow with Edit
  and Play under it, on the page. Where decks stand in a grid (the deck chooser, seats) the same look is a tile (`ArenaDeckTile`).
- **The deck page** (`DeckStudioWorkspaceScreen`): the commander's art behind the top (`DeckHeroArt`), name, bracket and combos on
  it, then the chapters (they pin to the top once scrolled past), the make-up bar whose chips filter the cards, and the cards
  two across. Add, Combos and Play along the foot. No price here: it is in Analysis.
- **Every card back is the app's own** (Caleb, 2026-12-03): walnut, a gold frame line, an ember glow and the M mark.
  Face-down cards, libraries, the opponent's hand, packs and draft flips use the image from `scripts/brand/card_back.mjs`
  (web `public/brand/card-back.jpg`, iOS `brand-card-back`). Never the Magic back.
- **Decks:** Deck Studio on the shell's ground (no NavigationStack: it paints an opaque page): search with one menu for
  sort and filters, whose decks as words, then the banners. The first tap chooses a deck, a second opens it. **Play means
  play:** a deck that passes its check opens the Play page at once, with no "Now playing" banner to press first. Deck
  Studio's binder parts (`Grimoire*`, `Binder*`) draw glass, pills and plaques; the page curl and the book film are off
  (`GrimoireStage.curlEnabled`).
- **Upgrades** (`DeckRecommendations.goals`): the five brackets as figures, yours marked Now. Tap another for the swaps that
  get there: the card that leaves, the one that comes, why, and Swap; Swap all is one edit, which one Undo takes back.
  Combos (`ComboTile`) are one card size, with their words and buttons in the same places.
- **Deck builder** (Arena's deckbuilder-1/2): sideways (`arenaBuilder`), two panes: the cards to add fill the left
  under ONE filter line (shelf, a short "Search", the mana values 0–7+ first, then the tools, running on to the right);
  a read-only deck shows its own cards there. The deck stands on the right as a 330 pt column: Save (or Edit a copy),
  tags and ⋯ at its head, the chapters (Cards · Ideas · Analysis) as a tab strip, the commander's round art, name and
  quick check, the cards by type (count, name, cost; − and + at a line's end while editable), the gold mana curve
  closing the list, and **Done beside Play at its foot**. Upright: one scrolling page, the tab strip under the head,
  one filter strip under the search, a read-only deck as name bars, and Done with Play in a bar along the foot. The
  quick check is one honest line ("Quick check · No issues found", XMage named for VoiceOver). The editor is a
  full-screen cover, outside the shell, so it draws its own ground.
- **One look behind every button** (Caleb, 2026-12-30: "There's a combination of old and new everywhere. I need it to be
  unified"). Before restyling a page, list every panel it opens and restyle those too.
- **Pages, not sheets:** Friends, Options, What's new, Downloads, How to Play, the welcome, the bracket and the error report
  take the whole screen on the flat ground (`arenaPanel` from `ArenaPanelMetrics.page`, 500 pt), covering the top bar, and
  slide in from their own edge. Narrower ones are questions (`ArenaPromptPanel`, a card report): they float over the blurred,
  darkened screen with no box round them. The head is `ArenaPanelHeader`: a large left-aligned title, `PlayBackButton`, and
  the same round button with an x. A page closes itself with `\.arenaPanelClose` (fall back to `dismiss` only outside a
  panel). No system alerts or action sheets in the menus; messages opened in a game are a full-screen cover.
- **Options** (`ArenaOptionsView`): large serif rows in three groups, two columns sideways. Settings are rows with a hairline
  under each: `SettingToggle`, `SettingChoice` (words with the ember underline), `SettingValue`; `ArenaCheckbox` is the same
  switch without the hairline (`SettingSwitchFace`). `ArenaSlider` is a gold diamond on a drawn track. They draw nothing of
  the system control: a real Toggle or Slider reaches VoiceOver and UI tests only through `.accessibilityRepresentation` (a
  2% opacity overlay still showed its track).
- **What's new** opens on the newest release as a large picture with its notes; older ones are a picture beside the title.
  The build and links are the last row. **Downloads** opens on the count with Check beside it and one bar, and keeps Download
  fixed at the foot.
- **Friends** (`FriendsView`): your row, Friends and Messages as words, a soft search field, people as rows; two across
  sideways. A conversation has your bubbles in warm ember and theirs in quiet glass. A public profile matches your own.
- **The welcome** (first launch): the art, fading into the title, one line, Start the lessons, and the two other ways.
- **Profile:** the commander's art to the page's edges and up behind the bar (beside the player sideways), the name on it,
  three large numbers (games, won, trophies), the season rank, and Overview / Customization as words
  (`PlayWords`) under the art. Titles are chosen from rows, portraits and looks from pictures with their names.
- **Ranked** (`RankedHallView`): one hero, with when the season ends, your emblem inside a plain arc that fills as you climb
  the tier (`RankDial`), what is left to the next rank, and Play Ranked. Under it the ladder as one row of emblems with the
  bracket each allows, the leaderboard's top three with your own place, the season pass and past seasons.
- Pages have a back chevron only below a tab root, and fade at their foot.
- **The top bar** lights the icon of the utility whose panel is open (gear, news, downloads, friends) instead of
  a tab.
- Behind any panel the home page steps away entirely; only the dark ground shows under the scrim.
- **Wins and losses:** gold and a muted rose (`ArenaMenuStyle.win/loss`), never web green and red.
- **Copy** (AGENTS.md): no taglines, helper lines or secondary labels; a state line shows only when it says something
  (an invalid name, offline profiles, a search running). Real Arena reference shots for these pages are in
  `build_output/arena-menus-reference/more/` (see its INDEX.md).

Fixtures for screenshots (DEBUG, `--ondevice-setup-ui-test` with `MAGICMOBILE_UI_TEST_SOCIAL=1`):
`MAGICMOBILE_UI_TEST_OPEN=` `play`, `play-ranked`, `play-custom` (or `custom`), `play-friends`, `play-tables`, `play-host`,
`room`, `queue`, `play-cycle` (the chosen deck changing, for a recording), `decks`, `deck`, `profile`, `rankedHall`, `leaderboard`,
`friends`, `settings[:page]`, `updates`, `downloads`, `learn`, `learn-table`. GameAudio is silent under the UI-test flag
and with `MAGICMOBILE_MUTE_AUDIO=1` (a stalled simulator audio device otherwise holds the app on its launch screen).
