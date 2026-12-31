# TestFlight 0.1.1 (89): new menus with one look, lighter games

Uploaded and distributed to Internal and External testers on December 30, 2026; Beta App Review `APPROVED`.

## What changed since build 88
- **Menus:** Home near its original layout, one Play page with a picture for each way to play, Tables, hosting and joining as
  pages, and the same look on Ranked, Profile, the leaderboard, the collection, Friends and messages, Options, What's new,
  Downloads, How to Play, Lessons, the name page and the first-launch welcome.
- **Decks:** Play goes straight to setup with the chosen deck; Ideas takes a deck to another bracket, one swap or all at once;
  Tables to Decks no longer sticks.
- **In a game:** the opening hand is a readable card spread (hold to inspect), View Battlefield keeps the stack's card in
  sight, new versus and result screens, a commander's first arrival.
- **Lighter games:** cards and buttons drawn once, the hand's glow and the commanders' foil on Core Animation, engine updates
  read about 20 times faster, the AI at half its thinking time outside Ranked.

## Release
- **Source:** `codex/ios-build-89` in `~/Documents/MagicMobile-release-40` = `claude/deck-redesign` `ecf79400` (PR #305, not merged)
  + `codex/ios-build-88`'s records + `prepare`; source commit `4392ef0e`.
- **Engine:** unchanged since build 85, so games online with Android 60 and web still match.
- **Run:** `ios-0.1.1-89b`, fingerprint `37f926d2…`, delivery `2d943ab9…`, IPA `c0c4943b…`. Preflight `ios-fast` passed.

## Verification
- Package tests 938, 5 skipped, 0 failures; engine Swift tests 52. The app and all test targets compile.
- Every new menu and the opening hand were rendered on the Mac and looked at. The fast reader matched the old one on 20 engine
  replies and 61,500 damaged texts.
- GitHub: every check on PR #305 green except `swift`, which was still waiting for a free Mac at release; it passed on `1a5167bf`, the
  menus without the last speed fixes and the card spread. Its tests were run on the development Mac on the released source.
- **Not verified:** nobody saw it running on a phone or simulator before the upload; the UI tests compile but were not run. The
  glow, the foil and the speed gain need a phone: compare `game_heat` with build 88 (8.1% slow frames) on the same phone and table.
- Android and web were not released. `20261230120000_bracket_update.sql` is still not applied.
