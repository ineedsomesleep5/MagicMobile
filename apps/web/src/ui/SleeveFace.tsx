/**
 * A season's card sleeve (Caleb, 2026-12-02: "the season sleeve looks just like the normal one"): an opaque cloth in the
 * season's two shades with a quilted lattice, a double trim in its metal, corner studs, MagicMobile's mark engraved in
 * the middle and a slow foil sheen. Sized by its box (CSS), so the same face serves the menus (SleeveCard), your library
 * on the board (ArenaPile) and the flip of every card you draw (ArenaCard). Palettes: core/seasonPass.ts sleevePalette.
 */
import { type CSSProperties, useId } from "react";
import { sleevePalette } from "../core/seasonPass";
import { BRAND_MARK } from "./menus/brandMarkPaths";
import "./sleeveFace.css";

/** `living`: the season pass's living sleeve (75 XP): light drifts through the cloth and the mark breathes. */
export function SleeveFace({ season, className = "", living = false }: { season: string; className?: string; living?: boolean }) {
  const { edge, glow, deep, mid } = sleevePalette(season);
  const id = useId().replace(/:/g, "");
  return (
    <div className={`sleeveface ${living ? "living" : ""} ${className}`} aria-hidden="true"
      style={{ ["--edge" as string]: edge, ["--glow" as string]: glow, ["--deep" as string]: deep, ["--mid" as string]: mid } as CSSProperties}>
      {living && <i className="sleevelife" />}
      <i className="sleevelattice" />
      <i className="sleevetrim" />
      <svg className="sleevemark" viewBox="150 120 700 760">
        <defs>
          <linearGradient id={`sm${id}`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#fff6dc" /><stop offset=".45" stopColor={edge} /><stop offset="1" stopColor={mid} /></linearGradient>
        </defs>
        <path d={BRAND_MARK.cardFrame} fill={`url(#sm${id})`} />
        <path d={BRAND_MARK.sparkle} fill={`url(#sm${id})`} />
        <path d={BRAND_MARK.monogram} fill={`url(#sm${id})`} />
      </svg>
      <i className="sleevestuds" />
      <i className="sleevesheen" />
    </div>
  );
}
