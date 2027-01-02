# Eight looks in one app

Caleb, 2026-12-31: all six new looks go into the real game, "the entire game and menu and everything", to swap between in the menu and test on a phone, and today's look
stays as the seventh ("what we have now isn't bad, and maybe after testing I want to take some of that stuff into it"). Ink is his favourite so far; Ink, Arcana and Modern are
"pretty much ready". First every look is finished as a design, then it is built.

Design page (private): six looks and today's, with Home, a second deck, deck building, a normal and a full board, every button. Sources and pictures:
`~/Documents/MagicMobile-looks` (not in git: it holds card pictures). Rules he gave: BRIEF4 to BRIEF7 there.

## What the app has today
- 169 Swift files, 89,000 lines. The menus take their colours from `BrandTheme` in only 67 places in 12 files; much of the rest names its colours where it draws.
- The Arena board has its own kit (`ArenaBoardViews`, `ArenaBoardPresentation`) and five table worlds (`ArenaTableTheme`). None of it changes for the look "Today".

## How it is built
1. **`AppLook`**: today ("Classic", put away since 2027-01-01, its code stays), modern, ink, arcana, tavern, ember, observatory, gate. Stored on the phone (`magicmobile.look`), switched in Settings at once, without a
   restart. Modern is the default; Modern and Ink are everyone's; the season pass gives Observatory (15 XP), Arcana (35), The Gate (50), Tavern (65) and Ember (90), for good (`SeasonPass.rewards`, `AppLook.open`).
   The pass's Arena tables are gone. UI tests open every look and start in today's (`AppLook.testing`); `MAGICMOBILE_UI_TEST_LOOKS=earned` gives a test what a player has.
2. **`LookKit`**, in the environment: colours by job, type, spacing, and the parts as views: buttons, icon button, tab bar, field, chip, switch, row, sheet, card tile, permanent, land,
   portrait, pile, phase line, table, backdrop. A look is one folder, `Looks/<Name>/`, that fills this list. A part it leaves out comes from Modern, so nothing is ever missing.
3. **One new layout, shared by all six**: where things stand on the board and how large they are is plain code without a look in it (`BoardField`): cards as large as fit, three rows a side,
   rows that slide beyond six, the two button places. Tested once with numbers. A fix here reaches every look. Home and the head of the deck page are the only pages each look
   lays out itself; they share their data (`HomeModel`, `DeckPageModel`).
   The hand is shared too: real cards that overlap, each with its mana cost as a column of the original symbols down the left edge, under the name (Caleb, 2026-12-31).
4. **Today** keeps its own views, untouched, behind the same switch.
5. Because every part has one name in every look, a piece of one look can be put into another by changing one line. That is how pieces of today's look can move over later.

6. **Animations are shared by all the looks** (Caleb, 2026-12-31): one motion system, `docs/MOTION.md`. A look only hands it the tile that flies and the outline that glows.

## Order
| Step | What | Done when |
|---|---|---|
| 0 | Designs finished: missing controls, twelve more moments and pages, a kit with numbers and cut images for each look | the lead signs each look off against the list below |
| 1 | `AppLook`, `LookKit`, the switcher, `BoardField` with tests; Modern as the first look on the board | a full game against the AI in Modern on a simulator in the cloud |
| 2 | Modern on every menu page | the picture tour shows no page of the old look by accident |
| 3 | Ink and Arcana, one builder each, only in their folder | the same tour, seven times |
| 4 | Tavern, Observatory, The Gate | the same |
| 5 | TestFlight, internal first, "Look" on Home for testers | Caleb swaps them on his phone |

Builders work only in `Looks/<Name>/`; one lead owns the shared parts and joins the work. Heavy builds and the picture tours run on GitHub (`ios-screens.yml`, one run a look).

## A look is ready when
- every state in BRIEF5 section 4 and every page in BRIEF7 exists in it; nothing covers a card, a name or a number on a full board;
- text on cards is 11.5 pt or more and 13 pt elsewhere, contrast 4.5 to 1, and Larger Text, Reduce Motion and VoiceOver work;
- its images stay under 6 MB, its fonts may ship in an app, and an untouched board rests as today's does (heat);
- the same UI tests pass in it as in Today.

