import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { AppConfig } from "../src/core/appConfig";
import { deckStyles, ending, factsReport, GameWatch } from "../src/core/gameFacts";
import type { GameSnapshot } from "../src/core/models";
import type { MatchRecord } from "../src/core/playerRecord";

const root = join(fileURLToPath(new URL(".", import.meta.url)), "../../..");
// eslint-disable-next-line @typescript-eslint/no-explicit-any
const cases: any = JSON.parse(readFileSync(join(root, "apps/android/core/src/test/resources/parity/game-facts-cases.json"), "utf8"));

describe("A finished game's facts (parity/game-facts-cases.json)", () => {
  it("knows how games end", () => {
    for (const item of cases.endings) expect(ending(item) ?? null, item.name).toBe(item.expect);
  });

  it("watches who goes first and the hands", () => {
    for (const item of cases.watch) {
      const watch = new GameWatch();
      for (const note of item.notes) watch.note(note.game, note.turn, note.viewerActive, note.hand);
      expect([watch.wentFirst ?? null, watch.mulligans ?? null], item.name).toEqual([item.wentFirst, item.mulligans]);
    }
  });

  const player = (playerId: string, more: object) => ({ playerId, life: 40, poison: 0, commanderTax: 0, zones: { library: [], hand: [], battlefield: [], graveyard: [], exile: [], command: [], stack: [], libraryCount: 50 }, ...more });
  const snapshot = (more: object) => ({ id: "g", phase: "combat", step: "Combat Damage", turn: 9, log: [], viewerPlayerId: "me", ...more }) as unknown as GameSnapshot;

  it("reads the last snapshot from both sides", () => {
    const watch = new GameWatch();
    watch.see(snapshot({ turn: 1, activePlayerId: "ai", players: [], promptEnvelopeV2: { id: "p1", message: "Mulligan to 6 cards?", confirmation: {} } }));
    const players = [player("me", { life: 12 }), player("ai", { life: 9, commanders: [{ id: "c", ownerPlayerId: "ai", damageToPlayers: { me: 22 } }] })];
    expect(watch.facts(snapshot({ players }), "loss")).toEqual({ ended: "commander", wentFirst: false, mulligans: 0, life: 12, foeLife: 9 });
    expect(watch.facts(snapshot({ players: [players[0], player("ai", { life: -2 })] }), "win")).toMatchObject({ ended: "combat", foeLife: -2 });
    // Another game's watch says nothing here, and a pod keeps only your own life.
    expect(new GameWatch().facts(snapshot({ players: [...players, player("ai2", {})] }), "win")).toEqual({ life: 12 });
  });

  it("sends known names only, and nothing without facts", () => {
    const match: MatchRecord = { id: "m", date: 0, mode: "quick", opponents: [{ name: "Grave Danger", isAI: true }], aiSkill: 3, deckID: "d", deckName: "Secret name", commander: "Krenko, Mob Boss",
      colors: ["R"], deckBracket: 3, outcome: "loss", turns: 12, durationSeconds: 300 };
    expect(factsReport(match)).toBeUndefined();
    const report = factsReport({ ...match, facts: { level: "easy", ended: "drain", life: 0, style: { creatures: 30, tokens: 4, gear: 1, cheap: 20, counterspells: 0 } } })!;
    expect(report.p_facts).toEqual({ opponents: 1, person: false, bracket: 3, turns: 12, seconds: 300, commander: "Krenko, Mob Boss", aiSkill: 3, level: "easy", ended: "drain", life: 0,
      creatures: 30, tokens: 4, gear: 1, cheap: 20, counterspells: 0 });
    expect(JSON.stringify(report)).not.toContain("Secret name");
    expect(JSON.stringify(report).length).toBeLessThan(500);
  });

  it("keeps a deck's style until the deck changes", () => {
    const store = new Map<string, string>();
    const shelf = { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => { store.set(k, v); } };
    const deck = { entries: [{ name: "Forest", quantity: 30, section: "deck" }] }, style = { creatures: 1, tokens: 2, gear: 3, cheap: 4, counterspells: 5 };
    deckStyles.keep(deck, style, shelf);
    expect(deckStyles.kept(deck, shelf)).toEqual(style);
    expect(deckStyles.kept({ entries: [{ name: "Forest", quantity: 31, section: "deck" }] }, shelf)).toBeUndefined();
  });

  it("takes Quick Match's levels from the server", () => {
    expect(AppConfig.parse({ quickMatch: { easy: { power: 3.5, skill: 2 }, hard: { power: 40, skill: 5 }, medium: "no" } })?.quickMatch).toEqual({ easy: { power: 3.5, skill: 2 } });
    expect(AppConfig.parse({})?.quickMatch).toBeUndefined();
  });
});
