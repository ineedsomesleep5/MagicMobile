// Turns what the news sources send into items (docs/NEWS.md). Pure functions: no network, no clock, no database, so
// supabase/tests/news.test.mjs runs them in Node. Everything a site sends is untrusted: only a cleaned title, a checked link
// and a checked date leave this file.

export type Item = {
  id: string;
  kind: "set" | "commander" | "bans" | "game-changers" | "headline";
  title: string;
  url: string | null;
  publishedAt: string;
  expiresAt: string;
  cardName?: string;
  artist?: string;
  setCode?: string;
};
export type FeedEntry = { title: string; link: string; date: string };
/** One card list as it was last read: oracle id → name, so a renamed card is not a change. */
export type CardList = { cards: Record<string, string> };

const DAY = 24 * 60 * 60 * 1000;
export const KEEP_DAYS = 14;
export const MAX_TITLE = 140;
export const MAX_FEED_CHARS = 2_000_000;
const MAX_HEADLINES = 20;
const MAX_ENTRIES = 200;
const MAX_DEPTH = 64;
const MAX_FIELD = 4000;

// Text

const NAMED: Record<string, string> = {
  amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", hellip: "…", mdash: "—", ndash: "–", lsquo: "‘", rsquo: "’",
  ldquo: "“", rdquo: "”", bull: "•", middot: "·", eacute: "é", trade: "™", reg: "®", copy: "©",
};

function decodeEntities(text: string): string {
  return text.replace(/&(?:#(\d{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z]{2,8}));/g, (whole, decimal, hex, name) => {
    if (name) return Object.hasOwn(NAMED, name) ? NAMED[name] : whole;
    const code = decimal ? parseInt(decimal, 10) : parseInt(hex, 16);
    return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : "";
  });
}

/** Control, invisible and text-direction characters, and halves of a character that Postgres would refuse. */
const dropInvisible = (text: string) => text.replace(/[\t\n\r\u2028\u2029]/g, " ").replace(/[\p{Cc}\p{Cf}\p{Cs}\p{Co}]/gu, "");

const stripTags = (text: string) =>
  text.replace(/<(script|style)\b[\s\S]*?(?:<\/\1\s*>|$)/gi, " ")
    .replace(/<!--[\s\S]*?(?:-->|$)/g, "")
    .replace(/<\/?(?:br|p|div|li)\b[^>]*>?/gi, " ")
    .replace(/<[/!?]?[a-zA-Z][^>]*>?/g, "");

/** A plain title of at most 140 characters; empty when nothing readable is left. */
export function cleanTitle(raw: string): string {
  let text = raw.slice(0, MAX_FIELD);
  // Feeds escape their HTML once or twice, so markup can appear only after decoding.
  for (let round = 0; round < 3; round++) {
    const next = decodeEntities(stripTags(dropInvisible(text)));
    if (next === text) break;
    text = next;
  }
  text = stripTags(dropInvisible(text)).replace(/\s+/g, " ").trim();
  return cut(text);
}

function cut(text: string): string {
  const letters = Array.from(text);
  if (letters.length <= MAX_TITLE) return text;
  const head = letters.slice(0, MAX_TITLE - 1).join("");
  const space = head.lastIndexOf(" ");
  return (space > MAX_TITLE / 2 ? head.slice(0, space) : head).replace(/[\s,;:–—-]+$/, "") + "…";
}

/** The link as stored, or null: https only, on one of the source's domains, without tracking or a fragment. */
export function cleanLink(raw: string, domains: string[]): string | null {
  const text = raw.trim();
  if (!text || text.length > 2000) return null;
  let url: URL;
  try { url = new URL(text); } catch { return null; }
  if (url.protocol !== "https:" || url.username || url.password || url.port) return null;
  if (!domains.some((domain) => url.hostname === domain || url.hostname.endsWith("." + domain))) return null;
  url.hash = "";
  for (const key of [...url.searchParams.keys()]) if (key.toLowerCase().startsWith("utm_")) url.searchParams.delete(key);
  return url.href.length <= 500 ? url.href : null;
}

/** FNV-1a, 64 bits: the same link always makes the same id. */
export function shortHash(text: string): string {
  let hash = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(text)) hash = BigInt.asUintN(64, (hash ^ BigInt(byte)) * 0x100000001b3n);
  return hash.toString(16).padStart(16, "0");
}

// Feeds

