/**
 * The deck pages (scripts/build-decks.mjs writes them): the site's type and colours, and a card's picture beside its name
 * while the pointer rests on it, or below the list when it is tapped.
 */
import "@fontsource-variable/source-serif-4/opsz.css";
import "./decks.css";

const preview = document.createElement("img");
preview.className = "dpreview";
preview.alt = "";
preview.width = 244;
preview.height = 340;
document.body.append(preview);

const imageFor = (name: string) => `https://api.scryfall.com/cards/named?exact=${encodeURIComponent(name)}&format=image&version=normal`;
let shown: HTMLElement | undefined;

function show(button: HTMLElement, x?: number, y?: number) {
  const name = button.dataset.card;
  if (!name) return;
  // The picture shows once it has arrived: never an empty frame while it loads, nothing if it fails.
  if (shown !== button) { preview.classList.remove("on"); preview.src = imageFor(name); }
  shown = button;
  const rect = button.getBoundingClientRect();
  const width = 244, height = 340, gap = 16;
  const left = (x ?? rect.right) + gap + width > innerWidth ? (x ?? rect.left) - gap - width : (x ?? rect.right) + gap;
  const top = Math.min(innerHeight - height - 8, Math.max(8, (y ?? rect.top) - height / 2));
  preview.style.translate = `${Math.max(8, left)}px ${top}px`;
  if (preview.complete && preview.naturalWidth > 0) preview.classList.add("on");
}

preview.addEventListener("load", () => { if (shown) preview.classList.add("on"); });
preview.addEventListener("error", () => preview.classList.remove("on"));

function hide() {
  shown = undefined;
  preview.classList.remove("on");
}

const cardAt = (target: EventTarget | null) => (target instanceof Element ? target.closest<HTMLElement>(".dcard") : null) ?? undefined;
document.addEventListener("pointermove", (event) => {
  if (event.pointerType !== "mouse") return;
  const button = cardAt(event.target);
  if (button) show(button, event.clientX, event.clientY); else if (shown) hide();
});
document.addEventListener("focusin", (event) => { const button = cardAt(event.target); if (button) show(button); });
document.addEventListener("focusout", hide);
// A tap shows the card in the middle of the screen; a second tap, or a tap anywhere else, puts it away.
document.addEventListener("click", (event) => {
  const button = cardAt(event.target);
  if (!button || (event as PointerEvent).pointerType === "mouse") { if (!button) hide(); return; }
  if (shown === button) { hide(); return; }
  show(button, innerWidth / 2 - 122 - 16, innerHeight / 2);
});
addEventListener("scroll", () => { if (shown) hide(); }, { passive: true });

// The card support page's search: it narrows the list as you type, and says so when a card isn't on it.
for (const input of document.querySelectorAll<HTMLInputElement>("input[data-filter]")) {
  const list = document.getElementById(input.dataset.filter!);
  const empty = document.querySelector<HTMLElement>("[data-empty]");
  if (!list) continue;
  const items = [...list.querySelectorAll<HTMLElement>("li")];
  input.addEventListener("input", () => {
    const words = input.value.toLowerCase().split(/\s+/).filter(Boolean);
    let shownCount = 0;
    for (const item of items) {
      const on = words.every((word) => item.dataset.name!.includes(word));
      item.hidden = !on;
      if (on) shownCount += 1;
    }
    if (empty) empty.hidden = !(words.length > 0 && shownCount === 0);
  });
}
