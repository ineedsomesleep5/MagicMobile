/**
 * The public deck pages: /decks/ and /decks/<slug>/ for every deck the browser game lets you play (the five precons and
 * the included bracket decks). Each shows the deck by card type with a curve, and "Play it now" opens the browser game with
 * that deck chosen (`?deck=precon:…` or `?deck=included:…`, read in apps/web MenuShell).
 *
 *   node apps/site/scripts/build-decks.mjs
 *
 * Reads apps/web/public/generated (made by apps/web/scripts/prepare_data.py) and writes apps/site/decks/, which Vite builds
 * as pages (vite.config.ts), with /cards/: which Commander cards the game plays (public/card-support.json, written by
 * scripts/decks/build_deck_data.py). Commander art and its artist come from Scryfall once and are kept in scripts/deck-art.json, so
 * a rebuild asks Scryfall only about new commanders. Run it again after the decks change and commit what it writes.
 */
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const site = join(here, "..");
const generated = join(site, "../web/public/generated");
const out = join(site, "decks");
const artFile = join(here, "deck-art.json");
const WEB = "https://magicmobile-web.vercel.app";
const SITE = "https://magicmobile-downloads.vercel.app";
const BRACKETS = { 1: "Exhibition", 2: "Battlecruiser", 3: "Clash", 4: "High-Power", 5: "Unlimited" };
const COLOUR_NAMES = { W: "white", U: "blue", B: "black", R: "red", G: "green" };

const read = (file) => JSON.parse(readFileSync(join(generated, file), "utf8"));
const precons = read("precons.json").decks;
const included = read("ai-decks.json").decks;
const official = existsSync(join(generated, "official-precons.json")) ? read("official-precons.json").decks : [];
const catalogue = read("catalogue.json");

// name -> [typeLine, manaValue]; split and double-faced cards answer to their front face too.
const cards = new Map();
for (const row of catalogue.cards) cards.set(row[0], { type: row[1], mv: Number(row[4]) || 0 });
for (const [full, front] of Object.entries(catalogue.aliases)) if (cards.has(front) && !cards.has(full)) cards.set(full, cards.get(front));
const card = (name) => cards.get(name) ?? cards.get(name.split(" // ")[0]) ?? { type: "", mv: 0 };

const slug = (text) => text.toLowerCase().normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const esc = (text) => String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const decks = [
  ...precons.map((d) => ({ ...d, group: "precons", bracket: 2, selection: `precon:${d.id}`,
    commander: d.entries.find((e) => e.section.startsWith("commander"))?.name })),
  ...included.map((d) => ({ ...d, group: `bracket-${d.bracket}`, selection: `included:${d.id}` })),
  // Wizards' precons XMage can play (scripts/decks/build_official_precons.py), by year.
  ...official.map((d) => ({ ...d, group: `official-${d.released.slice(0, 4)}`, selection: `official:${d.id}`, official: true })),
].map((d) => ({ ...d, slug: slug(d.name) }));
// A name used twice (an official precon and one of ours, or two years) takes its set code.
const seenSlugs = new Map();
for (const d of decks) seenSlugs.set(d.slug, (seenSlugs.get(d.slug) ?? 0) + 1);
for (const d of decks) if (seenSlugs.get(d.slug) > 1 && d.official) d.slug = `${d.slug}-${d.set.toLowerCase()}`;
if (new Set(decks.map((d) => d.slug)).size !== decks.length) throw new Error("Two decks share a page name");
const officialYears = [...new Set(official.map((d) => d.released.slice(0, 4)))];

