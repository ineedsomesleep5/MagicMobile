# TestFlight 0.1.1 (81): a smarter deck builder

Uploaded and distributed to Internal and External testers on December 3, 2026, from PR #296 (`claude/deck-pass`,
`249567b9`). Android build 57 and the web deploy carry the same deck builder. The engine is unchanged (build 74's,
XMage `dac400b`), so Commander Draft stays hidden until the 3094d37 engine release.

## What changed
- **Combos:** a deck's combos show as a plus ("✦ 9 combos"), with what each makes and the cards one away, in the
  commander's colours (data from Commander Spellbook, credited and linked).
- **Prices:** every deck shows about what it costs; the Decks page has a Budget filter. Basic lands are free.
- **Suggested:** Ideas sorts cards by what the deck needs (lands, ramp, card draw, removal, wipes).
- **New decks** open on "Choose your commander".
- **Commander Draft:** built (same seeded draft as the web), shown only on an engine with the `draft` deck format.
- **Tests:** BadgeArtStoreTests' fake server is locked, since prefetch asks for several pictures at once (signal 11).

## Release
- **Source:** `codex/ios-build-81` in `~/Documents/MagicMobile-release-40` = `249567b9` + `prepare` (`77569812`), ledger
  `6a1c77b1`.
- **Run:** `ios-0.1.1-81`, delivery `0bb15f40…`, distribution fingerprint `338b6fac…`. Preflight `ios-fast` passed.
- **Distribution:** External group added, Internal kept, Beta App Review `APPROVED`.

## Verification
- Deck data, combos, prices and draft tests on all three platforms; `swift test` for DeckStudioCore and CommanderDraft.
- Simulator: the Decks page with its price line ("About $49") and the Budget filter.
- **Not verified:** the full UI test suite and a phone check.