/** Shop, price and finance posts: not news about playing. */
const SALES = new RegExp([
  "\\bsales?\\b", "\\d ?% ?off\\b", "\\bdiscounts?\\b", "\\bdeals\\b", "\\bdeal of the\\b", "\\bcoupons?\\b", "\\bpromo codes?\\b",
  "\\bblack friday\\b", "\\bcyber monday\\b", "\\bpre-?orders?\\b", "\\bbuy ?lists?\\b", "\\bbuy ?outs?\\b", "\\bprices\\b",
  "\\bprice (?:spikes?|drops?|watch|guide|increases?|trends?|check|history)\\b", "\\bfinanc(?:e|es|ial)\\b",
  "\\binvest(?:ing|ments?|ors?)?\\b", "\\bspecs?\\b", "\\bspeculat\\w*", "\\bmarket watch\\b", "\\bmovers and shakers\\b",
  "\\bsponsored\\b", "\\bgiveaways?\\b", "\\bcards to buy\\b", "\\bworth buying\\b",
].join("|"), "i");
export const isSalesPost = (title: string) => SALES.test(title);

function attribute(tag: string, name: string): string | undefined {
  const match = new RegExp(`\\s${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`, "i").exec(tag);
  return match ? decodeEntities(match[1] ?? match[2]) : undefined;
}

/** The end of the tag that starts at `start`, past any ">" inside quotes; -1 when it never ends. */
function tagEnd(xml: string, start: number): number {
  let quote = "";
  for (let i = start + 1; i < xml.length; i++) {
    const c = xml[i];
    if (quote) { if (c === quote) quote = ""; } else if (c === '"' || c === "'") quote = c;
    else if (c === ">") return i;
  }
  return -1;
}

type Field = "title" | "link" | "published" | "updated";
const FIELDS: Record<string, Field> = {
  title: "title", link: "link", pubdate: "published", published: "published", "dc:date": "published", updated: "updated",
};

/**
 * The entries of an RSS or Atom feed: title, link and date as sent, still unchecked. Reads forward once, expands no
 * declared entities and loads nothing. A broken feed gives the entries that are whole; something that isn't a feed throws,
 * so an error page counts as a failed read and not as "no news".
 */
export function parseFeed(xml: string): FeedEntry[] {
  if (xml.length > MAX_FEED_CHARS) throw new Error("feed too large");
  const entries: FeedEntry[] = [];
  const stack: string[] = [];
  let isFeed = false;
  let entry: Partial<Record<Field, string>> | null = null;
  let entryDepth = 0; // the entry's own place in the stack
  let field: Field | null = null;
  const add = (text: string) => {
    if (entry && field && stack.length >= entryDepth + 2) entry[field] = ((entry[field] ?? "") + text).slice(0, MAX_FIELD);
  };
  let i = 0;
  while (i < xml.length && entries.length < MAX_ENTRIES) {
    const open = xml.indexOf("<", i);
    if (field) add(decodeEntities(xml.slice(i, open < 0 ? xml.length : Math.min(open, i + MAX_FIELD))));
    if (open < 0) break;
    const skip = xml.startsWith("<!--", open) ? "-->" : xml.startsWith("<![CDATA[", open) ? "]]>" : xml.startsWith("<?", open) ? "?>" : "";
    if (skip) {
      const end = xml.indexOf(skip, open + 2);
      if (end < 0) break;
      if (skip === "]]>" && field) add(xml.slice(open + 9, Math.min(end, open + 9 + MAX_FIELD)));
      i = end + skip.length;
      continue;
    }
    const end = tagEnd(xml, open);
    if (end < 0) break;
    i = end + 1;
    if (xml[open + 1] === "!") continue;
    if (xml[open + 1] === "/") {
      const at = stack.lastIndexOf(xml.slice(open + 2, Math.min(end, open + 100)).trim().toLowerCase());
      if (at < 0) continue;
      if (entry && at <= entryDepth) {
        if (at === entryDepth) entries.push({ title: entry.title ?? "", link: entry.link ?? "", date: entry.published ?? entry.updated ?? "" });
        entry = null;
      }
      stack.length = at;
      if (!entry || stack.length <= entryDepth + 1) field = null;
      continue;
    }
    const tag = xml.slice(open, Math.min(end, open + MAX_FIELD));
    const name = /^<([^\s/>]{1,60})/.exec(tag)?.[1].toLowerCase();
    if (!name) continue;
    if (stack.length === 0 && (name === "rss" || name === "feed" || name === "rdf:rdf")) isFeed = true;
    if (!isFeed) throw new Error("not a feed");
    const isEntry = name === "item" || name === "entry";
    if (isEntry) {
      if (entry) stack.length = entryDepth; // the one before never closed: drop it
      entry = {};
      entryDepth = stack.length;
      field = null;
    } else if (entry && stack.length === entryDepth + 1) {
      const wanted: Field | null = Object.hasOwn(FIELDS, name) ? FIELDS[name] : null;
      field = wanted && entry[wanted] === undefined ? wanted : null;
      if (field === "link") {
        const href = attribute(tag, "href");
        if (href !== undefined) {
          if ((attribute(tag, "rel") ?? "alternate") === "alternate") entry.link = href;
          field = null;
        }
      }
    }
    if (xml[end - 1] === "/") {
      if (isEntry) entry = null;
      if (!entry || stack.length === entryDepth + 1) field = null;
    } else {
      stack.push(name);
      if (stack.length > MAX_DEPTH) throw new Error("feed nested too deeply");
    }
  }
  if (!isFeed) throw new Error("not a feed");
  return entries;
}