Android and the web follow once Caleb has chosen: the kit's numbers and images are the same.

## Log
- 2026-12-31: animations shared, with their own agent (branch `claude/shared-motion`).
- 2026-12-31: six looks designed through eight rounds with Caleb; approved layout on Ink and Modern; plan written.

- 2027-01-01: **Ember**, the eighth look. Caleb on the night study: "I like the tavern one you made but I want you to full dive in this style". Tavern stays as it was.
- 2027-01-01: **Tavern's fire, candles, lantern and mug in real 3D**. Caleb on TestFlight 92: "could use 3d models so the fire looks alive".

## Tavern's 3D things (2027-01-01)

Hearth fire with logs, candlesticks, lantern, mug and the table's candle are our own models in the painted room (`Looks/Tavern/Inn3D*.swift`, `Inn3D.metal`).

- **Each thing has a transparent layer of its own size** (`Inn3D`), so a page pays for the candle and not for the wall. One clock moves them all (`Inn3DClock`): 30 steps a
  second in the menus, 24 on the table, half of that on a warm phone or in Low Power Mode. It stops with Reduce Motion, when nobody has touched the page for a while, in the
  background, and under a full-screen page (`tableCovered`).
- **The light on the paint is a picture** (`Inn3DGlow`, added with plus lighter) that trembles with its flame. The paintings behind hold no flames or glow of their own.
- **Making them:** `scripts/looks/inn3d.py` in Blender models and bakes, `scripts/looks/inn3d_pack.py` puts the result into the asset catalog (3.8 MB).
- A `UIImageView` or `MTKView` inside a representable answers `sizeThatFits` with the proposal, or it grows to its picture's size and the glow lands beside its flame.
- Heat and frame time on a phone are not measured yet.

## A style won in the season pass (2027-01-01)
`LookReveal` is the reward's page: the won style's own place over the whole screen with your commander in it (Tavern's sign by the fire, the gate on the stairs, the great lens, the tarot card,
the night city), its lettering and its buttons. It opens that style's way. Caleb turned down a small picture of the style on the worn style's page. Another style is being worn while it shows, so nothing
in it may read `LookSkin.look` or `ArenaMenuStyle`; big words take their manner from `\.wordLook`. See it with `moment:tavern`, `moment:gate`, `moment:observatory`, `moment:arcana`, `moment:ember`.

## Ember (2027-01-01)

A comic at night, lit by two lamps: cyan from the left, magenta from the right. Slanted dark plates with a 2 pt edge (magenta at rest, all cyan with dark letters once
chosen), headlines in leaning white metal with dots in their foot, one yellow slab for the one main action. The designs: `MagicMobile-looks/ember/v2` (pages, film).

- **Kit.** `EmberStyle` holds the colours, the face and the plate shape, `EmberInk` the letters, `EmberControls` the plate, the slab and the board's buttons. A full-width
  primary button from 46 pt up is the slab; lower or hugging ones are cyan plates, so a page never has two slabs.
- **No word on a face.** Every page with a figure takes its places from a plan in `EmberPlacement.swift` (numbers only). `EmberScene.place` finds the one rect for the figure
  from its head (`ArtFocus.head`, or the face Vision sees) and returns nil when the head has no room, nobody knows it, or a cut of the art would show; then the art
  stands in a slanted panel. `EmberPlacementTests` checks every page at three phone sizes with heads left, middle, right, high and low.
- **One body.** What lies inside a plate's frame and what steps over it are two pictures of one rect (`EmberPlacement.Layer`), tested too.
- **Table.** An inked tavern table seen from above (Caleb picked it of four, 2027-01-01), with a candle seen from above too: `ember-table`, `ember-table-wide`, `ember-candle`.
- **Board.** `EmberTile` paints a permanent as one finished picture, off the main thread, once for each state (5 to 11 ms on a Mac, 45 to 95 ms to cut a figure, once an
  art). `EmberTileFace` keeps the last picture until the next is ready.
