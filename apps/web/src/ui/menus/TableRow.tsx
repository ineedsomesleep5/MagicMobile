/**
 * The table for a game you set up yourself (iOS ArenaTableRow): Random, or one by name, in the opponent row's glass
 * pop-over. Quick Match's Advanced and the Custom Table show it; every other game draws its own (tables.ts).
 */
import { useEffect, useRef, useState } from "react";
import { gameAudio } from "../audio";
import { ARENA_TABLES, isArenaTable, RANDOM_TABLE, TABLE_TITLES } from "../arena/tables";

export const TABLE_PICK_KEY = "mm.web.arenaTablePick";

/** `tables`: the ones you may pick (the season pass's, outside Advanced and Custom); every table when left out. */
export function TableRow({ pick, setPick, tables = ARENA_TABLES }: { pick: string; setPick: (value: string) => void; tables?: readonly string[] }) {
  const [open, setOpen] = useState(false);
  const chosen = isArenaTable(pick) && tables.includes(pick) ? pick : undefined;
  const list = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    list.current?.querySelector(".on")?.scrollIntoView({ block: "center" });
    const close = (e: PointerEvent) => { if (!list.current?.parentElement?.contains(e.target as Node)) setOpen(false); };
    const key = (e: KeyboardEvent) => { if (e.key === "Escape") { e.stopPropagation(); setOpen(false); } };
    window.addEventListener("pointerdown", close);
    window.addEventListener("keydown", key, true);
    return () => { window.removeEventListener("pointerdown", close); window.removeEventListener("keydown", key, true); };
  }, [open]);
  const title = chosen ? TABLE_TITLES[chosen] : "Random";
  const choose = (value: string) => { gameAudio.play("ui-tap"); setPick(value); setOpen(false); };
  return (
    <div className="mopponent">
      <button type="button" className="mopponentrow" data-id="table.pick" aria-expanded={open} aria-label={`Table, ${title}`}
        onClick={() => { gameAudio.play("ui-open"); setOpen(!open); }}>
        <span>Table</span><em>{title}</em>
        <svg className="mchev" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7" /></svg>
      </button>
      {open && (
        <div ref={list} className="mpopover glass" role="listbox">
          <button type="button" role="option" aria-selected={!chosen} className={!chosen ? "on" : ""} onClick={() => choose(RANDOM_TABLE)}><i />Random</button>
          {ARENA_TABLES.filter((table) => tables.includes(table)).map((table) => (
            <button key={table} type="button" role="option" aria-selected={table === chosen} className={table === chosen ? "on" : ""}
              onClick={() => choose(table)}><i />{TABLE_TITLES[table]}</button>
          ))}
        </div>
      )}
    </div>
  );
}