/** Headlines worth keeping, newest first: a title, an allowed link, a date in the last 14 days, no shop posts, each link once. */
export function headlineItems(entries: FeedEntry[], source: string, domains: string[], now: Date): Item[] {
  const seen = new Set<string>();
  const items: Item[] = [];
  for (const entry of entries) {
    const title = cleanTitle(entry.title);
    const url = cleanLink(entry.link, domains);
    const time = Date.parse(entry.date.trim());
    if (!title || !url || Number.isNaN(time) || seen.has(url) || isSalesPost(title)) continue;
    // A day of grace for clocks and time zones; anything later is a wrong date.
    if (time > now.getTime() + DAY || time <= now.getTime() - KEEP_DAYS * DAY) continue;
    seen.add(url);
    const published = Math.min(time, now.getTime());
    items.push({ id: `${source}:${shortHash(url)}`, kind: "headline", title, url, publishedAt: iso(published),
      expiresAt: iso(published + KEEP_DAYS * DAY) });
  }
  return items.sort((a, b) => b.publishedAt.localeCompare(a.publishedAt)).slice(0, MAX_HEADLINES);
}

// Scryfall

type Json = Record<string, unknown>;
const iso = (time: number) => new Date(time).toISOString();
const text = (value: unknown) => (typeof value === "string" ? value : "");
const isDay = (value: string) => /^\d{4}-\d\d-\d\d$/.test(value) && iso(Date.parse(value) || 0).startsWith(value);
const isSetCode = (value: string) => /^[a-z0-9]{2,8}$/.test(value);

/** The rows of a Scryfall list; anything else is a failed read. */
export function listRows(json: unknown): Json[] {
  const data = (json as Json | null)?.data;
  if (!Array.isArray(data)) throw new Error("not a Scryfall list");
  return data.filter((row) => row !== null && typeof row === "object");
}

const COUNTED_SETS = new Set(["expansion", "commander", "core", "masters", "draft_innovation", "eternal"]);

/** Paper sets still to come, each once: a Commander set that comes with a bigger set is part of it. */
export function setItems(json: unknown, now: Date): Item[] {
  const today = iso(now.getTime()).slice(0, 10);
  const coming = listRows(json).filter((set) =>
    COUNTED_SETS.has(text(set.set_type)) && set.digital !== true && isSetCode(text(set.code)) && isDay(text(set.released_at)) &&
    text(set.released_at) >= today);
  const codes = new Set(coming.map((set) => text(set.code)));
  return coming.filter((set) => !codes.has(text(set.parent_set_code))).flatMap((set) => {
    const title = cleanTitle(text(set.name));
    const release = Date.parse(text(set.released_at));
    return title ? [{ id: `set:${text(set.code)}`, kind: "set" as const, title, url: cleanLink(text(set.scryfall_uri), ["scryfall.com"]),
      publishedAt: iso(release), expiresAt: iso(release + 2 * DAY), setCode: text(set.code) }] : [];
  }).sort((a, b) => a.publishedAt.localeCompare(b.publishedAt));
}

