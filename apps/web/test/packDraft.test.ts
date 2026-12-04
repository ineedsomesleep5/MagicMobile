import { describe, expect, it } from "vitest";
import type { Catalogue, CatalogueCard } from "../src/core/deckStudio/catalogue";
import { buildDeck, deckProblems, deckSize, draftPool } from "../src/core/draft/commanderDraft";
import {
  aiPackDraft, autoStep, BOOSTER_SIZE, cardTier, chooseCommander, COMMANDER_CHOICES, draftedCards, keepCards, KEEP, leftOut, mixSeed,
  openBooster, packDraftOver, packDraftPool, PACKS, packStage, replayPackDraft, shuffled, startPackDraft,
} from "../src/core/draft/packDraft";
import { seededRandom } from "../src/core/deckStudio/analysis";

// The same made-up pool as PackDraftTests.swift: five colours of leaders and spells, with roles, plus colourless relics.
const colors = ["W", "U", "B", "R", "G"];
const roles = ["ramp", "cardFlow", "interaction", "protection", "recursion"];
const cards: CatalogueCard[] = [];
for (const c of colors) {
  for (let i = 0; i < 4; i++) cards.push({ name: `${c} Leader ${i}`, typeLine: "Legendary Creature — Human", types: ["CREATURE"], colorIdentity: [c], manaCost: `{2}{${c}}`, manaValue: 3, setCodes: [], roles: [] });
  for (let i = 0; i < 60; i++) {
    const creature = i % 3 === 0;
    cards.push({ name: `${c} Spell ${i}`, typeLine: creature ? "Creature — Elf" : i % 3 === 1 ? "Instant" : "Sorcery", types: [creature ? "CREATURE" : i % 3 === 1 ? "INSTANT" : "SORCERY"],
      colorIdentity: [c], manaCost: `{1}{${c}}`, manaValue: 2 + (i % 5), setCodes: [], roles: [roles[i % 5]], oracleText: i === 7 ? "Take an extra turn after this one." : i === 8 ? "Gain control of target creature." : "Draw a card." });
  }
}
for (let i = 0; i < 30; i++) cards.push({ name: `Relic ${i}`, typeLine: "Artifact", types: ["ARTIFACT"], colorIdentity: [], manaCost: "{2}", manaValue: 2, setCodes: [], roles: i % 2 ? ["ramp"] : [] });
const byName = new Map(cards.map((c) => [c.name, c]));
const catalogue = { card: (name: string) => byName.get(name) } as unknown as Catalogue;
// Played counts: a spell's number decides how many lists play it, so the tiers are fixed.
const curated = Array.from({ length: 12 }, (_, list) => ({
  entries: cards.filter((c, i) => c.name.includes("Leader") || (i * 7 + list) % 12 < 1 + (i % 9)).map((c) => ({ name: c.name, quantity: 1, section: "deck" })),
}));

