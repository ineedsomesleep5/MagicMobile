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

## Log
- 2026-12-31: decided and briefed.
