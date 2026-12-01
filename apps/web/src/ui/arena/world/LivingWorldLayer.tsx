/**
 * The living world under the board's cards (LivingWorld.ts). The stage's still plate stays beneath it until the first frame
 * is drawn, and stays the whole time where WebGL 2 is missing, Board Effects is Off or the system asks for less motion.
 * A tap on the bare table reaches the world as a poke; game events arrive through worldEvents.
 */
import { type RefObject, useEffect, useRef } from "react";
import type { ArenaTable } from "../tables";
import { LivingWorld, type WorldMode } from "./LivingWorld";
import { canDrawWorlds } from "./webgl";
import { worldEvents } from "./worldEvents";

export default LivingWorldLayer;
export function LivingWorldLayer({ table, mode, height, cssWidth, margin, dread, activity, stageRef }: {
  table: ArenaTable; mode: WorldMode | "off"; height: number; cssWidth: number; dread: number;
  /** How far the window reaches past the board on each side, in board points: the world fills it. */
  margin: { x: number; y: number };
  /** Changes whenever the table shows something new: the world wakes from rest. */
  activity: string; stageRef: RefObject<HTMLDivElement | null>;
}) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const worldRef = useRef<LivingWorld | undefined>(undefined);
  const live = table !== "walnut" && mode !== "off" && canDrawWorlds();
  // The latest size, read when the world finishes loading (the board measures itself after its first paint).
  const size = useRef({ height, cssWidth, margin });
  size.current = { height, cssWidth, margin };

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas || table === "walnut" || mode === "off" || !live) return;
    let world: LivingWorld | undefined;
    let cancelled = false;
    try { world = new LivingWorld(canvas, table, mode); } catch { return; }
    worldRef.current = world;
    if (import.meta.env.DEV) (window as unknown as { mmWorld?: LivingWorld }).mmWorld = world;
    world.setSize(size.current.height, size.current.cssWidth, size.current.margin);
    world.load().then(() => {
      if (cancelled) return;
      world!.setSize(size.current.height, size.current.cssWidth, size.current.margin);
      world!.wake();
      world!.setHidden(document.hidden);
    }).catch(() => { canvas.style.opacity = "0"; });
    const stopListening = worldEvents.listen((event) => world?.react(event));
    const visibility = () => world?.setHidden(document.hidden);
    document.addEventListener("visibilitychange", visibility);
    return () => {
      cancelled = true;
      stopListening();
      document.removeEventListener("visibilitychange", visibility);
      world?.dispose();
      worldRef.current = undefined;
    };
    // The world is rebuilt only for a new table or mode; size, dread and activity are passed on below.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live, table, mode]);

  // Every render: the world does nothing unless the size really changed.
  useEffect(() => { worldRef.current?.setSize(height, cssWidth, margin); });
  useEffect(() => { worldRef.current?.setDread(dread); }, [dread]);
  useEffect(() => { worldRef.current?.wake(); }, [activity]);

  // A touch anywhere on the table keeps the world awake; a tap on the bare table pokes it.
  useEffect(() => {
    const stage = stageRef.current;
    if (!live || !stage) return;
    const move = () => worldRef.current?.wake();
    const down = (event: PointerEvent) => {
      worldRef.current?.wake();
      if (event.target !== stage && event.target !== canvasRef.current) return;
      const box = stage.getBoundingClientRect();
      worldEvents.send({ kind: "poke", x: (event.clientX - box.left) / box.width, y: (event.clientY - box.top) / box.height });
    };
    stage.addEventListener("pointermove", move, { passive: true });
    stage.addEventListener("pointerdown", down, { passive: true });
    return () => { stage.removeEventListener("pointermove", move); stage.removeEventListener("pointerdown", down); };
  }, [live, stageRef]);

  if (!live) return null;
  return <canvas ref={canvasRef} className="aworld" aria-hidden="true"
    style={{ left: -margin.x, top: -margin.y, width: 956 + 2 * margin.x, height: height + 2 * margin.y }} />;
}
