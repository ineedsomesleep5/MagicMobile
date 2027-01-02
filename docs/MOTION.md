# One set of animations for every look

Caleb, 2026-12-31: "Make sure the animations for the abilities and attacking and everything are good as well. I don't think each needs their own style animations, they can all
share animations", with one agent adding and improving them. So: one motion system, seven looks (`docs/THEMES.md`). History and architecture: `docs/BOARD_FX_ROADMAP.md`.

## What a look may change, and what it may not
- **Shared:** every timing, curve, path, particle, impact, sound and haptic. Effects take the colour of the card (`BoardFXTint`), never of the look.
- **From the look, through one small value (`BoardFXSurface`):** the view of a permanent, of a card on the stack and of a portrait (so the thing that flies is the thing on the board),
  the outline a glow follows, and whether the table is bright. No look brings its own effect code.
- **Positions only from anchors** (tile, stack, portrait, pile, hand), never from numbers of one layout. The new boards have three rows a side, rows that slide, and other corners.
- Today's look gets the better animations too. Its art, frames and layout do not change. The old Hearth board stays as it is.

## What exists (iOS)
Cast, ability on the stack, arrival, attack and block marks, strike, first strike, damage number, leaving (graveyard, exile, hand), counters, power and toughness, phasing, transform,
steal, token forming, life change, board wipe in a cascade, victory. Timings: `BoardFXScheduler.arenaDuration`. Levels Full, Reduced, Off; Game Speed; Reduce Motion.

## What to add or make better, in this order
1. **Attacks with weight.** Choosing an attacker lifts it; attacking tiles lean in. A strike has wind-up, hit, a stop of a few frames, recoil. Its force follows the damage: 1-2 a tap,
   3-5 a hit, 6-9 heavy with a crack of light, 10 and more shakes the table once. Keywords the snapshot shows: flying comes from above with a shadow, trample carries on into the player,
   lifelink sends light home, deathtouch and double strike read at once. Many attackers, or one tile standing for x14, go as a volley that ends within 1.6 s.
2. **Abilities that show who did what.** The source answers first (a short pulse), then a line or bolt goes from it, or from the spell, to what changed in the same update: damage, a
   destroyed card, a buff, counters, life, cards drawn, a tapped or stolen permanent. Several targets fan out. If the snapshot cannot say who caused it, no line is drawn.
3. **Moments with nothing or too little today:** a countered spell, equipment or an aura attaching, tapping and untapping (a whole row untaps as a wave), mana leaving a land for the
   pool, draw, discard, mill, shuffle, the opening hand dealt and a mulligan, a commander dying and going home, commander damage, poison, a player knocked out, the last hit of the game.
4. **Turn change** and the phase line moving on, so whose turn it is never needs reading.
5. **Full boards.** Something happens to a card that has slid out of view: the row brings it in, or the edge shows it. Effects shrink with the cards.
6. **Was a fault, now fixed:** flights showed a dark placeholder for about 0.2 s before the art drew. Only a card whose picture was never downloaded still flies as its printed stand-in.

## Rules
- Effects decorate what already happened. They never hold up input or the engine, and never show what the player may not know (a drawn card stays face down for the others).
- Nothing takes longer than today unless it is a commander or the end of the game. Usual actions stay under 0.6 s. A tap on the board hurries the rest along.
- A board at rest draws nothing. Effects are capped; a full board must not drop frames or heat the phone.
- Readable on the darkest table (Today, Observatory) and the brightest (The Gate): light alone disappears on cream stone, so an effect also needs a dark or solid edge.
- No more than three flashes a second. Reduced keeps the information without travel; Off keeps numbers and marks.
- Other games are studied for timing only. Nothing is copied. No paid assets, no new package, no download without Caleb's word. Sounds: those the app has.

## Done when
- each moment is in the scripted walkthrough (`MAGICMOBILE_DESIGN_PREVIEW=board-fx`), has a unit test for its event and timing, and has been looked at frame by frame;
- there are clips at true speed for Caleb, before and after, on a normal and a full board;
- the existing board tests pass, and none is weakened.

Android and the web follow with the looks.

## Every moment
Lengths are for the Arena pace at Standard speed, in seconds. "New" was made for this plan, "kept" is as it was, "open" is not made yet. A length is what the game may wait for; dust and
sparks may fade a little longer (`ScheduledBoardFX.aftermath`), and nothing waits for them.

