// One pass over the news sources (docs/NEWS.md): each is read, checked and stored on its own, so one that fails leaves the
// others and its own last good items alone. The network, the database and the clock come in from index.ts or a test.
import { type CardList, cardListChange, commanderItems, headlineItems, type Item, type ListKind, listRows, MAX_FEED_CHARS, parseFeed, setItems } from "./news.ts";

export const USER_AGENT = "MagicMobile/1.0 (news)";
const TIMEOUT_MS = 8000;
/** Scryfall asks for at most two searches a second; every call to it waits this long after the one before. */
export const SCRYFALL_GAP_MS = 600;
const MAX_PAGES = 4;
const MAX_JSON_BYTES = 8_000_000;
const HOUR = 60 * 60 * 1000;

export type Source = {
  id: string; enabled: boolean; domains: string[]; last_ok: string | null; etag: string | null; last_modified: string | null;
  state: CardList | null;
};
type Marks = { etag: string | null; lastModified: string | null };
type Reading = Marks & { items: Item[]; state?: CardList };
export type Deps = {
  fetch: typeof fetch;
  now: () => Date;
  sleep: (ms: number) => Promise<void>;
  sources: () => Promise<Source[]>;
  store: (source: string, reading: Reading) => Promise<void>;
  fail: (source: string, reason: string) => Promise<void>;
};
type Answer = Marks & { status: number; body: string };
type Get = (url: string, accept: string, marks?: Marks) => Promise<Answer>;
type Reader = { everyHours: number; scryfall: boolean; read: (source: Source, get: Get, now: Date) => Promise<Reading | "unchanged"> };

const JSON_TYPE = "application/json";
const SEARCH = "https://api.scryfall.com/cards/search?unique=cards&order=name&q=";

async function search(query: string, source: Source, get: Get): Promise<(Marks & { cards: Record<string, unknown>[] }) | "unchanged"> {
  const cards: Record<string, unknown>[] = [];
  let marks: Marks = { etag: null, lastModified: null };
  for (let page = 1; page <= MAX_PAGES; page++) {
    const answer = await get(`${SEARCH}${encodeURIComponent(query)}&page=${page}`, JSON_TYPE,
      page === 1 ? { etag: source.etag, lastModified: source.last_modified } : undefined);
    if (answer.status === 304) return "unchanged";
    const json = JSON.parse(answer.body);
    // Scryfall's word for "no cards match".
    if (answer.status === 404 && json?.object === "error" && json?.code === "not_found" && page === 1) return { cards: [], ...marks };
    if (answer.status !== 200) throw new Error(`answered ${answer.status}`);
    cards.push(...listRows(json));
    if (json.has_more !== true) {
      // The mark covers one page only, so a longer list is always read again.
      if (page === 1) marks = { etag: answer.etag, lastModified: answer.lastModified };
      return { cards, ...marks };
    }
  }
  throw new Error("too many pages");
}

const cardList = (kind: ListKind, query: string): Reader => ({
  everyHours: 20, scryfall: true,
  async read(source, get, now) {
    // Without a remembered list there is nothing to compare, so ask for the whole answer.
    const found = await search(query, source.state ? source : { ...source, etag: null, last_modified: null }, get);
    if (found === "unchanged") return found;
    return { ...cardListChange(kind, source.state, found.cards, now), etag: found.etag, lastModified: found.lastModified };
  },
});

const headlines = (url: string): Reader => ({
  everyHours: 5, scryfall: false,
  async read(source, get, now) {
    const answer = await get(url, "application/rss+xml, application/atom+xml, application/xml;q=0.9",
      { etag: source.etag, lastModified: source.last_modified });
    if (answer.status === 304) return "unchanged";
    if (answer.status !== 200) throw new Error(`answered ${answer.status}`);
    return { items: headlineItems(parseFeed(answer.body), source.id, source.domains, now), etag: answer.etag, lastModified: answer.lastModified };
  },
});

