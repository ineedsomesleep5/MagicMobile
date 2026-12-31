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
6. **Known fault:** every flight shows a dark placeholder for about 0.2 s before the art draws.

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
| Countered spell, equip and aura, tap and untap wave, mana, discard, mill, shuffle, opening hand, mulligan, commander dying, commander damage, poison, knocked out, last hit | | | | open (3) |
| Turn change, phase line | | | | kept banner, rest open (4) |
| Cards out of view | | | | open (5): effects already shrink with the cards |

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
- the two libraries' places, passed to `boardFXOverlay(libraries:)`.

What a tile does is in `BoardFXMotion.swift` (numbers only, tested), what is drawn over the board in `BoardFXStage.swift`, hits and bolts in `BoardFXShaders.metal` (`mmImpact`, `mmBolt`).
Without a surface (Hearth) `BoardFXOverlay` paints as it always did.

## Filming
Push to `ci/screens/motion/<scenes>`, for example `ci/screens/motion/attacks+abilities@utopia`: `board-motion.yml` films `BoardFXScene` at a tenth of the speed on a free GitHub Mac.
`scripts/ci/board_motion_clip.sh out.mp4 before/attacks-radio-night after/attacks-radio-night` makes the clip at true speed and its contact sheet.

## Log
- 2026-12-31: decided and briefed.
- 2026-12-31: attacks (1) and abilities (2) built and filmed on `claude/shared-motion`; the table above says what is new. Stopped there for Caleb to look.
