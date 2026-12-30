# TestFlight 0.1.1 (87): decks as art, the new deck page, new cards everywhere, Ideas crash fixed

Uploaded and distributed to Internal and External testers on December 30, 2026; Beta App Review `APPROVED`.

## What changed since build 86
- **Crash:** Deck Studio's Ideas page stopped the app on every open with a commander (reported from a phone). Fixed, with a test.
- **Decks:** a banner of the commander's art for each deck in place of the deck boxes. The deck page has the art behind its
  head, a make-up bar that filters, cards two across, and Add, Combos and Play.
- **Cards:** the showcase face in the builder, search, drafts, opening hand, hand, stack, piles and pickers. A chosen
  printing keeps its own art in it.
- **Table, upright:** the hand runs to the front line; one row under it (you, library, graveyard, exile, skip, main
  button); piles name their card; phases outlined in black on bright tables.
- **Upgrades** starts with the Game Changers that take a deck up to the player's bracket.

## Release
- **Source:** `codex/ios-build-87` in `~/Documents/MagicMobile-release-40` = `claude/deck-redesign` `80f1f92f` (PR #305, not merged)
  + `codex/ios-build-86`'s records + `prepare`.
- **Engine:** unchanged from builds 85 and 86, so games online with Android 60 and web still match.
- **Run:** `ios-0.1.1-87`, fingerprint `1b31eadb…`, delivery `407d9bf5…`, IPA `c264978f…`. Preflight `ios-fast` 14/14.

## Verification
- Package tests 923, 5 skipped, 0 failures; every check on PR #305 green, `swift` included; the app and all test targets compile. Views were rendered on the Mac and looked at.
- **Not verified:** nobody saw it running on a phone or simulator before the upload. 
- Android and web were not released; the server migration `20261230120000_bracket_update.sql` is still not applied.
