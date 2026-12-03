# Commander Draft

Commander Legends' limited format, played alone against seven AI drafters (Caleb, 2026-12-03). Online drafts with
friends are not built yet.

## Format

- Eight drafters, three 20-card packs each, two commanders in every pack.
- Two cards a pick; packs pass left, then right, then left. Everyone ends with 60 picks.
- The deck: one commander and at least 59 more cards, copies allowed, all in the commander's colours. Basic lands are free.
- The game: a normal two-player Commander game (40 life, commander damage) against one AI drafter's deck.

## Engine

The pinned XMage Commander validator only accepts 100-card singleton decks, so the bridge has a second deck format:
`"format": "draft"` on a deck (`packages/ondevice-engine/docs/PROTOCOL.md`, `DeckLoader.validateDraft`). It checks the
three rules above. Engines before the 3094d37 update reject the key, so every client shows Draft only on an engine
that has it (the web checks the engine's upstream; `?draft` shows it in development).

## Where

- Logic: `apps/web/src/core/draft/commanderDraft.ts`, tests in `apps/web/test/commanderDraft.test.ts`.
- Web screen: `apps/web/src/ui/menus/DraftScreen.tsx`, the Play panel's Draft gem.
- Packs come from the cards the app's own decks play (precons and AI decks): every card is one the engine plays.
- AI drafters take their first commander early, then prefer its colours and the cards the app's decks play most.
- A draft is saved as its seed and your picks (`mm.web.draft.v1`), so a reload replays it exactly.
- Games record as casual, under the deck name "Draft · <commander>".
