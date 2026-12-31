// Refreshes the news (docs/NEWS.md). A schedule calls it with the secret NEWS_REFRESH_SECRET in the x-news-secret header;
// anyone else is refused before anything is read. The apps never call it: they read mm_news().
import { type Deps, refresh, type Source } from "./refresh.ts";

const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const digest = async (value: string) => new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value)));

/** Compares digests in full, so the time taken says nothing about the secret. */
async function sameSecret(given: string, expected: string): Promise<boolean> {
  const [a, b] = await Promise.all([digest(given), digest(expected)]);
  return a.reduce((difference, byte, i) => difference | (byte ^ b[i]), 0) === 0;
}

async function database(path: string, body?: unknown): Promise<Response> {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const response = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/${path}`, {
    method: body === undefined ? "GET" : "POST",
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(8000),
  });
  if (!response.ok) throw new Error(`database answered ${response.status}: ${(await response.text()).slice(0, 200)}`);
  return response;
}

const deps: Deps = {
  fetch,
  now: () => new Date(),
  sleep: (ms) => new Promise((done) => setTimeout(done, ms)),
  sources: async () => await (await database("mm_news_sources?select=id,enabled,domains,last_ok,etag,last_modified,state&order=id")).json() as Source[],
  store: async (source, reading) => {
    await database("rpc/mm_news_store", { p_source: source, p_items: reading.items, p_etag: reading.etag,
      p_last_modified: reading.lastModified, p_state: reading.state ?? null });
  },
  fail: async (source, reason) => { await database("rpc/mm_news_fail", { p_source: source, p_error: reason }); },
};

Deno.serve(async (request) => {
  const secret = Deno.env.get("NEWS_REFRESH_SECRET") ?? "";
  if (secret.length < 32) return reply(503, { code: "news_not_configured" });
  if (!await sameSecret(request.headers.get("x-news-secret") ?? "", secret)) return reply(401, { code: "not_allowed" });
  if (request.method !== "POST") return reply(405, { code: "method_not_allowed" });
  try {
    return reply(200, { sources: await refresh(deps) });
  } catch (error) {
    console.error("news-refresh", error);
    return reply(500, { code: "refresh_failed" });
  }
});