export const READERS: Record<string, Reader> = {
  "scryfall-sets": {
    everyHours: 20, scryfall: true,
    async read(source, get, now) {
      const answer = await get("https://api.scryfall.com/sets", JSON_TYPE, { etag: source.etag, lastModified: source.last_modified });
      if (answer.status === 304) return "unchanged";
      if (answer.status !== 200) throw new Error(`answered ${answer.status}`);
      return { items: setItems(JSON.parse(answer.body), now), etag: answer.etag, lastModified: answer.lastModified };
    },
  },
  "scryfall-commanders": {
    everyHours: 20, scryfall: true,
    async read(source, get, now) {
      const found = await search(`is:commander game:paper is:firstprinting date>=${now.toISOString().slice(0, 10)}`, source, get);
      if (found === "unchanged") return found;
      return { items: commanderItems(found.cards, now), etag: found.etag, lastModified: found.lastModified };
    },
  },
  "scryfall-bans": cardList("bans", "banned:commander"),
  "scryfall-game-changers": cardList("game-changers", "is:gamechanger"),
  // Both are off in mm_news_sources until the site has agreed.
  "edhrec": headlines("https://edhrec.com/articles/feed"),
  "mtggoldfish": headlines("https://www.mtggoldfish.com/feed"),
  // DISABLED: "youtube" has no reader. It needs a YouTube Data API key, which doesn't exist yet (docs/NEWS.md).
};

/** A body of at most `limit` bytes. */
async function readBody(response: Response, limit: number): Promise<string> {
  if (!response.body) return "";
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let size = 0;
  let body = "";
  while (true) {
    const { done, value } = await reader.read();
    if (done) return body + decoder.decode();
    size += value.byteLength;
    if (size > limit) {
      await reader.cancel();
      throw new Error("answer too large");
    }
    body += decoder.decode(value, { stream: true });
  }
}

/** What happened to each source: "stored 8", "unchanged", "off", "recent", "no reader" or "failed: why". */
export async function refresh(deps: Deps): Promise<Record<string, string>> {
  const report: Record<string, string> = {};
  let scryfallCalls = 0;
  let scryfallBusy = false;

  const getter = (reader: Reader): Get => async (url, accept, marks) => {
    if (reader.scryfall) {
      if (scryfallBusy) throw new Error("Scryfall asked us to wait");
      if (scryfallCalls++) await deps.sleep(SCRYFALL_GAP_MS);
    }
    const headers: Record<string, string> = { "User-Agent": USER_AGENT, Accept: accept };
    if (marks?.etag) headers["If-None-Match"] = marks.etag;
    if (marks?.lastModified) headers["If-Modified-Since"] = marks.lastModified;
    // A feed that moves is a failed read: no request ever goes to an address that isn't written above.
    const response = await deps.fetch(url, { headers, redirect: "manual", signal: AbortSignal.timeout(TIMEOUT_MS) });
    if (reader.scryfall && response.status === 429) scryfallBusy = true;
    const mark = (name: string) => response.headers.get(name)?.slice(0, 300) ?? null;
    return { status: response.status, body: await readBody(response, reader.scryfall ? MAX_JSON_BYTES : MAX_FEED_CHARS),
      etag: mark("etag"), lastModified: mark("last-modified") };
  };

  for (const source of await deps.sources()) {
    const reader = Object.hasOwn(READERS, source.id) ? READERS[source.id] : undefined;
    const now = deps.now();
    if (!source.enabled) { report[source.id] = "off"; continue; }
    if (!reader) { report[source.id] = "no reader"; continue; }
    if (source.last_ok && now.getTime() - Date.parse(source.last_ok) < reader.everyHours * HOUR) { report[source.id] = "recent"; continue; }
    try {
      const reading = await reader.read(source, getter(reader), now);
      await deps.store(source.id, reading === "unchanged" ? { items: [], etag: source.etag, lastModified: source.last_modified } : reading);
      report[source.id] = reading === "unchanged" ? "unchanged" : `stored ${reading.items.length}`;
    } catch (error) {
      const reason = error instanceof Error ? error.message : String(error);
      report[source.id] = `failed: ${reason}`;
      await deps.fail(source.id, reason).catch(() => {});
    }
  }
  return report;
}