- **Motion** (after `v2/film/film.js`) runs on the shared layer (docs/MOTION.md, "Each style's own"): the numbers are `LookManner.neon`, the drawing is `EmberMotion` (splash, stripes, turn
  word, moment page, gold card) and `EmberVersus` (upright and sideways, two plans of one scene). Headlines land through `LookBigWord` without the splash; `emberFly` is `lookArrive` with
  Ember's own numbers. Home plays its opening in full after a start and after a game, later pages at a third of the time. At rest a page is still; on the board only the seam and
  the candle move. The slab's words keep clear of its arrow (`EmberSlabWords`), and the arrow goes where there isn't room for both. Letters lean, so `LookManner.lean` cuts a word between them along that line.
- **Nobody waits for a figure.** Cutting a commander out takes up to seconds on a slow phone and the versus page is short, so `EmberVersusAhead` (in `OnDeviceRootView`, while the game loads) has the seats'
  likenesses made before the page opens; `EmberLikenessStore` keeps the newest 24 on disk by card. One that isn't ready stands in as the plain art with soft edges from the first frame, and is swapped only
  until VS lands. No picture at all: `EmberUnknown`, a shape with the name's first letter, on Profile and Home too.
- **Versus** (`EmberVersus`). No panels: every commander's art fills its side of the cut to the page's edges. `EmberVersusPlan` lays it by the head (Vision's face, else the eye's spot, else
  where heads mostly are) so that VS, every name and every player's line miss it; VS moves along the cut if the middle has a face. Upright against one it reads name, face, VS, face, name. A figure that is cut out stands free on rays in its side's colours (`EmberBurst`), with a baked ink outline and a hard shadow, so it may be larger than its picture: the head is up to half of what shows, never closer than 1.45 points a pixel. One that isn't cut out keeps its picture and the rays only light it. As VS lands a comic star, a ring and speed lines strike out of the cut (`struck`), clear of every head and player's line. A light background sinks towards pink above, teal below, so the figure is the brightest thing. `EmberLikeness` makes each picture ready once, off the main
  thread (about 0.1 s on a Mac): grain out, lifted by its face's own light, never white and never black, shadows teal on your side and plum on theirs. A good
  cut-out comes forward, gets a thin cyan or magenta line on the side of the lightning and may reach over it; without one the page is the same page. Two or three opponents are slanted slices. Painting, rays and lightning are drawn once per plan off the main thread (`EmberVersusPaint`). `ember-clash` shows in the far corners only.
- Its paintings are ours: `scripts/looks/ember_table.swift` makes the table, the seam and the candle; `ember-night`, `ember-clash` and `ember-table-wide` are the designer's (Codex; the wide table's prompt is `side-table/ember.txt`).

## How a look is built on iOS (2026-12-31)

One choice, `magicmobile.look` (`Looks/AppLook.swift`), changes the board and every menu. `AppLook.built` lists the looks a player can pick;
Settings > Look shows each as a picture (`Looks/LookPicker.swift`, pictures in `Assets.xcassets/Looks/Pictures`). `today` is the app as it was and
its drawing never goes through the parts below.

| File | What it holds |
|---|---|
| `Looks/LookParts.swift` | the board's eight parts: permanent, portrait, pile, phase, button, button label, table, icon |
| `Looks/LookMenus.swift` | the menus' parts: ground, button, icon, title, word, switch, slider, bar, deck picture, header, foot bar, Home, result |
| `Looks/LookSkin.swift` | colours and letters; `ArenaMenuStyle` and `ArenaGlass` answer with the chosen look's |
| `Looks/BoardField.swift` | how large cards stand and in how many rows, shared by all; no drawing |
| `Looks/LookGame.swift` | what opens over a table: panel, row, chip, plate, spinner, tab, and the words that stand in for a print still loading |
| `Looks/LookWorlds.swift` | pages over pages: panel head, table tile, deck hero, card row |
| `Looks/LookCards.swift` | ability card and its words, card back, a mode's door, a person's seat, a deck's name |
| `Looks/LookWell.swift`, `LookFonts.swift` | hollows to write in; the look's letters in front of `.caption`, `.headline`, `.plaque` and the rest |
| `Looks/<Name>/` | one look's drawing of every part, and nothing else |

