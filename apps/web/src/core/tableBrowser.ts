/**
 * The table browser (supabase/migrations/20261203130000_table_browser.sql): how many players are online, and the public
 * tables and draft rooms with a seat open. A host lists its table while it waits for players; the house rules are the
 * draft's six (packDraft.ts HOUSE_RULES), left out of the packs at a draft and agreed on at a game table.
 */
import { HOUSE_RULES, type HouseRule } from "./draft/packDraft";
import { arr, get, int, type J, str } from "./json";

export type TableKind = "game" | "draft";
export interface TableListing {
  code: string; kind: TableKind; seats: number; openSeats: number; bracket?: number; rules: HouseRule[];
  /** The other players seated so far (the host not counted). */
  players?: string[];
}
export interface PublicTable extends TableListing {
  host: string;
  /** Seconds since the table was first listed. */
  since?: number;
}
export interface Lobby { online: number; tables: PublicTable[] }

const RULE_IDS = new Set<string>(HOUSE_RULES.map((r) => r.id));
const CODE = /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/;

export const Lobby = {
  /** mm_lobby's reply, row by row: a row that doesn't read is left out. */
  parse(json: J | undefined): Lobby | undefined {
    const online = int(get(json, "online"));
    const rows = arr(get(json, "tables"));
    if (online === undefined || online < 0 || !rows) return undefined;
    const tables = rows.flatMap((row): PublicTable[] => {
      const code = str(get(row, "code")), kind = str(get(row, "kind")), host = str(get(row, "host"));
      const seats = int(get(row, "seats")), openSeats = int(get(row, "openSeats")), bracket = int(get(row, "bracket"));
      if (!code || !CODE.test(code) || (kind !== "game" && kind !== "draft") || !host || seats === undefined || seats < 2 || seats > 4
        || openSeats === undefined || openSeats < 1 || openSeats >= seats) return [];
      const rules = (arr(get(row, "rules")) ?? []).map((r) => str(r)).filter((r): r is HouseRule => r !== undefined && RULE_IDS.has(r));
      const players = (arr(get(row, "players")) ?? []).map((n) => str(n)).filter((n): n is string => n !== undefined && n.length > 0)
        .slice(0, seats - openSeats - 1).map((n) => n.slice(0, 40));
      const since = int(get(row, "since"));
      return [{ code, kind, host: host.slice(0, 40), seats, openSeats, rules, players,
        ...(bracket !== undefined && bracket >= 1 && bracket <= 5 ? { bracket } : {}), ...(since !== undefined && since >= 0 ? { since } : {}) }];
    });
    return { online, tables };
  },
  /** mm_table_publish's arguments. */
  params(listing: TableListing): Record<string, J> {
    return { p_code: listing.code, p_kind: listing.kind, p_seats: listing.seats, p_open_seats: listing.openSeats,
      p_bracket: listing.bracket ?? null, p_rules: listing.rules, p_players: (listing.players ?? []).slice(0, 3) };
  },
  same(a: TableListing | undefined, b: TableListing | undefined): boolean {
    if (!a || !b) return a === b;
    return a.code === b.code && a.kind === b.kind && a.seats === b.seats && a.openSeats === b.openSeats && a.bracket === b.bracket
      && a.rules.join(",") === b.rules.join(",") && (a.players ?? []).join("\n") === (b.players ?? []).join("\n");
  },
};

/** How long a table has waited: "New", "4 min", "1 hr". */
export const waitedFor = (seconds: number) => (seconds < 60 ? "New" : seconds < 3600 ? `${Math.floor(seconds / 60)} min` : `${Math.floor(seconds / 3600)} hr`);

/** A house rule as a chip: "No extra turns". */
export const houseRuleChip = (rule: HouseRule) => {
  const title = HOUSE_RULES.find((r) => r.id === rule)?.title ?? rule;
  return `No ${title.charAt(0).toLowerCase()}${title.slice(1)}`;
};
