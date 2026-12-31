/**
 * The table browser (supabase/migrations/20261203130000_table_browser.sql): how many players are online, and the public
 * tables and draft rooms with a seat open. A host lists its table while it waits for players; the house rules are the
 * draft's six (packDraft.ts HOUSE_RULES), left out of the packs at a draft and agreed on at a game table.
 */
import { HOUSE_RULES, type HouseRule } from "./draft/packDraft";
import { arr, get, int, type J, str } from "./json";

export type TableKind = "game" | "draft";

/** What a host says about a table, from a fixed list (iOS TableTag; the server's mm_table_publish checks it). */
export const TABLE_TAGS = [
  { id: "casual", title: "Casual" }, { id: "highPower", title: "High power" }, { id: "cedh", title: "cEDH" }, { id: "precons", title: "Precons only" },
  { id: "newPlayers", title: "New players" }, { id: "noRush", title: "No rush" }, { id: "voice", title: "Voice chat" },
] as const;
export type TableTag = (typeof TABLE_TAGS)[number]["id"];
const TAG_IDS = new Set<string>(TABLE_TAGS.map((t) => t.id));
export const tableTagTitle = (tag: TableTag) => TABLE_TAGS.find((t) => t.id === tag)?.title ?? tag;
/** One mood a table: casual, high power and cEDH rule each other out. */
const MOODS = new Set<TableTag>(["casual", "highPower", "cedh"]);
export const toggleTableTag = (tag: TableTag, tags: readonly TableTag[]): TableTag[] => {
  if (tags.includes(tag)) return tags.filter((t) => t !== tag);
  const kept = MOODS.has(tag) ? tags.filter((t) => !MOODS.has(t)) : tags;
  return TABLE_TAGS.map((t) => t.id).filter((id) => id === tag || kept.includes(id));
};

/** The deck brackets a table takes, lowest and highest; undefined is any. */
export type TableBrackets = readonly [low: number, high: number];
export const TableBrackets = {
  title: ([low, high]: TableBrackets) => (low === high ? `Bracket ${low} only` : `Brackets ${low}–${high}`),
  allows: (range: TableBrackets, bracket: number | undefined) => bracket !== undefined && bracket >= range[0] && bracket <= range[1],
  /** The range after a tap on one of the five brackets (iOS TableBrackets.tapped). */
  tapped(bracket: number, range: TableBrackets | undefined): TableBrackets | undefined {
    if (!range) return [bracket, bracket];
    const [low, high] = range;
    if (bracket < low) return [bracket, high];
    if (bracket > high) return [low, bracket];
    if (low === high) return undefined;
    if (bracket === low) return [low + 1, high];
    if (bracket === high) return [low, high - 1];
    return [bracket, bracket];
  },
};

/** What a table asks of a deck, and the deck someone would bring. */
export interface TableTerms { tags?: TableTag[]; brackets?: TableBrackets }
export interface TableDeck { bracket?: number; isPrecon: boolean }
/** Why a deck can't sit at a table, or undefined when it can. */
export const tableRefusal = (terms: TableTerms | undefined, deck: TableDeck): string | undefined => {
  if (terms?.tags?.includes("precons") && !deck.isPrecon) return tableTagTitle("precons");
  if (terms?.brackets && !TableBrackets.allows(terms.brackets, deck.bracket)) return TableBrackets.title(terms.brackets);
  return undefined;
};
export interface TableListing extends TableTerms {
  code: string; kind: TableKind; seats: number; openSeats: number; bracket?: number; rules: HouseRule[];
  /** The other players seated so far (the host not counted). */
  players?: string[];
  /** The host's commander, looked up for the table's art and never shown as words. */
  commander?: string;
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
      // A tag from a newer app is left out; the table still shows.
      const tags = (arr(get(row, "tags")) ?? []).map((t) => str(t)).filter((t): t is TableTag => t !== undefined && TAG_IDS.has(t));
      const low = int(get(row, "bracketMin")), high = int(get(row, "bracketMax")), commander = str(get(row, "commander"));
      const brackets = low !== undefined && high !== undefined && low >= 1 && low <= high && high <= 5 ? [low, high] as const : undefined;
      return [{ code, kind, host: host.slice(0, 40), seats, openSeats, rules, players,
        ...(bracket !== undefined && bracket >= 1 && bracket <= 5 ? { bracket } : {}), ...(since !== undefined && since >= 0 ? { since } : {}),
        ...(tags.length > 0 ? { tags } : {}), ...(brackets ? { brackets } : {}), ...(commander ? { commander: commander.slice(0, 141) } : {}) }];
    });
    return { online, tables };
  },
  /** mm_table_publish's arguments. */
  params(listing: TableListing): Record<string, J> {
    return { p_code: listing.code, p_kind: listing.kind, p_seats: listing.seats, p_open_seats: listing.openSeats,
      p_bracket: listing.bracket ?? null, p_rules: listing.rules, p_players: (listing.players ?? []).slice(0, 3),
      p_tags: listing.tags ?? [], p_bracket_min: listing.brackets?.[0] ?? null, p_bracket_max: listing.brackets?.[1] ?? null,
      p_commander: listing.commander?.slice(0, 141) ?? null };
  },
  same(a: TableListing | undefined, b: TableListing | undefined): boolean {
    if (!a || !b) return a === b;
    return a.code === b.code && a.kind === b.kind && a.seats === b.seats && a.openSeats === b.openSeats && a.bracket === b.bracket
      && a.rules.join(",") === b.rules.join(",") && (a.players ?? []).join("\n") === (b.players ?? []).join("\n")
      && (a.tags ?? []).join(",") === (b.tags ?? []).join(",") && (a.brackets ?? []).join("-") === (b.brackets ?? []).join("-") && a.commander === b.commander;
  },
};

/** How long a table has waited: "New", "4 min", "1 hr". */
export const waitedFor = (seconds: number) => (seconds < 60 ? "New" : seconds < 3600 ? `${Math.floor(seconds / 60)} min` : `${Math.floor(seconds / 3600)} hr`);

/** A house rule as a chip: "No extra turns". */
export const houseRuleChip = (rule: HouseRule) => {
  const title = HOUSE_RULES.find((r) => r.id === rule)?.title ?? rule;
  return `No ${title.charAt(0).toLowerCase()}${title.slice(1)}`;
};
