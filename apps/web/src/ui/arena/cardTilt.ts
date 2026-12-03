/**
 * Cards answer the pointer (the web's own touch; MTG Arena's and Manafold's cards do the same): the card under it turns a
 * few degrees toward it and a light glides over its face. One listener on the stage sets CSS variables on that card
 * (arena.css reads --crx, --cry, --cmx, --cmy, --csh), so no card re-renders.
 */
const VARS = ["--crx", "--cry", "--cmx", "--cmy", "--csh"];

export function attachCardTilt(stage: HTMLElement): () => void {
  let current: HTMLElement | undefined;
  const clear = () => { if (current) for (const name of VARS) current.style.removeProperty(name); current = undefined; };
  const move = (event: PointerEvent) => {
    if (event.pointerType !== "mouse" || event.buttons !== 0) { clear(); return; }
    const card = (event.target as HTMLElement | null)?.closest?.<HTMLElement>(".acard[data-view=face], .acard[data-view=tile]") ?? undefined;
    if (card !== current) clear();
    if (!card) return;
    current = card;
    const box = card.getBoundingClientRect();
    const x = Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)), y = Math.min(1, Math.max(0, (event.clientY - box.top) / box.height));
    const reach = card.hasAttribute("data-hand") ? 10 : 6;
    card.style.setProperty("--cry", `${((x - 0.5) * reach).toFixed(2)}deg`);
    card.style.setProperty("--crx", `${((0.5 - y) * reach).toFixed(2)}deg`);
    card.style.setProperty("--cmx", `${(x * 100).toFixed(1)}%`);
    card.style.setProperty("--cmy", `${(y * 100).toFixed(1)}%`);
    card.style.setProperty("--csh", "1");
  };
  stage.addEventListener("pointermove", move, { passive: true });
  stage.addEventListener("pointerleave", clear, { passive: true });
  stage.addEventListener("pointerdown", clear, { passive: true });
  return () => { clear(); stage.removeEventListener("pointermove", move); stage.removeEventListener("pointerleave", clear); stage.removeEventListener("pointerdown", clear); };
}
