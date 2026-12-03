/**
 * The world answers the game (iOS ArenaWorldEvents and NativeGameView.arenaWorldReactions): each scheduled board effect's
 * moment becomes a reaction sent to whatever living world is on screen. Three or more permanents leaving in one batch are a
 * wipe; at most six reactions a batch.
 */
import type { ScheduledBoardFX } from "../../../core/boardEvents";
import type { WorldEvent } from "./worldSpec";

type Listener = (event: WorldEvent) => void;
const listeners = new Set<Listener>();

export const worldEvents = {
  send(event: WorldEvent) { listeners.forEach((listener) => listener(event)); },
  listen(listener: Listener): () => void { listeners.add(listener); return () => { listeners.delete(listener); }; },
};

/** The moments one batch of board effects gives the world: seconds after the batch starts, and the reaction. */
export function worldMoments(scheduled: ScheduledBoardFX[], viewerID: string): { at: number; event: WorldEvent }[] {
  const moments: { at: number; event: WorldEvent }[] = [];
  const leaving = scheduled.filter((fx) => fx.event.type === "leftBattlefield");
  if (leaving.length >= 3) moments.push({ at: leaving[0].delay, event: { kind: "wipe" } });
  for (const fx of scheduled) {
    const event = fx.event;
    if (event.type === "combatStrike") moments.push({ at: fx.delay, event: { kind: "strike" } });
    else if (event.type === "leftBattlefield" && leaving.length < 3) moments.push({ at: fx.delay, event: { kind: "death" } });
    else if (event.type === "spellCast" && event.weight !== "ability") moments.push({ at: fx.delay, event: { kind: "spell", big: event.weight === "big" || event.weight === "commander" } });
    else if (event.type === "lifeChanged" && event.delta < 0 && event.playerID === viewerID) moments.push({ at: fx.delay, event: { kind: "hit", big: event.delta <= -5 } });
  }
  return moments.slice(0, 6);
}