| Moment | What triggers it | Length | Sound | State |
|---|---|---|---|---|
| Attacker picked | you tap it, before sending (`CombatSelectionState`) | held | select tick | new: lifts and leans, `Stance.chosen` |
| Attack declared | `isAttacking` turns on | 0.25 + spring | attack | new: crouch, spring, leans in while attacking; its own edge lights |
| Block declared | `blocking` gains an attacker | 0.3 | block | new spring; link kept |
| Strike | damage step, an attacker with a target | 0.45 each, 0.38 apart, all within 1.6 | strike or your hit, louder with force; both at 10+ | new |
| … trample | keyword, blocked, and the player also lost life | +0.1 inside the strike | second hit | new: goes on into the player |
| … flying | keyword | same | same | new: rises, drops from above, shadow far below it |
| … lifelink | keyword and damage | same | life gain | new: light goes home to the portrait |
| … deathtouch | keyword | same | same | new: the hit is venom green |
| … double, first strike | two damage steps | each as a strike | same | kept beat and label, new strikes |
| … a pile (x14) | same card, power, target | five go, the pile stays | as strikes | new: numbers add up |
| Damage number | marked damage rises | 0.6 | none beside a strike, else strike | new: slams in, size by force, dark edge |
| Portrait hit | a strike or life loss reaches a player | 0.34 + stop | as the strike | new: gives way; its life falls hit by hit |
| Ability put on the stack | new ability object with a source on the table | 0.5 | ability (yours) | new: the source swells and sends it up |
| Ability or spell does something | exactly one object left the stack in this update, or the object named that target | 0.17 to arrive, taken out of what follows | one soft chime, then the effect's own | new: bolt (harm) or bowed light (gift), all targets together |
| Buff, counters | power, toughness or counters change | 0.8 | counter | new swell or shrink under the kept marks |
| Tapped by something else | became tapped, reached by a line | 0.4 | card pickup | new shudder |
| Cards drawn | hand up and library down together | 0.5 | the hand's own | new for an opponent: a face-down card flies to their hand; yours comes in with your hand |
| Life change | life differs | 1.0 | life gain or loss | new: the number stands beside the portrait, not on the life it counts |
| Leaves (graveyard, exile, hand) | gone from the table | 0.8 | death, exile, pickup | kept burn; it now takes its hit before it burns |
| Board wipe | six or more leave at once | about 1.6 in a cascade | death | kept |
| Arrival, commander arrival | new on the table | 0.6 | by card type | kept |
| Cast, reveal of an opponent's spell | new spell on the stack | 0.35, 1.6 | by card type | kept |
| Stolen | controller differs | 1.2 | steal | kept |
| Phasing, transform, token forming | see `BoardEventDiffer` | 0.6-0.8 | exile, card play, arrival | kept |
| Opponent's spell shown | a spell from their hidden hand | 0.3 of its landing | by card type | new: comes face down in the look's back and turns over |
| Countered | an object that says "counter" resolved, and what it named went with it; with a way out ("unless") only a permanent spell that never landed | 0.6 | exile, block | new: the card is cut in two, "Countered" |
| Aura, Equipment | `attachedToInstanceId` gains a host | 0.45 | artifact when it moves | new: an Equipment already on the table flies over; a band in its colour closes round the host |
| Row untaps | several cards of one row stop being tapped | 0.22 each, 0.035 apart, all within 0.52 | card pickup | new: a wave with a light along it; one card alone untaps at once |
| Mana | a land or rock taps and the pool grows, or your own object is on top of the stack | 0.45 | tick | new: the symbol goes to the pool, or to the card it pays for |
| Pile to pile (discard, mill, exile, back to hand, a spell done with) | a card changes zone without touching the table; an unknown one is told by what got smaller, hand or library | 0.4, 0.05 apart, five shown and "+n" | card play or exile; a spell done with is quiet | new: turns over where a hidden zone ends; the pile shows it when it lands |
| Shuffle | the object that resolved says "shuffle" | 0.5 | shuffle | new: two halves, twice |
| Cards into your hand | new in hand | up to three 1.16 each as before; four to seven 0.24, 0.06 apart | card draw | new: face down off the library, turned over on the way; a new hand is dealt |
| Opening hand, mulligan | the hand shown changes | 0.42, 0.06 apart; back in 0.22 | card draw, shuffle | new: dealt one by one and turned over; gathered and dealt again |
| Commander goes home | graveyard, exile or table to command | 0.4 | life gain | new: gold to its player's portrait |
| Commander damage, poison | the total rises | 1.0, words | none, counter | new: "Edgar Markov 7/21", "Poison 3/10" by the portrait |
| Player out, last hit | `hasLeft`, or the game is over and they didn't win | 1.0; the last 1.6, the result comes up after 1.3 | hit, then death | new: the table darkens around them, the portrait cracks |
| Turn change | the active player changes | 0.6 beside the 0.9 banner | the turn chime | new: a band of light crosses the table to whose turn it is, their portrait rings; the look's phase sign is its own |
| Card out of view | an effect has a card that slid off its row | 0.18 | none | new: the row brings the first one in, unless a finger is on it or you are choosing; others act from the screen's edge |

