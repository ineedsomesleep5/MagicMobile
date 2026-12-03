/**
 * The Arena board's table worlds (docs/ARENA_WORLDS.md), as on iOS (`ArenaTableTheme` and `ArenaTableDraw` in
 * apps/ios/MagicMobile/GameBoardTheme.swift). Every game draws its table from its match ID, so a game keeps its table and
 * the draw matches the phones'. Only Quick Match's Advanced and the Custom Table pick one, for the games they start.
 * The worlds stand still here: their motion and sounds are iOS's.
 */
export const ARENA_TABLES = ["walnut", "radio-night", "utopia", "halloween", "volcano"] as const;
export type ArenaTable = (typeof ARENA_TABLES)[number];
/** The Table row's choice: one of the tables, or a draw. */
export const RANDOM_TABLE = "random";

export const TABLE_TITLES: Record<ArenaTable, string> = {
  walnut: "Walnut", "radio-night": "Radio Night", utopia: "Utopia", halloween: "Halloween", volcano: "Volcano",
};

export const isArenaTable = (value: string | undefined): value is ArenaTable => ARENA_TABLES.includes(value as ArenaTable);

/** FNV-1a over the UTF-8 bytes, 64 bits: iOS's `stableHash`. */
export function stableHash(text: string): bigint {
  let hash = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(text)) hash = ((hash ^ BigInt(byte)) * 0x100000001b3n) & 0xffffffffffffffffn;
  return hash;
}

/** This game's table: the one picked for it, else its draw. Without a match yet, the walnut. */
export function drawTable(match: string | undefined, picked?: string): ArenaTable {
  if (isArenaTable(picked)) return picked;
  if (!match) return "walnut";
  return ARENA_TABLES[Number(stableHash(match) % BigInt(ARENA_TABLES.length))];
}

/** The table's plate for a board this tall (layout.ts PLATES' `shape`). Worlds come from apps/web/scripts/world_plates.py. */
export const tablePlate = (table: ArenaTable, shape: string) => (table === "walnut" ? `/arena/table${shape}.jpg` : `/arena/world-${table}${shape}.jpg`);

/**
 * How cards and piles sit in a world's light (ArenaTableTheme.cardShadow and pileShadow): each world's sun or moon is behind
 * the player, so shadows fall away up the table. The walnut keeps the board's own lamp and shadows.
 */
export interface TableLight { cardShadow: string; shadowY: number; shadowX: number; blur: number; pileShadow: string }
export const TABLE_LIGHT: Record<Exclude<ArenaTable, "walnut">, TableLight> = {
  "radio-night": { cardShadow: "rgba(8,5,18,.85)", shadowX: 1.5, shadowY: -3, blur: 5, pileShadow: "rgba(8,5,18,.72)" },
  utopia: { cardShadow: "rgba(92,56,26,.42)", shadowX: 0.5, shadowY: -2.5, blur: 4, pileShadow: "rgba(92,56,26,.42)" },
  halloween: { cardShadow: "rgba(10,5,13,.85)", shadowX: 1, shadowY: -3, blur: 5, pileShadow: "rgba(10,5,13,.72)" },
  volcano: { cardShadow: "rgba(13,4,3,.85)", shadowX: 0, shadowY: -2.5, blur: 5, pileShadow: "rgba(13,4,3,.72)" },
};

/** A pale table: thin light controls drawn straight on it get dark glass behind them (ArenaTableTheme.isBright). */
export const isBrightTable = (table: ArenaTable) => table === "utopia";
