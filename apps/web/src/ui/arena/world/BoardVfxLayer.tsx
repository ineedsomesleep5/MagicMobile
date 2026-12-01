/** The three.js effects above the cards (BoardVfx.ts), at Full board effects where WebGL 2 is there. */
import { useEffect, useRef } from "react";
import { type ActiveBoardFX, type BoardFXEvent, ScheduledBoardFX } from "../../../core/boardEvents";
import { type VfxResolver, BoardVfx } from "./BoardVfx";
import { canDrawWorlds } from "./webgl";

export default BoardVfxLayer;
export function BoardVfxLayer({ active, version, resolver, height, cssWidth, clock }: {
  active: ActiveBoardFX[]; version: number; resolver: VfxResolver; height: number; cssWidth: number; clock: () => number;
}) {
  const underRef = useRef<HTMLCanvasElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const vfxRef = useRef<BoardVfx[]>([]);
  const live = canDrawWorlds();
  const latest = useRef(resolver);
  latest.current = resolver;

  useEffect(() => {
    const canvas = canvasRef.current, underCanvas = underRef.current;
    if (!live || !canvas || !underCanvas) return;
    let layers: BoardVfx[];
    try { layers = [new BoardVfx(underCanvas, clock, "under"), new BoardVfx(canvas, clock, "over")]; } catch { return; }
    vfxRef.current = layers;
    // Development only: `mmVfx.play(events)` plays sample effects through the real renderer (visual checks without a game).
    if (import.meta.env.DEV) {
      (window as unknown as { mmVfx?: unknown }).mmVfx = {
        play(events: { event: BoardFXEvent; delay?: number; duration: number }[]) {
          const start = clock();
          const list = events.map((e, i) => ({ start, scheduled: new ScheduledBoardFX(9000 + i, e.event, e.delay ?? 0, e.duration, true, "arena") }));
          layers.forEach((vfx) => vfx.inject(list, latest.current));
        },
      };
    }
    return () => { layers.forEach((vfx) => vfx.dispose()); vfxRef.current = []; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live]);

  useEffect(() => { vfxRef.current.forEach((vfx) => vfx.setSize(height, cssWidth)); });
  // A new batch of effects, or one that started or ended: hand over the list and where everything is now.
  useEffect(() => { vfxRef.current.forEach((vfx) => vfx.update(active, resolver)); });
  void version;

  if (!live) return null;
  return (
    <>
      <canvas ref={underRef} className="avfx under" aria-hidden="true" />
      <canvas ref={canvasRef} className="avfx" aria-hidden="true" />
    </>
  );
}
