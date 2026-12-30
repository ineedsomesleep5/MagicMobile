# TestFlight 0.1.1 (86): deck builder, battlefield cards, faster turns

Uploaded and distributed to Internal and External testers on December 30, 2026; Beta App Review `APPROVED`.

## What changed
- **Recommendations** (Ideas): cards are matched on text, types, power, toughness, mana value and color, so cards with no text
  are found too; the deck leads more as it fills; filters, and Upgrades that swap a card for a better one for the same job.
- **Fill to 100** uses the same engine, inside a template from real decks and the deck's bracket.
- **Brackets** follow Wizards' update of December 14, 2026: new names, 59 Game Changers, new limits.
- **Looks:** showcase cards in the deck builder and on the battlefield, no boxes in the deck builder, the bracket dial, the
  Ember button, and commanders chosen by tapping the card.
- **Games:** the next decision shows sooner after an answer, and lands you can play glow green in the hand.

## Release
- **Source:** `codex/ios-build-86` in `~/Documents/MagicMobile-release-40` = `claude/deck-redesign` (PR #305) + `prepare` (`c30f9448`). PR #305 was not merged when this was uploaded.
- **Engine:** unchanged from build 85 (`--verify-installed` exit 0), so games online with Android 60 and web still match.
- **Run:** `ios-0.1.1-86`, fingerprint `dea102bf…`, delivery `b9db29e1…`, IPA `90e599e5…`. Preflight `ios-fast` 14/14.

## Verification
- CI on the PR: all green except `swift`, which failed one timing test (`testCPUMeterFindsTheSearchThreads`, 0.023 s against
  0.03 s on a slow runner, code this PR doesn't touch) out of 917; it passes locally, and two
  reruns were cancelled because GitHub had no free Mac.
- **Not verified:** none of the new iPhone screens or battlefield cards were seen running before the upload (the simulator
  tool needs someone at the Mac). The server migration `20261230120000_bracket_update.sql` is not applied: the live server
  still reads brackets by the old lists, which only decides the underdog pip.
- Android and web were not released with this build.