// Commander art and artist, from Scryfall once, in one request for every new commander (/cards/collection, 75 at most).
const art = existsSync(artFile) ? JSON.parse(readFileSync(artFile, "utf8")) : {};
const missing = [...new Set(decks.map((d) => d.commander))].filter((name) => !art[name]).sort();
for (let i = 0; i < missing.length; i += 75) {
  const response = await fetch("https://api.scryfall.com/cards/collection", {
    method: "POST", headers: { Accept: "application/json", "Content-Type": "application/json", "User-Agent": "MagicMobileSite/1.0" },
    body: JSON.stringify({ identifiers: missing.slice(i, i + 75).map((name) => ({ name })) }),
  });
  if (!response.ok) throw new Error(`Scryfall said ${response.status}`);
  const reply = await response.json();
  if (reply.not_found?.length) throw new Error(`Scryfall has no ${reply.not_found.map((n) => n.name).join(", ")}`);
  for (const found of reply.data) {
    const face = found.image_uris ? found : found.card_faces?.[0];
    // XMage spells some names without accents (Clavileno); Scryfall answers with them (Clavileño).
    const fold = (text) => text.normalize("NFKD").replace(/[\u0300-\u036f]/g, "");
    const name = missing.find((n) => [found.name, found.name.split(" // ")[0]].some((f) => n === f || fold(n) === fold(f))) ?? found.name;
    art[name] = { crop: face.image_uris.art_crop, card: face.image_uris.normal, artist: face.artist ?? found.artist, scryfall: found.scryfall_uri.split("?")[0] };
  }
  await new Promise((resolve) => setTimeout(resolve, 600));
}
const sorted = Object.fromEntries(Object.entries(art).sort(([a], [b]) => a.localeCompare(b)));
writeFileSync(artFile, `${JSON.stringify(sorted, null, 2)}\n`);
for (const deck of decks) if (!art[deck.commander]) throw new Error(`No art for ${deck.commander}`);

const GROUPS = [["Creatures", /Creature/], ["Planeswalkers", /Planeswalker/], ["Instants", /Instant/], ["Sorceries", /Sorcery/],
  ["Artifacts", /Artifact/], ["Enchantments", /Enchantment/], ["Battles", /Battle/]];
const groupOf = (type) => (/^Land|[ —]Land\b/.test(type.split(" // ")[0]) ? "Lands" : GROUPS.find(([, test]) => test.test(type))?.[0] ?? "Other");

const pips = (colors) => (colors ? [...colors] : ["C"]).map((c) =>
  `<img class="pip" src="https://svgs.scryfall.io/card-symbols/${c}.svg" alt="${COLOUR_NAMES[c] ?? "colourless"}" width="20" height="20">`).join("");
const colourWords = (colors) => {
  const words = [...(colors || "")].map((c) => COLOUR_NAMES[c]);
  return words.length === 0 ? "colourless" : words.length === 1 ? `mono-${words[0]}` : words.join(", ").replace(/, ([^,]*)$/, " and $1");
};
const playURL = (deck) => `${WEB}/?deck=${encodeURIComponent(deck.selection)}`;

