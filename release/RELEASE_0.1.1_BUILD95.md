# TestFlight 0.1.1 (95): win the styles, and the notes on build 94

Uploaded on January 2, 2027 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 94
- **Styles are won in the season pass:** Observatory at 15 XP, Arcana 35, The Gate 50, Tavern 65, Ember 90. Everybody has Modern (the new default) and Ink. Classic is hidden; its code stays. The pass no
  longer gives world tables. The server can add XP to a player's pass (`pass_grants`, live since January 1); the owner's account has the whole pass.
- **The reward page is the won style's own place over the whole screen** with your commander in it, and opens that style's way. The other prizes are shown larger.
- **Ember** lies on an inked tavern table, upright and sideways. Playable spells glow cyan, lands green. Thinner land borders, in Tavern too.
- **The table candles are seen from above,** like the cards round them.
- **Art that can't be cut out** fills the commander's frame instead of standing there as a small square.
- **Small cards** keep their mana cost, name and numbers inside the card.
- **The Gate's pages** have no line across them any more.
- **The gilded rewards** show in every style.
- **A locked style says that it is locked** to VoiceOver too.

## Release
- **Source:** `codex/ios-build-95` `e6dde98e` = `claude/tavern-night` `eabcfb7c` on build 94, without the Mac-only AI arena files.
- **Engine:** unchanged from build 92.
- **Run:** `ios-0.1.1-95`, fingerprint `35ea4bdc…`, delivery `282dc09f…`, IPA `21e7101c…`.

## Verification
- 1,086 package tests, 5 skipped, 0 failures on the release source; preflight `ios-fast`.
- **Touch tests in a simulator, GitHub run 53260565947 on `eabcfb7c`: all nine passed,** the new player's included. The run before (53257831921) failed on that one: its player had won the pass, and a locked style
  told VoiceOver that it was open. Both fixed.
- Looked at in the app as a Mac window: the five reward pages upright, sideways and on the smallest iPhone, and how they open; Ember's and Tavern's boards in the same sizes; the gilded reward in every new style;
  the style picker as a new player sees it.
- **Not verified:** heat, battery, frame time and smoothness on a real phone; a whole game in each look; the server's pass on the owner's phone. Web and Android keep their table rewards: they have no styles.
