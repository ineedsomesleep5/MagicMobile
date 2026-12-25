# Commander Draft

Draft a Commander deck from packs, then play it (Caleb, 2026-12-03). Two kinds, chosen in "Create a draft":

- **Pack draft** (the default, after Caleb's Manafold screenshots, in our own art and names): 13 packs each.
- **Classic**: Commander Legends' limited format against seven AI drafters.

## Pack draft

- Pack 1 holds six commanders; you keep one. Hold a commander to read the whole card.
- Packs 2–13 are boosters. Pick one of three themed boosters, or roll for one. Each opens 12 cards in your commander's
  colours, and you keep 5. The 3D pack tears open by a drag across its top, or a tap: light runs along the seam, the
  cards slide up out of the pack as it drops away, and the stack is dealt face down to its places before the cards flip.
- That is 60 picks. The deck is the commander plus 59 or more cards, copies allowed, basics free.
- Nobody passes packs, so every seat drafts on its own. A seat's packs come only from the seed and its seat number
  (mulberry32 through `mixSeed(seed, seat, pack, salt)`). The web and iOS make the same packs from the same seed, and
  both test suites pin the same vectors.
- House rules leave strategies out of every pack: mass land destruction, stax & prison, extra turns, two-card combos,
  theft, chaos.
- AI drafters are people with a name, a face and a colour (`aiPersonas.ts`, `AIPersonas.swift`, same list and order).
  The face is their commander's art once they have one.

## Online drafts (web; iOS)

- 2–4 players draft together over the table relay (`apps/web/src/table/draftRoom.ts`, `DRAFT_ROOM_VERSION` 1). No cards
  travel: the room carries only the seed, the house rules, who sits where, which pack each seat is on, and who is ready.
- The host's device is the room:
  - It seats people in join order.
  - It starts the draft. With "AI fills empty seats" on, AI drafters take the empty seats.
  - It turns a player who leaves into an AI drafter.
  - When everyone is ready, it opens an ordinary relay game table and sends its code. Everyone joins that table with
    their drafted deck.
- Lobby choices: Solo, Private (code only) or Public, the pick timer, house rules.
- A Public room is listed in the table browser while it has a seat open (docs/SERVER_CONTROLS.md, "Table browser").

## Classic

- Eight drafters, three 20-card packs each, two commanders in every pack.
- Two cards a pick; packs pass left, then right, then left. Everyone ends with 60 picks.
- The deck has the same rules as above.
- The game is two-player Commander (40 life, commander damage) against one AI drafter's deck.

## Engine

The pinned XMage Commander validator only accepts 100-card singleton decks, so the bridge has a second deck format:
`"format": "draft"` on a deck (`packages/ondevice-engine/docs/PROTOCOL.md`, `DeckLoader.validateDraft`). It checks the
deck rules above. Engines from before the 3094d37 update reject the key, so every client shows Draft only on an engine
that has it. On the web, the client checks the engine's upstream, and `?draft` shows Draft in development.

## Where

| Part | Web | iOS |
| --- | --- | --- |
| Pack draft rules | `apps/web/src/core/draft/packDraft.ts` | `PackDraft.swift` |
| Deck rules and builder | `apps/web/src/core/draft/commanderDraft.ts` | — |
| Screens | `apps/web/src/ui/menus/draft/` (DraftHub, PackDraftScreen, BoosterPack, Pack3D, PremiumCard, PackDraftBuild, OnlineDraft) | `apps/ios/MagicMobile/Menus/Draft/` |
| Classic | `DraftScreen.tsx` | `CommanderDraftScreen.swift` |

- Packs come from the cards the app's own decks play (precons and AI decks), so every card is one the engine plays.
- A solo pack draft is saved as its settings and steps (`mm.web.draft.v2` on the web), so a reload carries on.
- Games record as casual, under the deck name "Draft · <commander>".
