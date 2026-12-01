/**
 * The end of a game, lit in three.js behind the word (GameResult.tsx): a win bursts into turning rays, a shockwave and
 * rising gold motes that keep drifting; a loss lets cold ash fall; a draw glows violet. One SpriteBatch canvas in the result
 * screen's own pixels, stopped when the screen goes.
 */
import { useEffect, useRef } from "react";
import { type RGB, Shape, SpriteBatch } from "./SpriteBatch";
import { canDrawWorlds } from "./webgl";

const hash = (n: number) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const easeOut = (t: number) => 1 - Math.pow(1 - Math.min(1, Math.max(0, t)), 3);

export default function ResultFx({ outcome }: { outcome: "victory" | "defeat" | "draw" | "stopped" }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const canvas = ref.current;
    if (!canvas || !canDrawWorlds() || window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return;
    let batch: SpriteBatch;
    try { batch = new SpriteBatch(canvas, 500); } catch { return; }
    const start = performance.now();
    const tone: RGB = outcome === "victory" ? [1, 0.72, 0.3] : outcome === "draw" ? [0.66, 0.45, 1] : [0.5, 0.62, 0.8];
    batch.loop(() => {
      const t = (performance.now() - start) / 1000;
      const w = canvas.clientWidth || 956, h = canvas.clientHeight || 440;
      const ratio = Math.min(2, window.devicePixelRatio || 1);
      batch.setView(w, h, w * ratio, h * ratio);
      batch.begin();
      const cx = w / 2, cy = h * 0.42;
      if (outcome === "victory" || outcome === "draw") {
        // The burst as the word lands, then rays that keep turning slowly.
        const wave = easeOut(t / 0.9);
        batch.emit(Shape.Ring, cx, cy, 60 + w * 0.5 * wave, (60 + w * 0.5 * wave) * 0.42, 0, tone, 0.8 * Math.max(0, 1 - t / 0.9), 0.04);
        batch.emit(Shape.Glow, cx, cy, w * 0.34, h * 0.3, 0, tone, 0.35 + 0.5 * Math.max(0, 1 - t / 0.5));
        const settle = Math.min(1, t / 0.6);
        for (let i = 0; i < 16; i++) {
          const angle = (i / 16) * Math.PI * 2 + t * 0.07;
          const length = w * (0.32 + 0.16 * hash(i)) * settle;
          batch.emit(Shape.Ray, cx + Math.cos(angle) * length / 2, cy + Math.sin(angle) * length * 0.3, length / 2, 14 + 12 * hash(i * 3), Math.atan2(Math.sin(angle) * 0.6, Math.cos(angle)), tone, 0.2);
        }
        for (let i = 0; i < 90; i++) {
          const life = ((t * (0.1 + 0.12 * hash(i)) + hash(i * 3.7)) % 1);
          const x = w * hash(i * 9.3) + Math.sin(t * 0.8 + i) * 16;
          const y = h * (1.05 - life * 1.1);
          const size = 2 + 3.5 * hash(i * 2.1);
          batch.emit(i % 7 === 0 ? Shape.Streak : Shape.Glow, x, y, size, i % 7 === 0 ? 1.2 : size, -Math.PI / 2, tone, Math.sin(Math.PI * life) * (0.5 + 0.5 * Math.sin(t * 3 + i)) * Math.min(1, t));
        }
      } else {
        // Ash drifting down through a cold light.
        batch.emit(Shape.Glow, cx, cy, w * 0.3, h * 0.26, 0, tone, 0.22);
        for (let i = 0; i < 70; i++) {
          const life = ((t * (0.05 + 0.05 * hash(i)) + hash(i * 3.7)) % 1);
          const x = w * hash(i * 9.3) + Math.sin(t * 0.5 + i) * 26;
          const y = h * (-0.05 + life * 1.1);
          batch.emit(Shape.Mote, x, y, 2 + 5 * hash(i * 2.1), 2 + 5 * hash(i * 2.1), 0, [0.62, 0.66, 0.74], 0.28 * Math.sin(Math.PI * life), hash(i));
        }
      }
      batch.render();
    });
    return () => batch.dispose();
  }, [outcome]);
  return <canvas ref={ref} className="aresultfx" aria-hidden="true" />;
}
