/** Fill to 100, the deck wizard (src/core/deckStudio/fill.ts), on the real catalogue. */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { BracketRules, type CommanderBracket } from "../src/core/brackets";
import { Catalogue } from "../src/core/deckStudio/catalogue";
import { EditorOperations, emptyDraft, type DeckDraft } from "../src/core/deckStudio/draft";
import { ComboIndex } from "../src/core/deckStudio/deckData";
import { deckNeeds, FILL_TARGETS, fillDeck } from "../src/core/deckStudio/fill";
import { DeckRecommender } from "../src/core/deckStudio/recommend";

const generated = join(__dirname, "..", "public/generated");
const read = (file: string) => JSON.parse(readFileSync(join(generated, file), "utf8"));
const catalogue = Catalogue.fromJSON(read("catalogue.json"));
const rules = new BracketRules(read("commander-brackets.json"));
const recommender = new DeckRecommender(read("deck-recommendations.json"), (name) => catalogue.card(name), new ComboIndex(read("deck-combos.json")));
const excluded = new Set([...rules.gameChangers, ...rules.massLandDenial]);
const adds = (draft: DeckDraft, bracket: CommanderBracket = 2) => fillDeck(draft, catalogue, recommender, rules, bracket);

const withCommander = (name: string): DeckDraft => EditorOperations.replacePrimaryCommander(emptyDraft("Test"), name, false);
const apply = (draft: DeckDraft) => {
  let next = draft;
  for (const add of adds(draft)) next = EditorOperations.addCopies(next, add.name, "deck", add.quantity);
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
      expect(rules.evaluate(filled.rows.map((r) => r.cardName)).minimum).toBe(2);
    });
  }

  it("fills the template and leans on the commander's plan", () => {
    const filled = apply(withCommander("Krenko, Mob Boss"));
    const cards = filled.rows.map((r) => catalogue.card(r.cardName)!);
    const role = (r: string) => cards.filter((c) => c.roles.includes(r)).length;
    expect(role("ramp")).toBeGreaterThanOrEqual(8);
    expect(role("interaction")).toBeGreaterThanOrEqual(8);
    expect(cards.filter((c) => /Goblin/.test(c.typeLine ?? "")).length).toBeGreaterThanOrEqual(25);
    expect(cards.filter((c) => /Dragon/.test(c.typeLine ?? ""))).toEqual([]);
  });

  it("keeps what the player already chose and adds nothing to a full deck", () => {
    let draft = withCommander("Krenko, Mob Boss");
    draft = EditorOperations.addOne(draft, "Goblin Chieftain");
    draft = EditorOperations.addCopies(draft, "Mountain", "deck", 20);
    expect(adds(draft).some((a) => a.name === "Goblin Chieftain")).toBe(false);
    const filled = apply(draft);
    expect(count(filled)).toBe(100);
    expect(adds(filled)).toEqual([]);
    expect(adds(emptyDraft())).toEqual([]);
  });

  it("goes as far as the deck's bracket lets it", () => {
    const names = adds(withCommander("Krenko, Mob Boss"), 4).map((a) => a.name), report = rules.evaluate(["Krenko, Mob Boss", ...names]);
    expect(report.gameChangers.length).toBeGreaterThan(0);
    expect(report.minimum).toBeLessThanOrEqual(4);
  });

  it("counts the deck's needs against the template", () => {
    const needs = Object.fromEntries(deckNeeds(EditorOperations.addOne(withCommander("Krenko, Mob Boss"), "Arcane Signet"), catalogue).map((n) => [n.key, `${n.have}/${n.target}`]));
    expect(needs).toEqual({ lands: "0/37", ramp: "1/10", cardFlow: "0/10", interaction: "0/10", boardWipe: "0/2" });
  });
});