**When there is no line:** combat damage, two objects resolving in one update that named nothing, a new object or another step in the same update. A card that changes itself only swells.

## How a look plugs in
`BoardFXSurface` (`BoardFXSurface.swift`) is all a look gives. Put it on the board once:

```swift
var surface = BoardFXSurface.today(theme: worldTable)      // start from today's
surface.permanent = { card, size in AnyView(InkTile(card: card, size: size)) }
surface.outline = { card, rect in Path(roundedRect: rect, cornerRadius: 3) }
surface.brightTable = false                                 // true on cream stone or daylight: effects paint and darken
board.environment(\.boardFXSurface, surface)
```

Then three marks on the look's own views:
- each permanent: `.anchorPreference(key: PortraitCardBoundsKey.self, ...)` with its id, then `.boardFXCardMotion(id)` (`pile: true` when the tile stands for several);
- each portrait: its seat anchor (`TavernSeatAnchor`), `.boardFXSeat(playerID)`, and its life inside `BoardFXLife` so it falls with the hits;
- the piles, the other hand and the mana, passed to `boardFXOverlay(libraries:opponentHand:piles:mana:)`; a graveyard or exile pile stands inside `BoardFXPile`, which shows a card once it has landed.

The moments of 3 and 4 are read in `BoardFXMoments.swift` (two snapshots in, `BoardFXMoment`s out) and drawn in `BoardFXMomentStage.swift`. They are placed beside the other effects and never move them.

What a tile does is in `BoardFXMotion.swift` (numbers only, tested), what is drawn over the board in `BoardFXStage.swift`, hits and bolts in `BoardFXShaders.metal` (`mmImpact`, `mmBolt`).
Without a surface (Hearth) `BoardFXOverlay` paints as it always did.

## Full-screen scenes
Caleb, 2027-01-01: "I love the full animations, I want more of them." One shared layer for all the new looks, held upright; Classic has none. A look gives `strength` (1; 0 is a board without scenes),
`shade`, `flare` and `title` on `BoardFXSurface`, all from its `LookSkin`, and no code.
Models: `MagicMobile-looks/night-tavern/engine.js` (staging, whirl) and `MagicMobile-looks/ember/motion/colours.js` (the colours), both our own.

**Files.** `BoardFXShow.swift`: which play gets one, its times, full or short (portable; `BoardFXShowTests`). `BoardFXSceneArt.swift`: what each looks like, from rectangles and seconds only, so a sheet can be drawn from it on a Mac.
`BoardFXShowStage.swift`: where and when, the dark, the camera, the ring. `BoardFXShaders.metal`: `mmPillar`, `mmWhirl`, `mmSmoke`, `mmBlaze`, `mmBark`, `mmQuake`, `mmWave`, `mmGate`, `mmDial`, `mmBend`, `mmTwoTone`. A show is a moment like the others (`BoardFXMoment.show`), placed on effects that already have their times.

**Staging** (built)

