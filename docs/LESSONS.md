# Lessons log

Fixes and gotchas worth knowing before you start. Every agent (Claude, Codex) searches this for its
area at the start of a task and adds an entry before handing back whenever it fixed something non-obvious,
lost time to a trap, or learned how a tool or service really behaves.

Write an entry for what the next agent would otherwise rediscover. Skip what the code, a commit
message or another doc already makes plain. Link to that doc instead.

## The strip of blurred art under the clock is the system's (2027-01-02)

From iOS 26 a scroll view that reaches the top of the screen blurs what passes under the clock, in a strip with a hard edge. On the drafted deck's page it looked like a picture that starts too low, and no change to the
safe area moved it. `NoSystemScrollBlur` at the app's root turns it off for every scroll view.

## A swap suggestion is judged by fit, never by how many people play a card (2027-01-02)

Ideas took Master of Barbs and Tomik out of Caleb's Ingris Stingerquill deck for two tutors. New and unusual cards place around 10,000th in popularity, which costs them 8 points, more than everything the
commander adds, so "the deck's weakest card" was always its most personal one. What leaves is now chosen without popularity (`bond`, docs/DECK_HELPER.md), and a card with no helper job is never given up.
Teaching the ranking which effects go together failed twice on real decks (Top picks found 46% → 39% and → 25%), by pairs written by hand and by pairs learned from the precons: every broad pairing pushes better cards out.
Eight styles of commander at a low weight (`STYLES`) kept it level. Run `--measure` before believing any change there.

## The engine's rules text has markup (2027-01-02)

A keyword line arrives as `Toxic 1 <i>(reminder)</i>`. `XmageCardIcon.keywordIcons` removed the brackets and not the `<i></i>`, so every keyword with a reminder had no sign, for months, on cards whose
engine icon was missing too. The pictures never showed it, because their sample cards had clean text: `MAGICMOBILE_BOARD_ABILITIES=1` is now a table with the engine's own wording.

## 390 or 440 (2027-01-02)

Today's board is 440 points wide and the other looks' boards 390. A width written as a number is right in one of them: the raised hand ended 26 points past the screen's edge. Take it from the layout (`hand.table`).

## A locked button that says it is open (2027-01-02)

`Button {…}.disabled(true).accessibilityElement(children: .ignore)` makes a new accessibility element that no longer knows the button is disabled: the style picker's locked looks looked locked and did nothing,
but VoiceOver and `XCUIElement.isEnabled` had them open. A `Button` is one element already, so give it a label and a value and leave `accessibilityElement` out. Also: `MAGICMOBILE_UI_TEST_SOCIAL=1` is a player
with 36 games and most of the season pass, whose prize page covers the first screen. A test about a new player takes `MAGICMOBILE_UI_TEST_SOCIAL=new`.

## A thing on the table is seen from above, like the cards (2027-01-01)

Tavern's candle was a good 3D model and still looked wrong ("it's not sitting right"): it was seen from 50 degrees while the cards and the felt are seen straight down, and its shadow lay beside it. A prop
on a board stands at 70 degrees or more, with a dark, tight shadow right round its foot and a wide soft one under it, and its light is centred on its flame. To try a pose in seconds without the app, compile
`Inn3DProp.swift` and `Inn3DModel.swift` with a small `SCNRenderer` main and `xcrun -sdk macosx metal`.

## A modifier round the game must not branch on the look (2027-01-01)

`lookProgress()` returned `self` for Classic and a styled view for every other look. It stands round the whole game, so leaving or choosing Classic in the middle of a game made a new
`NativeGameView`: the Look panel shut, and the result's statistics and the chosen attackers were gone. The game itself went on, so nobody saw it; the touch test did, because it
asks whether the panel still shows the new choice. Put the look inside the style (or the modifier's values), never an `if` round the content. To see a switch without a finger:
`MAGICMOBILE_PREVIEW_PANEL=looks-ink`, with the first look stored and not pinned by `-magicmobile.look`.
The same pictures showed the panel in the last look's frame after a switch, in every look: a modifier with equal values isn't drawn again when only `LookSkin.look` changed. What can
be on the screen while the look changes takes `.id(look)` from the environment.

## Under a visible clock nothing can be touched (2027-01-01)

Classic's gear stands at the height of the clock. A game hides the status bar, so it works there; the board fixtures did not, and iOS kept every touch on the gear for itself. The
picture "game menu" had shown a closed menu for days without anybody seeing it: a picture run that touches something must also assert what opens. `.statusBarHidden` inside a
fixture doesn't get through `OrientationHostingRoot`; `LookTourClock` asks for it outside.

## Ember's last round (2027-01-01)

- **Something that must stand on the first frame is made before the page, not by it.** Cached for the second time only, the versus figures still came 3 s late the first time.
- **A page that fades by itself spoils the sweep that takes it away.** Home stepped back to nothing when `brandAmbientMotion` went off, which also happens when Decks opens: the stripes came over bare ground.
- **A removal transition can play twice.** With a second page change right after the first, SwiftUI showed the page already swept away for one frame; `LookPageLeaving` remembers that it is gone.
- **`drawHierarchy` shows a SwiftUI `Canvas` late or displaced.** A flash that seems to hang in a film made in the Mac window has to be judged in a simulator's film.
- **A Mac copy of the app writes into this account's own Library.** It is not sandboxed: a card picture it saved made `NativeDeckArtworkTests` fail (8 failures, "35742 bytes") though no code had changed. Start such a copy, or
  the tests, with `CFFIXED_USER_HOME` set to a folder of its own.
- `heavy.sh` is not re-entrant: a script that takes the lock itself, started through `heavy.sh`, waits for itself and blocks everybody.

## A drawn background takes no touch, so the tile under it must (2027-01-01)

"The commander's pop-up won't open" in Tavern, and the same in Ink, Ember and Observatory. Every look draws its rows, chips and panels with `.allowsHitTesting(false)`, and a plain button takes
touches only where it shows something: on a tile, the strokes of its words. Anything else fell through to the dimmed table, which closes the panel. `LookPanel`, `LookRow`, `LookChip` and
`LookTabFace` now lay a clear shape under what they draw (`takesTouches`, `Looks/LookGame.swift`), and a player's panel keeps the touches beside its tiles.

- Test a tile at its corner, not at its middle: the middle is where the words are, and the test passes or fails by the letter it hits.
- A launch argument (`-magicmobile.look ink`) can't be changed by anything in the app. A test that chooses another look starts with `MAGICMOBILE_UI_TEST_LOOK` instead.

## See every screen without a simulator: the app as a Mac window (2027-01-01)

`scripts/looks/mac-window/` builds a copy of the whole app for the Mac (`build.sh`, 1 to 4 minutes) and walks it through boards, pages and moments in a window of a phone's size (`tour.sh`, about 4
seconds a picture, two or three looks side by side). It can't show touch, the Dynamic Island or a phone's frame times: those stay with GitHub's `ios-screens.yml` and the phone.

- A picture run with the fixture account counted as signed in, so its first call (`mm_app_config`) signed up a guest on the live server, on GitHub too. `SupabaseLite.fetchToken` refuses in every automated run now.
- A copy with a new identifier is a new player. The first run signed up an empty guest on the live server; `prep.py` now points every address of ours nowhere, and stops if it finds none.
- `UIScreen.main` is the whole screen, in this window and in iPad split view: measure the window.
- Sheets and 3D views are missing from `drawHierarchy` of the window: draw the presented view by itself. Vision cuts figures out here, which it does not in a simulator.
- Compile a copy of the sources: an edit during the build fails it.
- The Mac sets our own fonts about a tenth of their size lower than an iPhone: a number that hangs out of its plate here may be centred there. Compare with a simulator picture first.
- Board scenes can be filmed here too (`CLEAN=` lets the scene's player run, `strip.py` lays the pictures out by the scene's clock). Numbers drawn in a
  `Canvas` wander on the Mac while rings and cards stay put: judge those on a simulator film.
- Words found in a picture are often teeth, folds or branches. `ArtFocus` leaves out only lettering that can be read (`FigureFit.isWord`), or the face goes with it.

## Cut a page off, don't make it invisible (2027-01-01)

Ember's page changes stood black for several frames. The sweep switched the old page's `opacity` from 1 to 0 at the moment it was covered, inside `.animation(nil)`, and SwiftUI
faded it anyway over the transition's whole length: the old page was gone before the first stripe came. A `clipShape` whose path is empty or the whole page switches in one frame
(`LookPageClip`, `.neon`). Ink's `.slam` is cut the same way. Look at a film one frame at a time; at 5 frames a second it looked like a slow phone.

## What a finger moves must not be state of the whole board (2027-01-01)

Sliding along the hand felt rough on a phone in every look. `liftedCardID` and `inspectedCard` were `@State` of `NativeGameView`, so every card the finger crossed redrew the board, its
arrows and its overlays, and the magnifier showed nothing until its large picture was decoded. What follows a finger lives in an `@Observable` object that only the views that show it read
(`ArenaHandFocus`), a row of cards takes its touches in one `UIGestureRecognizer` over all of it (a `DragGesture` per card loses the finger at each edge), and the pictures two cards either side
are fetched before they are needed, with the board-size picture standing in.

- A smart pass waited only for what had an effect to wait for. Opponents' triggers had none, so they resolved unread. Time to read goes by the words on top of the stack (`BoardReading`),
  not by the animation.
- Saliency loves lettering: on a player's own art with a title across it, `VNGenerateAttentionBasedSaliencyImageRequest` points at the title. `VNDetectTextRectanglesRequest` costs 3 to 16 ms and
  finds nothing in printed art.
- The simulator tool refuses when nobody is at the Mac ("requires an attended session"), and GitHub's free Xcode 27 Macs can be short for hours.

## The last second of a game is still the game (2027-01-01)

Two faults sat between the last hit and the result, where only a film shows them (the photos start at the finished page; "victory first" is
the one that did catch the second).

- A light look (Arcana, The Gate) wears night colours while a game is played. It went back to day as soon as `snapshot.isCompleted` was true,
  but the last hit plays for two seconds after that: white words on an ivory plate. `LookSkin.use(_:playing:decided:)` keeps the night until
  `GameCompletionOverlay` is drawn (`showResult`).
- A whole page must not use the board's pop-up transition: `.scale` alone starts at 0, so Victory grew out of a small see-through picture. Pages use
  `.lookPage(…, .over)`, and a big word on them waits until the sweep has all but passed (`manner.page * 0.85`).

## A sideways page is its own page (2027-01-01)

Victory and Defeat drew the card's picture over the whole screen: fine upright, but a phone on its side blew one eye up to the size of a hand, and the words lay on it. Looks that
draw a scene need one for each way the phone is held: the scene at the left, the words in a column of their own at the right (`LookResultModel.Aside`; rank-ups: `LookMomentStage`).
Check three more things sideways: a button in the look's colour on a field of that colour (Ink's lime on lime), a number that hangs below its portrait at the foot of the screen
(Observatory's life), and a word that is drawn larger than its frame next to a second button (Ink's phase).

- A name on a picture is `ArenaMenuStyle.caption` on a foot of `captionShade`, never `text` on a fade to the page's ground: on a light look that is navy on grey haze. Where the whole
  picture dissolves into a light page instead, it has to be gone before the name starts (`PlayPage.heroBand`). A way in with a picture is the look's own `LookDoor`.
- `.frame(maxWidth:maxHeight:)` takes all the room it is offered, so a panel with little in it stands as a tall empty box. To be "as high as its content, at most this", measure it in a
  small `Layout` (`ArenaPanelSize`).
- A pinned heading covers what a list scrolls to when the list is hardly taller than the row: no pinned headings on a phone on its side.
- To judge a look's page in seconds, draw it in a little Catalyst window app: the real view files, the real asset folder compiled with `actool` (a copy: links are skipped), and card art
  from disk. Cut-out figures work there, which the Simulator can't do.

## Never fade something out on a bouncing spring (2027-01-01)

In the rank-up the old badge left on the new one's spring (damping 0.55). While that spring settles the opacity stays a hair from 0 for about half a second, and on film the badge's small tag
stood there alone at full strength, in every look. It can't be seen in a still picture, `ImageRenderer` or a Catalyst copy (`drawHierarchy`): only in the simulator's film. What leaves gets its own
`.easeOut` (`.asymmetric(insertion:removal:)`), and a view with filters, shadows and overlays a `.compositingGroup()` under its transition so that it fades as one picture.

## What hangs on a view that draws nothing never runs (2027-01-01)

`content(nil).background { loader }` with a `content` that returns nothing for nil has no view to hang the loader on: The Gate's Profile niche waited for a picture nobody was
fetching, on phones too, and passed for "the Simulator can't cut figures out" in every photo. Put the content in a `ZStack`. An empty place in a photo is a fault until the
fallback has been seen working.

## A page that is left goes behind the ground (2027-01-01)

SwiftUI moves a view that is being removed from a `ZStack` behind everything else at its depth. The menus' pages and their ground lay at the same depth, so in every look the old page was
gone at the first picture, whatever its removal transition said, and a page change showed an empty ground. The ground now has `.zIndex(-1)`. Three more things from the same hunt:

- The ground belongs to its page: switched at the first touch, the next page's ground stood behind the old page's words. It has the page's id and a turn of its own (`.lookPage(…, .ground)`).
- Play lies over the pages instead of replacing them, so they keep their state. They are uncovered by Play's own sweep (`LookPageUnder`), and a page that changes while Play covers it
  needs a transition that hides it: with `.identity`, or none, a removed view still stands there for as long as the change around it is animated.
- While the new page is built the phone is busy, and the old page's removal runs on all the same. Two transitions that must share an edge need one clock: the new page writes how far it is
  (`LookPageTurn.swept`), the old one reads it.
- A page that is laid out tipped (`rotation3DEffect`) has no screen edges: its `safeAreaInsets` are 0 and `ignoresSafeArea` does nothing, and in the app that stayed so when it stood
  again. Tavern's Home came back a head too low, its sheets with a black strip above and below. Tip it with a `GeometryEffect` and `.ignoredByLayout()`.
- A value computed from an `Animatable`'s own progress is animated a second time by the transaction and runs behind: `.animation(nil) { $0.opacity(x) }`.
- A page change can be tried on the Mac in seconds: a small Catalyst app with `LookMotion.swift`, `LookManner.swift` and two plain pages, `usleep` in the new one's body, pictures by
  `drawHierarchy`. That doesn't see a moving `Canvas` (it shows an old picture of it), so the sweep itself is judged on film.

## A full board of drawn cards: one picture each (2027-01-01)

Ember's plates have rims, ribbons, shadows and lit figures. As SwiftUI views forty of them would be thousands of layers; `EmberTile.paint` draws each into one image on a
queue of its own and the view shows an `Image`. What made that work: the key names everything that changes the picture, the last picture of the same card stays until the
next is ready, and light (playable, attacking) is a separate picture behind it, so a change of light redraws nothing. To judge such views on a Mac, `ImageRenderer` runs no
`.task` and no `UIViewRepresentable`, so give the preview the same painter called directly. And a figure cut by the art's own edge looks wrong in the open: hide that edge off
the screen or under something (`EmberScene.place`), or keep the figure in its frame. Two more from its menus: a rule like "no word on a face" holds only as code. Keep the
page's places as plain numbers in one file without SwiftUI, let the page and a unit test read the same ones, and ask the test for heads in every corner. And a nested function
that reads `self`'s `let`s inside a struct's `init` type checks alone but fails to compile ("may only be initialized once"); give it local values.

## Words on the effects stage: on the look's plate, in their own place (2027-01-01)

Words drawn inside the stage's `Canvas` can't use a look's views, so "Mirelle is out" stood on one black box in all six. Anything said on a plate goes through
`BoardFXStage.notice` (shown by `BoardFXNotice` on `LookPlate`). A big word gets a place with a test, not an offset from the nearest thing: a commander's name was pushed up
from its card and ended behind it (`BoardFXShow.nameSpot`, `testACommandersNameIsNeverBehindItsCard`). A film fixture that plays on to the result must call
`LookSkin.use(playing:)` each time it draws, as the app does, or a light look's page shows night letters on paper.

"First strike" was the last plain tag: it isn't a moment but an event of its own, so the sweep for the others missed it (`BoardFXStage.notices` carries it now). And a sign that two
states share keeps its identity when its words change: "Your turn" jumped to the other side of the table as it faded, until the turn banner got an `.id` of player and turn.

## A mark that shows twice: look for the board it was first made for (2027-01-01)

Night and the storm count lay on the opponent's life in every new look. `boardPhasePresentation` (`Board/NativeGameView.swift`) hangs them under the classic board's top bar
whenever the board is not the Tavern table, and the Arena board came later with its own place for them. When something stands on the Arena board twice, search for
`!isTavernBoard`: it also means Arena. `LookTourUITests` now counts `board.tableHints` at `zone-inspection`.

## Show what is ready; don't wait for what makes it nicer (2027-01-01)

Four looks showed a commander only once Vision had cut out the figure, so the first page after a start had an empty head. `Patience.show` (`Looks/Modern/FigureFit.swift`)
gives a view the plain art after 0.35 s and the figure when it comes: use it for any picture that waits for a slow extra. On a GitHub Mac a debug build works half a
minute on every draft, so a picture run waits for the page's own words ("Pack N of 13"), never a fixed time. And look at numbers at the size a phone shows them: Arcana's
number face draws "/" as a hairline, so 4/4 read as 44.

## Own icons as symbol sets, and a new test that never ran (2026-12-31)

A custom `.symbolset` needs only the medium-size drawing to scale with text, but the guide lines of all three sizes: without them `actool` refuses every icon, which a type
check never shows. Its drawing must be one filled outline: `scripts/looks/glyphs.py` turns Phosphor's
strokes into that. Write `Image(sign:)`, never `systemName`; `LookGlyphTests` names an icon without a drawing. `apps/ios/Package.swift` lists its test files by name: a
new portable test runs only once it is added there, so check that the count of tests went up.

## A part that is missing in the app can look finished in every preview (2026-12-31)

Ink's portrait never let its commander step out: the artist's file held a comment where the cut-out belonged, and its own pictures were drawn from the
design. Compare real-app pictures with the approved design part by part, and search a new look's folder for comments that promise something.

## A theme's picture run must open what hides behind a touch (2026-12-31)

The in-game settings kept an old leather plate in all six looks because no picture showed them. `LookTourUITests` opens sheets through fixture switches
(`MAGICMOBILE_PREVIEW_OPEN_MENU`, `..._OPEN_LOG`, `CARD_DESIGN`): add a step for every sheet a page can open. GitHub cancels a job that waits about
15 minutes for a runner, so a missing shard is not a failed one: run it again.

## An overlay does not get the environment set before it (2026-12-31)

`board.environment(\.look, x).overlay { Hand() }`: `Hand` does not see `x`, because the overlay stands outside what the modifier wraps. The opening hand kept the
old cards in every new look for that reason. In `NativeGameView` each layer over the table gets `arenaBoard` and `look` itself.

## A contract that hands out one tile makes every theme look alike (2026-12-31)

Six looks could draw a deck tile and page parts, but the app placed them; the result was one page with six frames. `Looks/LookPages.swift` hands over whole
pages: the app gives data and its working buttons, a look decides what a deck is and where everything stands. With hundreds of rows, hand over data that is
worked out when first read (`LookDeck.tile`), or a page that lays itself out loses the laziness of the list it replaced.

## A green test run can fail its GitHub job (2026-12-31)

GitHub starts a step's shell with `bash -e`. `set -uo pipefail` does not turn that off, so a last `grep "failed"` that finds nothing (the good case) ends
the step with 1. Write `set +e -uo pipefail` when a step collects results and then decides its own exit code (`.github/workflows/ios-screens.yml`).

## Test card art on an emulator that is online (2026-12-31)

The Android emulator starts with Wi-Fi and data off (`svc wifi enable; svc data enable`), so a build with broken picture addresses looks fine: built-in art shows
and the rest is simply blank. Check with a card the app has never shown. Doing so found two old bugs in `CardArtwork.kt`: a failed or cancelled fetch
counted as "tried lately" for 30 minutes, and a second view of the same card asking during the first fetch got nothing and never asked again. A cache that
remembers *asking* must say what happens to everyone who asks while the answer is on its way.

## How to add an entry

Newest first, under the right heading. Keep each one to a few lines:

```
- YYYY-MM-DD (who): What went wrong or surprised you. **Fix / rule:** what to do instead.
  Where: file paths, PR or workflow run.
```

If an entry turns out to be wrong or stale, correct it in place and add the date. Don't append a
contradicting one.

## Style and Android parity

- 2026-12-31 (Claude): The whole iOS app can be type-checked in about 80 s without a build: `swiftc -typecheck -wmo` over `apps/ios/MagicMobile`
  with the voice library's simulator frameworks on `-F`, the on-device package compiled to a module first, and a small module map for
  `CMagicEngine`. **Without `-wmo` it starts one compiler per file and takes many times longer.** Give every checkout its own output folder: a
  shared log is overwritten by the next run and then "0 errors" belongs to someone else. And read the errors, not the exit code: a wrapper script
  that ends in `tail` or `grep` returns 0 for a failed `swift test`.
  Where: `docs/THEMES.md`, `Looks/`.

