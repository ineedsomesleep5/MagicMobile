# TestFlight 0.1.1 (88): undo against the AI, tables with terms, play while you wait, card reports, game speed

Uploaded and distributed to Internal and External testers on December 30, 2026; Beta App Review `APPROVED`.

## What changed since build 87
- **Undo** in games against the AI (never Ranked): take back one play or several from the pill beside the main button, or the game
  menu. The engine's own save of each decision is restored, so draws and the shuffle don't change.
- **Tables:** each stands on its host's commander. The host picks the brackets it takes, a mood and the house rules; the app
  checks a deck when it joins and at Ready, and offers the decks that fit. Filters: Fits my deck, Casual, and so on.
- **Play the AI while you wait:** a hosted table stays open and listed behind the game, and says when it is full.
- **Report a card** from the game menu or an opened card. **Game Speed** in Options, Gameplay: Relaxed, Standard, Fast.
- **Menus** (`f5a9daa3`, `b2dd129b`): the modern look on every page, headings in long lists, EDHREC full screen, four small fixes.

## Release
- **Source:** `codex/ios-build-88` in `~/Documents/MagicMobile-release-40` = `claude/deck-redesign` `efc3dfb3` (PR #305, not merged)
  + `codex/ios-build-87`'s records + `prepare`.
- **Engine:** unchanged from builds 85 to 87, so games online with Android 60 and web still match.
- **Server:** `20261230180000_table_tags.sql` applied live before the upload; older builds list and read tables as before.
- **Run:** `ios-0.1.1-88`, fingerprint `c2b7967f…`, delivery `b57602fa…`, IPA `0742fc05…`. Preflight `ios-fast` 14/14.

## Verification
- Package tests 937, 5 skipped, 0 failures. Undo on the real engine (JVM): 57 undos, every zone exact. The app and all test
  targets compile. Tables and the board's corner were rendered on the Mac and looked at.
- GitHub: every check on PR #305 green except `swift`, which GitHub cancelled because no Mac was free. Its parts were run on the
  development Mac on the same source and passed; only its type-check time budget was not.
- **Not verified:** nobody saw it running on a phone or simulator before the upload. That covers undo on the native engine,
  hosting while playing the AI, and an online game between platforms.
- Android and web were not released. `20261230120000_bracket_update.sql` is still not applied.
