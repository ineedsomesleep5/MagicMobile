/** Fill to 100, the deck wizard (src/core/deckStudio/fill.ts), on the real catalogue and the app's own curated decks. */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { BracketRules } from "../src/core/brackets";
import { Catalogue } from "../src/core/deckStudio/catalogue";
import { EditorOperations, emptyDraft, type DeckDraft } from "../src/core/deckStudio/draft";
import { type CuratedList, FILL_TARGETS, fillDeck } from "../src/core/deckStudio/fill";

const generated = join(__dirname, "..", "public/generated");
const read = (file: string) => JSON.parse(readFileSync(join(generated, file), "utf8"));
const catalogue = Catalogue.fromJSON(read("catalogue.json"));
const rules = new BracketRules(read("commander-brackets.json"));
const curated: CuratedList[] = [
  ...read("precons.json").decks.map((d: CuratedList) => ({ entries: d.entries })),
  ...read("ai-decks.json").decks.map((d: CuratedList) => ({ entries: d.entries })),
];
const excluded = new Set([...rules.gameChangers, ...rules.massLandDenial, ...rules.extraTurns]);

const withCommander = (name: string): DeckDraft => EditorOperations.replacePrimaryCommander(emptyDraft("Test"), name, false);
const apply = (draft: DeckDraft) => {
  let next = draft;
  for (const add of fillDeck(draft, catalogue, curated, excluded)) next = EditorOperations.addCopies(next, add.name, "deck", add.quantity);
  return next;
};
const count = (draft: DeckDraft) => draft.rows.reduce((n, r) => n + r.quantity, 0);

describe("fill to 100", () => {
  for (const commander of ["Krenko, Mob Boss", "Atraxa, Praetors' Voice", "Isamaru, Hound of Konda", "Kozilek, the Great Distortion"]) {
    it(`builds a legal-looking hundred around ${commander}`, () => {
      const filled = apply(withCommander(commander));
      expect(count(filled)).toBe(100);
      const identity = new Set(catalogue.card(commander)!.colorIdentity);
      const cards = filled.rows.map((r) => catalogue.card(r.cardName)!);
      for (const card of cards) expect(card.colorIdentity!.every((c) => identity.has(c)), card.name).toBe(true);
      // Singleton but for basics, and nothing that would lift it past Battlecruiser.
      for (const row of filled.rows) if (!catalogue.card(row.cardName)!.typeLine!.startsWith("Basic")) expect(row.quantity, row.cardName).toBe(1);
      for (const card of cards) expect(excluded.has(card.name), card.name).toBe(false);
      const lands = filled.rows.filter((r) => catalogue.card(r.cardName)!.types!.includes("LAND")).reduce((n, r) => n + r.quantity, 0);
      expect(lands).toBe(FILL_TARGETS.lands);
    });
  }

  it("fills the template and leans on the commander's plan", () => {
    const filled = apply(withCommander("Krenko, Mob Boss"));
    const cards = filled.rows.map((r) => catalogue.card(r.cardName)!);
    const role = (r: string) => cards.filter((c) => c.roles.includes(r)).length;
    expect(role("ramp")).toBeGreaterThanOrEqual(8);
    expect(role("interaction")).toBeGreaterThanOrEqual(8);
    expect(cards.filter((c) => /Goblin/.test(c.typeLine ?? "")).length).toBeGreaterThanOrEqual(15);
  });

  it("keeps what the player already chose and adds nothing to a full deck", () => {
    let draft = withCommander("Krenko, Mob Boss");
    draft = EditorOperations.addOne(draft, "Goblin Chieftain");
    draft = EditorOperations.addCopies(draft, "Mountain", "deck", 20);
    const adds = fillDeck(draft, catalogue, curated, excluded);
    expect(adds.some((a) => a.name === "Goblin Chieftain")).toBe(false);
    const filled = apply(draft);
    expect(count(filled)).toBe(100);
    expect(fillDeck(filled, catalogue, curated, excluded)).toEqual([]);
    expect(fillDeck(emptyDraft(), catalogue, curated, excluded)).toEqual([]);
  });
});
