/** The table worlds: each game draws the same table the phones would, a pick holds for its game, and every plate exists. */
import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { PLATES } from "../src/ui/arena/layout";
import { ARENA_TABLES, drawTable, stableHash, tablePlate } from "../src/ui/arena/tables";

describe("Arena tables", () => {
  it("hashes as iOS's stableHash (FNV-1a, 64 bits)", () => {
    expect(stableHash("")).toBe(0xcbf29ce484222325n);
    expect(stableHash("a")).toBe(0xaf63dc4c8601ec8cn);
    expect(stableHash("foobar")).toBe(0x85944171f73967e8n);
  });

  it("draws every table about as often from the engine's match IDs", () => {
    const counts = new Map<string, number>();
    for (let i = 0; i < 5000; i++) {
      const table = drawTable(crypto.randomUUID());
      counts.set(table, (counts.get(table) ?? 0) + 1);
    }
    for (const table of ARENA_TABLES) expect(counts.get(table) ?? 0).toBeGreaterThan(850);
  });

  it("keeps a game's table, honours a pick and starts on the walnut", () => {
    const match = "6f1c2a64-1d9e-4c55-9d0b-5c7d2b8f0e11";
    expect(drawTable(match)).toBe(drawTable(match));
    expect(drawTable(match, "volcano")).toBe("volcano");
    expect(drawTable(match, "random")).toBe(drawTable(match));
    expect(drawTable(undefined)).toBe("walnut");
  });

  it("has a plate for every table at every window shape", () => {
    for (const table of ARENA_TABLES) {
      for (const { shape } of PLATES) expect(existsSync(resolve(__dirname, "../public", `.${tablePlate(table, shape)}`)), `${table}${shape}`).toBe(true);
    }
  });
});
