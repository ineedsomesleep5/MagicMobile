/**
 * The draft's booster packs (Caleb liked Manafold's 3D pack opening; ours is our own foil pack in CSS 3D, no engine): a
 * crimped foil pack with thickness that turns toward the pointer, in its theme's colour, with the MagicMobile mark and its
 * theme's emblem. Opening: drag across the crimped top to tear it off, or tap; the strip flies away, sparks rise and the
 * pack drops away for the cards.
 */
import { useEffect, useRef, useState } from "react";
import type { BoosterTheme } from "../../../core/draft/packDraft";
import { gameAudio } from "../../audio";
import { CARD_BACK_URL } from "../../cardArt";
import { BrandMark } from "../BrandMark";
import { PACK_EMBLEM, PACK_EMBLEM_BOX } from "./packEmblems";

export type PackLook = BoosterTheme | "commander" | "roll";

/** Each look's foil: its deep colour and the light that marbles through it. */
const FOIL: Record<PackLook, [string, string]> = {
  creatures: ["#3d7a45", "#bfe08e"], interaction: ["#2d5c9c", "#a4cdff"], ramp: ["#2c7a5a", "#a6e8c4"], cardDraw: ["#4a46a6", "#bcb8ff"],
  voltron: ["#4f5663", "#c9d0da"], graveyard: ["#5a3378", "#cfaaee"], spells: ["#a8432b", "#ffb98a"], artifacts: ["#4a463f", "#a89b85"],
  lands: ["#7a5a32", "#ecc995"], everything: ["#7d4290", "#ffd88a"], commander: ["#9a6a22", "#ffe3a3"], roll: ["#5c6684", "#dff6ff"],
};


/** The crimped top and bottom edges as a clip path: small teeth along both ends. */
const ZIG = (() => {
  const teeth = 22, depth = 1.6;
  const top = Array.from({ length: teeth + 1 }, (_, i) => `${((i / teeth) * 100).toFixed(2)}% ${i % 2 ? depth : 0}%`);
  const bottom = Array.from({ length: teeth + 1 }, (_, i) => `${(100 - (i / teeth) * 100).toFixed(2)}% ${i % 2 ? 100 - depth : 100}%`);
  return `polygon(${[...top, ...bottom].join(", ")})`;
})();

export function PackFace({ look, title, count }: { look: PackLook; title: string; count?: string }) {
  const [a, b] = FOIL[look];
  return (
    <span className={`ppackbody look-${look}`} style={{ ["--fa" as string]: a, ["--fb" as string]: b, ["--zig" as string]: ZIG }}>
      <i className="ppackfoil" aria-hidden="true" />
      <i className="ppackshine" aria-hidden="true" />
      <span className="ppackmark"><BrandMark size={44} glint /></span>
      <svg className="ppacksigil" viewBox={`0 0 ${PACK_EMBLEM_BOX} ${PACK_EMBLEM_BOX}`} aria-hidden="true"><path d={PACK_EMBLEM[look]} /></svg>
      <b className="ppacktitle">{title}</b>
      {count && <small className="ppackcount">{count}</small>}
    </span>
  );
}

function tiltTo(el: HTMLElement, clientX: number, clientY: number) {
  const box = el.getBoundingClientRect();
  const x = Math.min(1, Math.max(0, (clientX - box.left) / box.width)), y = Math.min(1, Math.max(0, (clientY - box.top) / box.height));
  el.style.setProperty("--ry", `${((x - 0.5) * 22).toFixed(2)}deg`);
  el.style.setProperty("--rx", `${((0.5 - y) * 14).toFixed(2)}deg`);
  el.style.setProperty("--mx", `${(x * 100).toFixed(1)}%`);
  el.style.setProperty("--my", `${(y * 100).toFixed(1)}%`);
}

/** A pack you can choose: it turns toward the pointer and lifts; a click chooses it. */
export function PackChoice({ look, title, count, onChoose, id, delay = 0 }: { look: PackLook; title: string; count?: string; onChoose: () => void; id?: string; delay?: number }) {
  const ref = useRef<HTMLButtonElement>(null);
  return (
    <button ref={ref} type="button" className="ppack choice" data-id={id} aria-label={title} style={{ ["--enter-delay" as string]: `${delay}s` }}
      onPointerMove={(e) => { if (ref.current) tiltTo(ref.current, e.clientX, e.clientY); }}
      onPointerLeave={() => { for (const n of ["--ry", "--rx", "--mx", "--my"]) ref.current?.style.removeProperty(n); }}
      onClick={() => { gameAudio.play("ui-open"); onChoose(); }}>
      <span className="ppackturn"><PackFace look={look} title={title} count={count} /></span>
    </button>
  );
}

/**
 * The chosen pack, big and sealed: drag across its top to tear it (or tap). `opened` runs once the pack has fallen away.
 * With reduced motion the pack opens at once.
 */