- 2026-12-31 (Claude, card art): Scryfall turned its pictures into WebP under new names. After January 1, 2027 `small`, `large`,
  `art_crop`, `border_crop` and PNG hotlinks are gone, and `normal` is called `jpeg`; use `thumb`, `grid`, `display`, `art` and `crop`
  (https://scryfall.com/blog/new-webp-images-jpeg-deprecations-237). Builds before TestFlight 91 / Android 61 ask for the old names,
  so they show only art already saved on the phone. **Rule:** name sizes through `ScryfallPicture` (iOS, Android) or `SCRYFALL_SIZE`
  (web), let `image/webp` through every type check, and read Scryfall's blog and API changelog when planning a release.
  Where: `NativeDeckArtwork.swift`, `ArtworkTransport.kt`, `apps/web/src/core/tokenArt.ts`, `apps/site/scripts/build-decks.mjs`.
- 2026-12-31 (Claude, draft pages): (1) A saved thing that opens by itself hides its replacement: Caleb's Classic draft from
  December 3 reopened on every tap of Draft, so he never met the 13-pack draft that replaced it. **Rule:** a front page offers
  Continue; it doesn't jump. (2) A card with the player's own picture has no meaningful art box: cropping to it filled the
  Victory screen with lettering. Show the whole picture where it is the hero (`CustomCardArt.shared.revision(forName:)`).
  (3) `Pack3D.swift` has no UIKit, so an `SCNRenderer` snapshot on the Mac draws the real packs for a preview.

- 2026-12-30 (Claude, art to the top edge): `.padding(.top, -inset)` together with `.ignoresSafeArea(edges: .top)` moves the
  art up twice: ignoring the safe area already starts it under the clock, and the negative padding lifts it by the same
  amount again. **Rule:** one container ignores the safe area, and you add the inset yourself: to the art's height, and as
  padding above whatever must stay clear of the clock. Read the inset from the `GeometryReader` outside that container.
  Where: `PlayScaffold` (`Menus/PlayPage.swift`), `ArenaHomeView.portrait`.

- 2026-12-30 (Claude, combo tiles): combos ran into each other in the sideways row because each tile stood in a fixed 276 pt
  slot while three cards and their plus signs took 326 pt; SwiftUI draws the overflow over the next tile without a word.
  **Rule:** a tile's width comes from its content (`ComboTile.width(cards)`), and the row or grid asks the tile for it. A
  number typed at the call site goes stale the first time the card size changes. Where: `DeckStudio/Showcase/PageKit.swift`,
  `DeckRecommendations.swift`.

- 2026-12-30 (Claude, brackets and recommendations): (1) Regenerate the iOS project with `--spec native-engine.yml` (below);
  the plain `xcodegen generate` drops the native engine's settings without a word. (2) The catalogue has no power, toughness
  or artist: `card-faces.json` does, for the picture Scryfall's `cards/named` picks. The web's usual art is the engine's own
  printing, a different picture by a different artist, so the showcase look asks for `cards/named` (`showcaseArtURL`) and a
  card with a chosen printing shows as printed. (3) `oracleText` still holds XMage markup, `&bull` without its semicolon
  included. (4) A new `Resources/*.json` needs a line in `apps/web/scripts/prepare_data.py`, `scripts/android/prepare_assets.py`
  and the `inputs.file` list in `apps/android/app/build.gradle.kts`. (5) The simulator tool refuses when nobody is at the Mac.

- 2026-11-01 (Claude, trophies on Android and web): the same scroller clips differently on each platform. iOS cuts all
  four sides. CSS `overflow-x: auto` makes `overflow-y` clip too, at the padding box. Compose's `horizontalScroll` cuts only
  left and right and leaves 30 dp above and below (`clipScrollableContainer`, read from foundation 1.7.6), so the season
  shelf's glow clipped on iOS and web but not Android. **Rule:** check the platform before copying a glow fix. Compose's
  `Modifier.padding` also refuses negative values, so the iOS fix doesn't port as written. On Android, `colorAdjust` and
  `alpha` layers cut at the box's bounds: a greyed medal's layer is 78 dp around a 46 dp medal to keep its glow. On web,
  `.mprofilecoin > span` styles the label and would also catch `AwardMedal`'s `<span>`, so the medal sits in an `<em>`.
  Filtering `shelf` rows out of the Awards row must decide the card too, or a player with only trophies gets an empty card.
  `apps/web/node_modules` can be a symlink into another checkout, where `npm ci` would rewrite that checkout's packages.
  In a fresh worktree, vitest fails with ENOENT on `public/generated` until `python3 apps/web/scripts/prepare_data.py` runs
  (offline, git-ignored). Put `env JAVA_HOME=...` before `zsh scripts/dev/heavy.sh`, not after `--`, so `--stop-gradle` finds
  Java. `heavy.sh`'s lock isn't first come, first served: a later job can jump ahead of one already waiting.
  Where: `ranked/ProfileVisuals.kt`, `apps/web/src/ui/menus/profile.css`.

- 2026-10-30 (Claude, profile frame rate): `.shadow` on a view that holds other views is worked out from all of them, again
  on every frame a scroll moves it, and `ArenaGlassPanel` did that to every card on the profile's long plain `VStack`.
  **Rule:** a panel's shadow goes on its background shape; a shadow on a picture with transparency gets flattened with
  `.drawingGroup()` (pad it first or the glow is cut, `AwardMedal`). The profile can't simply become a `LazyVStack`:
  `RankedUITests` and `ProfileHistoryUITests` expect `profile.season` and `profile.history` to exist on opening. Repeating
  motion off the board uses `AmbientLoop`, not `repeatForever`, and `TimelineView(.animation)` always gets a
  `minimumInterval`: uncapped it runs at 120 a second on ProMotion. Also: Xcode 27.2's `simctl` and `devicectl` are
  scripts that run `xcodebuild -runFirstLaunch` when CoreSimulator is older than they expect, and without an admin
  password that hangs forever with no message. If one hangs, Caleb runs `sudo xcodebuild -runFirstLaunch` once.
  Where: `Board/ArenaBoardViews.swift`, `AmbientMotion.swift`.

- 2026-10-29 (Claude, name gate): every install and browser makes an anonymous Supabase account on first open, so of
  720 accounts 716 had no name and showed nowhere (no leaderboard, friends or saved games). **Rule:** a profile that is
  reachable but nameless gets the name screen before the menus (`PlayerAccount.needsName`: phase ready and no username;
  iOS `NameGateView` over the root, Android `menus/NameGate.kt` over `OnDeviceRoot`, web `NameGate.tsx` in `.mroot`), with
  Google (and Apple on iOS) for players who already have a profile. Offline or with the server down it never shows, so
  nobody is locked out of playing. Don't claim a test name on the live server from a test browser: it makes a profile.

- 2026-10-28 (Claude, card picture sync): the phones named custom card pictures by a hash of the card key, so the
  files alone can't say which cards have pictures, and iOS hashed `"card:" + full name` while Android hashed the name
  and the web keyed by front face. **Rule:** the card key is the front face, trimmed, lower case on every platform
  (`CustomCardArt.cardKey`, web `artKey`); the phones keep `index.json` of keys beside the files. A new Supabase
  Storage bucket needs its own `storage.objects` policies (none exist by default). Where: docs/CARD_ART_SYNC.md.
- 2026-10-28 (Claude, Galaxy S23 Ultra report): on a 3-button phone the Back/Home/Recents bar stayed on screen during
  games; the board only kept clear of it. **Rule:** a game hides every system bar (`HideStatusBarWhileShown` hides
  `systemBars()`, swipe shows them for a moment), so the board runs edge to edge on 3-button phones as on gesture ones;
  Android's one-time "Viewing full screen" notice is the system's. The hand's hold-to-magnify and slide both work on
  the emulator with 3-button navigation at 420 and 480 dpi: to test by adb, the resting hand's touch strip ends about
  40 dp above the rail (log `rect` from `ArenaHandTouch` if unsure), `input swipe x y x+2 y 2500` run in the
  background is a hold (screenshot mid-swipe), and a swipe that moves from its first frame is a scrub, never a hold.
  Where: `board/LandscapeBoard.kt`.

- 2026-10-27 (Claude, stack tab): in `board/ArenaBoardViews.kt` the imported `testTag` is the semantics property
  (`androidx.compose.ui.semantics.testTag`), so `Modifier.testTag(...)` there fails to compile ("cannot be invoked as a
  function"). **Rule:** set it inside `.semantics { testTag = ... }` in that file. Where: `ArenaStackTab`.

- 2026-10-24 (Claude, Android freeze log): the app's JVM unit tests (`:app:testDebugUnitTest`) build `OnDeviceSession` without
  `unitTests.isReturnDefaultValues`, so any `android.*` call the session reaches (`SystemClock`, `Build`, `Debug`) throws there.
  **Rule:** code the session calls on every poll uses `System.nanoTime()` and wraps device lookups in `runCatching`; keep the
  pure part in core. The freeze log lives in `OnDeviceDiagnostics.directory` (`noBackupFilesDir/Diagnostics`). Where: core `game/FreezeLog.kt`, app `ondevice/FreezeLog.kt`.

- 2026-10-23 (Claude, deck sync Android): (1) Android's `DeckStore` reads every `*.json` in `filesDir/decks-v1` as a
  deck, so a file put there (the sync record) makes the whole library unreadable; the record lives beside it in
  `filesDir/decks-v1-sync.json`. (2) The saved `Deck` keeps names to 300 characters (validateDraft allows 512 bytes), so
  `forkName` takes a character limit too. (3) `heavy.sh --stop-gradle` runs `gradlew --stop` without your `env
  JAVA_HOME=...` prefix and fails ("Unable to locate a Java Runtime"); stop the daemons yourself with `JAVA_HOME` set.
  Where: core `studio/DeckSync.kt`, app `studio/DeckLibrarySync.kt`.
- 2026-10-23 (Claude, Android Arena board phase D): (1) Inside a `BoxWithConstraints`, `maxWidth` read from a nested
  Row/Column/lambda fails to compile ("cannot be called in this context with an implicit receiver", the scope DslMarker):
  copy it to a `val` at the top of the BoxWithConstraints block. (2) A layer that "steps aside" (View Battlefield) drops its
  content from composition instead of SwiftUI's `opacity(0) + allowsHitTesting(false)`: Compose has no hit-test switch, and a
  pointer-consuming invisible layer would still block the board. Keep a browser's picks in state above the frame's content so
  they survive. (3) The Filament D20 scene draws over the board with `View.BlendMode.TRANSLUCENT`, a zero-alpha clear colour,
  `UiHelper.isOpaque = false` before `attachTo` and a non-opaque TextureView (`D20TableScene(onBoard = true)`); runtime
  still unchecked on an emulator. (4) The worktree guard refuses `cat >> file <<EOF` appends and multi-step python edits
  mixed with greps; use the Edit tool. Where: `apps/android/app/src/main/java/io/magicmobile/android/board/ArenaBrowsers.kt`,
  `ondevice/StartingRollTable.kt`.

- 2026-10-23 (Claude, Android Arena board phase C): four things that differ from SwiftUI. (1) Compose hit-tests overlapping
  siblings exclusively, so a full-screen hand surface would swallow every tap on the lanes: the hand's touch boxes are the
  fan's band and the popped card's frame (`Modifier.place(rect)`), the iOS `touchSurface`/`carrySurface` pair. A full-screen
  Box with no pointer modifier of its own (the overlay and panel layers) does not block the table. (2) Per-tile 3D lean needs
  each tile's global frame at draw time; the Arena lanes and piles lean as one `graphicsLayer` each (`arenaLean`, rotationX
  with `cameraDistance` and the pivot under the screen's centre), and `boundsInRoot` still reports the leaned bounds for the
  arrows. (3) The glow border's light is a software bitmap per outline (`ArenaGlowImages`: `extractAlpha` with a
  `BlurMaskFilter`, drawn three times, the inner card cut with DST_OUT), drawn with `BlendMode.Plus`; never blur per tile.
  (4) `backs.scryfall.io` is outside `ArtworkTransport`'s allowed hosts, so the Arena card back stays the drawn leather back;
  widening the allowlist is a security change for Caleb. Also: in an isolated worktree the guard refused a heredoc Python edit
  once and allowed it once; the Edit tool always works. Where: `apps/android/app/src/main/java/io/magicmobile/android/board/`.

- 2026-10-22 (Claude, Android Arena menus phase B): three traps. (1) A screen moved inside the menu shell's page box sits
  under the top bar, so a full-screen cover drawn from it (Deck Studio's editor) ends up below the bar: the shell steps aside
  while the cover is open (`DeckStudioRootView(covered =)` sets `decksCovered`, which drops the top padding and hides
  `ArenaTopBar`). (2) `LocalArenaMenuBackdrop` carries into Dialogs and in-place overlays, so `PublicProfileScreen` drew no
  backdrop and showed the page under it; it sets the local false for itself. (3) In an isolated agent worktree the guard
  refuses heredoc Python, `sed -f` and `xargs` git calls; save the script in the scratchpad and run `python3 -I script.py
  <file>`. Also: the Mac's disk filled (ENOSPC) while three agent worktrees built at once; check `df -h` before parallel
  Gradle work. Where: `apps/android/app/src/main/java/io/magicmobile/android/ondevice/OnDeviceRootView.kt`, `ranked/`.

- 2026-10-22 (Claude, Android Arena menus): an agent worktree cut from `main` lacked the newest iOS Arena sources
  (orange `ArenaButtonFace`, the sans/serif `font()` mix, the `home-art-*` sets), which lived only on `claude/arena-mode`.
  **Rule:** before porting an iOS screen, check `git log --all -- <iOS file>` for a newer commit and merge it, so the port
  and `prepareBrandAssets` see the same files. In Compose, `runCatching { ImageBitmap.imageResource(id) }` does not
  compile (a try/catch around a composable call); resolve drawables through `R` so a missing one fails the build instead.
  Where: `apps/android/app/src/main/java/io/magicmobile/android/menus/`.

- 2026-10-20 (Claude, Arena mode): a pitched Blender camera (`tavern_table.py --pitch`) draws the far half of the mat
  narrower and its true centre above its visual middle. Cards placed on the canvas edge spilled onto the frame at the
  opponent's land row, and the compass sat about 50 pt high. **Rule:** measure the rendered plate (sample brightness
  rows with `magick … -crop Wx1+0+y txt:-` to find the mat's inner edge per row) before setting lanes. Move the emblem
  with `--emblem-y`. Render a portrait mat wider than the screen when the far rows need its full width
  (`arena_layout.json` portrait mat −16…456). Also: `print -r` writes `\n` literally in zsh. An asset
  `Contents.json` written that way breaks actool ("failed to read asset tags") with no file named; use real newlines
  as `install_tavern_assets.sh` does.
- 2026-10-20 (Claude): the hidden-card image `https://gatherer.wizards.com/Images/CardBack.jpg` answers 404 since
  Gatherer's redesign, so every face-down card fell back to its placeholder. **Fix:** Scryfall's card back
  (`backs.scryfall.io/large/0/a/0aeebaf5-….jpg`) in `CardImageURL.image("Hidden card")`; the Arena board caches it once in
  Caches (`ArenaCardBackArt`, only with the artwork consent). Where: `Board/CardImageURL.swift`, `Board/ArenaBoardViews.swift`.

- 2026-10-11 (Claude): the guided first game's coach (`GuidedGame.swift` / `GuidedGame.kt`) reads only
  the snapshot (prompt envelope, legal action types, stack, turn), not the board's interaction
  state, so it stays inside the SwiftPM package and the JVM core and both run the same
  `guided-game-cases.json`. **Rule:** a new coach note gets a case there first; a snapshot case is a
  patch over `base`.
- 2026-10-11 (Claude): the battlefield picker is gone; Walnut Tavern is the only table. At launch both
  apps delete the saved `magicmobile.boardAppearance`, so players stuck on an old skin return to the
  tavern. **Rule:** UI tests that need another board still pin it with the
  `-magicmobile.boardAppearance arena` launch argument (iOS argument domain, untouched by the reset)
  or `MAGICMOBILE_UI_TEST_BOARD_APPEARANCE` (set after the reset). Where: `MagicMobileApp.swift`,
  Android `MainActivity.kt`. Updated 2026-10-14 (Claude): the other boards' textures are gone; `arena`
  (the classic layout on a plain gradient) is the only other value, and anything else resolves to the
  tavern.
- 2026-10-11 (Claude): Android screens drift back to plain Material, `IosAlert` or `IosListRow`
  when a port reaches for whatever control is handy. **Rule:** follow `docs/TAVERN_STYLE.md` and use
  the `Tavern*` counterpart of the iOS piece; port the piece into `ui/TavernKit.kt` first if it is
  missing.
- Undated (recorded in `DESIGN.md`, Components): the menu and the board used two
  slightly different golds because `MagicPalette` kept its own copy. **Rule:** new code takes colours
  from `GameBoardTheme.current` / `TavernPalette` / `BrandTheme`, never a fresh literal.
- 2026-10-03 (Claude): parity golden entries for a new adapter case can be written by hand in the
  iOS format, but only count once regenerating on iOS gives no diff:
  `MAGICMOBILE_WRITE_PARITY_GOLDENS=1 swift test --package-path apps/ios --filter ParityGoldenTests`.
- 2026-09-24 (Claude): Apple's fonts can't ship on Android. Inter, Source Serif 4 and Nunito stand
  in, with widths fitted by `AppleFontMetrics`. Small wrap differences against iOS are expected; a
  layout that only fits with SF metrics isn't.

- 2026-10-11 (Claude): the held card inspector can't take taps: `inspectionTouchPassthrough()` turns hit
  testing off while a finger holds the card, so a button on it only works when the inspector was opened
  explicitly. **Rule:** anything a held inspector must show without a tap happens by itself (the double-faced
  flip turns after 1.4 s); give opened inspectors a real button as well. Where: `Board/CardInspector.swift`,
  `board/InspectorViews.kt`.

- 2026-12-31 (Claude): A `GeometryEffect` on a view that ignores the safe area moves it by more than its own offset: once the view no longer touches the screen's edge
  SwiftUI gives its safe area back, so `BoardImpactShake` dropped the whole board about 50 points while it shook. Nobody saw it because it lasted half a second.
  **Fix:** `.modifier(effect.ignoredByLayout())` for any motion that is only for the eye. Where: `NativeGameView.boardObservationChrome`.
- 2026-12-31 (Claude): A shader's first use builds its program and drops frames, which falls on the first hit of a game. **Fix:** `Shader.compile(as:)` (iOS 18) as the
  board opens (`BoardFXStage.warmUp`).
- 2026-12-31 (Claude): `zIndex` counts among all children of a `ZStack`, so flying cards with a `zIndex` covered the hits and numbers drawn after them. **Fix:** give
  things that order themselves a `ZStack` of their own.
- 2026-12-31 (Claude): Judging an effect needs true speed and every frame, and a GitHub simulator draws about 6 frames a second. **Rule:** slow both the effects' clock and
  the simulator's animations ten times (`BoardFXTime`, `SimulatorSlowMotionAnimationState`), film with `simctl recordVideo`, speed it up after. See "Filming" in `docs/MOTION.md`.
- 2027-01-01 (Claude, The Gate's Profile): a `LookProfileStage` begins under the page's header, so its first `ArenaMenuStyle.barHeight` and a
  little more are never seen. Place a face below that line, not at the top of the stage. Look at the crop of the face in a page's photo, not only
  at whether a picture is there: this one hid the eyes through two rounds of "the picture shows now".
- 2027-01-01 (Claude, TestFlight 92): the committed Xcode project must come from `native-engine.yml` (`cd apps/ios && xcodegen generate --spec
  native-engine.yml --project . --project-root . --no-env --quiet`). Generated from `project.yml`, as the GitHub photo runs do for themselves, it
  still compiles and links for the App Store, but without the rules engine: a good Release compile proves nothing here. Run the `ios-fast`
  preflight (`generated-project`) on a release branch before its first compile, not last.
- 2027-01-01 (Claude): Board shaders without a simulator. `xcrun -sdk macosx metal BoardFXShaders.metal -o fx.metallib`, then a small macOS SwiftUI program with `ShaderLibrary(url:)` and `ImageRenderer` draws
  `Rectangle().colorEffect(...)` at eight times over a picture of a board: a sheet of every scene in seconds, on a dark and a bright look. **Rule:** tune a shader this way first, then film it in the app; it shows the picture, not the timing in
  the game or the cost on a phone.
- 2027-01-01 (Claude): Keep what a scene looks like in a file that knows only rectangles and seconds (`BoardFXSceneArt.swift`): the Mac program then compiles the app's own file, and sheet and app cannot drift apart. SwiftUI calls a stitchable function by name with
  any arguments and the type check says nothing when they don't match: the picture is just missing. **Rule:** change a shader's signature, its call and its line in `BoardFXStage.warmUp` together.
- 2027-01-01 (Claude): A word cut into letters (`LookLetterSheet`) takes its shadow with it: a wide soft one is cut too and flies along as a grey slab behind a large letter. **Rule:** a tight shadow on words that arrive by letter.
- 2027-01-01 (Claude): A camera over the board must not move what you reach for. **Fix:** the same `GeometryEffect` twice with one animated clock, the board's forwards and the hand's and the buttons' backwards, both
  `.ignoredByLayout()`, so touches and anchors never see it. Where: `BoardFXCamera`.

## Gameplay

- 2026-12-30 (Claude, the stack while you choose): "View Battlefield" showed the table without the card on the stack, the very
  card the choice was about. The board hides its stack card, caption and corner whenever a choice screen is up
  (`browserOpen`), and each screen kept "stepped aside" in a `@State` of its own, so the board never knew. **Fix / rule:** the
  board owns `arenaPeeking` and hands it down as an environment binding; while it is true the stack card shows, opens and
  doesn't tuck itself, and the table isn't dimmed for choices that aren't on it. Any new choice screen must use
  `ArenaPeekButton`, which sets it and clears it when the screen goes; never a button with only a local flag. Android still
  has the bug. Where: `Menus/ArenaMenuKit.swift`, `Board/NativeGameView+Arena.swift`.

- 2026-10-28 (Claude, "won't let me tap mana to pay propaganda cost", TestFlight feedback): a mana payment asked
  while someone else holds priority (Propaganda or Ghostly Prison's attack tax, paid while attackers are declared and
  before anyone has priority in that step; Rhystic Study; ward) came with an empty `canPlayObjects`, so the apps let
  nothing be tapped and Auto Pay was dimmed. Upstream XMage lists playables for the priority player only, and
  `PlayerImpl.SILENT_PHASES_STEPS` lists none at all in DECLARE_ATTACKERS/PRE; its desktop client lets you click any
  card regardless. **Fix / rule:** `ViewProjector.project(game, seats, query)` takes the question being published;
  for PLAY_MANA / PLAY_X_MANA the paying seat gets its activatable mana abilities (`getAvailableActivatedManaAbilities`,
  the same test a tap gets from `HumanPlayer.playManaAbilities`) instead of upstream's priority-only list. Engine
  change: a new native build for every platform. Test: `RealStackResponseTests attack-tax`; probe:
  `scripts/lessons/capture_targets.py`-style replay of an attack into Propaganda.

- 2026-10-27 (Claude): Gogo's "copy which ability?" target, asked in the declare attackers step, showed "Choose attackers."
  and 1 Attacker and the game could not go on: `ArenaCombatPhase` (iOS, Android, web `combatPhase`) took any target
  prompt plus a declare-attackers/blockers step name for the attack declaration. **Fix / rule:** combat is the prompt's
  own marker, `isCombatSelection` (`GAME_SELECT` answered with a target); never infer combat from the step name alone.
  `MobilePromptPresentation`'s step fallback now also defers to that marker.
- 2026-10-27 (Claude): Smart pass let your own trigger resolve whatever you held, so Gogo could never copy Zur's attack
  trigger (no priority with the trigger on the stack). `respondsToStack` is too broad for your own items (any counterspell
  says yes). **Fix / rule:** on your own top item, stop only for a non-spell, non-mana row with an explicit
  `respondsToStack: true` (`hasAbilityResponse`, all three platforms + parity/smart-pass-cases.json).
- 2026-10-27 (Claude): iOS showed the default art first, then swapped to the chosen printing, every game: the view's offline
  pass fell back to the card's default art when the chosen printing wasn't saved, and live-fetched chosen printings were never
  saved. **Fix / rule:** save a fetched printing under `printingKey` like default art; the offline pass passes
  `defaultArtFallback: false` when live images are on; CardArtChoices prefetches the playing deck's printings. Android never
  had it (one load call, writes its cache file). The web board ignored chosen printings until core/artChoices.ts.
- 2026-10-27 (Claude): Custom card art is drawn over the art box (8%/14.5%/84%/38.5%, the same window the illustration crop
  uses) of the real card image, so names and rules stay real and art-only views get the picture for free. Device-local
  only (CustomCardArt on iOS/Android, IndexedDB on web); nothing is uploaded.
- 2026-10-27 (Claude, tables): one guest leaving ended the match for everyone. The relay keeps the table; the apps failed it:
  `beginLobby`'s `onDisconnect` (it replaces `attachRelay`'s once the lobby opens) and an `end` packet from any guest both
  called `fail`. **Rule:** once the game is on, only the host leaving ends it; a guest's `end` or the relay's `gone` makes
  the host concede that seat and send `left`, and an away guest can be voted out (TableLeaveRules on all three; PROTOCOL.md,
  Players who leave). Packets from a player who left are dropped (`gonePeers`).

- 2026-10-27 (Claude, starting roll): the Arena board's roll cover is see-through (black at 0.8), so anything the board draws
  under it shows: the opening hand appeared behind a three-player roll because XMage asks the mulligan as soon as the host
  answers the starting player. **Rule:** a board overlay that must wait for the roll checks `startingRollVisible`
  (`OpeningHandOverlay` on iOS and Android); the web keeps the roll up until its result has shown.

- 2026-10-27 (Claude, freeze log): testers saw "The last game froze" after every launch. `engine-quiet` counted another
  person thinking for 3 minutes at a table, and every 2 s main-thread hitch was asked about. **Rule:** `FreezeRules.stall`
  takes `waitingOnPerson`; the launch prompt asks only about stalls and hangs of 8 s or more, at most once in 3 days
  (parity/freeze-cases.json). TestFlight feedback with screenshots: `asc testflight feedback list --app 6784735182
  --include-screenshots --output json`, then fetch each screenshot's signed `url` (the bare `origin` link answers 400).

- 2026-10-25 (Claude, hand and discard): two ways a gesture or a multi-card answer died partway. (1) The Arena hand's
  posture rule rested the hand whenever a card was dragged, so a card carried out of the *spread* hand collapsed the row
  under the finger and the carry never landed. A spread hand now stays spread while its card is carried (a raised one
  still tucks). (2) A drafted multi-card choice is sent one native answer at a time; the board ended the plan after 5 s
  with no prompt, and cancelled at once when the pending answer cleared before the poll showing the next prompt, so a
  slow engine handed a discard of seven back after a few cards. **Rule:** `CardChoicePlan.expectsMorePrompts` says
  whether answers are still owed (then wait 30 s, not 5), and an unchanged prompt gets 2 s before the plan stops; real
  rejections still stop it through the command failure. Never change layout or posture under a live gesture.
  Where: `ArenaBoardModel` handPosture (all three), `CardChoicePlan`, the boards' card-choice drivers.
- 2026-10-29 (Claude, AI decks): `build_ai_decks.py` rebuilt every deck from EDHREC on each run, and EDHREC's average
  decks drift, so adding commanders would have silently changed the measured decks; and a bracket combo that includes
  the commander (Kinnan + Basalt Monolith) made it try to swap out the commander forever. **Rule:** the builder now
  keeps every deck already in `ai-decks.json` (`--rebuild` to redo them) and swaps a combo's other card. Pick AI
  commanders whose plan works with one opponent (Caleb: Y'shtola is good, but not 1v1).
  Where: `scripts/ranked/build_ai_decks.py`, `docs/cloud/power-high-decks.md`.
- 2026-10-30 (Claude, deck updates): Android's `InputStream.readNBytes` needs API 33, and `runCatching` hides the
  `NoSuchMethodError`, so a download on an older phone would fail silently. Use `readBytes` with a Content-Length check.
  The AI deck file now updates from the server: a revision is only newer than the file the app shipped with, so a
  later app build can't be downgraded by an old offer. Where: `AIDeckDownloads.kt`, docs/SERVER_CONTROLS.md.
- 2026-10-30 (Claude, deck review): `deck_power.py ladder` shows the ladder bands in `deck-power-weights.json`, not what
  players get. Live Ranked takes its target from `ranked_ai_tuning`, and the picker skips the player's last 4 decks
  before taking the nearest 3, so a tier rotates through about 7 to 14 decks, not 3 per division. **Rule:** judge a
  tier's variety from the live bands with the recent window applied. Also, engine-heavy commanders (Korvold,
  Muldrotha, Kinnan Optimized) rate far below their formula because the AI cannot pilot them.
  Where: docs/cloud/reports/power-5.md, `AIDeckPool.pick`.
- 2026-10-30 (Claude, deck review): Gradle does not track `ai-decks.json` as a `:core:test` input, because
  `RankedParityTest` reads it straight from the iOS resources. After a ratings change `:core:test` reports success
  from the old result in seconds. **Rule:** add `:core:cleanTest` and check the timestamp in the result XML. A piped
  `heavy.sh ... | tail` also exits 0 when Gradle fails, so read `BUILD`. Where: `RankedParityTest.kt`.
- 2026-10-30 (Claude, power 5): the cloud session's background commands stop at 2 hours, so a 1,008-game calibration
  batch (about 3.2 h on 4 workers) was cut off at 619 games. Rerunning the same `ai_calibration.py run` command
  resumed it and replayed the interrupted game. A game that stops in the engine again on replay stays in the CSV as
  `engine-stopped`; `deck_power.py` counts only `ended` games with a winner. **Rule:** for batches over ~600 games,
  plan a second launch with the same arguments and append to the same log. Where: docs/cloud/reports/power-5.md.
- 2026-10-24 (Claude, deck Power): C3's precon round robin is not the only deck-strength data. Every calibration CSV
  in `docs/cloud/c3-results` and `c4-results` schedules both deck assignments per pair, so together they are 2,986
  skill-balanced games on the eleven Core decks, and they reorder the precons: Draconic Destruction wins 62% against
  precons but 45% overall (15% against The Ur-Dragon). The iOS catalogue has no power/toughness; creature stats come
  from pinned XMage's `Utils/mtg-cards-data.txt`. And a weight fit on eleven decks overfits: leave-one-out error was
  0.28 log-odds against 0.37 for "every deck is average". **Rule:** judge a deck rating with `deck_power.py check` (all
  CSVs, Bradley-Terry with going-first and per-file seat terms) and leave-one-out, not one run's order; rate decks by
  their own games where they have them. Where: `scripts/ranked/deck_power.py`, docs/DECK_POWER.md.
- 2026-10-19 (Claude, audio): AVAudioPlayer takes up to ~50 ms to start the first time, and making a player per
  play cost ~40 ms, so a card slam and its colour layer (since retired) started as a smeared flam. **Rule:** sounds meant to land
  together go through `GameAudio.playTogether` (one `play(atTime:)` on the device clock, set `lead` ahead), players are
  reused when idle, and `GameAudio.boardSounds` are preloaded when a game appears (`preload` existed on both
  platforms but was never called; Android's SoundPool skipped a first play still decoding). `simctl io recordVideo`
  records no audio: run a preview with `MAGICMOBILE_LOG_SOUNDS=1` and give the recording its soundtrack with
  `scripts/audio/demo_soundtrack.py`; pass `--rec-start` (the recorder's launch), since steps ~3 s apart otherwise sync
  one step off, and the turn banner crosses the step label. Where: GameAudio.swift/.kt, BoardFXOverlay, demo_soundtrack.py.
- 2026-10-19 (Claude, audio): pedalboard's `PitchShift` smears very short foley grains (under ~100 ms) into a faint
  tonal ring (seen as horizontal lines at 4-6 kHz in the spectrogram). **Rule:** to lower a recording's pitch, slow it
  down tape-style (`scipy.signal.resample_poly`), which also lengthens it naturally; keep pedalboard for EQ, compression
  and reverb. Kenney packs are Ogg, which afconvert cannot read: convert them with ffmpeg. Claude cannot listen, so check
  every render with `showspectrumpic`/`showwavespic` and a short-term loudness envelope before sending it to Caleb.
  A new cue's file is listed one by one in the Xcode project: after adding it to Resources/Audio, regenerate the
  project (`xcodegen generate --spec native-engine.yml …`) or it builds without it (GameAudioTests would catch it);
  Android stages the folder by itself.
  Where: scripts/audio/build_game_audio.py (`slowed`, `tavern_room`, `r_steal`), trials.py, SOURCES.md.
- 2026-10-19 (Claude): The dice table's recorded throws (`scripts/brand/d20.py --mode throws`) are tuned offline; the
  apps only play them. To change how a throw feels, change `START_DISTANCE`/`REST_SPOT`/`RAIL_KISS`/`PROFILES` and the
  picker, and check them with a quick harness that runs `simulate` and `throw_is_good` under Blender's bundled Python
  (`/Applications/Blender.app/Contents/Resources/5.2/python/bin/python3.13`; Homebrew's python3 has no numpy) before a
  Blender run. The resting face does not matter (the apps turn the die by a symmetry), and every throw must still touch
  the rail: `railTime` is required on both platforms and BoardPolishUITests expects "Rebounded from screen edge".
  Where: d20.py, `D20TableLayout` (`throwDepth` 11.5, 34–50 points per radius) in StartingRollDice.swift/.kt.
- 2026-10-19 (Claude): Ranked AI games used the shared "Who goes first?" preference (default "choose", and the
  Ranked lobby has no picker), so a ranked game asked the player to pick the starter instead of rolling the D20.
  **Rule:** a game's starting mode comes from `PlayMode.startingPlayerMode(preference:)` (Ranked always "roll"), not
  the raw preference, and resuming a ranked game never writes its "roll" back into the player's choice.
  Where: `OnDeviceRootView.swift`/`.kt` (`startingPlayerMode`), `PlayerRecord.swift`, `Ranked.kt`.
- 2026-10-15 (Claude, C1): `mm_record_game` now stores the server's standing at the moment a ranked game arrives
  (`20261015180000_ranked_record_points.sql`), but both apps upload a game as soon as it is recorded, racing
  `syncRank`, and `afterRefresh` uploads before it seeds. **Rule:** for ranked games, run `syncRank` first and upload
  after, or the rank history charts the points from before the game. A ladder floor can read only the current points:
  you can't fall out of a tier, so "start of your tier" equals "highest tier reached", and a stored peak can sit above
  the points (imported or seeded standings). Ladder SQL waiting for Caleb lives in `supabase/pending/`, outside
  `migrations/`, and is tested with `npm run test:ranked-pending --prefix supabase/tests`. Where: `docs/cloud/reports/c1.md`.

- 2026-10-11 (Claude): Arena-style smart auto-pass and phase stops needed no engine change. The poll
  already carries XMage's own playable list (`gameView.canPlayObjects`, with `manaAbility` marks) and
  the step, so the session sends the same `pass_priority` a tap sends. **Rule:** client-side pass
  scheduling belongs in `OnDeviceSmartPass` (iOS `OnDeviceYieldPolicy.swift`, Android core
  `game/OnDeviceSmartPass.kt`); an engine edit means a native rebuild on both platforms.
- 2026-10-11 (Claude): the Android app CI job runs `:core:contractChecks` but never the `:core:test`
  JUnit task, so a new core JUnit class only compiles there. **Rule:** call new core checks from
  `ContractChecks.kt`'s `main` so CI executes them.

- 2026-12-30 (Claude, checking Swift quickly): a whole-app type-check against the real iPhone SDK, with no build, takes seconds
  for a few files: `swiftc -frontend -typecheck` with every source, `-primary-file` for the changed ones, `-I/-F` at an earlier
  `Build/Products/Debug-iphoneos`, the `CMagicEngine.modulemap` from `GeneratedModuleMaps-iphoneos`, both plugin paths, and
  `-warn-long-expression-type-checking=120`. **Rule:** use it between edits and while other work edits files (a full build then
  fails at linking); it proves the types, not the app.
- 2026-12-30 (Claude, art and glows cut short of the edge): a ScrollView inside a padded page clips whatever reaches past the
  margin. **Rule:** put the margin on the content inside the scroll, not round the ScrollView.
- 2026-12-30 (Claude, half-width text in rows): `Text(...)` beside a `Spacer()` in an `HStack` is offered half the free width, so
  long names are cut with room to spare. **Rule:** `.frame(maxWidth: .infinity, alignment: .leading)` on the text, no Spacer.

## Performance

- 2026-12-31 (Claude, the engine gate's Mac has an older Xcode): the gate `magicmobile-issue4-nonsimulator.yml` compiles the
  whole app with Xcode 26.6. `OnDeviceRootView.lifecycleContent`, one chain of 150 lines, built on Xcode 27 and in the PR's
  `swift` job but failed there after 24 minutes ("unable to type-check this expression in reasonable time"). Split long modifier
  chains into named parts. Before starting the gate, time the app's functions with `-warn-long-function-bodies=1500` (the
  failing one took 2.0 s on Xcode 27) and look at the ones that grew since the last gate that passed.

- 2026-12-30 (Claude, AI search twice to three times faster): (1) **Profile before trusting an old profile.** October's said game
  copies; after they got cheaper, recalculating effects was 60%, and it was hidden in the same functions. (2) To prove a search
  change harmless, make the search repeat exactly: seed XMage's random numbers and its ids, run with `-XX:hashCode=2` (sets of
  abilities iterate by identity hash), and compare move, score and node count. Without that, unchanged code "differs" too.
  (3) XMage tosses a coin between equal first actions, so tests compare the score, not the target. (4) An upstream default
  field value (`= new ArrayList<>()`) runs in the copy constructor as well: every ability copy made five lists to throw away.
  (5) The browser engine searches on the game's own thread: anything a search marks on its thread must be undone when it ends
  (`RandomUtil.enterSearch`). Where: `prepare_upstream.py` (`FAST_PATCHES`), `tools/ai-calibration/SearchSpeed.java`.

- 2026-12-30 (Claude, build 88 slower and hotter): one game on build 88 reported 8.1% slow frames, 1185 MB and 33.6% CPU,
  against 1.0%, 761 MB and 25.4% on build 85 (the same iPhone 16 Pro Max, the Volcano table). A Time Profiler trace of a
  dev-signed build on that phone (`iphone-instruments-profiling`) said what it was: 43 to 47 stalls of 50 ms or more in 75 s,
  the longest 252 ms, nearly all the whole board's SwiftUI bodies worked out again. Inside them: the showcase card faces drawn
  live, button gradients painted by the CPU on every pass (about 7% of the main thread), and the breathing glow asking for 30
  passes a second. **Undo was not it:** a save takes about 25 ms. **Fix:** a game card is drawn once into a picture
  (`ArenaFaceCache`: one a frame, 40 MB at most, only faces up to 200 pt wide and not tokens), a button once into a stretchable
  one (`ArenaButtonArt`), the board's glow and foil run outside the app (next entry), and the AI thinks half as long in unranked games on
  the phone. The build with only the card pictures measured 4.4% slow frames; **the buttons, the glow and the shorter thinking
  are not measured on a phone yet.** Compare the next heat report from the same phone and table before calling it fixed.
  **Rule:** a new look on the board needs a heat report before release.
- 2026-12-30 (Claude, where a game's CPU goes): 75 s of the same trace, by thread: screen 46%, background tasks 27%, AI search
  21%, game thread 5%. (1) **Any SwiftUI step on the board costs the whole board:** a third of the main thread was the display
  link walking the view graph for the breathing hand glow and the commanders' foil, though neither view did any work itself.
  They now run on Core Animation (`Board/SystemBreath.swift`). **Rule:** nothing on the board loops through `TimelineView`,
  `repeatForever` or a state change; give it to a layer. (2) `JSONValue` through `JSONDecoder` was a quarter of the background
  work, 10 ms a snapshot on a Mac: `JSONFastReader` does it in 0.5 ms and leaves anything unusual to `JSONDecoder`; the
  adapter re-encodes with `looseData()`. (3) **Engine, not done, needs a native build:** `Json.append` calls `object(v)` for
  every key, which checks every key again (quadratic); of the AI's time about 44% is copying the game, 17% clearing those
  copies away, 3.5% random UUIDs from the secure generator, and only 16% rules. Speeding those up lets the same search see
  more in the same time. The new version is not measured on a phone.
- 2026-12-30 (Claude, 2.6 GB peak): that same game peaked at 2608 MB with two memory warnings, and build 79 did it too, so it
  isn't the menus or card art. The likely cause is the engine's heap growing while the AI searches (it usually lives at 150 to
  400 MB). A heap cap in `mm_graal_backend.c` could end a search with an out-of-memory error, so it needs its own phone test
  and wasn't tried.

- 2026-12-02 (Claude, iOS web parity pass): (1) To look at season-pass screens on a simulator without playing 50 games, seed the
  test store: launch once with `--ondevice-setup-ui-test` and `MAGICMOBILE_UI_TEST_PREFERENCES=<uuid>`, then write
  `magicmobile.pass.rewards` (`{"sleeve:2026-11": "2026-11", "gilded": …, "tables": …}`) into
  `<data container>/Library/Preferences/MagicMobile.UITests.<uuid>.plist` (`simctl get_app_container … data`) and relaunch with
  `MAGICMOBILE_UI_TEST_SOCIAL=1 MAGICMOBILE_UI_TEST_OPEN=collection|rankedHall|profile|play|decks`. Caleb's own defaults are untouched.
  (2) The board learns which deck is playing from the static `SeasonPass.playingDeckID` (set in `pinTable` as a game starts), so
  the per-deck sleeve reaches the pile without threading a deck through NativeGameView. (3) A plate sized to the stack card is
  too narrow upright (about 110 pt): give it a floor width and pin its right edge to the card's.

- 2026-12-02 (Claude, Android heat): Android games used 69% CPU against iPhone's 20%, and the heat reports put it all in
  "updates" (52% against 6%), not the board (14% against 13%) or the AI. Two causes found in the code, not on a device:
  (1) the card art memory cache held 24 MB of High (672 x 936, 2.5 MB) bitmaps, about nine cards, so a Commander board's
  twenty to forty cards fell out and were read and decoded again on every redraw (iPhone keeps 64 MB of board-size images);
  a card with only a Standard image also asked Scryfall again on every load. (2) iPhone apps run at 60 Hz unless they opt
  into ProMotion, but Android let a 120 Hz screen draw every animation twice. Fixes: a cache of a quarter of the heap
  (32 to 96 MB), no re-fetch of a key for 30 minutes, and the window's preferred mode nearest 60 Hz (MainActivity
  `DisplayRate`). The heat report now splits updates into cpuRender, cpuGC, cpuWorkers and cpuEngine so the next phone
  games confirm it. The emulator could not: offline there is no art, and a headless idle turn draws no frames. Also:
  every Android heat report said board "hearth" because that phone is set to the Hearth board, not a bug.
- 2026-12-02 (Claude, official precons): MTGJSON's deck files (decks/<file>.json.gz, about 50 KB each) give every
  Wizards Commander precon; 162 of 186 play in full on the pinned XMage once accents are folded (XMage spells
  "Lim-Dul's Vault", Scryfall "Lim-Dûl's"). Keep them players' decks only: adding them to the AI pool would change
  matchmaking that Power was tuned for. Android's AI deck parser mapped only "commander" to the commander section; the
  shared file says "commanders", so it now accepts both.
- 2026-10-18 (Claude): Instruments on Caleb's iPhone showed the board redrawing 30–60 times a second with nothing
  happening. Each glow's `TimelineView(.animation(minimumInterval: 1/30))` started on its own phase, so a few 30 Hz glows
  (plus the inspector's foil) drove SwiftUI at 60 Hz, and the AI thinking ring's `repeatForever` animation redrew every
  frame. Every update re-walks the whole board's display list (shadowed shapes even rebuild their shadow paths), so the
  cost follows the board's size, not the glow's; the app's own code barely shows in the samples. **Rule:** ambient
  timelines use `AmbientTimelineSchedule` (one grid, heat-aware, paused when `BoardActivity` says idle); a spinner that
  turns forever runs in Core Animation (`OrbitingArcView`). To name a ticker, export the time profile and run
  `scripts/ios/time_profile_summary.py`: gaps of 33.3 ms between display-link updates mean one 30 Hz timeline, 16.7 ms
  mean 60 Hz. Separately, `JSONValue.init(from:)` probes types with `try?`, and building those errors' coding paths was a
  quarter of the polling thread: skip decoding repeated replies (`OnDevicePollReader`) rather than editing the engine
  package's decoder, which ships with the engine.
- 2026-10-03 (Claude): a quiet Android tavern board used about 105% CPU on the emulator because
  breathing glows redrew every frame. **Fix:** one shared 20 Hz clock (`rememberBoardBreath` in
  `board/BoardSupport.kt`), read at draw time; it now uses about 45% CPU, and 0.6% with
  animations off. Any new ambient animation should use that clock, not its own
  per-frame animation.

## Website

- 2026-12-01 (Claude, web board, the "six things" pass): four traps. (1) Card Frames are off by default, so battlefield
  tiles are `.plain` with a `.pface`, not `.tile`: the commander foil, tilt and sheen written for `.tile` never showed. Style
  both. (2) Scryfall answers `/cards/named` and `/cards/search` at two requests a second and then 429s the whole address for
  minutes (the web game's own images too); fetch many cards in one `/cards/collection` POST (75 a request) instead
  (`apps/site/scripts/build-decks.mjs`). (3) Editing the web app while the autoplay driver plays through `web-live` hot
  reloads its page mid-game; an edit that briefly referenced a missing import threw and stalled the game. Don't edit during
  a recorded run. (4) Headless Chrome draws no WebGL by default, so a driver game shows the flat table and no effects; pass
  `--webgl --video` (SwiftShader, slow) to watch the worlds and effects in a recording.
- 2026-12-01 (Claude, web at PC sizes): the app's Browser pane is small and nearly square (about 530 x 570), so judging the
  web board or menus there shows a phone-like shape Caleb never sees. Emulate real windows (`resize_window` 1920 x 1080,
  1440 x 900, 1366 x 768) before calling a layout good or bad; the menus also zoom up to 1.5x past 1100 x 620 (`useMenuZoom`).
- 2026-12-01 (Claude, web three.js worlds and effects): three traps cost time. (1) Quads built in board space with y down
  wind clockwise on screen, and three.js culls them as back faces: every pass needs `side: THREE.DoubleSide`, or only the
  Points (which are never culled) show, on a black canvas. (2) The board measures itself after its first paint, and an effect
  that sized the world once from props kept 440 points on a 717-point board: keep the latest size in a ref and apply it on
  every render, and skip `renderer.setSize` unless the size really changes, because setting a canvas's size clears it. (3) The
  world is built when a game opens, so after hot reload the old world keeps running the old code: reload and replay the
  `?preview` table (script the clicks) before judging a change. Where: `apps/web/src/ui/arena/world/`.
- 2026-11-03 (Claude, web table worlds): the web's `?preview` table can't be reached by clicking through once the name gate
  is up, and naming the profile makes a real one on the live server. The gate now stays down for `?preview` in development;
  add `&table=<slug>` to see a world. A table's order in `tables.ts` `ARENA_TABLES` must match iOS `ArenaTableTheme.allCases`,
  because both draw by `stableHash(match) % count`.
- 2026-11-17 (Cursor, download site): build 56's APK is 144,310,775 bytes (SHA-256 `ab8621cee1189acbc247ae3b910ad8bba1c3f353dd1fdcb7a008d5da5860a9d1`), so it cannot be a normal git file, and `apps/site` must not link github.com. **Rule:** `releases.android.url` is the Cloudflare R2 file `https://downloads.calebfeliciano.com/android/MagicMobile-Android-0.1.1-build56.apk`. Updated 2026-11-17: a same-origin `/downloads/` path 404s; Caleb hosts the APK on R2. Where: `apps/site/src/releases.ts`.
- 2026-10-23 (Claude, web game speed and inspect): (1) Pacing the board (`core/gameSpeed.ts`,
  `ui/arena/usePacedSnapshot.ts`) delays only what the board shows; the session keeps the live game. Two traps came with
  it: a snapshot the board shows while newer ones wait still carries its prompt, which the engine has already moved past,
  so the paced copy drops its prompt and legal actions until the board catches up; and smart pass gives the board only
  `ingestWait` (1 s) to take in a new snapshot, so a paced board must publish when it will have caught up
  (`BoardPresentationHold.paceUntil`), or smart pass passes before the player has seen the opponent's action. The
  helpers that answer the game (Auto Pay, All Attack, trigger order) key on the live snapshot, not the shown one.
  (2) A press-and-hold that opens the inspector ends with a `click` on the common ancestor of where it began and where it
  ended (the inspector appeared in between), so it closed menus or hit the table. `inspectGesture.ts` swallows that one
  click in the window's capture phase. Hovering never opens the inspector any more (Caleb), so the old hover-based
  reading hold on the stack card is gone; reading means the inspector is open. Where: `apps/web/src/core/gameSpeed.ts`,
  `apps/web/src/ui/arena/inspectGesture.ts`, `apps/web/src/table/guestSession.ts` (`waitForBoardPresentation`).
- 2026-10-23 (Claude, web Arena look pass): the menus' stylesheet (`ui/menus/menus.css`) defines a global `.glass` whose
  colours are custom properties set only on `.mroot`. The game is drawn outside `.mroot` (MenuShell returns `GameScreen`
  before its root), so on the board those `var()`s were undefined, the whole `background` and `border` declarations
  became invalid at computed-value time, and every glass panel on the table (game log, player card, menus) went
  see-through. **Rule:** scope a shared class name to its surface (`.arena .glass`, `.mroot ...`), and when a panel
  looks transparent, check for a later rule with an unresolved `var()` before touching opacity. Where:
  `apps/web/src/ui/arena/arena.css`.
- 2026-10-23 (Claude, web): React's dev warning "Cannot update a component (`GameScreen`) while rendering a different
  component (`GameScreen`)" came from the hand drag: the pointer-up handler called `setCarry((c) => { dropCard(c.id);
  ... })`, and React runs updater functions during the next render, so the drop's `session.send` changed the table
  (a `useSyncExternalStore` store) mid-render. It showed in about half the games. **Rule:** updater functions stay pure;
  read the latest value from a ref in the handler and act there. To find such a warning, wrap `console.error` in an
  init script with `Error.stackTraceLimit = 60` and print `new Error().stack` (the default 10 frames stop inside React).
  Where: `apps/web/src/ui/GameScreen.tsx` (`carryNow`).
- 2026-10-22 (Claude, web Arena parity, night): the final autoplay games stalled on the driver, not the board. (1) A
  choice (a colour question) is answered with `resolve_choice`; the driver sent `choose_choice`, which the session
  ignores, 400+ times without a stall, since nothing failed. Copy the command the board's own control sends. (2) A
  multi-card library search (Cultivate) may not report what's chosen, so "pick the next card not in chosenTargets"
  toggles one card forever, and every answer brings a new prompt id, so a same-prompt stall check never fires. The
  driver now keeps its own picks and stops after thirty identical answers. (3) Wipes depend on the draw (two to four
  per 99-card precon); Caleb ruled shared cases plus a real sighting cover them. Don't grind games for a rare event.
  (4) A fresh worktree has no `apps/web/.vercel-deploy/.vercel` link. Write `project.json` from
  `npx vercel project inspect magicmobile-web` (its ID, team `team_rmblkjhTpvuvB3crwL3q2HJW`) rather than
  `vercel link --yes`, which can pull env files into a folder that gets uploaded. macOS has no `timeout` command.
- 2026-10-22 (Claude, web Arena parity, later): (1) A canvas `arc` with a slightly negative radius throws
  `IndexSizeError`, and thrown inside a React effect it unmounts the whole tree: a game went blank on turn 15. The
  painter now clamps radii, skips a mark that throws, and sits in an error boundary (`FXBoundary`); a painter test
  runs every event kind against a recording context. (2) Scryfall's `cards/named?exact=` never finds tokens ("Zombie
  Token" 404s); iOS searches `!"Zombie" t:token` and picks the printing whose name, type, rules, colours and P/T match
  (`core/tokenArt.ts`). The driver's `notFound` list in each game's summary shows any picture still asked for by name.
  (3) Checking that reading a card holds smart pass needs the inspector opened while the reveal still holds the pass
  (within about 0.8 s of the AI's spell): opened later, the pass has already been decided and the check proves nothing.
  (4) A subagent running git in the same worktree can leave `index.lock` for a moment; retry the commit instead of
  deleting the lock.
  (5) A 32-bit port of a 64-bit hash went negative: in JavaScript `x ^= x >>> 16` yields a *signed* int32 even when
  `x` was unsigned, so `x % 10000` was negative and the particle noise ran -1..1. It put sparks in the wrong places and
  threw on a win screen weeks later. Port Swift's `UInt64` arithmetic with BigInt (or `>>> 0` after every XOR) and test
  the range against an independent implementation.
- 2026-10-22 (Claude, web Arena parity): four traps checking the board on the real engine. (1) The desktop app's
  browser pane runs as a background page whenever the app window isn't in front, even with the pane shown and
  `document.visibilityState` "visible": `requestAnimationFrame` fires about once a second, so effect flights never drew
  and the board looked broken. Check animation and timing in headless Chrome (`apps/web/scripts/play.mjs`, which records
  the session's passes, the board's holds, flights and banners per game). (2) Vite's dev server reloads the whole page
  when a non-component module changes (`guestSession.ts`, `core/*`), and a reload drops the game: a driver kept looping
  on the setup screen for 18 minutes. Play long games against `vite preview` of a static build, not the dev server.
  (3) playwright-core 1.63 looks for headless shell build 1243 while the Mac's cache has 1217/1223: launch the installed
  Chrome with `channel: "chrome"` instead of downloading browsers. (4) An Edit that put `\u2028` in a regex wrote the raw
  line-separator character, and esbuild failed with "Unterminated regular expression" pointing at the next line; write
  such escapes with a script and check with `grep -c $'\xe2\x80\xa8'`.
- 2026-10-21 (Claude, web on Vercel): Vercel's Hobby plan refuses any static file over 100 MB, and the engine module
  is 137 MB. **Fix:** `stage_vercel.mjs` ships it gzipped (44 MB) and the worker unpacks it with DecompressionStream
  before the hash check. Vercel serves the `.gz` as `application/gzip` with no Content-Encoding, so the browser leaves
  it alone. Also: `vercel link` writes a `.env.local` holding a token into the folder it links, so the staged folder
  carries a `.vercelignore` for it. Preview URLs need a Vercel login, but the project's production URL doesn't. The
  in-app browser's javascript tool gives up after 45 s: poll in short calls. Where: `apps/web/scripts/stage_vercel.mjs`,
  `apps/web/README.md` ("Hosted on Vercel").

- 2026-10-21 (Claude, web Arena board): three traps. (1) The page is cross-origin isolated (COEP require-corp), so a
  CSS `background-image` from another origin is blocked; Scryfall's card back and mana symbols load only as
  `<img crossorigin="anonymous">`. `curl -I` without an `Origin` header shows no `access-control-allow-origin` on
  backs.scryfall.io or svgs.scryfall.io; with one it does. (2) Sorting every untapped pile before the tapped ones moved
  the next land under the pointer when you tapped one, so the next click hit the tapped land. Rows keep XMage's order,
  as on iOS (`pilesOf` in `layout.ts`). (3) While the desktop app's browser pane is hidden, screenshots lag a render
  behind; check what changed with `javascript_tool` before trusting a screenshot. Where: `apps/web/src/ui/arena/`.

- 2026-10-21 (Claude, web solo M3): two traps running the Web Image engine under Vite's dev server. (1) Every hot
  reload of the module that created the engine made a new `LocalEngine`, so each edit started another ~1 GB worker
  while the old one kept running; after a few edits the tab stalled and a reload hung. The engine singleton lives on
  `globalThis` (`localEngine()`). (2) Vite's dev server serves a classic worker unbundled, so a value import in
  `engine.worker.ts` breaks it in dev while `vite build` (IIFE) works: the worker has `import type` only. Also: XMage
  stops at every step for priority, so a client without smart pass asks for ~10 Pass clicks a turn; the web port
  is `src/core/smartPass.ts`. Where: `apps/web/src/engine/`, `apps/web/README.md`.

- 2026-10-20 (Claude, web guest M2): three traps in `apps/web`. (1) A ` `/` ` escape written into a JS
  regex literal can land in the file as the raw character, which ends the literal ("Unterminated regular expression");
  build such patterns with `new RegExp("…\\u2028…")`. (2) The desktop app's browser pane gives no animation frames
  while it is hidden, so a Three.js scene that only renders from `requestAnimationFrame` looks frozen in screenshots and
  `project()` reads a stale camera; `TableScene` renders once directly when the page is hidden and calls
  `camera.updateMatrixWorld()` after every resize. Updated 2026-10-21 (Claude, web solo M3): the Three.js table is gone;
  the web board is the DOM Arena board (`src/ui/arena/`), which renders without animation frames. (3) Simulator builds of the iOS app carry no XMage engine (the board
  says "NO ENGINE"), so a simulator cannot host a relay table; a phone-hosted test needs the Android emulator (with the
  simulator shut down) or a device. Where: `apps/web/src/core/displayText.ts`, `src/board/TableScene.ts`, `apps/web/README.md`.

- 2026-10-11 (Claude): the donation link lives in one place, the tip button on the site's support page
  (`apps/site/public/support/index.html`). Both apps' support links (main menu, Settings, Updates) and
  the home page open `https://magicmobile-downloads.vercel.app/support/`, so swapping the provider is a
  one-line site change that needs no app build. **Rule:** never link the apps straight to a payment or
  donation provider (Caleb, 2026-10-11, to keep iOS review safe); link our support page. Where:
  `NativeUpdateNewsView.swift` (`SupportProject`), Android `ondevice/SupportViews.kt`.
- 2026-10-11 (Claude): `pkill -f "vite preview"` inside a Bash call also matches that call's own shell
  and kills it (exit 144). **Rule:** stop a preview server by port or PID, or just start the next one on
  a new port. Same for calibration workers (C4, 2026-10-15): anchor the pattern, e.g.
  `pgrep -f '^java .*AICalibration'`.

## Native engine and releases

- **`asc` that hangs is asking for the keychain (2027-01-01).** `asc builds list` stood still with no output and no network while the Mac's screen was locked. The key's keychain item trusts `asc` by its
  exact `cdhash`, so a newer `asc` may have to be allowed again: only the person at the Mac can, with "Always Allow" and their password (never type it for them). Archive, export and upload use the key file and go on
  without it; only the distribution needs `asc`. Don't start the controller's distribution before `asc` answers (a failure there is recorded as "uncertain"), and don't repeat the call while it waits: prompts can pile
  up, and one whose process is gone does nothing when answered. Keep one request waiting, and distribute when it returns.

- 2026-12-02 (Claude, TestFlight 80): asc 7.10 answers `builds beta-app-review-submission view` for a build with no
  submission with exit 0 and `{"data": null}` (the error text moved to stderr), so the distribution step stopped as
  "uncertain" before adding groups. **Fix / rule:** `distribute-testflight-groups.sh` reads an empty lookup whose
  `links.self` names this build as "not submitted". After an uncertain distribution, read the release root's
  `beta-app-review-before.*` first; if nothing was added, rerun the script directly with the controller's recorded
  arguments. The controller also calls a run stale while any untracked file sits in the checkout: write the release
  doc after distributing. Where: `scripts/ios/distribute-testflight-groups.sh`, `release/RELEASE_0.1.1_BUILD80.md`.
- 2026-10-21 (Claude, web engine M1): the full engine's Web Image build fails in three places that the phone builds
  never hit.
  - **Compiling** ran out of a 10 GB builder heap with 4 threads. Two threads fit.
  - **Creating the image** (`WasmGCHeapWriter.write`, writing the 89 MB image heap as Wasm initializer code) needs
    about 17 GB of heap. With `-Xmx14g`, GraalVM's watchdog stopped it after 43 minutes of GC, without touching the
    swap. A free GitHub runner builds it only with `-Xmx24g` over a 16 GB swapfile on `/mnt`, with the watchdog off
    (`-H:DeadlockWatchdogInterval=0`); `-Ob` doesn't help with this stage.
  - **Chrome refused the module** because by default 100,000 image-heap objects go into one initializer function. One
    came out at 57.7 MB, and V8 caps a Wasm function at 7,654,321 bytes ("size … > maximum function size").
    `-H:ImageHeapObjectsPerFunction=4000` fixes it.

  The debug `.wat` is about 22× the `.wasm` (3.8 GB here) and is streamed to disk, so it doesn't cost heap.

  **Rule:** check a new build's function sizes before blaming the engine (`node packages/web-engine/wasm_functions.mjs <engine.js.wasm>`).
  Shrink the image heap (class metadata for 62k types) before relying on routine rebuilds.

  Where: `.github/workflows/magicmobile-web-image.yml`, docs/WEB_ENGINE_M1.md.

- 2026-10-20 (Claude, web engine M1): GraalVM Web Image 25.4 is single-threaded in more ways than "Thread.start runs
  nothing". `Thread.interrupt()` on the current thread is a no-op too, so XMage's AI timeout (interrupt the search,
  which then reads `isInterrupted()` in ComputerPlayer6, `PlayerImpl.canRespond`, `GameImpl.checkIfGameIsOver`) cannot
  work; there is no native zip library, so `GZIPInputStream`, `Inflater` and `CRC32` throw `UnsatisfiedLinkError`; timed
  waits (`BlockingQueue.poll(timeout)`, `Condition.await`) throw `IllegalMonitorStateException` or "Unsafe.park"; once a
  `FutureTask.run` after `Thread.interrupt()` trapped the whole instance ("Fatal unsafe read error"). Untimed
  `poll`/`offer`, `ConcurrentHashMap`, atomics, plain `ReentrantLock`, `java.awt.Color` and Gson work. **Rule:** probe a
  JDK API in a tiny image before relying on it (a 15–40 s build, ~0.7 GB); the web build rewrites copies of the sources
  (packages/web-engine/web_sources.py) and never the phone tree. `@JS` natives need `args={...}` unless compiled with
  `-parameters`, and `javac --release N` cannot see the `org.graalvm.webimage.api` module (compile without `--release`).
  A `@TargetClass(Thread.class) @Substitute start()` in user code is accepted and makes a stray start fail loudly.
  Where: docs/WEB_ENGINE_M1.md.
- 2026-10-20 (Claude, web engine M1): a game copy that ends (a player loses inside it) calls `GameImpl.end()`, which
  aborts the copy's players, and a `MobileHumanPlayer` copy shares the live player's input channel, so the live human's
  channel closes. Upstream `CombatUtil.willItSurviveSimple` (the AI choosing blocks) runs state-based actions on such a
  copy. After that, every question to the human throws "Mobile match stopped", XMage rolls back and asks again, and the
  game ends without the human. Phones run the same code; it showed up as 5 of 92 seeded JVM games in the web harness.
  **Rule:** copies must never close the live seat's channel; look for `GameImpl.end` → `abort` on a copy when a human
  suddenly can't answer. Where: `MobileHumanPlayer.abort`/copy constructor. 2026-10-26: it ended Caleb's winning ranked
  web game ("Too many errors", the AI won on life). Web fixed by a `web_sources.py` rewrite (branch
  `claude/web-engine-copy-abort`, `test/CopyAbortCheck.java` in CI). Phones: engine release D (2026-10-28, `ccd1365a`): only the
  live seat (constructed, or restored from a checkpoint) closes the channel on `abort()`; copies and control proxies never
  do (`MobileHumanPlayer.abort`/`ownsChannel`, regression `RealConcedeTests.endedCopyKeepsHumanAnswerable`).

- 2026-10-18 (Claude, release C out-of-memory): interrupting an AI search, upstream's only stop signal
  (`FutureTask.cancel(true)` at the timeout), does not stop code that never checks the flag. `SimulatedPlayer2.triggerAbility`
  makes a full deep game copy for every option of a trigger, and Loaming Shaman (Draconic Destruction) targets "any number"
  of graveyard cards: up to about 4,000 options (upstream's limit is 4 of 18 cards). A timed-out search kept copying while
  the AI's next search ran beside it, 1.9 GB in one node's children. Those copies also hang under a node the tree does not
  reach yet (`simulatePriority` handles triggers before it attaches the new node), so #202's copy count never saw them.
  **Rule:** stop searches at their game copies (`AISearchMemory.Stopped`), count the node being copied, and take a live
  heap dump before tuning budgets (MAT's leak suspects named the thread and the node). An out-of-memory error on a search
  thread is swallowed by its cancelled task (calibration only shows `engine-stopped`); `-XX:OnOutOfMemoryError=touch <file>`
  marks it. A watcher that flags search threads busy while the GAME thread is idle misses an orphan that overlaps the next
  search: count busy search threads instead. Where: `AISearchMemory.java`, `RealSearchMemoryTests` (`trigger-fan-out`).
- 2026-10-18 (Claude, release C AI memory): sharing card objects between game copies (`GameImpl`
  `MOBILE_LAZY_CARDS`) is exact only while a source is not changed again while a copy that shares its cards is alive.
  The AI's search sources are frozen once copied, or their copies are dropped before the source goes on, except
  `SimulatedPlayer2.triggerAbility`, which copies the game for each trigger option in the middle of
  `checkStateAndTriggered` and lets rules processing go on; copies made while a trigger is handled stay deep. Copies
  of the live game are always deep, so a late search thread never shares objects with it. **Rule:** a new game copy
  in AI code needs a frozen source or a copy that dies first; check it with `RealSearchMemoryTests` and
  `profile_long_games.py equivalence` (the switches `GameImpl.mobileLazyCards`, `ComputerPlayer6.mobileSearchMemory`).
- 2026-10-18 (Claude, release C AI memory): the engine ships no log4j configuration, so reload4j's root logger is
  DEBUG with no appender: on phones every `isInfoEnabled()`/`isDebugEnabled()` block runs and its output is dropped
  (in `ComputerPlayer6`, a score for every step of each root action's line, a board printout at each priority). The
  calibration and profile tools set WARN (`tools/ai-calibration/log4j.properties`), so their CPU numbers leave that out.
  Not changed yet. Also: memory readings in engine code avoid `java.lang.management`, which would make JMX reachable in
  the native image; `DeviceMemory` uses `os_proc_available_memory` (iOS), `/proc/meminfo` and a JVM property.
- 2026-10-18 (Claude, release C size cuts): GraalVM 22.1 compiles the static initializer of every reachable class
  that initializes at run time (`DynamicHubInitializer.buildRuntimeInitializationInfo`), and registering a class for
  checkpoint serialization or reflection makes it reachable. That kept all 589 set classes with their card lists in the
  image, and `mage.db.EntityManager` (a Serializable enum whose initializer opens H2 through ORMLite JDBC) pulled in H2.
  **Rule:** packages that are never game state stay out of the checkpoint list (`NOT_CHECKPOINTED` in
  `NativeReflectionExporter`); read the pinned toolchain's own sources (`lib/svm/builder/svm.src.zip` in the Gluon
  archive `scripts/android/prepare_toolchain.py` downloads) rather than guessing what makes code reachable. Gluon always
  adds `-H:EnableURLProtocols=http,https` (`allowHttps()` returns true); `-H:DisableURLProtocols` overrides it.
- 2026-10-18 (Claude): the JVM verifier loads every class a method returns where a supertype is expected, so a
  generated `switch` of `return X.getInstance();` loaded all 95 listed set classes the first time the engine started.
  **Fix:** `return (ExpansionSet)(Object)X.getInstance();` checks at run time instead (`GeneratedBoosterSets`).
  `test_real_engine.sh` fails if a game loads any `mage.sets` class. Also for memory readings: the test decks that
  `resolve_deck.py` builds use some Arena-only printings (AKR, ANB, HA4), so XMage's Commander validator falls back to
  `CardRepository.findCards(name)` and loads the whole card-metadata catalogue (about 87 MB of JVM heap); app decks only
  use eternal-legal printings. Measure with `build/isamaru.json`, or say which deck you used.
- 2026-10-18 (Claude, lighter engine step 1): JVM memory traps in the long-game profiles. `GcInfo` before/after usage
  covers every memory pool, Metaspace included (the card classes), so summing it read 550 MB "after GC" while the live
  heap was 147 MB; heap after a Serial GC also counts dead objects in the old generation. The card catalogue (about
  100 MB) loads on the first deck validation, so a baseline taken before `DeckLoader.load` is 27 MB, not 115. And
  AICalibration's schedule plays one deck pair per block of 4 games, so a 4-game run covers one pair. **Rule:** sum only
  `MemoryType.HEAP` pools, measure live heap with a full GC (or a heap dump), take baselines after loading the decks,
  and spread runs with `--first-game 0, 4, 8, ...`. async-profiler 4.1 (GitHub release; CPU mode works at
  `perf_event_paranoid` 2) and Eclipse MAT (download.eclipse.org) both run in the cloud container.
  Where: `scripts/profile_long_games.py`, docs/LIGHTER_ENGINE_PLAN.md step 1.

- 2026-10-15 (Claude, C4): XMage's AI search is limited by time, not by its 5000-node cap. Calibration
  searches use a median of 12–18 nodes (90th percentile about 600); each node copies the whole Commander
  game, about 20 ms. Attacks and blocks are fixed rules in `ComputerPlayer6` and never searched. **Rule:**
  more depth or nodes buys nothing; strengthen the AI in its decisions (`CombatPlanner`, `AIDifficulty.expert`).
  Where: docs/cloud/reports/c4.md.
- 2026-10-15 (Claude, C4): C3's calibration harness built `AIDifficulty` itself by reflection, so a new
  per-skill setting silently never reached calibration seats and a first run measured the old AI. **Rule:**
  calibration seats go through `XmageEngine.aiDifficulty`, the production seat parser.
  Where: `tools/ai-calibration/AICalibration.java`.
- 2026-10-15 (Claude, C4): GraalVM 22.1 has no `--emit build-report`, and Gluon's cross-compiles
  (`-H:+ExitAfterRelocatableImageWrite`) stop before the "Top 10" size table prints. The cloud container
  also can't download Actions artifacts (the blob host is refused). **Rule:** break code down with
  `magicmobile-native-code-sizes.yml` (symbols artifact, runs in Actions, about a minute); for the heap,
  dispatch the Android build with `native_reports`. Where: docs/cloud/engine-size.md.
- 2026-10-15 (Claude, C5): a seeded `RandomUtil` alone does not make an XMage game repeat. Libraries are
  filled from `Deck.getMaindeckCards()` (a `HashSet` in identity-hash order) before the opening shuffle;
  "in a random order" library placement uses `Collections.shuffle`'s own generator; AI reasoning draws
  from the same generator on the GAME thread; and a commander cast from the command zone uses the
  command object's copy of the spell ability (same ID as the card's, but with commander tax). Name
  checks also hide instance differences: test decks of 99 identical basics compare equal by name.
  **Rule:** compare card instances (the record's `c<n>` names), not names; when a replay diverges, run
  `RealGameRecordTests` with `-Dmagicmobile.recordOnly=<scenario>` and diff the per-entry traces it
  writes. Where: `GameRandom.java`, `GameRecorder.java`, `XmageEngine.build`, docs/cloud/game-record.md.
- 2026-10-15 (Claude, C5): a game replay that matched inside the recording JVM failed in a fresh one
  (simultaneous tokens enter in identity-hash order), and an exception in replay code inside an AI's
  `priority()` vanished: `GameImpl.playPriority` catches `Exception`, rolls back and asks again, which
  looked like an unrelated mismatch two entries later. **Rule:** verify replays in a fresh JVM
  (`GameReplay` command line); turn any replay-side exception into `GameRecorder.Stop` (an `Error`),
  never let it reach XMage's error recovery. A human's UUID answer is often not an object at all (a
  mode, or a triggered ability to order): name it by its place in the question's options first.
- 2026-10-15 (Claude, C5): `RealControlPrivacyTests` builds `XmageEngine.Running` by reflection with its
  exact constructor signature, so a new `Running` parameter compiles everywhere and then fails ten
  checks at run time with `NoSuchMethodException`. **Rule:** when `Running`'s constructor changes,
  update that rig too, and run `test_real_engine.sh`, not just the suite you touched.

- 2026-10-15 (Claude, C2): RELR packing needs Android API 28 only with lld's
  `--use-android-relr-tags` (`android+relr`); `-z pack-relative-relocs` uses the official tags and needs
  API 30. Packing only shrinks the table: bionic still applies all 4.5 M `libmmengine.so` relocations.
  GraalVM 22.1 has no option to remove them (`-H:+RelativeCodePointers` arrives in GraalVM 25).
  **Rule:** keep `--pack-dyn-relocs=android` at minSdk 26; measure before changing anything.
  Where: docs/cloud/c2-relocations.md.
- 2026-10-14 (Claude): build 38's privacy manifest declared only UserDefaults, but the executable also
  calls file-timestamp, boot-time and disk-space APIs, some from Swift (`systemUptime`,
  `contentModificationDate`, `systemFreeSize`) and some from the engine's static JDK libraries (`stat`,
  `fstat`, `lstat`, `fstatfs`, `fstatvfs`, `mach_absolute_time`). App Store Connect refuses that at App
  Store submission, though TestFlight let it through. **Rule:** `PrivacyManifestTests` (#155) scans the
  Swift sources only. After an engine update, check the executable's imports (REA `inspect_macho`, or
  `nm -u`) against `PrivacyInfo.xcprivacy`. Where: docs/audits/APP_AUDIT_2026-10.md.
- 2026-10-11 (Claude): a game froze at combat damage when trample killed the planeswalker being
  attacked. XMage then keeps the attackers in combat with a null `defenderId` (rule 506.4,
  `PlayerImpl.removeFromBattlefield` → `Combat.removeDefendingPermanentFromCombat`; phasing out and
  control changes do the same), and both snapshot adapters threw "Missing combat defender" on every
  poll. **Rule:** a missing field the rules allow is state, not corruption; the adapters now emit
  `defenderKind: "none"`. Before rejecting engine data, check upstream for when it can be null.
- 2026-10-15 (Claude, C2): upstream MAD depth counts one unit per action and scores the last unit
  before that action resolves, so at depth 1 the AI judges a spell while it is still on the stack and
  never casts anything; depth 2 is the shallowest useful search (one action seen resolved).
  **Rule:** N plies of lookahead is depth N+1. AI board fixtures must also call
  `game.getPlayerList().setCurrent(aiId)`: the search simulates whoever that cursor points at, and
  otherwise about half the runs search the human's priority and only ever see Pass.
  Where: `AIDifficulty.java`, `RealAIDifficultyTests.java`.
- 2026-10-11 (Claude): XMage AI skill sets search depth `max(4, skill)` and think time `skill × 3` s,
  so skills 1–4 play at the same depth. Tune difficulty with decks first (docs/RANKED.md).
  Corrected 2026-10-15 (Claude, C2): engine release A gives skills 1 and 2 depth 2 and 3 and adds
  seeded mistakes at skills 1–3 (`AIDifficulty.java`); skill 4 and up still use upstream's depth.
- 2026-09-27 (Claude): `verify_native.py` compares the whole engine package, including the iOS-only
  Swift wrapper, so Android build 10 had to ship with the package restored to the native library's
  source commit (`2c32482`). **Rule:** when the Android native library and the package source
  disagree, restore the package to the library's commit rather than rebuilding.

## Server

- 2026-12-31 (Claude, decks that answer yours): (1) A simulated rule is only as good as its guessed effect: "an answering deck is worth 0.5 log-odds" made it look twice as strong as the 0.03 (gear decks 0.3)
  the AI games support. **Rule:** measure the effect, then simulate that. (2) `power` in ai-decks.json has two owners: `deck_power.py rate --write` and `matchups.py --write` (`power.counter`). Each keeps the
  other's part. (3) To undo a function edited with `pg_get_functiondef` + `replace`, compare `prosrc` with a copy taken before the edit (`verify-ranked.mjs`).
- 2026-12-31 (Claude, game data): a queue in the app (`GameUploader`) must hold back a ranked game's facts until its result has settled, or the server can't check them against the ticket. A new
  kind of data goes on the privacy page before its switch goes on.

- 2026-12-31 (Claude, news): (1) Scryfall marks every card `not_legal` in Commander until its release day, so a search for upcoming
  cards with `legal:commander` finds nothing. **Rule:** search `is:commander is:firstprinting date>=<today>` and leave out acorn, silver-bordered
  and joke sets yourself. A search with no match answers 404 with `code: not_found`: an answer, not an outage. (2) Compare card lists by
  `oracle_id`, not by name. (3) Node 22.18+ runs an edge function's `.ts` modules directly, so `node --test` can test them if `Deno` stays in `index.ts`.
  Where: `supabase/functions/news-refresh/`, `supabase/tests/news.test.mjs`.
- 2026-12-31 (Claude, ranked model): (1) An AI chosen so that *this player* wins 55 to 65% makes rank measure games played, not strength (rank correlation 0.77 → 0.45 in
  `season_sim.py`), and people can lose on purpose to look weak. **Rule:** difficulty follows the ladder place; tune the tier's average. (2) A one-pip bonus is small where a win
  pays two and doubles the pay where a win pays one: check every bonus as "which win rate breaks even". (3) Raw records per deck or tier mislead, because strong players meet
  the hard decks: `joint_fit.py` allows for who was playing. (4) The record check forgives one AI skill step, so a ticket may not ask an old app for more than that. Where:
  docs/RANKED_MODEL.md, `supabase/pending/ranked_fair_match.sql`.

- 2026-11-17 (Cursor, send feedback): `grant execute ... to service_role` fails on a database that has no such role, and PGlite doesn't
  create it. **Rule:** grant inside `do` after `pg_roles` shows the role, and create `service_role` in the PGlite harness
  before the migration. `mm_feedback_summary(p_since)` is the start of the window (`created_at >= p_since`), not the end.
  Where: `supabase/migrations/20261117180000_feedback.sql`, `supabase/tests/verify-feedback.mjs`.

## Agent environment

- 2026-12-02 (Claude, iOS Fill to 100): `AIDeckPool.all`, `OfficialPrecons.all` and `BracketRules.bundled` read
  `Bundle.main`, so under `swift test` they quietly hold only the built-in precons (PreconCatalog) and empty bracket lists (no crash, wrong
  answers). **Rule:** a SwiftPM test that needs the shipped decks or bracket lists reads `MagicMobile/Resources/*.json`
  by `#filePath` and decodes with `AIDeckPool.decode` / `BracketRules(data:)`. Where: `MagicMobileTests/DeckFillTests.swift`.

- 2026-12-02 (Claude, iOS cast plate): `xcodebuild -list -project apps/ios/MagicMobileiOS.xcodeproj` hung for half an hour
  with no output while holding `heavy.sh`'s lock, so another worktree's compile waited behind it; `xcodebuild build` on the
  same project ran fine right after. **Rule:** don't run `-list` under the lock; the scheme is `MagicMobile`
  (`apps/ios/project.yml` `schemes`). If `heavy.sh --status` shows your job held for long with no output, check `ps` for a
  stuck xcodebuild and kill it.

- 2026-11-17 (Cursor, send feedback): `GameSnapshot.source` is `String?`. `PreviewLogTask` must take `String?`.
  Calling that modifier from inside `boardObservation`'s one long chain made the chain type-check in 7–9 seconds
  (`NativeGameView.swift` around the `onAppear`). **Rule:** keep the preview log in its own function, and split the
  observation modifiers across short functions that return `some View`. A modifier dropped into the long chain does not help.
  Also: `swift test --package-path apps/ios` compiles an explicit `sources` list in `apps/ios/Package.swift`.
  A new Swift file the Xcode target picks up from the folder is invisible there, so a type it calls fails with "cannot find in scope"
  and the test file is reported as unhandled. **Rule:** add the type to the MagicMobile target's `sources` and its tests to
  `OnDevicePresentationTests`.
- 2026-10-26 (Claude, voice chat): iPhones write the game's epoch upper case (`UUID().uuidString`), Android and the web
  lower case, so anything named from the raw epoch splits a mixed table. **Rule:** lowercase it (`VoiceChatRules.channel`).
  Agora's Android `io.agora.rtc:voice-sdk` pulls every extension (AI noise, spatial audio…); use `voice-rtc-basic` and iOS
  `RtcBasic`, both 4.6.4 (iOS has 4.7.0, Maven Central stops at 4.6.4). Shared case files live in
  `apps/android/core/src/test/resources/parity/`, not a root `parity/`. Claude never pastes the Agora certificate: Caleb sets
  `AGORA_APP_CERTIFICATE` in Supabase. Where: docs/VOICE_CHAT.md.
- 2026-10-27 (Claude, voice chat): Agora's new console shows only the App ID; the Primary Certificate is in the legacy one
  (console.agora.io → Realtime Communications Builder → Projects → pencil → Security). A wrong certificate still mints a
  token; only a join proves it, so check with the web SDK joining a test channel, not the function's 200. The board finds
  a seat from `seatNames`, which solo games leave empty, so a solo preview of voice needs the seat faked.
- 2026-10-27 (Claude, Android spread hand): dragging from the spread hand carried the wrong card, two places right of the
  finger. Two causes. (1) Kotlin 2.0.2x's Compose compiler (strong skipping) remembers `::localFun` references passed to a
  composable, so ArenaHandTouch kept the first composition's handlers: posture RESTING, the old cards and legal actions.
  **Rule:** hand a composable fresh `@DontMemoize { … }` lambdas (or state-backed reads), never `::localFun`, when the
  function reads parameters. (2) `Modifier.place` ends in `requiredSize`, and a surface wider than its parent is centred,
  shifting every touch; keep touch surfaces on screen. The Oct 25 spread-drag fix had only been checked on iOS: check
  Android's hand on the emulator (design preview `MAGICMOBILE_DESIGN_PREVIEW=normal-battlefield`, tap the hand's chevron,
  `input swipe` for a flick, `input motionevent DOWN/MOVE/UP` with a pause for a hold).

- 2026-10-26 (Claude, Android 42): the release build plus the emulator starved the 8 GB Mac into a watchdog kernel panic
  ("no checkins from watchdogd in 92 seconds", compressor "100% of segments limit (BAD) … LOW swap space"), and the reboot
  wiped `/private/tmp`, the scratchpad included. **Rule:** wait for idle and normal `memory_pressure` first, cap the Kotlin
  daemon (`-Xmx1536m`), `gradle --stop` before the emulator, start it with `-memory 1536 -no-window -gpu host`, and run a
  guard that kills qemu and Gradle if `kern.memorystatus_vm_pressure_level` stays at 4. Keep release scripts and evidence
  outside `/private/tmp`. Template: `~/Documents/MagicMobile-releases/android-42/android42.sh`.

- 2026-10-27 (Claude, leaderboard champions): `ranked_standings` has one row per player (primary key `user_id`); a finished
  season moves to `ranked_season_history` when the player next plays. **Rule:** last season's results are history rows plus
  standings still on that season (`mm_ranked_leaderboard` champions). In the PGlite suite players can't call
  `mm_current_season`; read season names into a setting before `set local role authenticated`.

- 2026-10-27 (Claude): adding three modifiers to `OnDeviceRootView.lifecycleContent` made Xcode give up on the chain ("unable
  to type-check this expression in reasonable time"). **Fix:** split the chain (`syncedContent` → `lifecycleContent`).
  `test/soloFlow.test.ts` on the web is flaky (random D20 ties stretch the roll past its 8 s wait): rerun before blaming a
  change.

- 2026-10-27 (Claude, Archidekt links): 18 of the 60 most-viewed Archidekt Commander decks lost cards on import. The bundled
  aliases cover only double-faced cards, and Archidekt sends adventure, omen and prepare cards by their full two-part name
  ("Brazen Borrower // Petty Theft") and accented names ("Troll of Khazad-dûm") that XMage spells in plain letters.
  **Rule:** names are tried exact, then plain letters, then the front of a two-part name, never a double-faced front with a
  different back (`NativeDeckCanonicalNames.candidates`, parity/card-name-cases.json); after that 3 of 60 decks miss only
  cards the engine doesn't have yet. The server can add fixes (`name_fixes`, docs/SERVER_CONTROLS.md).

- 2026-10-14 (Claude): REA on our own builds: `inspect_binary_layout` handles only Linux x86-64 ELF, and
  `decode_android_resources` / `inspect_android_package` need apktool or JADX, which aren't installed. For
  the arm64 engine use REA `inspect_with_objdump` (section headers) and the NDK's `llvm-readelf`
  (`/opt/homebrew/share/android-commandlinetools/ndk/*/toolchains/llvm/prebuilt/darwin-x86_64/bin`).
  For the manifest use build-tools `aapt2 dump xmltree|badging`; `aapt2 dump resources` maps a release
  APK's shortened `res/xx.webp` names back to drawables. Separately, `rg` in Claude's Bash is a shell
  function, so a `zsh script.sh` that calls it finds nothing, and with `2>/dev/null` it prints no error
  either. **Rule:** scripts use `grep` (or a real binary path), and get checked against a known hit first.
- 2026-10-14 (Claude): Cormorant's old-style figures are on by default in both the SC and Garamond
  files, so "1v1" reads "ivi" unless `lnum` is set (`UIFontDescriptor` feature settings on iOS,
  `fontFeatureSettings = "lnum"` in Compose). Its x-height is 0.386 em against about 0.475 for New
  York and Source Serif, which is why it is display-only. Bundled fonts in `Resources/Fonts` need a
  `UIAppFonts` entry in `Info.plist` plus pbxproj entries (CI and the TestFlight script regenerate the
  project with xcodegen, which picks the folder up anyway).
- 2026-10-12 (Claude): `OnDeviceRootView.presentedContent` is one very long SwiftUI modifier chain; adding
  two sheets tipped Xcode 27 into "unable to type-check this expression in reasonable time" (reported
  at an unrelated line near the end). **Fix:** the chain is split into `let` stages, and long `||`
  conditions live in computed properties (`menuSheetOpen`). Add new sheets in a helper such as
  `learningSheets(_:)` rather than lengthening the chain. After the split, the same sheets failed with
  "failed to produce diagnostic for expression" (a compiler crash, so it names no cause). Inside a sheet,
  pass plain closures that call named methods, and build the sheet's view in a typed computed property.
  Don't use multi-statement closures, `Task` blocks, ternaries that mix `nil` with a method reference, or
  bare method references (`skip: someMethod`). No Swift toolchain is installed in the cloud container,
  so CI is the only check.
- 2026-10-11 (Claude): the iOS CI `swift` job fails when any expression under `apps/ios/MagicMobile/Board/`
  takes over 200 ms to type-check, even after the build and tests pass. Wrapping a view in a Button inside
  the tavern bar's big ZStack, or a long settings body with ternaries, is enough to trip it. Cloud threads
  can't download the job's artifact that names the slow lines. **Rule:** keep new Board views small,
  as separate structs or helper functions with explicit types, rather than adding to a large closure.
- 2026-10-11 (Claude): a new iOS source file needs three registrations: `apps/ios/Package.swift`
  (`sources` of the target or test target, unless its folder is excluded, like `Board/`) and four
  entries in the committed `MagicMobileiOS.xcodeproj/project.pbxproj` (build file, file reference,
  group child, Sources phase). Copy a neighbour's entries with fresh 24-hex IDs.
  Corrected 2026-10-14 (Claude): hand-added entries build, but release preflight's `generated-project`
  check compares the pbxproj with XcodeGen output, and build 37's preflight failed on the entries from
  #138–#145. On a Mac, run `xcodegen generate --spec native-engine.yml --project . --project-root .
  --no-env --quiet` in `apps/ios` and commit the result. From the cloud (no xcodegen), hand-add the
  entries and expect the release to regenerate the project.
- 2026-10-11 (Claude): cloud containers can't reach dl.google.com, so `gradle` in `apps/android`
  fails on the Android plugin. The JVM-only `:core` tests still run from a throwaway root two levels under the repo (the
  parity tests read `../..`, e.g. `apps/zz-coreonly/`) that includes only `../android/core` with the Kotlin plugins and `jvmToolchain(21)` (the container has
  JDK 21, not 17). Maven Central answers 429 in bursts; retry with `--max-workers=1`. The app module
  only compiles in the `magicmobile-android-app.yml` PR check (or on Caleb's Mac).
- 2026-10-11 (Claude): cloud threads ignore `defaultMode: bypassPermissions` / `dontAsk` in settings
  files, and run in auto mode. Commands every thread may run without a prompt go in
  `permissions.allow` in `.claude/settings.json`; cloud threads apply it only while the project has
  a single repository.
- 2026-10-13 (Claude): to see the online turn timer on a real board without an online match, launch a
  Debug simulator build with `SIMCTL_CHILD_MAGICMOBILE_DESIGN_PREVIEW=normal-battlefield
  SIMCTL_CHILD_MAGICMOBILE_PREVIEW_TURN_ROPE=you|opponent|strike` (loops a 24 s cycle). The first
  rope design centred on the whole screen and covered the bottom creature row, so it became a ring
  on the pass button (yours) and on the opponent's medallion (theirs). A view that reads an
  `ObservableObject` it doesn't observe (TavernMedallion looking up the seat in `TurnClockFeed`)
  never refreshes when that object changes; resolve such lookups inside the observing view.
  Cloud containers can't reach Scryfall, so real card art only shows in a simulator or device run.
  On Android the ring's `LocalTurnClock` holds lambdas that read the table's state, not the values,
  so a clock tick recomposes only the rings instead of the whole board under the provider. Cloud
  containers have no Android SDK; the PR's Android app CI job is the compile check.
- 2026-10-15 (Claude, R2): `Data.write(options: .completeFileProtection)` passed in the iOS simulator tests but
  failed in preflight's `presentation-contracts`, which runs `apps/ios/Package.swift` tests on macOS, where file
  protection isn't supported and the write throws. CI's `swift` job didn't catch it. **Rule:** guard iOS-only write
  options with `#if os(iOS)`, and run `swift test --package-path apps/ios` (or preflight `ios-fast`) after
  touching code the package compiles. Where: `PlayerRecordStore.keepGameRecord`.
- 2026-10-15 (Claude): a test added to `BoardEventTimelineTests.swift` that used `BattlefieldRow` passed in the Xcode
  test target but broke CI's `swift` job, because `apps/ios/Package.swift` compiles that test file without the `Board/`
  views. **Rule:** tests of board views go in a file the package excludes (`PortraitPolishTests.swift`), and run
  `swift test --package-path apps/ios` (macOS, no simulator, ~1 min) before pushing iOS test changes.
- Card art tests that find a picture where they expect none (`NativeDeckArtworkTests`): a preview or the Mac window stored it. They share
  `~/Library/Application Support/MagicMobile-DownloadedArtwork-v1` with the tests. Run the tests with a home of their own:
  `CFFIXED_USER_HOME=<empty folder> swift test --skip-build …` (2027-01-01).
- 2026-10-16 (Claude, release A): after Xcode updated itself to 27.1, local `xcodebuild` failed with "missing Metal
  Toolchain" and "CoreSimulator is out of date" (simulator support disabled), although `xcodebuild -showComponent
  MetalToolchain` still listed the 27.0 toolchain as installed. The new Xcode needs its own first-launch components
  (`sudo xcodebuild -runFirstLaunch`, then `xcodebuild -downloadComponent MetalToolchain`), which need Caleb's password.
  Until then `swift test --package-path apps/ios` still works locally, and the PR's `swift` CI job (Xcode 27.0, installs
  its own Metal toolchain) is the iOS compile check; Android emulator screenshots stand in for simulator ones.
- 2026-10-16 (Claude, release A): fixtures must honour the same limits as the server function they stand in for. The
  leaderboard fixture ignored `p_limit`, so the Ranked Hall's three-badge teaser drew all ten players and overflowed;
  only an emulator screenshot showed it. `SocialFixtures.leaderboard` now takes `limit` on both platforms.
- 2026-10-16 (Claude, release A): build 42's archive failed with "cannot find type 'SocialFixtures'" because a new
  extension was appended after `SocialFixtures.swift`'s closing `#endif` (the fixtures are DEBUG-only). Package tests,
  the simulator UI tests and CI's `swift` job all build Debug, so only the Release archive saw it; nothing reached Apple.
  **Rule:** when adding to a `#if DEBUG` file, add inside the guard, and before a release run a Release compile
  (`xcodebuild build -configuration Release -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO`). A failed
  archive leaves the controller run `uncertain`: confirm with `asc builds list` that nothing uploaded, then plan a new
  run ID with the same build number.
- 2026-10-17 (Claude): release A put the per-game performance report inside the "Engine error report" sheet, whose
  button only appears after an engine error, so on a healthy phone the report was unreachable (Caleb couldn't find it).
  **Rule:** a feature the player is meant to use needs a path a tester can actually walk on a normal install; check it
  on the simulator/emulator from the main menu, not just the sheet in isolation. The report now has its own panel in
  Settings on both apps (`GamePerformancePanel`; iOS UI fixture `MAGICMOBILE_UI_TEST_PERFORMANCE=1`).
- 2026-10-17 (Claude, release B): in Postgres, `row_value IS NOT NULL` is true only when every field of the row is
  non-null, so `where c.last is not null` (a whole `friend_messages` row) dropped every conversation whose last message
  was unread (`read_at` null). Test a row's key instead (`(c.last).id is not null`). The PGlite suite caught it.
- 2026-10-17 (Claude, release B): a SwiftUI `Button` whose `.background`/`.overlay` sit outside the label only takes taps
  on the label's text; put the capsule inside the label with `.contentShape`. Synthesized UI-test taps on small targets
  can also be swallowed under load: find results by their label text and allow one retry, rather than fixed ids.
- 2026-10-17 (Claude, release B): the combo loop records only the player's own answers (`OnDeviceSession.send`), never
  smart pass, auto-yield or ability follow-ups (they call `submit` with their own action-id prefixes), and replays by
  card name, action text and target names, because tokens made by a loop get new ids every round.
- 2026-10-17 (Claude, release B): TestFlight 44 crashed on the player's first action in any solo game:
  `ComboLoop.cycle(in:)` looped over `1...min(12, history.count / 3)`, which is `1...0` with one or two steps, and a
  Swift closed range whose upper bound is below its lower bound traps (Kotlin's `1..0` is just empty, so Android was
  fine). The parity cases all had three or more steps. **Rule:** guard the bounds before building a `...` range from a
  computed value, and put the empty and smallest inputs in shared parity cases ("", "A", "AT" now are).
- 2026-10-17 (Claude, combo loop 2): exact replay was too strict for real loops. Chatterfang's round sacrifices
  Squirrel tokens, makes new ones and keeps shrinking one creature, so matching by card name and stopping on an
  unchanged life/zone digest stopped after 2 rounds. Record each choice as *kind* (whose, creature/artifact/…, token or
  card; options by name), prefer last round's pick, and put power, toughness, damage and tapped state in the digest.
  Passes are not round steps: record whether the stack was empty when a step was taken and pass for the player's own
  triggers before it. In the parity fixture, separate targets with `;`: card names like "Zacama, Primal Calamity"
  contain commas. Test snapshots that include `xmage` need every `panels` field or decoding fails.
- 2026-10-17 (Claude, TestFlight 46): the release controller distributes to External only from the exact commit it
  uploaded (`sourceCommit` is part of the run identity), with at most the upload's `build-ledger.json` change left
  uncommitted. Committing the ledger first and then running the second `resume` would invalidate the run. If the
  ledger is already committed: `git reset <upload commit>` (keeps the ledger as an unstaged change), run `resume` with
  the same fingerprint, then `git reset <ledger commit>` to return to the pushed branch. No force push needed.
- 2026-10-18 (Claude): CI's `swift` job also runs `packages/ondevice-engine/scripts/test_runtime_manager.sh`, which
  compiles `OnDeviceRuntimeManager.swift` with a fixed list of app files (not `OnDeviceSession.swift`), so a new app type
  used there fails only in CI ("cannot find type in scope") after every package test passed. **Rule:** keep the runtime
  manager's API in engine-package types (it now exposes `clientTransport`; the root view builds the
  `OnDevicePollReader`), and run that script locally after touching the manager.
- 2026-10-18 (Claude): `xcodebuild build -destination generic/platform=iOS` fails at "Verify staged native input
  hashes (device only)" ("Installed file set differs from owned native inputs") in a worktree without the staged engine.
  **Rule:** for a compile check, build `-destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`; device
  and Release builds need the engine staged (a release worktree).
- 2026-10-17 (Claude): main has a ruleset ("main: CI must pass", id 25329787) requiring `Download site build`, `app`,
  `boundary-tests`, `swift` and `real-jvm`, and the repo allows auto-merge (`gh pr merge N --auto --merge`). GitHub's
  auto-merge waits only for required checks, and a required check that never reports blocks the PR forever, so never
  put `paths:` on the `pull_request` trigger of a workflow with a required job. Filter inside the workflow instead: the
  `changes` job in magicmobile-ondevice.yml and magicmobile-android-app.yml decides, and a job skipped by `if:` counts
  as passing. A new required job needs the same pattern before it is added to the ruleset.
- 2026-10-18 (Claude, release C): a far-calls run can finish every step and still end `cancelled` when GitHub's runner
  hangs in "Complete job" until the 3 h job limit. Don't `gh run rerun` it: the rerun's artifact sits beside the first
  attempt's with the same name and `controller.py stage-native` refuses ("Expected one unexpired ... artifact").
  Dispatch a fresh run with the same `candidate_sha` and `cheap_run_id`. stage-native also refuses while
  `apps/ios/NativeEngine` exists: move the old engine into `packages/ondevice-engine/build/` first.
- 2026-10-14 (Claude): Cormorant SC has no lowercase; it sets lowercase as small caps, so mixed-case
  proper names like "iPhone" render as "iPHONE". On the site the platform plaques go full caps
  (`text-transform: uppercase`); keep such names out of Cormorant SC text in the app, or uppercase them.
  Headless Chrome's `--window-size` can't go below about 500 px wide, so phone-width site screenshots
  need playwright-core with a real 390 px viewport.
- 2026-10-19 (Claude, card moments): an image set named `tavern-*` in the iOS asset catalogue reaches Android for free
  (`prepareBrandAssets` copies every `tavern-*.imageset/*.png` into drawable-nodpi, dashes to underscores), so new board
  art needs no Gradle change if it follows that name. XMage's reported power and toughness already include counters:
  subtract the counters' share before calling something a pump, or every +1/+1 counter also plays a stats moment. And
  check the card view before adding a board state look: `ArenaBattlefieldCard` already dims phased-out permanents.
- 2026-10-19 (Claude, audio): `slowed(x, semitones)` in `scripts/audio/build_game_audio.py` is a tape-speed change whose
  sign is the pitch direction: negative slows it down (lower, longer), positive speeds it up (higher, shorter). Round 10
  passed +2/+3 to "slow" goblin voices and made them squeaky. Check the rendered length when retuning a voice.
  New-source traps: downloads.sonniss.com and pixabay.com pages sit behind a Cloudflare check (curl gets 403; never
  bypass). The GDC 2026 bundle's Google Drive mirror honours HTTP Range, so single WAVs can be pulled out of the
  1.3-1.9 GB zips without downloading them (it throttles: retry), and Pixabay's `cdn.pixabay.com/download/audio/...`
  files fetch fine with curl once a browser page has given the URL.
- 2026-10-19 (Claude, audio): Caleb judges sounds by ear on his phone, so audition on a page he can open there: the
  Tavern Sound Bin artifact plays every clip levelled, on a switchable landing sound, with Keep / Maybe / No /
  Comment marks saved to its `picks` db (read with ArtifactData). Pack clips as one base64 JSON per group: a publish
  takes at most 255 files. When rebuilding a take for the app, use the loudness target the audition used, not the
  level it measured: `match_loudness` saturates past -1 dB, so a sharp card snap asked for -22.2 lands at -25 (asking
  for -25 gave -27). Short cues build as `.caf`, which browsers can't decode: convert them to m4a for any web page.
- 2026-10-20 (Claude, Arena sections): BattlefieldRow sizes itself with `ArenaPermanentLayout`, which caps the shrink at
  five visible columns and splits into two rows once a row has more than five tiles. A board that lays out its own
  sections has to pass the card size it fitted and `preferredRows`, or a sixth creature scrolls behind the edge fade
  however wide the lane is. Count tiles the way the row draws them (`BattlefieldRow.arenaTileUnits`): piles open into
  single cards while they are targeted or in combat, and attachments peek out to the left.
- 2026-10-20 (Claude, simulator): after many launches that force landscape (`-magicmobile.portraitModeEnabled NO`) the
  iOS 26.5 simulator stopped turning apps when a UI test set `XCUIDevice.shared.orientation`: ProfileHistoryUITests'
  "Landscape charts sit side by side" failed alone and in order, and its recording stayed portrait. Rebooting the
  simulator (shutdown, boot) fixed it with no code change. Check the recording before debugging a rotation failure.
- 2026-10-21 (Claude, commander taken by a sweeper): Necromantic Selection destroyed Caleb's commander and returned it
  under the AI's control, and he was never asked about the command zone. That is the rules, not a bug. XMage moves a
  dead commander home as a state-based action (GameImpl, after CR 903.9a), which runs only after the spell has finished
  resolving, so a spell that destroys and then returns creatures takes the commander first. The board now says so
  (`ArenaCommanderSteal`). The log showed "Auto-passed: Necromantic Selection": smart pass stops for an opponent's
  spell only when the engine marks a playable answer (`respondsToStack`). It found none, probably because his mana was
  tapped, so the spell went by unread. Smart pass now also stops for an opponent's removal, sweepers and steals
  (`OnDeviceSmartPass.threatensViewer`, setting Stop for Removal). Holding a card open holds the pass too
  (`BoardPresentationHold.reading`). Android's smart pass has both since 2026-10-23 (Arena board phase C).
- 2026-10-21 (Claude, Arena glow and motion): three SwiftUI traps.
  - `ArenaStackArc` as a `Canvas` that trimmed its path by an `@State` animated in `onAppear` drew nothing on the board's
    overlay (`overlayPreferenceValue`), though the reticle beside it, a plain view, showed. The same arc as a `Shape`
    with `.trim(from:to:)` draws itself in. Use shapes for anything that animates.
  - A curve of an animated value (`sin(.pi * t)` for a flare) does not animate: SwiftUI interpolates modifier values
    between the start and end states, and a flare is 0 at both. Drive such moments with a short `TimelineView` that stops
    (`ArenaStackCard`'s landing).
  - A glow drawn as `.background` before a `.shadow` casts a shadow of its own light. Put the glow after the shadow.
  The glow border itself (`ArenaOutlineGlow`) blurs each outline once with Core Image and caches it, as the web
  board's `glowCanvas` does. Never blur live per tile.
- 2026-10-21 (Claude, Arena hand touch): a touch on the popped card's upper part went to the table, because the hand's
  touch surface stopped at the tucked hand. Two fixes that look obvious fail:
  - Growing the surface to cover where cards pop, then filtering touches with `UIView.point(inside:)`, made the lands
    under it untappable. The UI test caught it ("not hittable"): SwiftUI hit-tests a `UIViewRepresentable` by its frame.
  - Swapping in a new surface when the card pops would cancel the pan, because a gesture ends when its view leaves.
  So the popped card gets its own surface the size of its picture (`ArenaHandFan.touchSurface`). It stays where the
  card was while the card is carried (`carrySurface`), so the drag that started on it keeps going.
  The drop rule is `ArenaLayout.drops`: the whole table above the hand except the controls corner, after a carry of
  24 pt up or 80 pt in any direction. In landscape a popped card already sits over your land row, and a short sideways
  slide must not cast it.
- 2026-10-21 (Claude, Arena hand): a slide along the tucked hand skipped cards because the hit test gave a popped card
  its whole enlarged width, which covers its neighbours' strips, and ignored the fan's tilt. Scrubbing now maps the
  finger to each card's visible strip at the finger's height along its rotation (`ArenaHandFan.scrubCard`), with a small
  dead zone. Taps still prefer the popped card so a second tap plays it.
- 2026-10-21 (Claude, Arena fixtures): the card-choice browser opens only for `choose_target` prompts with
  `maxChoices == 1` (`PortraitInteractionPolicy.cardChoiceKey`): XMage asks one pick at a time and reports earlier picks
  in `options.chosenTargets`. A fixture asking for five picks at once never opened it. Long SwiftUI modifier chains
  with ternaries over colours (a split's number badge) time out the type checker; build such views from small helpers.
- 2026-10-20 (Claude, Arena panels): the prompt-detail sheet opens by itself for every ability, order, amount and
  search question (`PortraitInteractionPolicy.detailChoiceKey`, read in six places in NativeGameView). A board that answers
  one of those in its own view has to filter the key (`boardDetailChoiceKey`), or the sheet covers its view. Showing a
  sheet's view in an overlay instead (`boardSheet`) also breaks its close button: `dismiss` there acts on the nearest
  presentation, which can be the screen holding the board. Panels in an overlay close with `boardPanelClose`.
- 2026-10-20 (Claude, Arena browsers): a screen that takes over a prompt must use the same gate as the pop-up it
  replaces. `arenaQuestion` first checked only "the prompt has answers", so a mana payment counted as a question and
  hid the corner (Auto Pay, the phase strip); the Arena UI test caught it. Gate such screens with
  `CompactPromptPopup.shouldShow`, the payment checks and the other browsers' prompts. Also, XMage asks a trigger's
  targets as soon as that trigger goes on the stack, between its trigger-order prompts: a planned order must survive
  other questions (`arenaTriggerStep` keeps the plan until your next priority) and never answer one prompt twice.
- 2026-10-20 (Claude, Arena phase strip): on iOS a small custom `Shape` that returns `Path(roundedRect:cornerRadius:)`
  fills at the shape's whole frame size, starting from the rectangle's corner, while its stroke draws correctly: each
  card icon in the phase strip had a pale or dark block beside it. The same code renders fine through `ImageRenderer`
  on macOS, so a Mac probe doesn't reproduce it. Draw such rectangles from lines and arcs (`arenaRoundedRectPath`).
  Also, a child bigger than its `ZStack`'s fixed frame (a halo) makes the stack's shapes draw at the child's size on
  macOS: put halos in `.background`.
- 2026-10-22 (Claude, Arena menus): `ScrollViewReader.scrollTo` does nothing for an id inside a `LazyVGrid` nested in a
  `LazyVStack` until that row has been built, so the Play panel opened with the chosen deck off screen in landscape
  (portrait worked only because the row was already built). Put the scroll id on something always built (each shelf's
  heading in a plain `VStack`) and scroll to that.
- 2026-10-22 (Claude, Arena menus): a custom `Shape` animates only its `animatableData`. The deck box's side first took
  a value computed from `openness` outside the shape, so it jumped to the open shape while the rest animated. Pass
  constants into the shape and compute from the animatable value inside `path(in:)`.
- 2026-10-22 (Claude, Arena menus): menu pages shown as overlays (`arenaPanel`) are not presented, so `dismiss()` in them
  closes nothing. Read `\.arenaPanelClose` and fall back to `dismiss` only outside a panel. The app-wide
  `\.arenaBoard = true` reaches into a game too: the game sets its own board's value, and so does the starting roll.
- 2026-10-22 (Claude, screenshots): in zsh `for o in ${ORIENT:-port land}` loops once over the whole string; split it
  with `${=${ORIENT:-port land}}`.
- 2026-10-22 (Claude, screenshots): when the Mac's audio output stalls, the simulator app stays on its launch screen:
  the menu's `GameAudio.playMusic` calls `AVAudioPlayer.play()` on the main thread and waits on the audio device
  (`sample <pid>` shows `AQMEIO_Base::StartIO_Sync`). The stuck process also survives `simctl launch
  --terminate-running-process` and `simctl terminate`, so later launches just bring it back; `kill -9` it. Launch
  arguments don't reach the UI-test preferences suite, which the test launch resets anyway. GameAudio now stays silent
  under `--ondevice-setup-ui-test` and when `MAGICMOBILE_MUTE_AUDIO=1` is set (scripted screenshot runs). Also: a NavigationStack around a screen paints an opaque page,
  so Deck Studio inside the menu shell hid the room until the stack (which pushed nothing) was removed.
- 2026-10-22 (Claude, Hearth board): two player reports. (1) Held sideways, the tavern zone pop-over (`TavernMenu`, opened
  from a medallion) ran past the screen and could not scroll: its plain `VStack` is as tall as its rows and UIKit just
  clips a popover that is taller than the window. **Fix:** with a compact vertical size class the rows sit in a
  `ScrollView` under `.frame(maxHeight: screenHeight - 64)`; portrait is unchanged. A UI test cannot swipe a row that is
  scrolled out of view ("visible frame is empty"): swipe the scroll view that contains it
  (`BoardPolishUITests.testLandscapeZonePopoverReachesEveryRow`). (2) The "TURN N" plate showed XMage's turn number,
  which every player's turn raises (turn 9 of a two-player game is round 5). The snapshot carries no starting player
  and the log keeps only 64 lines, so `TableRounds` (Models.swift) counts the first player's turns as polls arrive;
  `OnDeviceSession` sets `GameSnapshot.round`, and `displayTurn` (round, else turns / players in) feeds the labels.
  `snapshot.turn` stays the engine's count for logic, stats and saved games. The game log's "TURN 9 for AI 1" lines are
  XMage's own text and still show the engine number. Where: `Board/BoardChrome.swift`, `Models.swift`,
  `OnDeviceSession.swift`, `PortraitBoardViews.swift`, `NativeGameView.swift`, `PortraitInteractionPolicy.swift`.
- 2026-10-22 (Claude, Arena menus): three SwiftUI traps from the Arena menus. (1) A custom control drawn over a real
  Toggle/Slider/Stepper at `.opacity(0.02)` still shows the system track or thumb on dark glass; draw only your own
  control and give VoiceOver and UI tests the real one with `.accessibilityRepresentation { Toggle(...) }` (XCUITest
  still finds `app.switches[id]`; a slider's `adjust` needs a tap on the drawn track instead). (2) `.opacity` on a
  container is applied to each layer, so a dimmed 3D deck box turned see-through; dim with a scrim over the area.
  (3) A view taller than its `.frame(width:height:)` is centred by that frame, so a drawer that runs into the home bar
  rose over the top bar: pass `alignment: .topLeading` to the frame, not only to the ZStack. Also: a judge working from
  memory missed whole layouts; compare against real reference shots (build_output/arena-menus-reference/more/).
- 2026-10-22 (Claude, Deck Studio upright page): `onGeometryChange` on a ScrollView that has a
  `.safeAreaInset(edge: .bottom)` after it reports the height already inside the inset bar, yet `safeAreaInsets.bottom`
  still names the bar's 60 pt, so subtracting it counts the bar twice. XCUITest shows the ScrollView's full frame. The
  upright chapters' `minHeight` was a guess (`geometry - 70`) that ran 100+ pt past the visible page once the Done and
  Play bar arrived, so a short Ideas page could scroll its own source picker under the tabs. It now uses the measured
  height plus 24 pt so the landing scroll still clears the header. Also: `scripts/deck-studio/ios-ui-tests.py` takes
  `build` then `test` as separate runs.
- 2026-10-22 (Claude, Arena look pass): (1) A `DragGesture` attached with `.gesture` to a view whose child is a `Button`
  never fires: the Button takes the touch, which is why the home carousel didn't swipe. Use `.highPriorityGesture` and
  check the drag is mostly sideways. (2) A pill drawn behind a label with `.padding(.vertical, inset)` must have a
  frame taller than the label, or the capsule shrinks to a line. `ArenaButtonFace` pads hugging pills and insets only
  filling ones (`fills`). (3) Scryfall's largest art crop is 626 px wide for every card. The home art is that crop,
  upscaled with Real-ESRGAN (official v0.2.5.0 macOS release, `realesrgan-x4plus`, 4× then Lanczos down to 1252 px),
  and shipped in the asset catalog. (4) To change how something looks on the Arena board only, branch on
  `\.arenaBoard` inside the shared style (`TavernButtonStyle`, `StartingRollCover`, `OpeningHandButtonStyle`) rather
  than at each caller. The menus set it true, and a game sets it to its own board.
- 2026-10-22 (Claude, TestFlight 56 crash): switching to the Arena board crashed on Caleb's iPhone (iOS 26.6.2) with
  EXC_BAD_ACCESS in the main thread's stack guard, inside `swift_getTypeByMangledName` called from
  `NativeGameView.arenaOpponentSeat` under `arenaTable`. The board was one giant `@ViewBuilder` value in a Release build
  (the piles, overlays, medallion branches and menu inlined into one nested type), and the device's main thread has
  about 1 MB of stack. Debug builds and the simulator, which has a larger stack, never showed it. The fix type-erases
  each table layer (`ArenaLayer`, an AnyView over a ZStack, with the z-order applied outside it) and the board in `body`.
  Rules: don't let one function build a whole screen as a nested view, split it into erased layers or separate `View`
  structs; read the crash with `asc testflight crashes list --app 6784735182 --sort -createdDate` and
  `asc testflight crashes log --submission-id <id>` (sandbox off).
- 2026-10-22 (Claude, Arena safe area): reading UIKit state in a SwiftUI body (`UIApplication...windows.first?.safeAreaInsets`,
  for padding) made the Arena scry browser lose its cards, even though the padding value was the same as before.
  Bisected to that one line. Pass measured insets down the environment instead: the Arena board sets `\.arenaSafeArea`
  from its root GeometryProxy, and full-table layers read `safeArea.top(_:)` / `safeArea.side`.
- 2026-10-23 (Claude, Android build 34): `build_release.sh` stopped at `:app:lintRelease` on one `SuspiciousIndentation`
  error: `} else` ended a line, and the Hearth `Column(` on the next line sat at the `if`'s indent. `compileDebugKotlin`
  and the unit tests pass with it, so it only shows up in lint, about 7 minutes into a release build. Write
  `} else Column(...)` or `} else {` with a brace, and run `:app:lintDebug` before starting a release build.
- 2026-10-23 (Claude, web accounts): (1) The web page is cross-origin isolated (COOP same-origin, for the engine's
  SharedArrayBuffer), so a Google sign-in pop-up can never report back to it. The web signs in by a full-page redirect
  to Google's OIDC implicit flow (`response_type=id_token`, nonce kept in localStorage) with MagicMobile's Web client
  `917754280625-metef3…`, then sends the ID token to Supabase as the phones do. No Supabase change was needed, but the
  page's origin must be both an Authorized JavaScript origin and (with the trailing `/`) an Authorized redirect URI on
  that client. Live site and `http://localhost:5173` were added 2026-10-23; a preview URL or a new port needs adding
  too, or Google answers `redirect_uri_mismatch`. (2) The server's `mm_heartbeat` accepts only `ios` or `android` as
  the platform, so the web sends none. (3) A 64-bit game seed can't go through `JSON.stringify` as a number: use
  `EngineJson.integer(bigint)`, which `encode` writes as a raw integer.
- 2026-10-23 (Claude, web rank after sign-in): the web showed Bronze IV 0–0 after signing in to a Silver account.
  `PlayerAccount.start()` returned at once when a load was already running, and React's dev double effect (or a return
  from Google) starts one before `setForeground`'s first beat. That beat then ran the heartbeat and rank sync with no
  profile name yet, so they skipped, and the rank only arrived 45 s later. `start()` now hands back the running load,
  and a sign-in waits for it before loading the signed-in profile. Test: "a foreground beat during a load waits…".
- 2026-10-23 (Claude, web Deck Studio): (1) Neither deck site lets a browser on our origin read its API: Archidekt
  answers with `access-control-allow-origin: http://localhost:3000`, Moxfield with Cloudflare's 403 and no CORS headers.
  The web fetches `/provider/archidekt/…` and `/provider/moxfield/…` on its own origin instead; Vite's dev and preview
  servers proxy them (`vite.config.ts` `providers`) and Vercel rewrites them (`scripts/stage_vercel.mjs`). Moxfield
  through Vercel answers 403 from its bot check (checked live 2026-10-23), so on the web a Moxfield deck is pasted as
  text. Archidekt's deck address must keep its trailing slash, which Vercel's `:path*` drops: the rewrite is
  `/provider/archidekt/decks/:id` → `…/api/decks/:id/`. (2) Card images
  in new screens need `crossOrigin="anonymous"`: the page is cross-origin isolated (COEP require-corp), so a plain
  `<img>` from Scryfall shows broken. (3) Writing ` ` as a regex escape in a TS source file turned into the literal
  line-separator character in one edit and broke the build; keep such characters as escapes and check the diff.
- 2026-10-23 (Claude, web hosting): (1) Browsers need CORS to `POST /v1/tables` on the relay (WebSockets aren't
  CORS-checked). The relay now answers the web app's origins only (`WEB_ORIGINS` in services/table-relay/src/index.js,
  deployed version fa6cbe16), so each browser counts against its own 5-a-minute creation limit. A new web origin (a
  custom domain, another dev port) must be added there and the relay redeployed, or Host Table fails with "Could not
  reach the table service". For a day it went through a Vercel rewrite instead, which shared Vercel's IPs. (2) A hosted table pauses ("Every player must return
  to the foreground") when the host's tab is hidden, as the phones do when backgrounded; with the Mac's display asleep
  Chrome also refuses screenshots and pointer clicks from Claude in Chrome, while page JavaScript still runs. Check
  `document.visibilityState` before reading a pause as a bug. (3) `apps/web/scripts/guest-join.mjs --code X` joins any
  table as a headless web guest on autopilot, with the profile server blocked so no player is made.
- 2026-10-23 (Claude, deck sync): the July 2026 `decks`/`deck_entries` tables were never used and couldn't hold the
  phones' decks (no companion section, 1,000-copy and 100-character limits, no art choice, no tombstones), so sync keeps
  each deck as one document in the decks.json shape (docs/DECK_SYNC.md). Ids: phones make upper-case UUIDs, Postgres
  answers lower case: compare ids without case and never rewrite a local id (selection ids, favourites and colours hang
  off it). Testing SQL functions as a player without leaving data: `begin; set local role authenticated; set local
  request.jwt.claims = '{"sub":"<uuid>","role":"authenticated"}'; …` with no commit (grant the temp table to
  `authenticated` first).
- 2026-10-23 (Claude, deck sync iOS): `DeckLibrary.swift` used to be excluded from `apps/ios/Package.swift`, so
  `DeckLibraryStore` logic only ran in the simulator test target. It is in the package now (pure Foundation/Combine), so
  `swift test --package-path apps/ios --filter DeckSyncTests` runs the deck-sync parity cases on macOS without a
  simulator. Also: `DeckLibraryRecord` decodes a missing `isCloudBacked` as true (read-only, `copyRequired`), so sync
  writes go through `applySyncedDurably`/`removeSyncedDurably`, which bypass that check and save `isCloudBacked: false`.
- 2026-10-23 (Claude, web on a filtered network): on Caleb's work network (a ContentKeeper web filter) every request to
  `*.supabase.co` failed, so the page made no profile ("BOB" was only the typed name) and Google sign-in ended in
  "You're offline" without any request reaching the server. SupabaseLite now falls back to the site's own `/sb/*` route
  (a Vercel rewrite and a Vite proxy to the project) when the direct address fails, and remembers it for that browser
  (`mm.web.supabaseRoute`). Direct stays the default because through Vercel every player would share its addresses
  against the server's per-address limits. The relay's WebSocket (`*.workers.dev`) can't go through a Vercel rewrite,
  so tables with people may still be blocked on such a network. When a web report says "nothing happens", check the
  auth logs for the browser's requests before reading the code: no requests means the network, not the flow.
- 2026-10-23 (Claude, CI type-check budget): the `swift` job's 200 ms budget counts `Board/` expressions only, and runner
  speed moves timings by about 10%, so an expression near the line fails some runs and passes others.
  `CardTile.swift`'s `.background { handGlow }` measured 205 ms in a long modifier chain (it failed #229 once and #235).
  A trailing `@ViewBuilder` closure in a long chain is expensive to infer: move it into a small `ViewModifier` and keep
  the content in one branch, so the view keeps its identity. `ArenaBoardPresentation.swift:818` measures about 2 s, but
  it sits outside `Board/`, so it isn't gated.
- 2026-10-23 (Claude, web board polish): three quiet web traps from Caleb's playtest. (1) `.arena-stage button
  { font-family: var(--sans) }` (0,1,1) outranks `.aplaque`'s serif (0,1,0), so every board button drew in the system
  sans (Segoe UI on Windows) and looked unlike iOS; `.arena-stage button.aplaque` restores the serif. Check computed
  font, not the class rule, when a web button "looks off". (2) The summoning-sickness hourglass existed only on the
  framed tile; the default frames-off `PlainTile` never drew it. A board mark belongs on both card views. (3) XMage can
  give a card a new object ID when it changes zones: `GameStats` matched dead creatures by ID only and counted 0
  destroyed; it now also matches a new graveyard card of the same name, as `BoardEventDiffer` already did. Also: card
  backs and mana symbols are served from the site (`public/arena/card-back.jpg`, `public/symbols`) because filtered
  networks block `backs.scryfall.io`/`svgs.scryfall.io`, and Recent games read every device's games through
  `mm_my_games` (the record of each device was local only).
- 2026-10-24 (Claude, web board lean): `ArenaTableLeanEffect` on iOS asks for a perspective lean converging on the
  screen's centre, but the iPhone draws every battlefield tile as an exact rectangle, only shorter by cos 22° (row-by-row
  edge scans of a 3× capture). The web copied the code, not the picture: `perspective()` with the origin under the board's
  centre sheared cards near the table's edges by about 10°. Caleb wanted the iOS look, so the web lean is now
  `rotateX(22deg)` with no perspective (`leanTransform` in `apps/web/src/ui/arena/layout.ts`). When porting a 3D effect,
  measure the shipped screen rather than trusting the call; a SwiftUI render of the same call on its own does shear.
- 2026-10-24 (Claude, download site "Hall and Cut"): two quiet traps. (1) A Scroll Craft `pan` act moves its rail by
  `p` in the engine's frame; correcting that rail from a second layer in your own rAF (to hold at each exhibit) lands a
  frame apart, so the walk shakes side to side when scrolled. Pin the act instead and set the rail's one transform from
  the act's own rect (`apps/site/src/hall.ts`). When scripting scroll tests, pass `behavior: 'instant'`: scrollcraft.css
  sets `scroll-behavior: smooth`, so back-to-back `scrollTo` calls cancel each other and the page barely moves.
  (2) Three.js r155+ lights are physical: a port of the app's D20 lighting (SceneKit, or three r128's legacy lights)
  needs `PointLight(color, i * Math.PI, 0, 0)` and `AmbientLight(color, i * Math.PI)` to come out the same
  (`apps/site/src/barDie.ts`).
- 2026-10-24 (Claude, freeze logger): a TestFlight "froze in ranked" report came with no crash log
  (`asc testflight crashes log` said no `betaCrashLogs` resource) and the server had no trace of the game: a freeze
  leaves nothing behind unless the app records it. The phones now keep a freeze log (docs/FREEZE_LOG.md) and send it
  only on the player's Send; read sent reports with `select created_at, platform, build, kind, report from
  diagnostic_reports order by created_at desc`. A hang's frames are binary offsets (MetricKit); symbolicate them with
  the build's dSYM. The main-thread watchdog pauses when the scene leaves `.active`, or a suspended app reads as a hang.

## Ranked AI wins: judge by turns, show why a win didn't count (2026-10-26)

- 2026-11-05: a player "stuck halfway through Plat I" had hit `mm_ranked_ai_start`'s hourly limit (then 10). When the
  ticket fails, every app still plays the game as ranked but counts it on the phone only: the victory screen adds a
  pip and the next `mm_ranked_standing` sync takes it back. Check `ranked_ai_games` per hour before suspecting the
  ladder maths. The limit is now 30 (`20261105120000_ranked_ai_hourly_limit.sql`); the apps still say nothing.

- Two of Caleb's wins (turns 11 and 13) settled `too_soon` under the old four-minute clock, and the apps never said so:
  the server's `settlement` was decoded and dropped. Now `mm_ranked_ai_record_check` bounds by turn and bracket, the
  settle answer carries `change` and `check`, and the apps store both on the match (`settleRanked`).
- PL/pgSQL reads an `IF` condition up to the first `THEN`, so `if x < case when … then 3 else 5 end then` is a syntax
  error ("at end of input"). Compute the CASE into a variable first.
- iOS game records were written with `.completeFileProtection`: a ranked sync while the phone was locked read nothing
  and sent the win as `no_record` (unverified for good). Records are now readable after first unlock, and a kept but
  unreadable record waits for the next sync on every platform.
- Saving an image into the asset store posts `didStoreArtwork`, which empties every decoded image in memory. Live
  fetches save with `announce: false`, or a game's first hundred cards would flush the cache a hundred times.
- XMage's AbilityPickerView labels keep `{this}`, while the card's rules name the card: matching the label against the
  rules failed and the fallback showed a raw `{this}`, drawn as a symbol chip. `abilityRule` now takes `sourceName`.
- Web board: pointer movement is in window pixels but browser rows scroll in board points, so a drag divides by the
  board's scale or it moves about twice as far.
- Ranked AI difficulty is tuned on the server (`ranked_ai_tuning`, docs/DECK_POWER.md): the engine already took a
  per-seat `aiMistakePercent` (and `aiSearchDepth`) override, so no engine change was needed, only apps that send the
  ticket's value. The record check must accept both the ticket's chance and the skill's standard one, or wins from
  apps released before the table settle `ai_settings`. Pick the opponent before opening a ticket: an unplayed ticket is
  abandoned as a loss after 12 hours.
- The daily cap of 12 ranked AI wins is gone (Caleb, 2026-10-26, after 254DADDY's 13th and 14th wins settled
  `capped`); the record check carries the weight now. Still in place: 10 AI tickets an hour (spam) and three counted
  human matches a day between the same pair (collusion).
- Seasons are quarterly from November 2026 (`mm_season_for`, applied live). Apps that still count months disagree from
  December 1, 2026 (they keep their own standing, as `adopting` refuses an older server season), so the iOS and
  Android releases with `RankLadder.season`'s quarterly rule must go out before then.

- Season badges (2026-10-26): a test fixture's arithmetic was wrong (Nov 2027 is Season 6: Season 1 is October 2026, then
  quarters 2–5 run Nov 2026 to Oct 2027). Check a parity case by hand before trusting the code that disagrees with it.
- A Vite config file outside `apps/web` can't resolve `vite/internal` (plugin-react imports it); start scratch pages from
  a script, or keep the config inside `apps/web`.
- Compose: inside a `Canvas` block a composable's own `size: Dp` parameter hides the canvas `size`; use `this.size`.
- Android 3-button navigation (2026-10-26, a tester's Samsung): a Compose `Dialog(decorFitsSystemWindows = false)` window was
  fitted between the system bars, drawn one status bar low, ran off the bottom, and got no insets at all (keyboard included),
  so the message box sat under Back/Home/Recents. `EdgeToEdgeDialogWindow()` (ui/SafeInsets.kt) spans the window and lets it
  take insets; the Arena board keeps clear of `WindowInsets.tappableElement` only, so gesture-nav phones stay full-bleed.
  Test it with `adb shell cmd overlay enable com.android.internal.systemui.navbar.threebutton` on the emulator.
- Hand fan (iOS + Android): a slide that sets off upward carries the card it began on; only a sideways start scrubs. Climbing
  through the fan on a thin card used to scrub onto a neighbour and carry that instead.
- Web ranked (2026-10-26): wins never counted. The web engine's records name `web-1:sha256:…`, which
  `ranked_engine_builds`' check refused, so no web build was listed (every web win: `unverified`, engine_build); and New
  Game after a ranked game reused the setup, so it ran with no ticket and the same seed. A web engine release must list
  its build (migration web_engine_builds), and a ranked rematch is `startRankedAI()`, a new ticket.
- Lessons (2026-10-27, docs/LESSONS_TUTORIAL.md): traps met while recording and playing them.
  - **Deck size.** XMage's test cheat adds staged cards on top of the dealt game, so every library showed 101. The
    recorder trims each library to 99 minus what it stages in hand, play and graveyard. Check that the zones add to 100.
  - **XMage picks a sole target itself.** No target question comes, so a coach line written for one ends up on the
    payment. Read the `LESSON_DEBUG=1` trace before writing `then` lines.
  - **The Arena board's words.** The corner says Next / To Combat, All Attack, 1 Attacker, 1 Blocker, Auto Pay. Casting a
    commander is three taps (portrait, Command, Cast), and the commander question's button says Move to command.
  - **Only the first opponent shows** at a multiplayer Arena table (BoardFocusTracker), so the recorder puts the lesson's
    focus player first in `players`.
  - **A turned-down move is an engine rejection.** Each session would show its error panel (Refresh, Leave, error
    report). Errors with `lesson_wrong_move` and `lesson_not_now` are kept out of every platform's error state.
  - **No engine in simulator builds.** The app gates everything on the engine. A lesson needs none:
    `--ondevice-setup-ui-test` with `MAGICMOBILE_UI_TEST_LESSON=<id>` opens one in DEBUG.
  - **Overlays outside the board miss the Arena look.** Maren's and the guided game's cards are the root's overlays, not
    the board's, so they never got `arenaBoard` (iOS) or `LocalArenaBoard` (Android) and drew leather tags. Give them
    the board mode's value. Android's `TavernTag`, `TavernPanelTitle`, `TavernSealButton` and `TavernMenuDivider`, and
    iOS's `TavernPanelTitle` and `TavernMenuDivider`, had no Arena version at all; the phase stops grid neither.
  - **A full-screen measuring layer swallows taps (iOS).** A `GeometryReader` around Maren's card blocked every tap on
    the board. Measure on a `Color.clear` with `allowsHitTesting(false)` and put the card in its overlay.
  - **A spring overshoots below zero (Android).** `animateDpAsState` with a spring went negative and `padding` threw
    "Padding must be non-negative". Clamp with `coerceAtLeast(0.dp)`.
  - **A remembered nudge replayed.** The coach card leaves the table between notes; its "wrong move" effect saw the
    run's old count when it came back and showed the nudge over the finish text. Compare with the last count seen.
  - **The lesson recorder trips the release engine check.** `packages/ondevice-engine/engine/tools/LessonCli.java`
    never ships, but preflight and Android's whole-package engine check count every file under the engine package, so
    TestFlight 68 first read `different-source`. Release branches (`codex/ios-build-N`, `codex/android-build-N`) leave
    it out, like the calibration tooling; keep doing that until the next engine release includes it.
- 2026-10-28 (Claude, targets the table can't show): Gogo copying Zur's attack trigger asks XMage's PICK_TARGET with
  `targetZone: STACK`; the candidates are stack object IDs (Zur's trigger and Gogo's own ability), which the adapter left
  as "Card details unavailable" rows the Arena board never draws, and the stack card tucked itself because a target was
  open. `ArenaTargetReach` (iOS/Android; web `stackChoices`) now sends stack choices to the stack browser in a choose mode,
  and in four-player games turns the board to the first opponent with choices when the shown one has none (a Doom Blade
  whose creatures were all on hidden opponents had nothing to tap). Graveyard and exile targets already reach the card
  browser (the adapter recovers them from the view). Real questions for each case: `scripts/lessons/capture_targets.py`
  (fixtures `target-*.json`, parity goldens included).
  - **Android `Modifier.glow` is a filled, blurred shape behind its element.** On an empty overlay Box it tints the card
    under it (the stack browser's choice ring, and the existing "Resolves next" ring, painted the card blue/gold). Put
    the glow on the card's own container and only the border on the overlay.
  - **Test a recorded engine question on the real board without the engine:** write it as a one-frame lesson
    (`expect` = the answer) over a lesson file temporarily, open it with `MAGICMOBILE_UI_TEST_LESSON` (iOS) or the
    Lessons list (Android, web), then `git checkout` the lesson file. A simulator build needs ad-hoc signing
    (`CODE_SIGN_IDENTITY=-`): with `CODE_SIGNING_ALLOWED=NO` dyld refuses the unsigned Agora frameworks at launch.
- 2026-10-20 (Claude, web engine research): GraalVM Web Image (Oracle GraalVM 25.4, `--tool:svm-wasm`) runs Java on
  one thread and fails quietly. `Thread.start()` returns without running anything, and `Object.wait`/`Thread.sleep`
  return at once, so a wait loop spins forever. A task on a thread pool fails with `IllegalThreadStateException`. Java
  serialization prints "Detected off-heap memory access" and hits a Wasm `unreachable` trap that kills the instance;
  it is not a catchable exception. Reflection on final fields and Gson work. **Rule:** a web engine build makes thread
  starts fail loudly and keeps checkpoint code out, including the `capabilities` save/resume self-test. Also, GitHub
  release assets send no CORS headers, so a web page cannot fetch them. Oracle's `latest/…tar.gz.sha256` links return
  404; check the download's Developer ID signature instead. Where: docs/WEB_ENGINE_OPTIONS.md.
- 2026-10-26 (Claude, deck helper): Deck Power (`docs/DECK_POWER.md`, `scripts/ranked/deck_power.py`,
  `deck-power-weights.json`) lives on `main`; feature branches cut before 2026-10-25 (`claude/arena-mode`) have none
  of it, so read it with `git show origin/main:…` instead of concluding it is unbuilt. A claude.ai artifact page
  cannot call Scryfall (or any host) at run time: the sandbox's CSP blocks `fetch` with a bare "Failed to fetch",
  even though Scryfall itself allows CORS. **Rule:** build card data ahead of time and publish it as files beside
  the page (`files:`), fetched by relative URL; the bulk endpoint now gives `jsonl_download_uri` (gzipped JSONL, no
  `download_uri`), and Node scripts calling Scryfall must send a `User-Agent` or get 400. The `youtube-watch`
  skill's "cloud can't reach YouTube" note does not apply to a desktop session on the Mac: `yt-dlp` and
  `youtube_transcript_api` run straight from Bash. Where: `docs/DECK_HELPER.md`, the Deck Helper artifact.
- 2026-10-26 (Claude, EDHREC data): `json.edhrec.com/pages/commanders.json` answers 403, but
  `commanders/year.json` (past two years) works and paginates through `more` → `commanders/year-past2years-N.json`,
  whose pages are a bare `{cardviews, more, total_pages}` object instead of the first page's
  `container.json_dict.cardlists`. Commander pages (`commanders/<slug>.json`) give `num_decks`/`potential_decks`
  and `synergy` per card by category, plus average type counts and `tag_counts`. About 2 s per page with the 0.6 s
  pause, so 1,700 commanders is an hour: cache everything (`fetch-edhrec.py` resumes). Scryfall's new oracle
  templating says "this land"/"this creature", not the card's name: patterns anchored on the name miss shock lands
  ("As this land enters, you may pay 2 life") and read "land enters" as landfall. Where: `scripts/deck-helper/`.
- 2026-10-26 (Claude, deck helper UI): the artifact sandbox also blocks outside images, so card art from
  `cards.scryfall.io` (URL from the Scryfall id: `/small/front/<a>/<b>/<id>.jpg`) only shows when the same page is
  served locally; `.claude/launch.json` + `preview_start` does that in the desktop app's browser pane, but a
  `runtimeArgs` port is not rewritten when the configured port is busy (the pane picks another and sets `$PORT`), so
  the server script must read `PORT` (`scripts/deck-helper/serve.py`). Where: docs/DECK_HELPER.md.
- 2026-10-26 (Claude, Arena promo capture): (1) Simulator builds have no rules engine (`XMAGE_NATIVE_LINKED` is
  device-only), so promo footage comes from design-preview fixtures: `board-fx` walkthrough (autoplay, 3.6 s steps),
  `opening-hand`, `victory`, and `MAGICMOBILE_STARTING_ROLL_FIXTURE=1`, which needs a tap for each seat. The Arena board
  draws its own "DEVELOPMENT FIXTURE · NO ENGINE" pill (`NativeGameView`), and two-seat fixtures have no commanders, so
  both medallions show "?". The local capture patch (worktree `MagicMobile-promo-arena`, never committed) hides the
  pill, adds commanders and auto-rolls. (2) `simctl launch --stdout=<file>` stays block-buffered until the app exits,
  so the MMSTEP/MMSOUND log came out empty. Use `--console-pty` in the background. (3) After a simulator cold boot,
  `recordVideo` starts about 2 s late and the first card art can flash a placeholder. Warm the simulator with one run
  first. (4) Real AI games title the roll "You rolls" (`MultiplayerD20View` appends "rolls" to the seat name "You"). The
  scripts and sync tool live in the private repo ineedsomesleep5/magicmobile-promo (`capture/`). (4) is fixed on PR 247.
- 2026-10-29 (Claude, Diamond retune): the live `ranked_ai_tuning` rows were hand-set by SQL and no longer match the
  migrations that created them (live Gold 6–7, Plat 6.75–7.75, Diamond 7.5–8.5), so a tuning migration must set
  absolute values, never add to what a migration file says. Read the live table first (read-only) before writing one.
  Deck Power now counts games against people too (`docs/cloud/ranked-results/`, anonymised): the export goes stale, so
  rerun the SQL in docs/DECK_POWER.md "Power v3" and `deck_power.py rate --write` before trusting a new rating. Where:
  supabase/migrations/20261029220000_ranked_diamond_retune.sql, scripts/ranked/deck_power.py.

- 2026-10-30 (Claude, web question stage and log): `.aplaque` is `display: grid`, so a label of text plus `RulesText`
  symbols needs one wrapping `<span>`, or each piece becomes its own row (mana symbols stacked down a pill). Question
  pills now wrap; other pills keep `nowrap`. `EngineDisplayText.text` trims, so running a log span through `RulesText`
  ate the spaces between spans ("CalebFplaysPlains"): `LogText` puts the edge spaces back.

- 2026-10-31 (Claude, Arena board mock-ups): a grey mask given to Codex's image tool comes back pasted in as a grey box,
  and "scenery around it" still runs into portrait's top land row. Follow up with an edit that removes the box, and give
  the horizon as a percentage of the image. Check every mock-up with `scripts/brand/arena_safe_zones.py --check`, which
  needs Pillow (not in the system Python). These images are concepts: the final board comes from Blender on the table's
  own camera, or the cards' lean won't match.
  `scripts/brand/arena_board_guide.py` renders a grey guide on that camera. Its true view shows no sky or horizon: the top
  of the frame is about 35° (landscape) or 43° (portrait) off straight down. Check hashes too: Codex once returned one file for two moods.
  Don't draw the play area as a dark shape in the guide: Codex paints it as a mat. A pale uneven clearing plus "one continuous landscape" blends the way Caleb wants.

- 2026-10-31 (Claude, simulator on Xcode 27): with only the iOS 26.5 runtime installed, a simulator reported Booted but never
  finished ("Timeout waiting for screen surfaces"). iOS 27.2 booted fine after `xcodebuild -downloadPlatform iOS`. An app
  built with `CODE_SIGNING_ALLOWED=NO` dies at launch on its Agora frameworks; ad-hoc sign `Frameworks/*`, the dylibs and
  the app. To try a plate without touching the repo, compile a copied asset catalog with `actool` and replace `Assets.car`
  in a copy of the app; `MAGICMOBILE_DESIGN_PREVIEW=crowded-battlefield` shows it. Allow about 70 s on this Mac before the screenshot.

- 2026-10-31 (Claude, Arena worlds): the two table cameras see different ground (portrait's card rows cover where landscape's far scenery stands), so one world needs a set per orientation. Every upright leans away from the point under the camera: below the screen in landscape (board y 596), so even bottom props rise toward the cards; on screen in portrait (y 744). A far moon throws shadows into the card rows, so keep it high and read `shadow_points_in_card_rows` in `qa.json`. In `check`, a merged scatter mesh has to be tested stone by stone or its bounding box flags everything.

- 2026-10-31 (Claude, Arena worlds): several Poly Haven models are sheets of variants in a row (shrub_03, weed_plant_02), so scaling the file makes each plant tiny; place each mesh on its own (`SHEETS`). A warm lamp on lilac ground turns pink, so keep lamps low and orange. A scatter must test what the camera sees, or most of it lands off-screen. `simctl` keeps a simulator's sideways orientation between launches, and the iOS Simulator tool needs Caleb's device approval to rotate: use a fresh device for portrait.

- 2026-10-31 (Claude, Arena worlds): `scene.ray_cast` on a scene that isn't the active one sees stale data, so call `view_layers[0].update()` and `depsgraph.update()` first. A Meshy roof is not flat or solid: cutting off its clutter leaves holes, so lay a flat deck over it before seating piles there.

- 2026-10-31 (Claude, iOS tests on Xcode 27): `scripts/deck-studio/ios-ui-tests.py` builds with `CODE_SIGNING_ALLOWED=NO`, and the Agora frameworks then fail to load, so a UI test hangs with "Failed to get background assertion". Ad-hoc sign the app's `Frameworks/*`, dylibs and test bundles, then run `xcodebuild test-without-building` with a time limit. The harness rejects unit tests in `--only-testing`, and the first UI test after a boot can miss its launch: open the app once first.

- 2026-10-31 (Claude, Arena worlds): modelling alone can't reach painted concept art, and three.js wouldn't help because the gap is detail, not the renderer. The route that worked for Utopia: lay out the world in `arena_world.py` for camera and seats, then have Codex repaint the render with the concept as a style image. It keeps geometry well, but check the result with `arena_safe_zones.py --check`: it can add shadows and strong grass over the card rows. For fronts the high table camera can't see, `rake` in a world file tilts scenery instead of the camera.

- 2026-10-31 (Claude, Arena worlds): portrait's `ArenaFrontRail` redraws the plate from `railTop` down, so on a world with no edge at y 815 the hand looks chopped off. Give every world a `front_wall`. In a Codex repaint, name the wall's row in the prompt and keep it free of plants, or the cut drifts off the wall.

- 2026-10-31 (Claude, Arena worlds): the camera stands over the table, so a wall on portrait's hand line shows its table side first: the foot of that side, not the top, must sit on `railTop`, or the hand covers half the wall. A repaint can be nudged without repainting: move the painted wall's band to the line and refill the gap. Blank cards in a fixture on a fresh simulator install are card art still downloading; a second launch shows them, so judge readability after one launch.

- 2026-10-31 (Claude, Arena worlds): when a plate only needs a new middle, don't accept a whole fresh repaint, because the seats and wall can drift. Repaint with the same camera, then composite only that band over the fitted plate with a soft mask. Give the second view the first view's finished ground as its reference so both match.

- 2026-11-01 (Claude, Arena world motion): `compositingFilter` doesn't blend a layer with a SwiftUI view behind it, so a black-backed glow darkens the plate into rectangles. Build glow as alpha instead: each pixel's alpha is its brightest channel (`ArenaWorldSprites.glow`). A glow map made from the plate's own colours also changes nothing when faded, because it equals what's under it; push it hotter first. Per-pixel noise on foliage boils and looks fake: use slow gusts that move leaves together. Masks taken from the final paint (`arena_world_motion.py`) can't drift, unlike Blender masks through a repaint. `ArenaBoardModelTests` also builds on macOS in `apps/ios/Package.swift`, so tests that need UIKit or `GameBoardTheme.swift` go in `BattlefieldBackdropTests`. A simulator freezes particles in mid-air if `layer.speed` goes to 0, so stop births and let them finish first.

- 2026-11-01 (Claude, Arena world motion): a shader hash on a growing clock dies slowly, and short clips can't show it. `arenaHash` kept 169 distinct values in 200 at the start, 8 by lattice row 3000 (about 15 minutes of a fall) and 1 by row 30000, because `p * 456.21` runs out of float precision. Fold the lattice (`p -= 289 * floor(p / 289)`) and keep the hash, since a better hash has a different mean and shifts every tuned threshold. Reproduce a late game with `MAGICMOBILE_WORLD_CLOCK=3000`. A `CADisplayLink` target that holds its view weakly leaves the link ticking forever once the view is gone, so have the target invalidate it. Two views asking for the same texture at once load it twice; collect the waiters. Set `colorspace` on a `CAMetalLayer` over an sRGB plate, because a seam from a colour mismatch shows only on a wide-gamut phone.

- 2026-11-01 (Claude, Arena world motion): `simctl io recordVideo` on a landscape app can record the phone's upright frame with the game sideways inside it, so check a clip's width and height before cropping regions, or you'll measure the wrong corner and chase a bug that isn't there. A launch can take over 12 seconds on a loaded Mac, and the app rotates just after launch, so brightness dips at the start of a clip are the launch screen and that turn, not the world. Flaring a glow that's already bright mostly clips: a tap needs its own light under the finger (`bloom`). Rest can be proved by frame difference: 0.00 across the whole frame for 15 seconds, then a real tap through the iOS Simulator tool wakes it.

- 2026-11-01 (Claude, Arena world motion): when macOS's own services push the load past about 100, UI tests fail on timing, not on the change: `testLandscapeLibraryChoices` typed before its search box had focus, and `ProfileHistoryUITests` missed a 5-second wait. Rerun the failed test alone on a calm Mac before blaming the code. Booting a simulator can itself push the load past 300, so give up on that run rather than risk a panic on this 8 GB Mac.

- 2026-10-31 (Claude, phone traces): the `Animation Hitches` template writes about 300 to 500 MB a second to
  `instruments*.ktrace` in the user temp folder and keeps the file after saving, so a 30 s recording filled the disk and
  lost the trace. Record 10 s and check free space first. xctrace needs `devicectl device info details` just before it or
  it times out "waiting for device to boot", and `--attach` can fail by name yet work by pid, or the reverse: try both.
  Two `.animation(minimumInterval: 1 / 30)` timelines fall between each other's frames and update the screen about 60
  times a second, so full-screen loops belong on `AmbientTimelineSchedule`.

- 2026-10-31 (Claude, blockers): XMage's `possibleBlockers` is every creature free to block, not per attacker, and
  `selectCombatGroup` then offers only attackers passing `CombatGroup.canBlock`. So a white creature lit up against an
  attacker with fear and tapping it did nothing. `QueryEncoder` now drops creatures that can block no attacker, using the
  same `canBlock`, so all three platforms get it and an empty list shows the existing "no creatures can block" state.

- 2026-10-31 (Claude, TestFlight 74): `preflight.py run` prints a `Checking ...` line per check before its JSON, so
  `json.load` on the saved output fails even when every check passed. Read from the first `{` line. The upload and
  distribution steps are safe to start on their own after a passing preflight.

## Awards (2026-10-30)

- A server-driven feature's app side has to carry everything it will ever need: art by URL with a drawn fallback, tint, rarity and the ceremony all shipped at once, so later awards are rows. The rules are data too, but a new rule `kind` still needs a migration.
- `ranked_profiles.title` is written by every app's publish, so a server title can't simply be set. A `before` trigger (`mm_awards_title`) wins over what the app sends, which also put it on leaderboards and old apps with no client change.
- Award rules run in a trigger on `ranked_standings`. It catches every error, so a bad rule row can't stop a ranked result; the dry run proved it with a broken rule.
- Dry-run a migration on the live database with an explicit `begin`, no commit, and a final `raise exception` carrying the results as JSON. Check afterwards that nothing stayed.
- `codex exec -i file "prompt"` treats the prompt as a second image and stops with "No prompt provided". Put `-i` after the prompt.
- The Board type-check gate fails at 200 ms, and a line can sit on that limit with no change in its file (NativeGameView's preview `.task`, 200-221 ms). Don't shorten a closure in a modifier chain to one line: a multi-statement closure is solved on its own, a one-line closure is solved with the whole chain, and that took the gate from 220 ms to 8 s. Keep the closure's statements and move the slow line into a method.
- One Swift file can be type-checked in about 20 seconds with no build: `swiftc -frontend -typecheck -primary-file <file>` plus every other source, `-warn-long-expression-type-checking=200`, a `-plugin-path` for the SwiftUI macros (`Platforms/iPhoneOS.platform/Developer/usr/lib/swift/host/plugins`), `-I` to a stub `AgoraRtcKit` module and to `MagicMobileOnDevice` emitted with a module map for `CMagicEngine`. It catches compile errors. Its timings come from the Mac's Xcode, which can differ from CI's: 27.2 here and 27.0 there disagreed about which line was slow.
- A screenshot from the browser pane can catch a CSS animation mid-way because the page is throttled. Check `getAnimations()` before calling a dim result a bug.
- An Xcode update drops the Metal Toolchain, and the archive then fails at `PageCurl.metal`, a minute in. Run `xcodebuild -downloadComponent MetalToolchain`, confirm Apple doesn't have the build, and rerun under a new run ID with the same build number.

- 2026-11-01 (Claude, Mac load): the load spikes that broke UI tests had a plain cause: System Settings left open on its Storage page, which ran about a dozen `StorageManagement` services for 18 hours. Check `ps -Ao pcpu,etime,command -r` for long-running system services before blaming a build. Closing the window stopped them and took free memory from 24% to over 50%. Field recordings for ambience can be 98% wind below 80 Hz, which a phone's speaker can't play, so level them on 300 Hz to 8 kHz and read the file names (`hydrophone` means recorded underwater). Editing a UI test during a harness build fails that build with no compiler error; wait for it to finish.

- 2026-11-01 (Claude, placements on Android and web): (1) `RankChange.placementLeft` set means a placement game, and 0 means placed, so a win the server holds back must not keep the old count. Web's spread kept 0 and would have played PLACED for a game that never counted. **Rule:** a held placement win adds one back (`placementLeft + 1`), so it shows "Placement 4 of 5", not the hidden position. (2) `parity/ranked-cases.json`'s "after placing the ladder counts as usual" row expects Gold II with 2 pips, so its sixth game needs a Gold deck: bracket 1 earns the underdog pip there. Play bracket 1 only while placing. (3) Web has no rank ceremony, only `.rankstrip`, so "placed" is its own overlay in `GameResult.tsx`. (4) Any screen that names `change.after` shows the climb: check the Arena result as well as the strip. Where: `Ranked.kt`, `rankLadder.ts`, `playerRecord.ts`, `ArenaBrowsers.kt`.

- 2026-11-01 (Claude, audio): `scripts/android/prepare_audio.py` converts every `.caf` in the iOS audio folder and accepts only 16-bit PCM, so an IMA4 file breaks every Android build, and iOS-only PRs don't catch it because CI skips the `app` job when no Android files change. New iOS audio needs `prepare_audio.py` run by hand, or a rule in it.

- 2026-11-01 (Claude, trophies): (1) `mm_ranked_apply` updates the standing before it inserts the result, so a rule that reads
  `ranked_results` from the standings trigger sees one game short: Flawless needed a trigger on `ranked_results` too. (2) A launch
  argument like `-quick.level 3` overrides `@AppStorage` for the whole run, so taps can't change it and a test looks like a broken
  picker. (3) A class inserted above an existing `@MainActor` line takes that mark, and the class it came from fails to build. A
  harness `build=1` with no error, though, means a file changed mid-build: leave Swift alone until it finishes.
  (4) `swift test` builds a package without the SwiftUI board views, so a test naming one passes the app harness and fails
  there as `error: fatalError`, which is a compile failure despite the name: read the lines above it. (5) A UI test seeding a rank
  must also count as placed (`MAGICMOBILE_UI_TEST_RANK` now does), or the home button says Placements.

- 2026-11-02 (Claude, heat tracker): (1) `current?.field = other ?? current?.field` reads `current` while writing it, which traps at run time as "Simultaneous accesses".
  Unwrap first. (2) A Time Profiler export lists thread names (`time_profile_summary.py`): the engine's search threads are `AI-SIM-MAD - N`, so CPU can be split
  by name from app code with no engine change. (3) A heat figure that ignores time in the background is meaningless on a phone: count readings up to 30 s apart as awake.
  (4) `ios-ui-tests.py test` runs a fresh harness build with its Agora frameworks unsigned, so the app dies at launch and xcodebuild then waits for it forever, for hours, with no
  output behind a `tail`. Ad-hoc sign `Products/Debug-iphonesimulator/*.framework` and the copies in the app first, and put a hard limit on every run:
  `perl -e 'alarm shift; exec @ARGV' 900 xcodebuild ... -test-timeouts-enabled YES -maximum-test-execution-time-allowance 240`. (5) Whether a world is still can be proved with no eyes:
  three `simctl io screenshot`s and ffmpeg's `psnr` on the plate: `inf` is pixel-identical.

- 2026-11-01 (Claude, painted coins): (1) A release script copied with `sed` kept an old build number in its wait loop (`=="76"`
  in `ios77.sh`), so "VALID" was the previous build and the wait ended at once. Grep a copied script for old numbers. (2) `apksigner`
  needs `JAVA_HOME` set. With stderr hidden it prints nothing, and comparing two blanks reads as "same key": check the digest isn't
  empty. (3) To drive the harness app by hand, sign each `Frameworks/*.framework` ad hoc, then the debug dylib, then the app, and launch
  with `--ondevice-setup-ui-test` and `MAGICMOBILE_UI_TEST_PREFERENCES`, or it stops at launch or shows "Native engine missing".

- 2026-12-02 (Claude, web menus polish): (1) `.mpanel` already exists in menus.css as the absolutely positioned side/centre panel, so
  reusing the name for a card material put the Ranked standing card on top of the pass. Grep a class name before inventing one
  (the shared card material is `.msurface`). (2) The web app is cross-origin isolated (COEP, for the engine's threads), so a remote
  image in a CSS `background-image` is blocked (`ERR_BLOCKED_BY_RESPONSE.NotSameOrigin…ByCoep`). Remote art must be an
  `<img crossOrigin="anonymous">` (Home's FocusedArt does this for `url` art). (3) In a hidden browser pane the `.mrise` entrances
  run seconds late; wait before judging a screenshot as empty.
- 2026-12-02 (Claude, sleeves and play blade): (1) `.msleeve` is Deck Studio's binder card class, and the pass's sleeve CSS
  under that name restyled the binder on the live site; pass sleeves are `.mpasssleeve`, and every sleeve face (menus, library,
  draws) is one component, `ui/SleeveFace.tsx`, sized by container units so it works from 24px to a full card. (2) Never
  `transform: scale()` a RankBadge to enlarge it: the badge includes its pips, so the scaled emblem drifts off its glow. The
  Ranked medallion sizes the emblem with `--medal` and centres the glow and rays on the emblem (`top` + `translate`, which
  composes with the breathing/rotating `transform` animations).

- 2026-12-03 (Claude, deck data and engine 3094d37): (1) `upstream.py prepare` stops at the first transformer anchor that
  changed, and each rerun takes half an hour on the blob:none XMage clone. Before rerunning, apply every entry of
  `prepare_upstream.PATCHES` to `git show <commit>:<path>` in one go to see all broken anchors at once. 3094d37 dropped
  ComputerPlayer's `pickedCards` and `chosenColors`, so that patch now covers only `lastUnpaidMana`. (2) XMage's
  `AbstractCommander.validate` hard-codes 100 cards and singleton, so a 60-card draft deck needs the bridge's own
  `"format": "draft"` check (`DeckLoader.validateDraft`); older engines reject the key, so gate Draft on the engine.
  (3) A list styled `display: grid` ignores the `hidden` attribute: add `[hidden] { display: none; }` for search filters.
  (4) Scryfall and Commander Spellbook keep accents that XMage drops (Lórien → Lorien): fold accents when matching names.
  (5) `RegistryTests` in `packages/ondevice-engine/tests/test_build_tools.py` fails locally on this Mac with or without
  changes (its Probe class doesn't compile); judge build-tool changes by the other tests and CI.
  (6) `upstream.py validate` writes its logs and `maintenance-precons/` write-once: before a rerun, move the old
  `maintenance-validation-*.log` files aside and trash the empty `maintenance-precons` folder. (7) A signal 11 in
  `OnDevicePresentationTests` came from `BadgeArtStoreTests`' fake server, which appended to an unlocked array while
  `prefetch` fetched nine pictures at once; an `@unchecked Sendable` test double needs a lock. Read the `.ips` in
  `~/Library/Logs/DiagnosticReports` for the faulting thread rather than the test named last in the log.
  (8) Porting the seeded Commander Draft from TypeScript to Swift/Kotlin: JavaScript's default `sort()` is UTF-16
  order, `localeCompare` matches `en_US` compare, and `splice(indexOf(x), 1)` with a missing name drops the last
  element. Match all three, then check the port against values generated by running the web's own code (seed 42).
  (9) On Kotlin, `java.text.Collator` doesn't sort like JavaScript's `localeCompare` and `ln(x)/ln(2)` can be one ulp
  off `Math.log2`, which reorders seeded picks: `core/WebParity.kt` emulates both, checked against a web golden file
  (`core/src/test/resources/draft/commander-draft-web.json`). Gradle needs `ANDROID_HOME`; inside `BoxWithConstraints`,
  read `maxWidth` into a local before nested composables use it.
  (10) `upstream.py validate` doesn't run the gate's `apps/ios/MagicMobileTests/EngineChecks/run.sh`, so an upstream
  prompt change can pass validation and fail the gate an hour later. 3094d37 asks for the convoking creature even when
  only one can pay (`affordability` got PICK_TARGET). Run `run.sh` in the candidate (JDK 21 on `PATH`) before dispatching.
  (11) The release Mac's disk fills up: every TestFlight run leaves a `build_output/testflight/native-release.*` folder
  of about 1.2 GB in the release worktree, and old `NativeEngine-*`/`verified-native-*` copies pile up under
  `packages/ondevice-engine/build/`. At 117 MB free, `stage-native` failed half-way and left a partial
  `apps/ios/NativeEngine/lib` that blocks the next try ("already exists"): remove it and rerun. Check `df -h` before a
  release and keep only the newest TestFlight folder and the current production engine copy.
  (12) The guarded Android script's `settle` waits for memory pressure level ≤ 1. Browser-pane tabs left open on the
  web game held about 2 GB and kept the Mac at level 2, so the build sat for two hours without a word in `run.log`.
  Close preview tabs before a heavy build; if `run.log` stops at "== build", check `kern.memorystatus_vm_pressure_level`.

- 2026-12-24 (Claude, engine 33eab47): (1) Patches applying cleanly says little about adapter risk. Read the diff of
  `GameImpl`, `SimulatedPlayer2` and `CardInfo` for new transient fields, constructors that changed meaning and renamed
  columns: 33eab47 had one of each, and only the renames would have failed to compile. (2) `upstream.py prepare` timed out
  after 180 s fetching from the blob:none clone, because it asked for the whole history; it now imports one commit deep,
  and detection reads objects in one batch (6 minutes to seconds). (3) The weekly check runs in the main checkout, which
  can sit on an old branch with an old `upstream.lock.json`: run detection and the patch dry run from `origin/main`.
  (4) `upstream.py validate` refuses the receipts once the new pins are committed to the checkout whose tool it runs.
  Validate before committing them, or run the tool from a detached worktree at the prepare commit. (5) A CI watcher in a
  session's background shell dies with the session: check `gh run list` for a dispatch it never made. (6) In zsh,
  `$SHA:refs/...` applies the `:r` modifier; write `"${SHA}:refs/..."`.

- **Upstream's JUnit tests on our patched engine (Dec 2026).** `mvn -pl Mage.Tests -am test -Dtest=...` in a candidate's
  `.upstream/mage` fails every test with "Couldn't load deck, deck size=0": the patched `Sets()` is empty and
  `MobileCardFactories` has no factory. In the throwaway tree, add a static block to `MageTestPlayerBase` that installs a
  reflective factory and adds the sets `ClassScanner` finds in `mage.sets`, then delete `Mage.Tests/db`. About 2 minutes.
- 2026-12-03 (Claude, pack draft, online draft, table browser, season pass on the web): (1) Sizing inside the menus:
  they are scaled with a zoom, so `dvh`/`vh` and media widths don't match what you see. The draft grids overflowed
  until they used `container-type: size` with `cqh`/`cqw` and `justify-content: safe center`. The pass rail got a
  layout width of 676 under a 700 min-width and scrolled its first prize away. **Rule:** size menu content from its
  container, and judge it at real PC sizes. (2) `.mroot` scrolled sideways at 375 px (scrollLeft 57) when an overlay
  overflowed it. **Fix:** `overflow: clip`. (3) A grid row with `min-height: 0` gets an auto-row base size of 0, so the
  mobile hero pack collapsed over the options. **Fix:** `grid-auto-rows: max-content`. (4) Canvas paint helpers: a
  `mix()` that returns `rgb()` and is fed back into `mix` gives `rgb(NaN,…)`. Return hex. Fine ribs on a small seal
  alias into a coloured moiré, so use fewer, softer ribs and no iridescence on the seal. (5) Headless checks: when the
  Browser pane is hidden, use Playwright with Chrome for Testing (`executablePath` to chromium-1223, `--use-angle=metal`).
  The first `goto` can time out because Vite re-optimizes deps (a new three.js import) and reloads, so use
  `waitUntil: "commit"`. `useStored` reads localStorage only at mount, so drive the UI instead of seeding storage
  after load. (6) The production relay refuses a localhost origin (CORS). `--disable-web-security` breaks the engine,
  because the page loses cross-origin isolation. **Fix:** run a relay copy that allows the dev port (`wrangler dev
  --port 8788`) and open the dev page with `?relay=http://127.0.0.1:8788`. (7) `OnlineScreen` replaces the menu tree,
  so a host's draft room left before it could announce its code. Close rooms explicitly (`DraftRoom.close()`), not on
  unmount. A drafted deck must reach the game room with format `"draft"`, and drafted players are auto-ready.
  (8) `codex exec -i a.png "prompt"`: the variadic `-i` swallows the prompt ("No prompt provided via stdin"). Pass the
  prompt on stdin, or put `-i` last. (9) PGlite SQL tests share one database, so earlier tests' `presence` rows counted
  in `mm_lobby`'s online number. Compare against a count taken in the same test (`set_config('test.online', …)`).
  (10) `app_settings` has a key check constraint (`app_settings_key_check`): a new key such as `event` needs the
  constraint dropped and re-added in its migration. (11) The shared `turn-clock-cases.json` rules are compared whole
  on the web (`toEqual`) but key by key on iOS and Android. A new rule (`moreTime`) must be added to the fixture or
  the web test fails. (12) Porting seeded draft code from TypeScript to Swift: mulberry32 needs wrapping multiplies
  (`&*`), JavaScript's default `sort()` is UTF-16 order, and a draw from an empty list must still consume its random
  number, or every later pack differs. (13) Slow-motion checks of a canvas animation: override `performance.now`,
  `requestAnimationFrame` and `setTimeout` in a Playwright init script so they run at a fraction of real time, and slow
  the CSS and Web Animations with CDP `Animation.setPlaybackRate`, then screenshot in a loop. (14) An additive sprite
  placed from a tilting group (`shell.localToWorld`) can swing in front of meshes it should sit behind (the falling
  pack pushed the light over the cards). Clamp its depth behind the meshes it backlights. (15) The table browser
  needs a username and the live `mm_lobby`, so a clean dev browser shows no tables. Open the dev page with `?tables`
  for sample tables (`apps/web/src/ui/menus/sampleLobby.ts`) and `?preview` to join one through the preview relay.
  The listing upsert keeps `listed_at` only while the code stays the same (`case when t.code = excluded.code`), so the
  30 s refresh doesn't reset a table's wait time.
- 2026-12-03 (Claude, iOS port of the draft-era features: draft, lobby, card back, Reduce Motion, heat tiers): (1) XCUI
  reports a visible control as not hittable when clipped scroll content or a screen under an overlay claims its hit
  point; `.isModal` on the overlay doesn't change that. **Fix:** `UITestHarness.tapDrawn` taps where the control is
  drawn. (2) State saved to `UserDefaults.standard` leaks between UI test launches (a left-open draft made the next
  launch's plaque read "Continue Draft", so `draft.start` never appeared). **Rule:** app state goes through
  `MagicMobilePreferences.current`. (3) Fixture launches that have games show the season pass ceremony over everything,
  so a test must close it first. (4) The 3D pack's accessibility overlay appeared before its SceneKit scene was built;
  offer a pack only once it is drawn. `ImageRenderer` doesn't draw SceneKit views. (5) `ProfileHistoryUITests` found
  the older game card by swiping up, which can leave the card at the bottom edge with its details (Review) below the
  screen, then swiped down, away from them. **Fix:** keep swiping up. It passed alone on a calm Mac before the fix, so
  "flaky" was half the story. (6) `ios-ui-tests.py test` rejects signed bundles (its stamp holds bundle digests) and
  unit-test selections. Run `xcodebuild test-without-building -xctestrun … -test-timeouts-enabled YES` under a time
  limit, and read the `.xcresult` only after xcodebuild exits. Booting a simulator and launching still pushed the load
  to about 280, so gate test runs on load. (7) SwiftUI: environment values don't cross a `UIHostingController`; a
  ternary between different shape styles needs `AnyShapeStyle`; use a `Grid` for equal-height cards; test fakes need
  `@MainActor`. (8) When one agent commits a large port in pieces, the project-file change that adds the new files
  lands in one commit, so the commits before it may not build alone. Stage partial files with
  `git apply --cached --recount`.
- 2026-12-30 (Claude, undo): (1) Undo against the AI needed no engine work: the save/resume checkpoint of each priority
  decision, hard-linked before the next save renames over it, restores in the same engine right after `destroy`. On the
  real engine (JVM), 57 undos of one to four plays put every hand, library order and board back exactly, about 20 ms each. (2) `NativeEngineTransport` is an actor whose calls run one after another, so a `checkpoint` op that
  waits holds up the player's next tap. **Rule:** ask with `waitMillis: 0` and look again. (3) A restored match keeps its
  ID but counts prompts and revisions from the start: anything keyed on "revision only goes up" (the effects director, the
  playtest recorder, log IDs) has to be told. (4) The engine saves only the first question of a `priority()` call, so a
  spell cast after tapping lands by hand shares the step before it. Multiplayer undo does need the engine: `create`
  refuses a checkpoint path with more than one human seat, and guests would need a "rewound" packet.
- 2026-12-30 (Claude, Fill to 100): a greedy fill that re-ranks from its own picks feeds on itself (40 ramp cards, matches fell
  from 42% to 28%). Rank once from what the player chose. And look at the finished deck, not only its score: the match was
  fine while a Bracket 2 Krenko deck held 43 combos.
- 2026-12-30 (Claude, TestFlight 87 feedback): (1) A `LazyVStack` lets a view go once it is off the screen, so its
  `onGeometryChange` stops just before the value that matters: the deck page's chapters never pinned. **Rule:** measure the
  stack itself for the scroll offset and keep the row's height from while it was there. (2) `minimumScaleFactor` does not stop
  Text from breaking inside a word on a narrow card; size the type to the longest word first (`ShowcaseText.size`). (3) One
  `WKWebView` can move between the page and a full-screen cover if a plain `UIView` holds it and only the active holder takes it.
- 2026-12-30 (Claude, TestFlight 86 crash and look): (1) The Ideas page crashed on every open: `used.formUnion(cover)` with
  a `cover` still lazy over a filter that reads `used`. Swift's exclusivity check stops the app, and it compiles without a
  word. **Rule:** finish a lazy sequence with `Array(…)` before changing anything its closures read, and keep such work
  in Core, where a package test runs it; inside a view nothing did. (2) A screen that has only been compiled is not
  done. When the simulator is out of reach, the views that need only SwiftUI render on the Mac: compile them with
  `swiftc` beside small stand-ins for the art and data, host them in an `NSHostingView`, and look at the picture. It showed
  tabs across the commander's face and a cut-off bracket name in minutes. (3) `TavernArtCrop` drew a battlefield tile's art
  by cropping a whole `CardTile`: whatever changes the card's face changes the table too.
- 2026-12-30 (Claude, card recommendations): (1) An average over real decks hides a whole kind of failure: Ruxa's first
  card without abilities stood at place 1,283 while the score looked fine, because few commanders ask for such a thing.
  **Rule:** besides `--measure`, read the picks of a dozen odd commanders (no text, stats, colours, small types), and
  read them again after adding a dozen cards: that is how one card in hundreds of combos was seen to pull every pick
  towards itself. (2) Tagger's tags have no display name; anything that lists features to the player must drop features
  without a label (they showed as nameless plans). (3) `xcodebuild … | grep` ends 0 when xcodebuild fails. Look for
  `** BUILD SUCCEEDED **`; the project is `apps/ios/MagicMobileiOS.xcodeproj`.
- 2026-12-29 (Claude, game speed): "the game is slow" was waiting, not work: frames were on time, the AI search was 1% of a
  core and the native engine plays a whole turn in under half a second. The delay was the app asking the engine too rarely
  (a poll right after an answer comes back empty, then a 0.3 s pause that the answer didn't wake). **Rule:** before
  optimizing drawing or the engine, time answer → next decision from the FreezeLog breadcrumbs or
  `testTheNextDecisionShowsSoonAfterAnAnswerAndEndTurnDoesNotIdle`. The rest of an opponent's turn is
  `BoardPresentationHold`, which Caleb asked for: don't shorten it without asking.
- 2026-12-04 (Claude, menu heat): Caleb's phone warmed up just sitting on the main menu. The board has rested after 15
  quiet seconds since TF 47, but the menus never did: the tavern room's flames, 42 sparks and the tilt sensor redrew the
  screen 15–30 times a second for as long as the menu was open, with about 105 offscreen passes (shadows) each frame.
  `BoardActivity` became `ScreenActivity` with `.board` and `.menu`; the menu's touches (`ScreenTouchActivity`) feed
  `.menu`, and the root sets `ambientResting` while it is idle. Pause on that, don't switch `brandAmbientMotion` off:
  that one resets the room to its first frame and centres the tilt, so the menu would jump on rest and again on the next
  touch. Paused timelines hold their current frame (`AmbientTimelineSchedule(paused:)`), the tilt `hold()`s, and
  `AmbientLoop` reads `ambientResting` itself. Two smaller traps: (1) `withAnimation(.repeatForever)` was still used on
  the season pass sleeves and foil cards, which redraws at 120 a second on ProMotion; they run on the ambient clock
  now. (2) A countdown whose words count whole seconds rounded down changes just after a boundary, so a schedule that
  fires exactly on it draws the old words for a whole minute (`HomeEvent.nextCountdownChange` adds 1 ms). (3) Set
  `ambientResting` on `syncedContent`'s `presentedContent`, not on the `menu` stack: the panels and the pass ceremony
  are attached above `menu` and kept moving. (4) To prove a rest, compare pixels, not files: two `simctl io screenshot`
  PNGs of the same frame differ byte for byte. Without the engine, launch with `--ondevice-setup-ui-test` and
  `SIMCTL_CHILD_MAGICMOBILE_UI_TEST_SOCIAL=1` to reach the menus; a `CODE_SIGNING_ALLOWED=NO` build won't launch
  (unsigned AgoraRtcKit).
  Where: `PerformanceAwareness.swift`, `AmbientMotion.swift`, `BrandUI.swift`, `TavernRoomBackdrop.swift`,
  `OnDeviceRootView.swift`, `Ranked/SeasonPassViews.swift`.
- 2026-12-31 (Claude, board motion, moments): four traps seen only frame by frame. (1) Anchors (`geometry[anchor]`) resolved in
  `overlayPreferenceValue` were off by up to the top safe area (62 pt) for single frames while a portrait moved in its own
  `TimelineView`; every glow jumped down and back. The board's own corner is now among the anchors and everything is measured from it
  (`arenaCorner`). (2) State set in `onChange` comes after the view's first frame: a drawn card stood in the hand, then flew from there,
  so "off the library" has to be known while the body is made (`ArenaHeldCards.drawn(since:)`). (3) A cancelled `.task(id:)` runs its
  `catch` after the next one began: a quick second turn lost its banner to the first one's clean-up; check the key before undoing.
  (4) `NativeArtworkMemory` was emptied whenever any picture was stored, so flights went dark at random; it forgets by card now.
- 2026-12-31 (Claude, filming): a `simctl recordVideo` file ends with the last change on screen, so its length says nothing about its clock; the app's log
  runs 1 to 3 s ahead of the picture (a tenth to a third of a second at 1/10 speed). Scenes carry a speck of colour per step and
  `scripts/ci/board_motion_steps.py` reads it. Free Macs are scarce: name scenes with "," to film them on one. zsh: `"$c:refs/…"` applies the
  `:r` modifier; write `"${c}:refs/…"`.
- 2027-01-01 (Claude, board motion): a tile, portrait or page drawn by a look gets none of today's timing by itself. Life fell before the hit on all six looks
  because only today's medallion used `BoardFXLife`; it now wraps every look's portrait (`ArenaSeatPortrait`, `LookPortraitModel.shownLife`). Film a new moment on a look too.

- **Looks' icons lay over the words beside them (2026-12-31).** `scripts/looks/glyphs.py` measures each Phosphor drawing with ImageMagick to set the
  symbol's margins. The drawings are in `currentColor`, which ImageMagick paints white, so on white every icon measured as nothing and all 438
  symbol files said they were 18 units wide: the icon still draws whole, but a `Label` and a round button lay it out as a sliver. A picture of the
  symbols alone looks perfect; check them in a `Label`. The script now stops on an empty drawing and `LookGlyphTests` reads every file's width.
- **A page over Home still counted as Home (2026-12-31).** `isHome` stays true while the Play panel is open, so Tables had no title bar in the new
  looks. Test for `playPanel` as well before hiding anything because of `isHome`.
- **Fixed system sizes are for icons.** `.font(.system(size:))` on words shows Apple's letters in every look; write `.font(.board(size, weight))`
  (`Looks/LookFonts.swift`), which is the system's in Classic only. The named styles (`.caption`, `.headline`) already switch.
- **GitHub's Macs: "The job was not acquired by Runner" shows as `cancelled`.** Nothing ran; run that shard again. In zsh write `"${C}:refs/heads/x"`,
  a bare `$C:refs` loses letters to a modifier.
  Where: `scripts/looks/glyphs.py`, `OnDeviceRootView.swift`, `Menus/ArenaTables.swift`, `Looks/LookFonts.swift`.

- **Heads were cut off in every upright window (2026-12-31, again 2027-01-01).** Art is wider than a board tile, a cover or a portrait, and the middle of the
  art is often a beast's shoulder; face finders don't know hounds or dragons. One finder and one rule serve every look: `ArtFocus` (`Looks/ArtFocus.swift`) asks
  Vision where the eye goes first, once per decoded picture (about 10 ms), and `FigureFit.cover` lays the art behind any window with that point in the middle,
  a little closer when it stands at the side. It lay on the head of 96 in 100 commanders (299 arts) and of all 177 the menus show. Never centre art by the
  figure's own middle, never average two bright spots, and trust a found face only where the eye goes too. A new view of card art uses `NativeCardArtworkView` with
  `.fill` (it does all this), or `FigureFit.cover` with `HeroFigure.head`. Cutting out a figure doesn't run in the Simulator, so judge those on a Mac with real art.
- **Vision is blind in the Simulator without saying so (2027-01-01).** The attention map there gives the same point (0.508, 0.418) for every picture, on the GPU and the
  CPU alike, so a whole photo run looked as if art was never framed. `.github/workflows/vision-probe.yml` shows it. In the Simulator `ArtFocus` now takes the points a Mac
  found (`Looks/ArtHeads.swift`, `MagicMobileUITests/heads.txt`); a card that is new in a tour needs `scripts/looks/heads.swift` run again, or it shows its middle.
- **The art itself was cut too low (2027-01-01).** `CardIllustrationCrop.window` is the one place that says where a card's art lies: from 12 % of the card's height
  (it was 14.5 %), true for the frames of 1993 to today. Crowns, ears and hats stand in that strip, and no framing brings back what was cut off before.
- **A SwiftUI view that reads a cache in `body` may never draw the new picture.** `InnCaseView` skipped its state change because the cache
  already answered with the new box; nothing then told SwiftUI to draw. Compare with the state, not with what `body` would show.

- **Vision inside `Task.detached` or a plain actor can freeze the whole app (2026-12-31).** `VNImageRequestHandler.perform` waits for other
  threads; when as many tasks as the chip has cores call it at once on Swift's shared threads, all of them wait for ever. It hung on GitHub's
  three-core Macs and, in a bench of 60 pictures, three times out of three on a six-core A18 Pro. Cure: an actor whose `unownedExecutor` is a
  `DispatchSerialQueue` of its own (`ArtQueue` in `Looks/ArtFocus.swift`), 60 pictures in 0.6 s. `FigureFitTests` checks every caller.
  The `why/*.txt.gz` beside a failed UI test holds a spindump: look for "exceeded cooperative thread limit".

- **Every draft picture showed the page before it (2027-01-01).** The tour's fixtures (`MAGICMOBILE_UI_TEST_OPEN=draft:<step>`) all used one seed, so `tableKey` never
  changed and the page kept the last step's draft; it looked like a slow Mac. Each step has its own seed now (`DraftHub.fixture`). When a fixture "never comes",
  ask first whether anything in it is different from the one before. While there: `PackDraft.Pool` reads the card pool once into rows (colour and theme as
  bits), eight times faster with exactly the same packs for the same seed.
- **White heat on letters with a dark rim.** Filling a cut letter's whole shape with the hot colour turns a rimmed face into a pale blob. Blend `.overlay` instead (the rim stays dark, the face goes
  white) and fade the layer as a whole: a blend over a half-clear layer comes out grey. Leaning letters are cut along their lean and by their bright faces (`LookManner.lean`), never by their rims.
- **Effects that belong to one style (2027-01-01, Caleb).** Mechanics move the same in every look. How a word lands, a page turns, a panel opens, the versus screen, the
  turn's word and a reward's page belong to the look: `Looks/LookManner.swift` (numbers, tested), `LookLetters.swift`, `LookMotion.swift`, `LookMoments.swift` and each
  `Looks/<Look>/<Prefix>Motion.swift`. White-hot letters, splashes and a shaking page only where `manner.bursts` (Ink and Ember; `LookMannerTests`). Never write a burst into shared code.
- **Letters are cut from the finished word.** `LookBigWord` draws the word once with `ImageRenderer` and cuts it where there is least ink, so painted titles and type move
  alike and the last frame is the view itself. A view inside it must not report its place: check `\.lookSnapshot` (Observatory's Victory did).
- **Film a look's own motion:** push to `ci/screens/motion/moments@<look>+pages@<look>` (`LookFilm.swift`, `board-motion.yml`), ten times slower, then `scripts/ci/board_motion_clip.sh`.
- **Card art that fills half a screen (Ember's versus, 2027-01-01).** The art is only 626 by 457. It never goes above 1.7 points a pixel, and a head takes about a third of what one sees between name and VS. Then: a guided filter FIRST, at its own size, and only a third of it mixed in (all of it turns hair and skin to wax)
  (the print's grain grows with every bit of light added; `CINoiseReduction` leaves salt and pepper), then light with a soft shoulder, then Mitchell's bicubic. No unsharp mask, no Lanczos: both draw white
  lines along hair and shoulders once the picture is lifted. Lift by the FACE's own light, not the whole figure's: a dark cloak round a light face burns the face out. A pale face in black hair has a dark mean too, so its skin (the 82nd percentile) has the last word. Eyes: small light spots in the eye band go down to what is round them before the lift, or they glow. A pale background
  sinks and leans to the side's colour (`EmberPaint.behind`); without a cut-out never tell figure from ground by colour inside face, neck and breast: skin often has the sky's colour and gets bitten off. Take the haze (the darkest 4 percent) away
  first. Coloured light belongs on the cut-out's outline only. Art without a face: Vision's attention map has several near-equal peaks (The Ur-Dragon's strongest is a small dragon in the background, and the
  order changes when the picture is only redrawn), so show every peak from seven tenths up. Colour a side with `.overlay` (darks stay dark); `.screen` over the whole side is a grey veil, keep it for a narrow band at the light itself. Where the art ends, its own
  blurred edge colours go on (`EmberLikeness.ground`), so a head can be placed freely and nothing is ever bare. A light or shade laid over a side that slides in must be larger than the page.

- **Photos pass, films don't (2027-01-01).** The first films of each look's own motion showed what no photo could. Four names at once stood still for a second and a half: a `Canvas`
  `drawLayer`, a mask (`clipToLayer`) and a blur per letter are each an off-screen pass. `LookLetterSheet` now carries its white-hot copy as a second picture, and light is a gradient.
  Film the page with the most of a thing on it (four players), not the one with two.
- **A pop-up can lie over a whole film.** A fresh Simulator has every season reward still to come, so the menus' film showed one reward page for 14 seconds and passed. Look at the sheet
  before believing "success".
- **Never film against a timed wait.** On a busy Mac `simctl launch` itself took longer than the scene's 30 seconds, so four of six films had no picture at all. The app now prints `MMREADY` and waits
  for a Darwin notification the recorder posts once it runs (`LookFilm.warmup`, `board_motion_record.sh`).
- **Words over the table need their own dark (`LookWordShade`).** Pale letters with a shadow read on the felt and vanish on a white lion.
- **Words round a prize:** `LookMomentStage` measures where the prize stands and gives the ground that point, so no ring, ray or jewel crosses a title. Don't place either by a share of the screen.
- **Three rows of creatures:** `ArenaRowFit.split` is the one place that cuts a side into rows, for the planner (`BoardField`) and the view (`BattlefieldRow`); before, the planner never tried three
  and 13 creatures or more slid sideways.
- **A versus page is a place, not two frames (2027-01-01).** The Gate's first two tries put pictures in arches on a wall and Caleb turned both down. What worked: one painted scene at two depths (their
  gate far at the head of the stairs, your arch so near that it crosses the page), openings painted in flat magenta and cut out by script (a JPEG, a mask and a shade for each scene, 2.2 MB for all
  ten pieces). `GateFar` holds the openings' measures; the paintings, prompts and `cut.py` are in `~/Documents/MagicMobile-looks/gate-versus/paint`.
- **Navy shade on yellow light turns green.** Shadows that fall on sunlit stone use `GateStyle.dusk`.
- **A sign that waits can be left standing.** The turn's word waits for a big show in the middle (`NativeGameView`, the turn-key task). A new turn cancelled that task while it waited and nobody took
  the old sign down: "Your turn" stood over the opponent's turn. Take a sign down when the next one is due, not only when its own time is up.
- **A near camera pushes wide things off the screen.** The board grows up to 1.14 times round the action, so a name as wide as the screen lost its first letter. Size and place wide words with
  `BoardFXShow.steady`, which knows how near the camera comes. The shock ring's still picture must move with the camera too (`BoardFXLens.camera`), or every card's name shows twice.
- **A page opened inside a page:** the bar above belongs to the first one, so both titles printed over each other. Page-size panels report `ArenaPageOverPage` and the bar makes way.
- **Look for the button styles a look never met.** `BrandButtonStyle`, `BinderMenu` and the welcome page still drew the oldest menus in every look: a style that isn't an `Arena…` one needs its own look branch.
- **A film that stops: the app or the recorder?** On GitHub the recorder sometimes writes two pictures in ten seconds and its clock falls behind, so a word seemed to hang in the air ("Gol") and the clip was
  cut in the wrong place. Every film now carries the step as a speck of colour (`LookFilm.mark`) and prints `MMSTALL` when the app itself stood still. A moment shown outside the board also needs
  `.environment(\.look, …)`, or today's banner appears.
- **Only a whole page asks for the page's paper.** `GrimoirePaper()` paints the look's entire page, so a strip under a button or a thumbnail that asked for it got a small second painting with a seam.
  A strip takes `PageFootFade`, a small piece `GrimoirePaper.piece`.
- **A look's painting made for an upright phone ends in the middle of a wide page.** Arcana's garden stood cut off on both sides of a sideways page; it now splits and keeps to the edges
  (`ArcanaGround`). Photograph every page on its side too (`ci/screens/looks-sideways`).
- **Each look draws its own sideways versus page** (`LookVersus` hands it a wide model; no shared fallback). Draw them on the Mac first: `LookVersusModel` and the page's file compile alone with a
  few stand-ins (Catalyst, `ImageRenderer`), which takes seconds instead of a GitHub round.
- **A rule that says "until its own is drawn" has to be looked for before a release.** Sideways every look fell back to today's table while its pop-ups kept the look: old and new mixed in one
  game. `testLookTableSidewaysKeepsEverythingApart` holds the looks' own sideways layout on six iPhone sizes.
- **Ember after the merge with the sideways boards (2027-01-01).** `LookLetterSheet.heat` is the white-hot copy of a word; for letters with a dark rim it is an overlay cut back to the letters (`filled(faces:)`), else the rim
  glows too. A commander's name on the board is light type (`BoardFXShowStage.named`), which vanishes on a yellow flash: a look with such a flash hands over its own letters (`BoardFXSurface.name`), as high as a
  line of type, or the words under it run into it. `ember-candle` is painted cut off by the screen's edge, so it must stand at x = 0, and its flame is not in the picture's middle.
  A new member of `LookManner` has to be looked for where the others are compared (`== .slam`): no compiler finds those.
- **A prize has to show in every look.** The pass's gilded foil and gilded deck were drawn for today's board only, so they did nothing in the seven new looks. `LookGilt` takes the look's own outline
  (`\.lookGold`, set by the row your permanents stand in). A new prize is checked in every look before it goes on the pass.
- **Small copies of a full-art card cut off their edges.** Below about 124 points wide the card's name, pips and numbers need the compact drawing (`ShowcaseFace.drawn`), or a grid of four columns
  pushes them outside.
- **A tiled painting with joints near the screen's edge looks like a broken line that comes and goes while scrolling.** The Gate's walls are plain plaster now: no straight joints behind text that scrolls.
