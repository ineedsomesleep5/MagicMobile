// MagicMobile's own card back (Caleb, 2026-12-03: "use our back of a card instead of magics"), at full card size: the
// deck box's back (ArenaBoxCardBack, DeckBox's BoxCardBack) with walnut grain, a gold frame line with a fine inner
// hairline, an ember glow and the mark (brandMarkPaths.ts) in its own colours. Writes the SVG and a JPEG every client
// uses: the web's public/brand/card-back.jpg and iOS's brand-card-back image set.
//
//   node scripts/brand/card_back.mjs            (from the repo root; renders with apps/web's playwright-core and
//                                               Chrome for Testing, as the web's headless checks do)
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "../..");
const paths = readFileSync(join(root, "apps/web/src/ui/menus/brandMarkPaths.ts"), "utf8");
const path = (key) => paths.match(new RegExp(`${key}: "([^"]+)"`))[1];

// 488 × 680 is a card's printed ratio; 1.5× that keeps it sharp on a phone and in the 3D pack.
const W = 732, H = 1020;
const edge = W * 0.035, frame = W * 0.07, mark = W * 0.52;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  <defs>
    <linearGradient id="walnut" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2e1c10"/><stop offset=".55" stop-color="#1d110a"/><stop offset="1" stop-color="#110907"/></linearGradient>
    <radialGradient id="ember" cx=".5" cy=".5" r=".55"><stop offset="0" stop-color="#ff804d" stop-opacity=".46"/><stop offset=".6" stop-color="#ff804d" stop-opacity=".1"/><stop offset="1" stop-color="#ff804d" stop-opacity="0"/></radialGradient>
    <radialGradient id="vignette" cx=".5" cy=".5" r=".75"><stop offset=".55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".55"/></radialGradient>
    <linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe7a8"/><stop offset=".5" stop-color="#e2b45e"/><stop offset="1" stop-color="#b9852f"/></linearGradient>
    <linearGradient id="brass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe69e"/><stop offset="1" stop-color="#d1943d"/></linearGradient>
    <filter id="grain" x="0" y="0" width="100%" height="100%">
      <feTurbulence type="fractalNoise" baseFrequency="0.085 0.0045" numOctaves="4" seed="7"/>
      <feColorMatrix values="0 0 0 0 0.55  0 0 0 0 0.33  0 0 0 0 0.18  0 0 0 1.6 -0.62"/>
    </filter>
    <filter id="markGlow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="14"/></filter>
    <clipPath id="field"><rect x="${edge}" y="${edge}" width="${W - edge * 2}" height="${H - edge * 2}" rx="${W * 0.03}"/></clipPath>
  </defs>
  <rect width="${W}" height="${H}" fill="#070505"/>
  <g clip-path="url(#field)">
    <rect width="${W}" height="${H}" fill="url(#walnut)"/>
    <rect width="${W}" height="${H}" filter="url(#grain)" opacity=".34"/>
    <rect width="${W}" height="${H}" fill="url(#ember)"/>
    <rect width="${W}" height="${H}" fill="url(#vignette)"/>
  </g>
  <rect x="${frame}" y="${frame}" width="${W - frame * 2}" height="${H - frame * 2}" rx="${W * 0.035}" fill="none" stroke="url(#gold)" stroke-opacity=".8" stroke-width="${W * 0.008}"/>
  <rect x="${frame + W * 0.018}" y="${frame + W * 0.018}" width="${W - (frame + W * 0.018) * 2}" height="${H - (frame + W * 0.018) * 2}" rx="${W * 0.022}" fill="none" stroke="#fad685" stroke-opacity=".28" stroke-width="${W * 0.003}"/>
  <g transform="translate(${(W - mark) / 2} ${(H - mark) / 2}) scale(${mark / 1000})">
    <path d="${path("cardFrame")}" fill="#ff6a3d" filter="url(#markGlow)" opacity=".55"/>
    <path d="${path("cardFrame")}" fill="#fd6648"/>
    <path d="${path("sparkle")}" fill="#fd6648"/>
    <path d="${path("monogram")}" fill="url(#brass)"/>
  </g>
</svg>
`;

const out = join(root, "apps/web/public/brand");
mkdirSync(out, { recursive: true });
writeFileSync(join(out, "card-back.svg"), svg);

const { chromium } = await import(join(root, "apps/web/node_modules/playwright-core/index.mjs"));
const browser = await chromium.launch({
  executablePath: `${process.env.HOME}/Library/Caches/ms-playwright/chromium-1223/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing`,
});
const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
await page.setContent(`<html><body style="margin:0">${svg}</body></html>`);
const png = join(out, "card-back.png");
await page.screenshot({ path: png, clip: { x: 0, y: 0, width: W, height: H } });
await browser.close();
console.log(`wrote ${join(out, "card-back.svg")} and ${png}`);
