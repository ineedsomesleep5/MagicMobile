# Deck builder data: combos, prices, card support

Three offline files feed the deck builder and the site, built at release time from two bulk downloads. Nothing is
looked up while someone builds a deck.

## Build

Everything at once, after every engine update (combos, prices, card looks, recommendations):

```bash
python3 scripts/decks/refresh.py --scryfall <oracle-cards-YYYYMMDDhhmmss.jsonl.gz> --tags <oracle-tags.jsonl.gz> --spellbook <variants.json.gz>
```

Only the combos and prices:

```bash
python3 scripts/decks/build_deck_data.py --scryfall <oracle-cards-YYYYMMDDhhmmss.jsonl.gz> --spellbook <variants.json.gz>
```

- **Scryfall Oracle Cards** bulk file (one card per line). Keep its timestamped name: the prices' date comes from it.
- **Commander Spellbook** export, `https://json.commanderspellbook.com/variants.json.gz` (about 760 MB unpacked; the
  script streams it). Its code is MIT; the app credits and links commanderspellbook.com wherever combos show.
- Both are downloaded by hand (ask Caleb first) and kept outside the repo, e.g. `~/Documents/MagicMobile-releases/deck-data-<date>/`.
- Rebuild after every engine update, since the names come from `ondevice-catalogue.json`.

## Outputs

| File | What | Read by |
|---|---|---|
| `apps/ios/MagicMobile/Resources/deck-combos.json` | Combos of 2–4 named cards, Commander-legal, the engine plays all of them; most played first | Deck Studio (all platforms) |
| `apps/ios/MagicMobile/Resources/card-prices.json` | One USD price per card in cents, dated | deck estimates, the Decks budget filter |
| `apps/site/public/card-support.json` | Commander-legal cards the engine plays, and the ones it doesn't | the site's `/cards/` page (`apps/site/scripts/build-decks.mjs`) |

The web copies the two resources in `apps/web/scripts/prepare_data.py`, Android in `scripts/android/prepare_assets.py`.

## Rules worth knowing

- Combos with three or four cards are kept only when at least 10 decks run them; every two-card combo is kept. That
  holds the file near 1.6 MB.
- Names match the engine's by exact name, alias, front face, then accent-folded (XMage writes "Lorien Revealed").
- The builder flags a deck's combos as a plus ("✦ 9 combos"), never as a warning. The ranked bracket rules keep their
  own curated list in `commander-brackets.json`; the two are separate.
- "One card away" only offers a missing card inside the commander's colours.
- Basic lands count as free in deck prices; a deck with unpriced cards is left out when a budget is set.

## Suggestions and the commander picker

`fill.ts` `suggestCards` (and its Swift and Kotlin ports) ranks cards the way Fill to 100 does: how many of the app's
decks play a card, plus a bonus when it fits the commander's plan, less for costly cards. `deckNeeds` counts lands, ramp,
card draw, removal and wipes against Fill to 100's template (37 / 10 / 10 / 10 / 2). A new deck opens on Ideas with
"Choose your commander", listing the commanders the app's decks lead with.
