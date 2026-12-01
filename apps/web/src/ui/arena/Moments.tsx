/**
 * Two things the web board says out loud (Caleb, 2026-12-01; Manafold's cast panel was the prompt):
 * - CastPlate: under the stack card, who is casting what and where each player stands (your call, thinking, passed), so a
 *   spell on the stack never leaves you wondering who the game waits for.
 * - ActionStrip: the opponent's latest action as one line under their hand for a few seconds, so their turn can be followed
 *   without opening the log. It sits in the top-left corner, clear of both players' cards. Smart pass's lines, turn dividers and your own actions stay out of it.
 */
import { useEffect, useRef, useState } from "react";
import { arenaLogLine, GameLogPresentation } from "../../core/gameLog";
import type { GameLogEntry, PlayerGameState } from "../../core/models";

export function CastPlate({ name, ability, casterID, viewerID, priorityID, players, left, top, width }: {
  name: string; ability: boolean; casterID?: string; viewerID?: string; priorityID?: string; players: PlayerGameState[];
  left: number; top: number; width: number;
}) {
  const caster = players.find((p) => p.playerId === casterID);
  const who = casterID === viewerID ? "You" : caster?.displayName ?? "Opponent";
  return (
    <div className={`acastplate ${casterID === viewerID ? "mine" : "theirs"}`} style={{ left, top, width }} role="status" data-id="arena.castPlate"
      aria-label={`${who} ${ability ? "activated" : "cast"} ${name}`}>
      <small>{who} · {ability ? "ABILITY" : "CASTING"}</small>
      <b>{name}</b>
      <ul>
        {players.map((player) => {
          const mine = player.playerId === viewerID;
          const holds = player.playerId === priorityID;
          const state = holds ? (mine ? "Your call" : "Thinking…") : player.playerId === casterID ? "Passed" : "Waiting";
          return <li key={player.playerId} className={holds ? "holds" : ""}><span>{mine ? "You" : player.displayName ?? "Opponent"}</span><em>{state}</em></li>;
        })}
      </ul>
    </div>
  );
}

const SHOWN_FOR = 3600;

/**
 * The engine's log line as one short sentence, or undefined for lines that only repeat the one before (a spell leaving the
 * stack for the battlefield, the attacker list under an attack).
 */
export function stripText(text: string): string | undefined {
  if (/ puts .+ from stack onto the Battlefield$/i.test(text) || /^(Attacker|Blocker)s?:/i.test(text)) return undefined;
  const ability = text.match(/^(.+?) activates: .+ from (.+)$/);
  if (ability) return `${ability[1]} activates ${ability[2]}`;
  return text.replace(/ from hand$/i, "").replace(/ during the game\.?$/i, "").replace(/ to Player\b/, " to you");
}

export function ActionStrip({ log, viewerName, top }: { log: GameLogEntry[]; viewerName?: string; top: number }) {
  const [line, setLine] = useState<{ id: string; text: string; tint?: string }>();
  const seen = useRef<string | undefined>(undefined);
  const last = log[log.length - 1];
  useEffect(() => {
    if (!last || last.id === seen.current) return;
    const first = seen.current === undefined;
    seen.current = last.id;
    if (first) return;   // joining or resuming a game: nothing just happened
    const shown = arenaLogLine(last);
    if (shown.kind !== "event") return;
    const text = new GameLogPresentation(last.message).plainText;
    if (viewerName && text.startsWith(viewerName)) return;
    const short = stripText(text);
    if (!short) return;
    setLine({ id: last.id, text: short, tint: shown.tint });
    const timer = window.setTimeout(() => setLine((current) => (current?.id === last.id ? undefined : current)), SHOWN_FOR);
    return () => window.clearTimeout(timer);
  }, [last, viewerName]);
  if (!line) return null;
  return <div key={line.id} className="aactionstrip" style={{ top, ["--tint" as string]: line.tint ?? "#ffd675" }} role="status" data-id="arena.actionStrip"><i /><span>{line.text}</span></div>;
}