- The app decides what is on a page and what a touch does; a look only draws. Sounds, accessibility and test names stay in the app.
- `Looks/LookPages.swift`: what a look lays out itself (Decks and the deck chooser, the head of Play, mode and level, the tops of Ranked and Profile, headings,
  rules). `Looks/<Name>/<Prefix>Pages.swift` draws them; `LookPlain.swift` stands in until it does. A deck is a different thing in each world: Tavern a leather
  box with the art engraved in it, Observatory a world on an orbit, The Gate a gateway, Arcana a tarot card, Ink a comic panel, Modern a magazine cover, Ember a plate its commander steps out of.
- Fonts and where they come from: `docs/LOOK_SOURCES.md`.
- A new page needs no work per look if it uses `ArenaMenuStyle` colours and fonts, `ArenaMenuStyle.veil` for soft fills, `well` for dark hollows, `onArt`
  for words over a dark foot of art, and the kit's buttons and controls. Never write `Color.white.opacity` or `.system(size:)` for words on a page.
- `LookSkin.use` runs before the root draws, and the menus carry the look as their identity, so a change redraws everything. A `static let` that
  copies a colour from `ArenaMenuStyle` keeps the old look's: make it computed.
- A light look (`LookSkin.light`: The Gate, Arcana) turns to night while a game is played: light words on its own dark blue, because questions and
  sheets stand over a dimmed table. A part that hard-codes dark ink must ask `LookSkin.night`. The result is a page again.
- No system or old interface inside a look (Caleb, 2026-12-31: "for each style there is no system or old ui"). Small spaced capitals are today's: write
  `text.plated` and `.plated(tracking)`, which leave a look's words as words. A part inside a look's panel has no plate of its own.
- **Icons:** write `Image(sign: "trash")`, `Label(_:sign:)`, `Button(_:sign:)` with the system's name. Today's look shows Apple's symbol, the others their own drawing (`LookGlyph`; Phosphor, MIT, licence in Resources/Fonts). A new symbol needs a line in `scripts/looks/glyphs.py`; `LookGlyphTests` says which is missing.
- Tavern's battlefield cards: painted frames or the art in a thin border, by choice (`CardFramesPreference.tavernKey`, `\.cardFrames`, Settings > Board and the game's settings). On by default.
- Cards in a game: full art or printed, by choice (`CardDesign`, Settings > Board and the game's settings), one choice for every look. Until the player
  chooses, today's look shows full art and the new looks the print. Either way a card in the hand shows its cost once, down its left edge.
- A look can be changed in the middle of a game (the gear's menu, Look). The board is drawn anew by `.id(look)`; everything you were doing is state of
  `NativeGameView` outside it. So nothing a look draws may hold state the game needs.
- A crowded side's lands keep a row of their own, whole. Behind the row in front is a choice (`BoardLands.tuckKey`, Tuck Lands, off).
- Lettering in a player's own art is never taken for its face (`FigureFit.spot(lettering:)`, `ArtFocus.lettering`).
- Piles stand upright, whole and side by side (`ArenaLayout.lookPortrait`); Modern keeps its steps. The opponent's name stands right of their portrait
  (`LookSeatName`).
- A commander steps out of its portrait in Ink, Modern, Arcana, Ember, Observatory and The Gate, never in Tavern, and only when `FigureFit.Step` finds its head
  outside the frame, in one piece, with a clear and smooth edge. Else the plain portrait, which has to look finished too.
- The draft's packs are the live 3D packs in every look (`LookPackStage`); a look draws only the stage under them.
- In a game the looks show the printed card wherever a card is read as one, with the cost down its left edge in the hand (`LookCostStrip`). What the
  table wants from you stands in the phase's place (`LookCaption`), never over a card.
- With the phone on its side every look keeps its own board (`ArenaLayout.lookLandscape`): two fields over each other, lands whole under the creatures
  (`BoardField.Rules.sideways`), the phase and the buttons in a column at the right under the stack, and a table painted for it (`<look>-table-wide`, its seam at 47.5 % of
  the height; Arcana's moon and sun lie where the layout has the portraits). Paintings and the script that cuts them: `~/Documents/MagicMobile-looks/side-table`. Ember's has the hearth
  at the far left, where nothing of the layout stands; its seam runs right between the fields and its candle stands on the screen's left edge under the camera's cutout, both as live layers.
- Pictures of every look in the real app: push to `ci/screens/looks` (`LookTourUITests`).

