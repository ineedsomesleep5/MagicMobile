# TestFlight 0.1.1 (93): Ember, looks mid-game, Tavern's living fire

Uploaded on January 1, 2027 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 92
- **Ember**, the eighth look in Settings > Look: a loud comic-book night with its own menus, versus pages, board, panels, results and word effects.
- **Looks change during a game:** gear > Look, on the same game.
- **Hand:** swiping along, holding and the pop-up were rebuilt to follow the finger.
- **Tuck Lands** is a setting, off by default.
- **Tavern:** fire, candles, lantern and mug are live 3D; the commander opens from the portrait's panel; a small life plate with a centred number; a hanging sign for the stack.
- **Time to read:** the game waits by the words of what is on top of the stack, an opponent's attack and blocks; a targeted spell shows its target first.
- **Every look:** "First strike" on the look's own plate, a turn's sign fades on its own side, the smallest phones keep every word, commanders shown on "Who goes first".

## Release
- **Source:** `codex/ios-build-93` `cd5ac7b8` = `claude/tavern-night` `a220d461` on build 92, without the Mac-only AI arena files.
- **Engine:** unchanged from build 92.
- **Run:** `ios-0.1.1-93`, fingerprint `49bda016…`, delivery `13cbb666…`, IPA `4ddb21b7…`. Preflight `ios-fast` passed, 1,072 package tests, 5 skipped, 0 failures.

## Verification
- Every look photographed in the app as a Mac window, upright and sideways, and at iPhone SE size; turns, abilities and attacks of the seven new looks filmed in a simulator on GitHub
  (code a few commits older).
- Touch test in a simulator (commander panel, hand, look switch in a game): Modern, Observatory and Ember passed on this code, Tavern, Ink and The Gate on `ae64e2f4`.
  **Classic failed** (below); Arcana had not run for lack of a free Mac.
- **Known flaws, fixed after this build in `claude/tavern-night` `9ea69d38`:** leaving or choosing Classic during a game makes a new board view, so the Look panel shuts and the
  result's statistics so far and the chosen attackers are lost (the game itself goes on); after a switch the open Look panel stands in the last look's frame.
- **Not verified:** heat, battery, frame time and smoothness on a real phone, above all Tavern's 3D fire; a whole game in each look. Sideways, Decks and Play still use
  Classic's layout in each look's colours.
