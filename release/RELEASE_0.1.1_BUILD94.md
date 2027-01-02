# TestFlight 0.1.1 (94): the look changes in a game without losing anything

Uploaded on January 1, 2027 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 93
- **Leaving or choosing Classic during a game keeps the board:** the Look panel stays open, and the result's statistics so far and the chosen attackers are kept.
- **The open Look panel takes the chosen look's frame** at once, in every look.

## Release
- **Source:** `codex/ios-build-94` `fc33d7bb` = `claude/tavern-night` `9ea69d38` on build 93, without the Mac-only AI arena files.
- **Engine:** unchanged from build 92.
- **Run:** `ios-0.1.1-94`, fingerprint `bbfa65e7…`, delivery `1ca6e284…`, IPA `4d0326b4…`.

## Verification
- 1,072 package tests, 5 skipped, 0 failures on the release source; preflight `ios-fast`.
- **Touch test in a simulator, GitHub run 53233502608 on `9ea69d38`: all eight looks passed** (commander panel, hand, look switch in a game on the same game).
- Filmed in the app as a Mac window: Classic to Ink, Ink to Classic, Ember to Tavern, Modern to The Gate.
- **Not verified:** heat, battery, frame time and smoothness on a real phone, above all Tavern's 3D fire; a whole game in each look. Sideways, Decks and Play still use
  Classic's layout in each look's colours.