function page({ title, description, path, image, body }) {
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <meta name="theme-color" content="#0c0d11">
  <title>${esc(title)}</title>
  <meta name="description" content="${esc(description)}">
  <link rel="canonical" href="${SITE}${path}">
  <link rel="icon" type="image/png" href="/favicon.png">
  <link rel="apple-touch-icon" href="/apple-touch-icon.png">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="MagicMobile">
  <meta property="og:url" content="${SITE}${path}">
  <meta property="og:title" content="${esc(title)}">
  <meta property="og:description" content="${esc(description)}">
  <meta property="og:image" content="${esc(image)}">
  <meta name="twitter:card" content="summary_large_image">
  <script type="module" src="/src/decks.ts"></script>
</head>
<body>
  <header class="dbar">
    <a class="dbrand" href="/"><img src="/site/mark.png" width="96" height="96" alt="">MagicMobile</a>
    <a class="dlink" href="/decks/">Decks</a>
    <a class="dlink" href="/cards/">Cards</a>
  </header>
  <main id="main">
${body}
  </main>
  <footer class="dfoot">
    <p class="disclaimer">Unofficial fan project. Not affiliated with or endorsed by Wizards of the Coast.</p>
    <p>MagicMobile is unofficial Fan Content permitted under the Fan Content Policy. Not approved/endorsed by Wizards. Portions of the materials used are property of Wizards of the Coast. ©Wizards of the Coast LLC.</p>
    <p>Card images and art from <a href="https://scryfall.com">Scryfall</a>; each artist is credited beside their art.</p>
    <nav aria-label="More"><a href="/">Home</a><a href="/decks/">Decks</a><a href="/cards/">Card support</a><a href="/support/">Support</a><a href="/privacy/">Privacy</a></nav>
  </footer>
</body>
</html>
`;
}

function deckPage(deck) {
  const a = art[deck.commander];
  const list = deck.entries.filter((e) => !e.section.startsWith("commander"));
  const count = deck.entries.reduce((n, e) => n + e.quantity, 0);
  const groups = new Map();
  for (const entry of list) {
    const info = card(entry.name);
    const group = groupOf(info.type);
    if (!groups.has(group)) groups.set(group, []);
    groups.get(group).push({ ...entry, mv: info.mv });
  }
  const order = [...GROUPS.map(([g]) => g), "Other", "Lands"].filter((g) => groups.has(g));
  // The curve: spells by mana value, 0 to 7 and up.
  const curve = Array(8).fill(0);
  for (const [group, entries] of groups) if (group !== "Lands") for (const e of entries) curve[Math.min(7, e.mv)] += e.quantity;
  const tallest = Math.max(1, ...curve);
  const bracket = `Bracket ${deck.bracket} · ${BRACKETS[deck.bracket]}`;
  const name = (n) => `<button type="button" class="dcard" data-card="${esc(n)}">${esc(n)}</button>`;
  const body = `    <section class="dhero" style="--art: url('${esc(a.crop)}')">
      <div class="dhero__in">
        <div class="dhero__text">
          <p class="dkicker">${pips(deck.colors)}<span>${esc(bracket)}</span></p>
          <h1>${esc(deck.name)}</h1>
          <p class="dcommander">Led by ${name(deck.commander)}</p>
          <p class="dsub">${esc(deck.subtitle)}</p>
          <a class="dplay" href="${esc(playURL(deck))}">Play it now</a>
        </div>
        <figure class="dface">
          <img src="${esc(a.card)}" alt="${esc(deck.commander)}" width="488" height="680" loading="eager">
          <figcaption>Art by ${esc(a.artist)}</figcaption>
        </figure>
      </div>
    </section>
    <section class="dbody" aria-label="Deck list">
      <div class="dcurve" role="img" aria-label="Mana curve: ${curve.map((n, mv) => `${n} at ${mv === 7 ? "7 or more" : mv}`).join(", ")}">
        ${curve.map((n, mv) => `<div><i style="--h:${(n / tallest).toFixed(3)}"><b>${n || ""}</b></i><span>${mv === 7 ? "7+" : mv}</span></div>`).join("")}
      </div>
      <p class="dcount">${count} cards</p>
      <div class="dgroups">
${order.map((group) => {
    const entries = groups.get(group).sort((x, y) => x.mv - y.mv || x.name.localeCompare(y.name));
    const total = entries.reduce((n, e) => n + e.quantity, 0);
    return `        <section class="dgroup"><h2>${group} <span>${total}</span></h2><ul>${entries.map((e) =>
      `<li>${e.quantity > 1 ? `<em>${e.quantity}</em>` : ""}${name(e.name)}</li>`).join("")}</ul></section>`;
  }).join("\n")}
      </div>
    </section>`;
  const description = deck.official
    ? `The ${deck.subtitle.replace(/, \d{4}$/, "")} precon, a ${colourWords(deck.colors)} Commander deck led by ${deck.commander}. Play it free in your browser against the AI.`
    : `${deck.subtitle}: a ${colourWords(deck.colors)} Commander deck led by ${deck.commander}. Play it free in your browser against the AI.`;
  return page({ title: `${deck.name}: ${deck.commander} Commander deck | MagicMobile`, description, path: `/decks/${deck.slug}/`, image: a.crop, body });
}

function indexPage() {
  const sections = [["precons", "Precons"], ...[1, 2, 3, 4].map((b) => [`bracket-${b}`, `Bracket ${b} · ${BRACKETS[b]}`]),
    ...officialYears.map((year) => [`official-${year}`, `Official precons · ${year}`])];
  const body = `    <section class="dindex">
      <h1>Decks</h1>
${sections.map(([group, title]) => {
    const inGroup = decks.filter((d) => d.group === group);
    return inGroup.length === 0 ? "" : `      <h2>${esc(title)} <span>${inGroup.length}</span></h2>
      <ul class="dgrid">${inGroup.map((d) => `<li><a href="/decks/${d.slug}/" style="--art: url('${esc(art[d.commander].crop)}')">
        <b>${esc(d.name)}</b><span>${esc(d.commander)}</span><i>${pips(d.colors)}</i></a></li>`).join("")}</ul>`;
  }).join("\n")}
    </section>`;
  return page({ title: "Commander decks to play in your browser | MagicMobile", path: "/decks/", image: art[decks[0].commander].crop, body,
    description: `${decks.length} ready-to-play Commander decks, from precons to optimized lists. Pick one and play it free in your browser.` });
}

/** /cards/: how many Commander-legal cards the engine plays, and a searchable list of the ones it doesn't yet. */
function cardsPage() {
  const support = JSON.parse(readFileSync(join(site, "public/card-support.json"), "utf8"));
  const share = (n, d) => `${((100 * n) / d).toFixed(1)}%`;
  const count = (n) => n.toLocaleString("en-US");
  const commit = support.upstreamCommit.slice(0, 7);
  const asOf = new Date(`${support.asOf}T12:00:00Z`).toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
  const top = support.top1000Supported === support.top1000 ? "All of them" : `${count(support.top1000Supported)} of ${count(support.top1000)}`;
  const body = `    <section class="dindex dcards">
      <h1>Card support</h1>
      <p class="dlede">MagicMobile plays on XMage, the open-source rules engine, so cards follow their real rules. A card it can\'t run yet never shows up in a deck.</p>
      <div class="dstats">
        <div><b>${share(support.supported, support.commanderLegal)}</b><span>${count(support.supported)} of ${count(support.commanderLegal)} Commander-legal cards</span></div>
        <div><b>${top}</b><span>of the 1,000 most-played Commander cards</span></div>
        <div><b>${count(support.missing.length)}</b><span>cards still to come</span></div>
      </div>
      <p class="dnote">Checked ${esc(asOf)} against Scryfall's card list. Engine: XMage <a href="https://github.com/magefree/mage/commit/${esc(support.upstreamCommit)}">${esc(commit)}</a>. New cards arrive with engine updates.</p>
      <h2>Not playable yet <span>${count(support.missing.length)}</span></h2>
      <input class="dsearch" type="search" placeholder="Search for a card" aria-label="Search cards not playable yet" data-filter="dmissing">
      <p class="dnote" data-empty hidden>That card isn't on this list, so if it's legal in Commander, you can play it.</p>
      <ul class="dmissing" id="dmissing">${support.missing.map((m) =>
        `<li data-name="${esc(m.name.toLowerCase())}"><b>${esc(m.name)}</b><span>${esc(m.type)}</span><i>${esc(m.set)}</i></li>`).join("")}</ul>
    </section>`;
  return page({ title: "Which Commander cards can you play? Card support | MagicMobile", path: "/cards/", image: art[decks[0].commander].crop, body,
    description: `MagicMobile plays ${share(support.supported, support.commanderLegal)} of Commander-legal cards (${count(support.supported)}) with their real rules, free in your browser and on your phone.` });
}

rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
writeFileSync(join(out, "index.html"), indexPage());
for (const deck of decks) {
  mkdirSync(join(out, deck.slug), { recursive: true });
  writeFileSync(join(out, deck.slug, "index.html"), deckPage(deck));
}
// The pages Vite builds (vite.config.ts), relative to the site.
const cardsOut = join(site, "cards");
mkdirSync(cardsOut, { recursive: true });
writeFileSync(join(cardsOut, "index.html"), cardsPage());
writeFileSync(join(out, "pages.json"), `${JSON.stringify(["decks/index.html", ...decks.map((d) => `decks/${d.slug}/index.html`), "cards/index.html"], null, 1)}\n`);
writeFileSync(join(site, "public/sitemap.xml"), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${["/", "/decks/", ...decks.map((d) => `/decks/${d.slug}/`), "/cards/", "/support/", "/privacy/"].map((p) => `  <url><loc>${SITE}${p}</loc></url>`).join("\n")}
</urlset>
`);
console.log(`Wrote ${decks.length} deck pages and the index to ${out}`);