| What | When | Length |
|---|---|---|
| Dark: the table at 35% brightness, 50 to 70% for a colour; the cards it is about stay lit. Over the table, under the stack card, your seat, your hand and the buttons | every scene but a commander's landing | 0.2 in, 0.25 out |
| Camera: 1.12, 1.2 for the last hit, 1.04 to 1.07 for a colour, about the thing it happens to. The hand and the buttons are put back where they were, so they lie still and take touches as always | full scenes | 0.3 in, 0.5 out |
| Freeze: both cards washed in warm white, then ring, number, burn | every strike of 10 or more | 0.085, the stop the strike already had: it is no longer |
| Bent ring with a little colour at its edge | commander landing, power 7 or more, hit of 10 or more, last hit | 0.4 |
| One flash in the look's own light, at most 0.55 strong, never white | commander landing, power 7 or more, planeswalker, extra turn; full scenes only | 0.3 |
| Two colours of the look, held still; number; quiet; cracks | last hit | 0.2, then 0.6; the result after 1.9 |
| Name in letters, each look's way (`LookLetterStage`), what follows the comma under it | commander cast | all standing by 0.95 |

**Scenes.** "Short" is what a card does after its first time in a game, or when shows come closer than 4 s, or at Game Speed Fast.

| Scene | What the snapshot must show | Full | Short | State |
|---|---|---|---|---|
| White: a column of light the card goes up in, a bloom where it stands, dust | a white spell resolved and a permanent was exiled | 1.0 | 0.5 | built |
| Blue: a whirl that pulls the board's own picture into it, takes the card at 0.4 and throws it out with a wet ring | a blue spell resolved and a permanent went to a hand or a library | 1.0 | 0.5 | built |
| Black: smoke closes over the board, violet rim; the cards wither in violet | a black spell resolved and two or more creatures are gone | 1.0 | 0.5 | built |
| Red: a heavy hit and fire on everything burnt | a red spell resolved and marked damage, took an opponent's life or something died | 1.0 | 0.5 | built |
| Green: two thick roots up from the hand's edge that close round the card; their leaves burst | a green spell resolved and its player's lands came, or creatures grew by 4 or more | 1.0 | 0.5 | built |
| Commander cast: its name; then its landing: the ring | `spellCast` with weight `commander`; a commander entering | 1.4, 0.45 | 0.6, no ring | built |
| Hit of 10 or more | `BoardFXForce.crushing` | 0.8 | freeze and dark only | built |
| Last hit | `knockedOut(last:)` | 2.2, the result covers the end | same | built |
| Power 7 or more lands: dust, stones, cracks, the ring; the 14 nearest cards hop, near ones first | a creature entered with power 7+ | 0.7 | 0.4 | built |
| Board wipe: one burning front over the table; each card goes as it is reached | three or more permanents left in one update, in no fight (the wipe rule that exists). More than six: before any colour but black | 0.75 and the cascade | same | built |
| Swarm of tokens: a light to each, a ring as each lands, two round them all | four or more tokens came to one player in one update | 0.65 and until the last lands | 0.5 | built |
| Ramp: light out of each land into a ring of beads round its player | three or more lands came to one player in one update, or the pool reached ten mana | 0.8 and until the last | none | built |
| Planeswalker arrives: a way opens behind the card and closes, a double ring | its type, entering | 0.9 | 0.4 | built |
| Extra turn: a hand of light once round the turn's word, which says "extra turn" | the turn number rose by one and the same player is active | 1.0 | same | built |
| A combo that repeats: the number of rounds, large, over the table; no other scene | `ComboLoop` is repeating | while it runs | same | built |

The wipe moves no time: the cards take the cascade's own times in the order they lie in, from the side of whoever did it (`BoardFXScheduler.sweep`). Order when two fit: last hit, commander, hit of 10, extra turn, wipe of more than six, colour,
planeswalker, power 7, wipe, tokens, ramp.

A scene over several things lasts as long as they take to go one after another. The five colours need a mana value of 4 or more, or three permanents changed; smaller spells keep their bolt. A spell of several colours takes the first
whose deed it did; one that did none has no scene, nor has an ability, a countered spell, two spells that went at once, or a spell in the same update as a fight (nobody can say which did what).

