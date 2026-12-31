/**
 * A card's rules text as the showcase look writes it (iOS ShowcaseText): reminder text gone, and abilities that are single
 * keywords sharing one line ("Flying, ward 2").
 */
const KEYWORDS = new Set(["flying", "trample", "vigilance", "deathtouch", "haste", "lifelink", "flash", "reach", "menace", "hexproof", "indestructible",
  "first strike", "double strike", "defender", "changeling", "shroud", "prowess", "cascade", "convoke"]);
const isKeywords = (line: string) => line.toLowerCase().split(", ")
  .every((part) => KEYWORDS.has(part.trim()) || /^(ward|toxic|annihilator|bushido|protection from) ?[\w—{}]+$/.test(part.trim()));

export function showcaseLines(oracle: string): string[] {
  const out: string[] = [];
  let held: string[] = [];
  const flush = () => { if (held.length > 0) out.push(held.join(", ")); held = []; };
  for (const raw of oracle.replace(/<[^>]+>/g, "").replace(/&mdash;?/g, "—").replace(/&bull;?/g, "•").replace(/ ?\([^)]*\)/g, "").split("\n")) {
    const line = raw.trim();
    if (!line) continue;
    if (isKeywords(line)) { held.push(held.length === 0 ? line : line[0].toLowerCase() + line.slice(1)); continue; }
    flush();
    out.push(line);
  }
  flush();
  return out;
}

/** The name before its title: "Krenko" for "Krenko, Mob Boss". */
export const shortName = (name: string) => name.split(" // ")[0].split(",")[0];
/** "Legendary Creature", or "Creature — Goblin": the short form that fits a small card. */
export const shortType = (typeLine = "") => {
  const line = typeLine.split(" // ")[0];
  return /^(Legendary|Artifact Creature)/.test(line) ? line.split(" — ")[0] : line;
};
/** A card's ink: the dark ground its art sinks into and the bright tone of its type line. */
export const showcaseInk = (colors: readonly string[] = []): "M" | "W" | "U" | "B" | "R" | "G" | "C" =>
  colors.length > 1 ? "M" : ((colors[0] as "W" | undefined) ?? "C");
