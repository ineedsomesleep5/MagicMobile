/**
 * The draft's cards (Caleb, 2026-12-03: "the cards had this 3D glow that made it feel premium"): a real card that turns
 * toward the pointer with a foil light over it, a glow around its own outline in its tier's colour (gold for what the
 * app's decks play most, blue for the next), face down and blurred until it flips, and read in full by holding it
 * (or right-clicking). Nothing here re-renders on pointer moves: CSS variables carry the tilt.
 */
import { type ReactNode, useEffect, useRef, useState } from "react";
import type { CardTier } from "../../../core/draft/packDraft";
import { cardImageURL, CARD_BACK_URL } from "../../cardArt";
import { HOLD_INSPECT } from "../../arena/inspectGesture";

const reachDeg = 9;

function setTilt(el: HTMLElement, clientX: number, clientY: number) {
  const box = el.getBoundingClientRect();
  const x = Math.min(1, Math.max(0, (clientX - box.left) / box.width)), y = Math.min(1, Math.max(0, (clientY - box.top) / box.height));
  el.style.setProperty("--ry", `${((x - 0.5) * reachDeg * 2).toFixed(2)}deg`);
  el.style.setProperty("--rx", `${((0.5 - y) * reachDeg * 1.4).toFixed(2)}deg`);
  el.style.setProperty("--mx", `${(x * 100).toFixed(1)}%`);
  el.style.setProperty("--my", `${(y * 100).toFixed(1)}%`);
  el.style.setProperty("--lit", "1");
}
function clearTilt(el: HTMLElement) { for (const name of ["--ry", "--rx", "--mx", "--my", "--lit"]) el.style.removeProperty(name); }

export function PremiumCard({ name, tier = "plain", faceUp = true, selected, pressed, dim, onClick, onRead, delay = 0, badge, id }: {
  name: string; tier?: CardTier; faceUp?: boolean; selected?: boolean; dim?: boolean;
  /** On without the chosen glow (a card in your deck while building). */
  pressed?: boolean;
  onClick?: () => void;
  /** Hold (`held`: letting go closes it) or right-click: read the card in full. */
  onRead?: (name: string, held: boolean) => void;
  /** Seconds before the flip plays, for a reveal. */
  delay?: number;
  badge?: ReactNode;
  id?: string;
}) {
  const ref = useRef<HTMLButtonElement>(null);
  const hold = useRef<{ timer?: number; x: number; y: number; read: boolean }>({ x: 0, y: 0, read: false });
  const [loaded, setLoaded] = useState(false);
  useEffect(() => () => window.clearTimeout(hold.current.timer), []);
  return (
    <button ref={ref} type="button" data-id={id} aria-label={faceUp ? name : "Face-down card"} aria-pressed={selected ?? pressed}
      className={`pcard tier-${tier} ${faceUp ? "up" : "down"} ${selected ? "on" : ""} ${dim ? "dim" : ""} ${loaded ? "loaded" : ""}`}
      style={{ ["--flip-delay" as string]: `${delay}s` }}
      onPointerMove={(e) => {
        if (e.pointerType === "mouse" && faceUp && ref.current) setTilt(ref.current, e.clientX, e.clientY);
        const h = hold.current;
        if (h.timer !== undefined && Math.hypot(e.clientX - h.x, e.clientY - h.y) > HOLD_INSPECT.slop) { window.clearTimeout(h.timer); h.timer = undefined; }
      }}
      onPointerLeave={() => { if (ref.current) clearTilt(ref.current); window.clearTimeout(hold.current.timer); hold.current.timer = undefined; }}
      onPointerDown={(e) => {
        const h = hold.current;
        h.read = false; h.x = e.clientX; h.y = e.clientY;
        if (!faceUp || !onRead) return;
        // Touch tilts while pressed, so a phone feels the card too.
        if (e.pointerType !== "mouse" && ref.current) setTilt(ref.current, e.clientX, e.clientY);
        h.timer = window.setTimeout(() => { h.timer = undefined; h.read = true; onRead(name, true); }, HOLD_INSPECT.millis);
      }}
      onPointerUp={() => { window.clearTimeout(hold.current.timer); hold.current.timer = undefined; if (ref.current && !matchMedia("(hover: hover)").matches) clearTilt(ref.current); }}
      onContextMenu={(e) => { e.preventDefault(); if (faceUp && onRead && !hold.current.read) onRead(name, false); }}
      onClick={() => { if (hold.current.read) { hold.current.read = false; return; } onClick?.(); }}>
      <span className="pcardturn">
        <span className="pcardglow" aria-hidden="true" />
        <span className="pcardflip">
          <span className="pcardback"><img src={CARD_BACK_URL} alt="" draggable={false} /></span>
          <span className="pcardface">
            <img src={cardImageURL(name, "normal")} alt="" crossOrigin="anonymous" draggable={false} onLoad={() => setLoaded(true)} />
            <i className="pcardfoil" aria-hidden="true" />
            <i className="pcardshine" aria-hidden="true" />
          </span>
        </span>
        {badge}
      </span>
    </button>
  );
}

/** A card read in full: the large image and its words, over the dimmed draft. Held: letting go closes it; else a click. */
export function CardReader({ name, text, typeLine, held, close }: { name: string; text?: string; typeLine?: string; held: boolean; close: () => void }) {
  useEffect(() => {
    const key = (e: KeyboardEvent) => { if (e.key === "Escape") close(); };
    window.addEventListener("keydown", key);
    if (held) window.addEventListener("pointerup", close);
    return () => { window.removeEventListener("keydown", key); window.removeEventListener("pointerup", close); };
  }, [close, held]);
  return (
    <div className="preader" role="dialog" aria-label={name} onClick={held ? undefined : close}>
      <img src={cardImageURL(name, "large")} alt={name} crossOrigin="anonymous" draggable={false} />
      {(text || typeLine) && (
        <div className="preadertext mcard">
          <h3>{name}</h3>
          {typeLine && <small>{typeLine}</small>}
          {text?.split("\n").map((line, i) => <p key={i}>{line}</p>)}
        </div>
      )}
    </div>
  );
}
