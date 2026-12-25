/** The deck builder's combos and prices (deckData.ts) against the shipped files (scripts/decks/build_deck_data.py). */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { CardPrices, ComboIndex, dollars } from "../src/core/deckStudio/deckData";

const resources = join(__dirname, "..", "..", "ios", "MagicMobile", "Resources");
const combos = new ComboIndex(JSON.parse(readFileSync(join(resources, "deck-combos.json"), "utf8")));
const prices = new CardPrices(JSON.parse(readFileSync(join(resources, "card-prices.json"), "utf8")));

describe("Deck combos", () => {
  it("finds a two-card combo the deck holds, and what it does", () => {
    const { complete } = combos.find(["Thassa's Oracle", "Demonic Consultation", "Island", "Sol Ring"]);
    const oracle = complete.find((c) => c.cards.includes("Thassa's Oracle") && c.cards.includes("Demonic Consultation"));
    expect(oracle?.cards).toHaveLength(2);
    expect(oracle?.results[0]).toMatch(/Win the game|Each opponent loses/);
    expect(ComboIndex.link(oracle!)).toMatch(/^https:\/\/commanderspellbook\.com\/combo\//);
  });

  it("names the one card a deck is missing, within what the deck may add", () => {
    const { complete, near } = combos.find(["Isochron Scepter"]);
    expect(complete).toHaveLength(0);
    expect(near.some((n) => n.missing === "Dramatic Reversal")).toBe(true);
    const blocked = combos.find(["Isochron Scepter"], (name) => name !== "Dramatic Reversal");
    expect(blocked.near.some((n) => n.missing === "Dramatic Reversal")).toBe(false);
  });

  it("drops a bigger combo that only repeats a smaller one with the same result", () => {
    const deck = ["Isochron Scepter", "Dramatic Reversal", "Sol Ring", "Arcane Signet", "Mind Stone", "Thought Vessel", "Fellwar Stone"];
    const { complete } = combos.find(deck);
    for (const combo of complete) {
      expect(complete.some((o) => o !== combo && o.cards.length < combo.cards.length && o.cards.every((c) => combo.cards.includes(c))
        && o.results[0] === combo.results[0])).toBe(false);
    }
  });
});

describe("Card prices", () => {
  it("prices a deck, basics free and unknown cards counted apart", () => {
    expect(prices.card("Sol Ring")).toBeGreaterThan(0);
    const { cents, unpriced } = prices.deck([{ name: "Sol Ring", quantity: 1 }, { name: "Forest", quantity: 30 }, { name: "Not A Real Card", quantity: 2 }]);
    expect(cents).toBe(prices.card("Sol Ring"));
    expect(unpriced).toBe(2);
    expect(prices.asOf).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });

  it("reads whole dollars", () => {
    expect(dollars(123456)).toBe("$1,235");
  });
});
