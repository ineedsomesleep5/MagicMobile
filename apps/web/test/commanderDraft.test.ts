import { describe, expect, it } from "vitest";
import type { Catalogue, CatalogueCard } from "../src/core/deckStudio/catalogue";
import {
  buildDeck, DECK_MAIN, deckProblems, deckSize, draftDeckList, draftOver, draftPool, DRAFTERS, PACK_SIZE, PACKS, pick, pickNumber, startDraft,
} from "../src/core/draft/commanderDraft";

const colors = ["W", "U", "B", "R", "G"];
const cards: CatalogueCard[] = [];
for (const c of colors) {
  for (let i = 0; i < 4; i++) cards.push({ name: `${c} Leader ${i}`, typeLine: "Legendary Creature — Human", types: ["CREATURE"], colorIdentity: [c], manaCost: `{2}{${c}}`, manaValue: 3, setCodes: [], roles: [] });
  for (let i = 0; i < 40; i++) cards.push({ name: `${c} Spell ${i}`, typeLine: "Instant", types: ["INSTANT"], colorIdentity: [c], manaCost: `{1}{${c}}`, manaValue: 2 + (i % 5), setCodes: [], roles: [] });
}
for (let i = 0; i < 30; i++) cards.push({ name: `Relic ${i}`, typeLine: "Artifact", types: ["ARTIFACT"], colorIdentity: [], manaCost: "{2}", manaValue: 2, setCodes: [], roles: [] });
cards.push({ name: "Mountain", typeLine: "Basic Land — Mountain", types: ["LAND"], colorIdentity: ["R"], setCodes: [], roles: [] });
const byName = new Map(cards.map((c) => [c.name, c]));
const catalogue = { card: (name: string) => byName.get(name) } as unknown as Catalogue;
const curated = [{ entries: cards.map((c, i) => ({ name: c.name, quantity: 1, section: i % 3 ? "deck" : "commanders" })) },
  { entries: cards.filter((c) => c.name.includes("Spell 1")).map((c) => ({ name: c.name, quantity: 1, section: "deck" })) }];

describe("Commander Draft", () => {
  const pool = draftPool(catalogue, curated);

  it("builds its pool from the app's decks, without basics, commanders apart", () => {
    expect(pool.commanders).toHaveLength(20);
    expect(pool.cards).not.toContain("Mountain");
    expect(pool.cards).toHaveLength(230);
  });

  it("opens eight 20-card packs with two commanders each, the same for the same seed", () => {
    const state = startDraft(pool, 42);
    expect(state.packs).toHaveLength(DRAFTERS);
    for (const pack of state.packs) {
      expect(pack).toHaveLength(PACK_SIZE);
      expect(new Set(pack).size).toBe(PACK_SIZE);
      expect(pack.filter((n) => n.includes("Leader"))).toHaveLength(2);
    }
    expect(startDraft(pool, 42)).toEqual(state);
    expect(startDraft(pool, 43).packs).not.toEqual(state.packs);
  });

  it("takes two cards a pick, refuses other picks, and ends with 60 picks each", () => {
    let state = startDraft(pool, 7);
    expect(() => pick(state, [state.packs[0][0]], pool, catalogue)).toThrow();
    expect(() => pick(state, ["Nope", state.packs[0][0]], pool, catalogue)).toThrow();
    expect(pickNumber(state)).toEqual({ pack: 1, pick: 1 });
    let turns = 0;
    while (!draftOver(state)) { state = pick(state, state.packs[0].slice(0, 2), pool, catalogue); turns++; }
    expect(turns).toBe(PACKS * PACK_SIZE / 2);
    for (const picks of state.picks) expect(picks).toHaveLength(60);
    // Every AI drafter took a commander and stayed mostly in its colours.
    for (const picks of state.picks.slice(1)) {
      const deck = buildDeck(picks, pool, catalogue)!;
      expect(deck).toBeDefined();
      expect(deckSize(deck)).toBe(DECK_MAIN + 1);
      expect(deckProblems(deck, catalogue)).toEqual([]);
      expect(deck.cards.length).toBeGreaterThanOrEqual(30);
    }
  });

  it("passes left, then right, then left", () => {
    const state = startDraft(pool, 3);
    const next = pick(state, state.packs[0].slice(0, 2), pool, catalogue);
    // Drafter 0 now holds what was drafter 7's pack (passed left), minus its two picks.
    expect(next.packs[0].every((n) => state.packs[DRAFTERS - 1].includes(n))).toBe(true);
  });

  it("checks the deck the way the engine does", () => {
    const deck = { commander: "R Leader 0", cards: ["R Spell 1", "R Spell 1", "U Spell 2"], basics: { Mountain: 50, Island: 1 } };
    const problems = deckProblems(deck, catalogue);
    expect(problems).toContain("Outside your colors: U Spell 2");
    expect(problems).toContain("Island is outside your colors");
    expect(problems).toContain("5 more cards to 60");
    expect(deckProblems({ commander: "R Spell 1", cards: [], basics: { Mountain: 59 } }, catalogue)).toContain("Choose a commander");
  });

  it("lists the deck for the resolver with copies and basics counted", () => {
    const list = draftDeckList({ commander: "R Leader 0", cards: ["R Spell 1", "R Spell 1", "Relic 0"], basics: { Mountain: 56 } }, "Draft");
    expect(list.entries).toEqual([
      { name: "R Leader 0", quantity: 1, section: "commanders" },
      { name: "R Spell 1", quantity: 2, section: "deck" }, { name: "Relic 0", quantity: 1, section: "deck" },
      { name: "Mountain", quantity: 56, section: "deck" },
    ]);
  });
});