export function TearPack({ look, title, count, opened, still }: { look: PackLook; title: string; count?: string; opened: () => void; still: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  const [tear, setTear] = useState(0);
  const [torn, setTorn] = useState(false);
  const drag = useRef<{ x: number; moved: boolean; top: boolean } | undefined>(undefined);
  const done = useRef(false);
  const finish = () => {
    if (done.current) return;
    done.current = true;
    setTear(1); setTorn(true);
    gameAudio.play("shuffle");
    window.setTimeout(opened, still ? 0 : 720);
  };
  useEffect(() => { if (still) finish(); }, [still]);
  return (
    <div ref={ref} className={`ppack tear ${torn ? "torn" : ""}`} role="button" tabIndex={0} aria-label={`Open ${title}`} data-id="draft.pack.tear"
      style={{ ["--tear" as string]: tear.toFixed(3) }}
      onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") finish(); }}
      onPointerDown={(e) => {
        const box = ref.current!.getBoundingClientRect();
        drag.current = { x: e.clientX, moved: false, top: e.clientY - box.top < box.height * 0.3 };
        (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId);
      }}
      onPointerMove={(e) => {
        if (ref.current && !torn) tiltTo(ref.current, e.clientX, e.clientY);
        const d = drag.current;
        if (!d || torn) return;
        const box = ref.current!.getBoundingClientRect();
        const dx = Math.abs(e.clientX - d.x);
        if (dx > 6) d.moved = true;
        if (d.top && d.moved) {
          const progress = Math.min(1, dx / (box.width * 0.75));
          setTear(progress);
          if (progress >= 0.62) finish();
        }
      }}
      onPointerUp={() => {
        const d = drag.current;
        drag.current = undefined;
        if (!d || torn) return;
        if (!d.moved) finish(); else if (tear < 0.62) setTear(0);
      }}>
      <span className="ppackturn">
        <PackFace look={look} title={title} count={count} />
        <span className="ppackstrip" aria-hidden="true"><PackFace look={look} title="" /></span>
        <i className="ppacktearline" aria-hidden="true" />
        {torn && <span className="ppacksparks" aria-hidden="true">{Array.from({ length: 14 }, (_, i) => <i key={i} style={{ ["--i" as string]: i }} />)}</span>}
      </span>
    </div>
  );
}

export interface Pack3DItem { look: PackLook; title: string; count?: string; id?: string }

/**
 * The packs in real 3D (Pack3D.ts, loaded on first use): "choose" stands the offered packs side by side, a click picks one;
 * "tear" is one sealed pack you rip open. Without WebGL the CSS packs above stand in. Hidden buttons keep both usable from
 * the keyboard and by name.
 */
export function Pack3DView({ items, mode, still, onChoose, opened }: {
  items: Pack3DItem[]; mode: "choose" | "tear"; still: boolean; onChoose?: (index: number) => void;
  /** The pack is open; `from` is where its card stack stands on screen (not given without WebGL or with motion off). */
  opened?: (from?: import("./Pack3D").PackRect) => void;
}) {
  const host = useRef<HTMLDivElement>(null);
  const scene = useRef<import("./Pack3D").PackScene | undefined>(undefined);
  const [failed, setFailed] = useState(false);
  const calls = useRef({ onChoose, opened });
  calls.current = { onChoose, opened };
  const key = items.map((item) => `${item.look}|${item.title}`).join(";");
  useEffect(() => {
    let live = true;
    let made: import("./Pack3D").PackScene | undefined;
    import("./Pack3D").then(({ PackScene }) => {
      if (!live || !host.current) return;
      try {
        made = new PackScene(host.current, items.map((item) => ({ title: item.title, count: item.count, colors: FOIL[item.look],
          emblem: PACK_EMBLEM[item.look], prism: item.look === "roll", gold: item.look === "commander", back: CARD_BACK_URL })), mode, still,
        { choose: (i) => { gameAudio.play("ui-open"); calls.current.onChoose?.(i); }, opened: (from) => calls.current.opened?.(from), rip: () => gameAudio.play("shuffle") });
        scene.current = made;
      } catch { setFailed(true); }
    }, () => setFailed(true));
    return () => { live = false; made?.dispose(); scene.current = undefined; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, mode]);
  if (failed) {
    return mode === "tear"
      ? <TearPack look={items[0]!.look} title={items[0]!.title} count={items[0]!.count} still={still} opened={() => opened?.()} />
      : <div className="pboosters">{items.map((item, i) => <PackChoice key={item.look} look={item.look} title={item.title} count={item.count} id={item.id} delay={i * 0.08} onChoose={() => onChoose?.(i)} />)}</div>;
  }
  return (
    <div ref={host} className={`p3d ${mode}`} data-id={mode === "tear" ? "draft.pack.tear" : "draft.boosters"}>
      <div className="p3dkeys">
        {items.map((item, i) => (
          <button key={item.look} type="button" data-id={item.id} aria-label={mode === "tear" ? `Open ${item.title}` : item.title}
            onClick={() => { if (mode === "tear") scene.current?.rip(); else if (scene.current) scene.current.choose(i); else onChoose?.(i); }} />
        ))}
      </div>
    </div>
  );
}
