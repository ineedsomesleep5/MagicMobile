/**
 * The draft's header pieces: the pick timer as a ring that turns red near the end with "More time" beside it, the
 * players as round portraits with a ring for how far each has drafted (open seats dashed), and the pack dots.
 */
import { useEffect, useRef, useState } from "react";
import { cardImageURL } from "../../cardArt";
import { gameAudio } from "../../audio";

/** A countdown that calls `expired` once at zero; it holds while `paused` (a pack tearing, a card read). */
export function useCountdown(seconds: number | undefined, key: string, paused: boolean, expired: () => void) {
  const [left, setLeft] = useState(seconds ?? 0);
  const remaining = useRef((seconds ?? 0) * 1000);
  const fired = useRef(false);
  const run = useRef(expired);
  run.current = expired;
  useEffect(() => { remaining.current = (seconds ?? 0) * 1000; fired.current = false; setLeft(seconds ?? 0); }, [key, seconds]);
  useEffect(() => {
    if (seconds === undefined || paused) return;
    let last = performance.now();
    const timer = window.setInterval(() => {
      const now = performance.now();
      remaining.current -= now - last; last = now;
      const s = Math.max(0, Math.ceil(remaining.current / 1000));
      setLeft((old) => { if (s !== old && s <= 5 && s > 0) gameAudio.play("ui-tick"); return s; });
      if (remaining.current <= 0 && !fired.current) { fired.current = true; run.current(); }
    }, 250);
    return () => window.clearInterval(timer);
  }, [seconds, paused, key]);
  const add = (extra: number) => { remaining.current += extra * 1000; fired.current = false; setLeft(Math.ceil(remaining.current / 1000)); };
  return { left, add };
}

export function TimerRing({ left, total }: { left: number; total: number }) {
  const r = 19, c = 2 * Math.PI * r;
  const share = total > 0 ? Math.max(0, Math.min(1, left / total)) : 0;
  const urgent = left <= 10;
  return (
    <span className={`ptimer ${urgent ? "urgent" : ""}`} role="timer" aria-label={`${left} seconds left`}>
      <svg viewBox="0 0 44 44" aria-hidden="true">
        <circle cx="22" cy="22" r={r} className="ptimertrack" />
        <circle cx="22" cy="22" r={r} className="ptimerarc" strokeDasharray={`${share * c} ${c}`} transform="rotate(-90 22 22)" />
      </svg>
      <b>{left}</b>
    </span>
  );
}

export interface DraftSeat {
  id: string;
  name: string;
  /** Their commander once chosen: the portrait shows its art. */
  commander?: string;
  /** 0–1: how far they've drafted. */
  progress: number;
  kind: "you" | "ai" | "friend" | "open";
  color?: string;
  /** Voice: talking now. */
  talking?: boolean;
}

export function SeatPortrait({ seat, size = 40 }: { seat: DraftSeat; size?: number }) {
  const r = size / 2 - 2, c = 2 * Math.PI * r;
  const initial = seat.name.replace(/^Old /, "")[0]?.toUpperCase() ?? "?";
  return (
    <span className={`pseat ${seat.kind} ${seat.talking ? "talking" : ""}`} style={{ width: size, height: size, ["--seat" as string]: seat.color ?? "#e8be70" }}
      title={seat.kind === "open" ? "Open seat" : seat.name} aria-label={seat.kind === "open" ? "Open seat" : seat.name}>
      {seat.kind !== "open" && (seat.commander
        ? <img src={cardImageURL(seat.commander, "art_crop")} alt="" crossOrigin="anonymous" draggable={false} />
        : <b>{initial}</b>)}
      {seat.kind !== "open" && (
        <svg viewBox={`0 0 ${size} ${size}`} aria-hidden="true">
          <circle cx={size / 2} cy={size / 2} r={r} className="pseatring" strokeDasharray={`${Math.max(0, Math.min(1, seat.progress)) * c} ${c}`}
            transform={`rotate(-90 ${size / 2} ${size / 2})`} />
        </svg>
      )}
      {seat.kind === "ai" && <i className="pseatai" aria-hidden="true">AI</i>}
    </span>
  );
}

export function SeatRow({ seats }: { seats: DraftSeat[] }) {
  return <div className="pseats" data-id="draft.seats">{seats.map((seat) => <SeatPortrait key={seat.id} seat={seat} />)}</div>;
}

export function PackDots({ total, current }: { total: number; current: number }) {
  return <span className="pdots" aria-label={`Pack ${current} of ${total}`}>{Array.from({ length: total }, (_, i) => <i key={i} className={i + 1 < current ? "done" : i + 1 === current ? "now" : ""} />)}</span>;
}

export function KeepDots({ need, chosen }: { need: number; chosen: number }) {
  return (
    <span className="pkeep" aria-label={`${chosen} of ${need} chosen`}>
      <span className="pkeepdots">{Array.from({ length: need }, (_, i) => <i key={i} className={i < chosen ? "on" : ""} />)}</span>
      <b>{chosen} of {need}</b>
    </span>
  );
}