describe("Pack draft", () => {
  const base = draftPool(catalogue, curated);
  const pool = packDraftPool(base, catalogue, []);

  it("mixes seeds and shuffles the same way as iOS", () => {
    expect(mixSeed(42, 0, 1, 0)).toBe(2955427170);
    expect(mixSeed(7, 3, 13, 4)).toBe(3203502833);
    expect(shuffled(["a", "b", "c", "d", "e", "f"], seededRandom(99))).toEqual(["f", "a", "d", "c", "e", "b"]);
  });

  it("opens six commanders in different colours, the same for the same seed and seat", () => {
    const state = startPackDraft(pool, catalogue, 42, 0);
    expect(state.commanderPack).toHaveLength(COMMANDER_CHOICES);
    expect(new Set(state.commanderPack.map((n) => n[0])).size).toBe(5);
    expect(startPackDraft(pool, catalogue, 42, 0)).toEqual(state);
    expect(startPackDraft(pool, catalogue, 42, 1).commanderPack).not.toEqual(state.commanderPack);
    expect(state.commanderPack).toEqual(["R Leader 2", "U Leader 2", "G Leader 1", "B Leader 0", "W Leader 0", "R Leader 1"]);
  });

  it("offers three themes, opens 12 cards in the commander's colours, best last, and keeps five", () => {
    let state = chooseCommander(startPackDraft(pool, catalogue, 42, 0), "R Leader 2", pool, catalogue);
    expect(packStage(state)).toBe("booster");
    expect(state.offers).toHaveLength(3);
    expect(state.offers).toEqual(["cardDraw", "interaction", "graveyard"]);
    state = openBooster(state, state.offers![0], pool, catalogue);
    expect(state.opened!.cards).toHaveLength(BOOSTER_SIZE);
    expect(new Set(state.opened!.cards).size).toBe(BOOSTER_SIZE);
    expect(state.opened!.cards.every((n) => n.startsWith("R ") || n.startsWith("Relic"))).toBe(true);
    const ranks = state.opened!.cards.map((n) => ({ gold: 2, blue: 1, plain: 0 })[cardTier(pool, n)]);
    expect([...ranks].sort((a, b) => a - b)).toEqual(ranks);
    expect(state.opened!.cards).toEqual(["R Spell 26", "R Spell 16", "R Spell 41", "R Spell 6", "R Spell 11", "R Spell 21", "R Spell 46", "R Spell 36", "Relic 2", "R Spell 55", "Relic 3", "R Spell 1"]);
    expect(() => keepCards(state, state.opened!.cards.slice(0, 4), pool, catalogue)).toThrow();
    const kept = state.opened!.cards.slice(0, KEEP);
    state = keepCards(state, kept, pool, catalogue);
    expect(state.pack).toBe(3);
    expect(state.picks).toEqual(kept);
  });

  it("rolls a booster with a gold card in it when the colours have one", () => {
    for (const seed of [5, 6, 7, 8]) {
      const first = startPackDraft(pool, catalogue, seed, 2);
      const state = openBooster(chooseCommander(first, first.commanderPack[0], pool, catalogue), "roll", pool, catalogue);
      expect(state.opened!.rolled).toBe(true);
      const identity = byName.get(state.commander!)!.colorIdentity!;
      const goldThere = [...pool.gold].some((n) => !n.includes("Leader") && (byName.get(n)!.colorIdentity ?? []).every((c) => identity.includes(c)));
      expect(cardTier(pool, state.opened!.cards[BOOSTER_SIZE - 1])).toBe(goldThere ? "gold" : "blue");
    }
  });

  it("drafts 13 packs to 60 picks, never the same card twice, and replays from its steps", () => {
    let state = startPackDraft(pool, catalogue, 11, 0);
    while (!packDraftOver(state)) state = autoStep(state, pool, catalogue);
    expect(state.pack).toBe(PACKS + 1);
    expect(state.picks).toHaveLength(60);
    expect(new Set(state.picks).size).toBe(60);
    expect(replayPackDraft(pool, catalogue, 11, 0, state.steps)).toEqual(state);
    expect(replayPackDraft(pool, catalogue, 11, 0, [{ kind: "commander", name: "Nope" }])).toBeUndefined();
    const deck = buildDeck(draftedCards(state), base, catalogue, state.commander)!;
    expect(deckSize(deck)).toBe(60);
    expect(deckProblems(deck, catalogue)).toEqual([]);
  });

  it("lets every AI seat draft a legal deck", () => {
    for (let seat = 1; seat < 4; seat++) {
      const state = aiPackDraft(pool, catalogue, 77, seat);
      const deck = buildDeck(draftedCards(state), base, catalogue, state.commander)!;
      expect(deckProblems(deck, catalogue)).toEqual([]);
    }
  });

  it("leaves house-ruled cards out of every pack", () => {
    expect(leftOut(byName.get("R Spell 7")!, "extraTurns")).toBe(true);
    expect(leftOut(byName.get("R Spell 8")!, "theft")).toBe(true);
    const strict = packDraftPool(base, catalogue, ["extraTurns", "theft"]);
    expect(strict.cards).not.toContain("R Spell 7");
    expect(strict.cards).not.toContain("U Spell 8");
    expect(strict.cards.length).toBe(pool.cards.length - 10);
  });
});