function cardFields(card: Json) {
  const front = (Array.isArray(card.card_faces) ? card.card_faces[0] : null) as Json | null;
  const whole = cleanTitle(text(card.name));
  return {
    oracleId: text(card.oracle_id) || text(front?.oracle_id),
    // Both halves of a split card are its name; other two-sided cards go by their front.
    name: card.layout === "split" ? whole : whole.split(" // ")[0],
    artist: Array.from(cleanTitle(text(front?.artist) || text(card.artist))).slice(0, 120).join(""),
    url: cleanLink(text(card.scryfall_uri), ["scryfall.com"]),
    setCode: isSetCode(text(card.set)) ? text(card.set) : undefined,
  };
}

/**
 * New commanders in sets still to come. Scryfall calls every card not_legal until its release day, so a card counts as legal
 * when nothing about it says otherwise. The database keeps the day an id was first seen.
 */
export function commanderItems(cards: Json[], now: Date): Item[] {
  const seen = new Set<string>();
  const items: Item[] = [];
  for (const card of cards) {
    const { oracleId, name, artist, url, setCode } = cardFields(card);
    const legality = text((card.legalities as Json | undefined)?.commander);
    if (!/^[0-9a-f-]{36}$/.test(oracleId) || !name || seen.has(oracleId) || legality === "banned" || card.digital === true) continue;
    if (card.security_stamp === "acorn" || card.border_color === "silver" || card.border_color === "gold") continue;
    if (["funny", "memorabilia", "token", "minigame", "alchemy"].includes(text(card.set_type))) continue;
    seen.add(oracleId);
    items.push({ id: `commander:${oracleId}`, kind: "commander", title: cut(`New commander: ${name}`), url, publishedAt: iso(now.getTime()),
      expiresAt: iso(now.getTime() + KEEP_DAYS * DAY), cardName: name, artist: artist || undefined, setCode });
  }
  return items;
}

export type ListKind = "bans" | "game-changers";
const LIST_TEXT = {
  "bans": { added: "Banned in Commander", removed: "Unbanned in Commander", query: "banned:commander" },
  "game-changers": { added: "New Game Changers", removed: "No longer Game Changers", query: "is:gamechanger" },
};

/**
 * What changed in a card list since it was last read. The first read only remembers the list. A list that lost or gained half
 * its cards at once is more likely a broken answer, so it throws and the old list stays (docs/NEWS.md says how to accept it).
 */
export function cardListChange(kind: ListKind, before: CardList | null, cards: Json[], now: Date): { state: CardList; items: Item[] } {
  const rows = new Map(cards.map(cardFields).filter((card) => card.oracleId && card.name).map((card) => [card.oracleId, card]));
  if (!rows.size) throw new Error("empty card list");
  const state: CardList = { cards: Object.fromEntries([...rows].map(([id, card]) => [id, card.name])) };
  const old = before?.cards;
  if (!old || typeof old !== "object" || !Object.keys(old).length) return { state, items: [] };
  const added = [...rows.keys()].filter((id) => !Object.hasOwn(old, id));
  const removed = Object.keys(old).filter((id) => !rows.has(id));
  if (Math.max(added.length, removed.length) * 2 > Object.keys(old).length) {
    throw new Error(`implausible change: ${added.length} added, ${removed.length} removed`);
  }
  const day = iso(now.getTime()).slice(0, 10);
  const item = (side: "added" | "removed", ids: string[], names: string[]): Item[] => {
    if (!ids.length) return [];
    const card = ids.length === 1 ? rows.get(ids[0]) : undefined;
    return [{
      id: `${kind}:${side}:${day}:${shortHash([...ids].sort().join())}`, kind, title: nameList(LIST_TEXT[kind][side], names),
      url: card?.url ?? `https://scryfall.com/search?q=${encodeURIComponent(LIST_TEXT[kind].query)}`,
      publishedAt: iso(now.getTime()), expiresAt: iso(now.getTime() + KEEP_DAYS * DAY),
      cardName: names[0], artist: rows.get(ids[0])?.artist || undefined,
    }];
  };
  return { state, items: [...item("added", added, added.map((id) => state.cards[id])), ...item("removed", removed, removed.map((id) => old[id]))] };
}

/** "Banned in Commander: A, B and 3 more", with as many names as fit. */
function nameList(label: string, names: string[]): string {
  for (let shown = names.length; shown > 0; shown--) {
    const rest = names.length - shown;
    const line = `${label}: ${names.slice(0, shown).join(", ")}${rest ? ` and ${rest} more` : ""}`;
    if (Array.from(line).length <= MAX_TITLE) return line;
  }
  return cut(`${label}: ${names[0]}`);
}