**Rules for scenes**
- Beside the schedule, never in it: no delay, hand-off or smart pass changes because of it (`testNothingWaitsForAShow`). Its deed falls on the moment the board already shows it.
- One at a time. The last hit always plays.
- A touch anywhere ends the scene within 0.12 s and does what it was for (`ScreenActivity.touches`, which only listens). The last hit is always seen. No camera while you choose a target, drag, lift or read a card; one that is under way goes back in 0.15 s.
- Reduce Motion and Reduced: only the dark and the name, as a fade. Off: nothing. Hot phone or low power: no scene, the usual effects stay. `DeviceHeat.isLight`: no bent ring.
- No full white flash at all; three flashes a second in all. At rest nothing is mounted.
- Every picture is sized by the tile it happens to, a colour's a third larger when it is one thing alone; at most six pictures a colour.
- Done when it is filmed on Ink and Tavern on a crowded board and its frame time is measured on a board of 18 permanents a side, on a phone. **Neither has happened yet.**

**The ring and the two colours** are drawn from one still picture of the screen, taken as the blow lands (`BoardFXLens.still`, two pixels a point; the whirl uses the same, taken as it begins, and is water alone on a warm phone): SwiftUI's `distortionEffect` and `layerEffect` leave out views backed by UIKit, and the rows
(`ScrollView`) and the living worlds are. Only the ring itself shows the picture, so the board goes on moving inside and outside it. What taking it costs on a phone is open; if it drops frames, the ring goes and the last hit keeps its picture.

## Each style's own
Caleb, 2027-01-01: word effects that pop belong to Ink and Ember alone. What a play does is one shared set in each look's own shade; how a word arrives and what a gold card lets loose is the look's own (`LookManner`, `LookLetters`, `SceneReveal`).

| Look (`AppLook.manner`) | How a big word lands | Page to page | A panel opens | The table meets | The page behind a rank, an award or a reward |
|---|---|---|---|---|---|
| Classic (`still`) | it fades, as it did | a fade | grows a little, as it did | as it was | as it was |
| Modern (`slide`) | a thin line is drawn and the letters rise from behind it | a hairline fold crosses, the new page behind it slides 34 points, 0.28 | rises 14 points and stops, 0.30 | a spread: one line across, their picture over it and yours under it | dark round one light, a hairline drawn round what was won |
| Ink (`slam`) | each letter slams down white hot, ink splashes, a burst of strokes at the last | a wide brush stroke covers the page, the new one stands behind it, 0.40 | stamps in from the left, tilted, with a kick back | both halves driven together, cut apart by one climbing stroke, VS on a blot | a bright field torn across; the burst stands up as the badge lands |
| Ember (`neon`) | each letter comes down white hot between a cyan and a magenta shadow, a yellow slab runs along under the word and is gone with the last, slanted shards fly | three slanted stripes, magenta, cyan and dotted violet with a yellow hem, cross and cover the page; the old page is cut off behind them, never faded, 0.40 | flies in along its slant from the right | the same three stripes, both halves, filled to the edges by their art, slide in along the cut; the art lands a fifth too large and keeps coming nearer slowly; lightning in the cut, VS holds everything for five frames; on its side the cut stands upright | rays over the whole page in the prize's colour, a cyan and a magenta slab across it and a comic star behind the prize, with sparks; after a loss cold, slabs in slate, rain |
| Arcana (`gild`) | gold leaf runs across each letter and leaves glints | a band of leaf crosses, the finished page behind it, 0.42 | grows from 96%, no bounce | each side's card is laid, the sun between them | the sun opens over the garden; after a loss moonlight |
| Tavern (`drop`) | heavy brass letters drop one by one, a thud and a little dust each | the page swings down from its upper edge and settles, 0.42 | drops 30 points and swings until it is still | painted boards swing on chains, a brass boss driven in between | the inn at night: a wreath comes down, the fire answers; after a loss it is out |
| Observatory (`stars`) | stars joined by a line become letters | a lens opens from the middle, 0.44 | grows from 90% | two lenses travel one orbit into line | an eclipse: the corona comes up round it; after a loss only night |
| The Gate (`stone`) | a crack of light opens and the letters with it, grit falls | two stone leaves part, 0.44 | rises 20 points, no bounce | the doors open on two arches, names cut in the wall | the gate at the top of the stairs, shut until it lands, then full of light |

From page to page the old page stays until the sweep has passed over it; there is never an empty ground in between (`LookPageTurn.swept`).

A defeat (`quiet`) has no heat and no splash in any look. Reduce Motion: fades only.

