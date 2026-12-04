/**
 * The home page's event card: the server's event (appConfig `event`) until it ends, otherwise the next double-XP weekend
 * while the `doubleWeekends` switch is on, with a countdown to its start or end. Weekends are the player's own Saturday and
 * Sunday, as the pass counts them (seasonPass.ts isWeekend).
 */
import type { AppEvent } from "./appConfig";
import { isWeekend } from "./seasonPass";

export interface HomeEvent { id: string; kicker: string; title: string; countdown: { label: "Starts in" | "Ends in"; at: number }; play?: AppEvent["play"] }

/** Local midnight `days` days after `date`'s. */
const midnight = (date: number, days: number) => { const d = new Date(date); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() + days); return d.getTime(); };

/** The weekend running now, or the next one: local Saturday 00:00 to Monday 00:00. */
export function doubleWeekend(now: number): { starts: number; ends: number } {
  const day = new Date(now).getDay();
  if (isWeekend(now)) return { starts: midnight(now, day === 6 ? 0 : -1), ends: midnight(now, day === 6 ? 2 : 1) };
  return { starts: midnight(now, 6 - day), ends: midnight(now, 8 - day) };
}

export function homeEvent(now: number, server: AppEvent | undefined, doubleWeekends: boolean): HomeEvent | undefined {
  if (server && server.ends > now) {
    const upcoming = server.starts !== undefined && server.starts > now;
    return { id: `event-${server.id}`, kicker: server.kicker ?? "Event", title: server.title, play: server.play,
      countdown: upcoming ? { label: "Starts in", at: server.starts! } : { label: "Ends in", at: server.ends } };
  }
  if (!doubleWeekends) return undefined;
  const weekend = doubleWeekend(now);
  return weekend.starts <= now
    ? { id: "weekend", kicker: "Double XP", title: "4 XP a win this weekend", play: "quick", countdown: { label: "Ends in", at: weekend.ends } }
    : { id: "weekend", kicker: "Event", title: "Double XP weekend", play: "quick", countdown: { label: "Starts in", at: weekend.starts } };
}

/** "2d 4h", "5h 12m", "12m 30s", "30s". */
export function countdownText(ms: number): string {
  const s = Math.max(0, Math.floor(ms / 1000));
  const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  if (d > 0) return `${d}d ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  if (m > 0) return `${m}m ${sec}s`;
  return `${sec}s`;
}
