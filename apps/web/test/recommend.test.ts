/** parity/recommend-cases.json: the same picks, order and reasons on every platform (iOS DeckRecommenderTests, Android DeckRecommenderTest). */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { BracketRules } from "../src/core/brackets";
import { Catalogue } from "../src/core/deckStudio/catalogue";
import { ComboIndex } from "../src/core/deckStudio/deckData";
import { DeckRecommender, NO_FILTER, type RecommendFilter } from "../src/core/deckStudio/recommend";

const root = join(__dirname, "..", "..", "..");
const read = (path: string) => JSON.parse(readFileSync(join(root, path), "utf8"));
const resource = (name: string) => read(`apps/ios/MagicMobile/Resources/${name}`);
const catalogue = Catalogue.fromJSON(read("apps/web/public/generated/catalogue.json"));
const recommender = new DeckRecommender(resource("deck-recommendations.json"), (name) => catalogue.card(name), new ComboIndex(resource("deck-combos.json")));

const rules = new BracketRules(resource("commander-brackets.json"));

describe("deck recommendations", () => {
  for (const item of read("apps/android/core/src/test/resources/parity/recommend-cases.json")) {
    it(`${item.commanders.join(" and ")}${item.deck.length ? `, ${item.deck.length} cards in` : ""}`, () => {
      const input = { commanders: item.commanders, deck: item.deck, plan: item.plan };
      const all = recommender.recommend(input);
      expect(all.slice(0, 40).map((r) => r.card.name)).toEqual(item.top);
      expect(all[0].score).toBeCloseTo(item.score, 3);
      expect(all.filter((r) => r.card.types?.includes("LAND")).slice(0, 12).map((r) => r.card.name)).toEqual(item.lands);
      expect(recommender.recommend({ ...input, popular: 0.3 }).slice(0, 24).map((r) => r.card.name)).toEqual(item.picks);
      const copies = (adds: { name: string; quantity: number }[]) => adds.map((a) => [a.name, a.quantity]);
      expect(copies(recommender.fill(input, rules, 2))).toEqual(item.fill);
      expect(copies(recommender.fill(input, rules, 4))).toEqual(item.fillHigh);
      if (item.upgrades.length) expect(recommender.upgrades(input).slice(0, 12).map((u) => [u.card.name, u.better.map((c) => c.name)])).toEqual(item.upgrades);
      expect(all.slice(0, 40).map((r) => recommender.reason(r.card, input))).toEqual(item.reasons);
    });
  }

  it("keeps to what the player asks for", () => {
    const input = { commanders: ["Krenko, Mob Boss"] };
    const ask = (filter: Partial<RecommendFilter>) => recommender.recommend(input).filter((r) => recommender.allows(r.card, { ...NO_FILTER, ...filter })).map((r) => r.card);
    expect(ask({ costs: [7] }).slice(0, 30).every((c) => c.manaValue! >= 7)).toBe(true);
    expect(ask({ text: "goblin haste" }).slice(0, 30).every((c) => /goblin/i.test(c.name + c.typeLine + c.oracleText) && /haste/i.test(c.oracleText!))).toBe(true);
    expect(ask({ wants: ["treasure"] }).slice(0, 30).every((c) => /Treasure/.test(c.oracleText!))).toBe(true);
    expect(ask({ colours: ["C"] }).slice(0, 30).every((c) => c.colorIdentity!.length === 0)).toBe(true);
    expect(ask({ gems: true }).some((c) => c.name === "Sol Ring")).toBe(false);
    expect(ask({ fresh: true }).length).toBeGreaterThan(20);
    expect(recommender.wants(input.commanders)[0].id).toBe(recommender.themes(input.commanders)[0].id);
    expect(recommender.themes(input.commanders).every((theme) => theme.label !== "")).toBe(true);
  });

  it("leaves out what it is told to, and has nothing to say without a commander", () => {
    const krenko = { commanders: ["Krenko, Mob Boss"] };
    expect(recommender.recommend({ ...krenko, excluded: new Set(["Sol Ring"]) }).some((r) => r.card.name === "Sol Ring")).toBe(false);
    expect(recommender.recommend({ commanders: [] }).every((r) => r.card.colorIdentity!.length === 0)).toBe(true);
    expect(recommender.themes(krenko.commanders).map((t) => t.id)).toContain("token");
  });
});