**A gold card as it turns** (`SceneBurst`, 1.3 s at most): Classic its circle of warm light; Modern one thin line round its edge; Ink a star as it stands on its edge, two rings and one warm flash; Ember a star, two gold rings, sparks and the card's name on its foot for a moment; Arcana leaf laid down both edges with a few glints;
Tavern brass dust from under it; Observatory seven small stars joined by a fine line; The Gate a crack of light behind it.

**A gold card from a pack, Ember alone** (`EmberPullStage`): the page behind the cards breaks into gold rays from that card and keeps them while the pack lies open; "Gold!" stands over the page's head for 2 s. Reduce Motion: the rays stand still, no word.

**Only Ink and Ember** (`manner.bursts`): white heat, the star, rings that run out from a deed, short strokes and splashes, a shaking board. Everywhere else a deed is answered by a soft light that spreads. The bent ring, the whirl's wet ring and the ring of a heavy
hit are matter, not comic signs, and stay in every look.

On the board: a commander's name stands under its card (`BoardFXShow.nameSpot`) and goes through `LookLetterStage.draw`, faster if it must be so that it stands by 0.95 s; the combo's number slams only in Ink and Ember, elsewhere its arcs turn and the number changes; the dark is `ArenaDim.color`, the look's own night; the flash
is half as strong outside those two.

## Filming
Push to `ci/screens/motion/<scenes>`, for example `ci/screens/motion/attacks+abilities@utopia`: `board-motion.yml` films `BoardFXScene` at a tenth of the speed on a free GitHub Mac. Scenes: `attacks`, `abilities`, `events` (it was called `moments`), `turns`, `full`, `opening`, `colours`, `staging`, `masses`; and a look's own motion (`LookFilm`): `moments`, `pages`. Judge on `@ink` and `@tavern`: Caleb plays the looks, and Classic's small cards make everything look small. After the `@` comes a table or a look (`events@gate`).
`scripts/ci/board_motion_clip.sh out.mp4 before/attacks-radio-night after/attacks-radio-night` makes the clip at true speed and its contact sheet.

## Log
- 2026-12-31: decided and briefed.
- 2026-12-31: attacks (1) and abilities (2) built and filmed on `claude/shared-motion`; the table above says what is new. Stopped there for Caleb to look.
- 2026-12-31: moments (3), the turn (4), full boards (5) and the dark start of flights (6) built on `claude/shared-motion` after the six looks were finished; scenes `moments`,
  `turns` and `full`. What cannot be told from a snapshot is not shown: a spell countered "unless" its caster pays, when it was no permanent; a card whose origin could be hand or library.
- 2027-01-01: films of Radio Night, Observatory and The Gate looked through frame by frame. Fixed from them: a look's portrait lost its life before the hit; the result could cover the last hit
  after an undo; a spell's target out of view came in only when it was gone; the counterspell flew over the card it cut. Those fixes are tested, not filmed yet. Full-screen scenes planned.
- 2027-01-01: staging and the five colours built for the new looks (`BoardFXShow`). Judged so far from the shaders drawn over pictures of Ink and The Gate on the Mac (LESSONS, "Board shaders without a simulator"), from unit tests and the
  whole-app type check. Not filmed in the app, not seen on a phone. Every effect is now sized by its tile up to 2.4 times on the looks (it stopped at 1.25), numbers and lines up to 1.7.
- 2027-01-01: blue, green and white redrawn after Caleb's sheets; the seven planned scenes built (`BoardFXSceneArt`). Judged as sheets over Ink, Tavern and The Gate at 375 points, not yet in the app, on film or on a phone. A gold card and big words are each look's own.
- 2027-01-01: first films of `moments` and `pages` from the real app (Ink, Modern, Observatory). Fixed from them: names standing still over four players, Ink's seam over your commander's eyes, titles crossed by the eclipse's
  jewel, the turn's word lost on pale cards, a season reward over the whole film of the menus. To be filmed again on the fixed build, with Arcana, Tavern and The Gate.
- 2027-01-01: `moments` and `pages` of Arcana, Ink, Modern and Observatory looked through. Fixed: the old page was gone before the sweep began, in every look; "New award" ran across the sun's rays. The page change was tried on the Mac, not yet on film.
