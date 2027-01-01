# TestFlight 0.1.1 (92): seven looks

Uploaded on January 1, 2027 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 91
- **Seven looks** in Settings > Look: Modern, Ink, Arcana, Tavern, Observatory and The Gate beside today's look, now called Classic. Each draws the menus, decks,
  board, panels, cards on the stack and its own animations; attacks, blocks and abilities share new animations.
- **Cards and art:** Full-Art Cards, Card Frames (Tavern), and pictures framed on the character.
- **Draft:** drafted decks stay on the shelf and earn boosters.
- **Ranked:** quick wins meet an AI deck that answers yours; every win still counts (server side, already live).

## Release
- **Source:** `codex/ios-build-92` `f491c41b` = `claude/looks-menus` `e359d242` (draft PR #315, which holds #314) without the Mac-only AI arena files.
- **Engine:** unchanged from build 91.
- **Run:** `ios-0.1.1-92`, fingerprint `bcdbd985…`, delivery `ce2cd15a…`, IPA `43a7c87f…`. Preflight `ios-fast` 14/14, 1,059 package tests, 5 skipped.

## Verification
- Photos and slowed films of the real app in a simulator for all six new looks, upright and sideways.
- The first preflight found the Xcode project generated without the native engine; it was regenerated from `native-engine.yml` (docs/LESSONS.md).
- **Not verified:** the looks on a real phone (heat, frame time with crowded boards, figures cut out of card art), and a whole game in each look. Sideways, Decks
  and Play still use Classic's layout in each look's colours.
