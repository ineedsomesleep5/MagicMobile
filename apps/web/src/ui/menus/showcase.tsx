/**
 * The showcase card look, the swelling gauges, the bracket page and the Recommended page (iOS DeckStudio/Showcase). The art
 * runs to a card's edges and sinks into ink of its colour, with live text on top; bars swell where the deck sits.
 */
import { useEffect, useMemo, useRef, useState } from "react";
import { type BracketReport, type BracketRules, CommanderBracket, DeckBracketPreference } from "../../core/brackets";
import type { Catalogue, CatalogueCard } from "../../core/deckStudio/catalogue";
import { type CardFaces, type ComboIndex, loadFaces, loadRecommendations, type NearCombo } from "../../core/deckStudio/deckData";
import { basicLandNames, type DeckDraft, DraftPresentation } from "../../core/deckStudio/draft";
import { deckNeeds, FILL_TARGETS, type NeedKey } from "../../core/deckStudio/fill";
import { DeckRecommender, filterCount, NO_FILTER, type RecommendFilter, type RecommendInput, type Upgrade } from "../../core/deckStudio/recommend";
import { shortName, shortType, showcaseInk, showcaseLines } from "../../core/deckStudio/showcaseText";
import { gameAudio } from "../audio";
import { ManaSymbol, RulesText } from "../arena/Symbols";
import { cardImageURL, hasChosenArt, manaSymbols, showcaseArtURL } from "../cardArt";
import { Btn, SearchField } from "./kit";
import "./showcase.css";

let faces: CardFaces | undefined;
function useFaces(): CardFaces | undefined {
  const [known, setKnown] = useState(faces);
  useEffect(() => { if (!known) loadFaces().then((value) => { faces = value; setKnown(value); }, () => undefined); }, [known]);
  return known;
}

/** A card in the showcase look: `compact` shows only its name, cost and stats (a strip, a combo's pieces). `width` in px. */
export function ShowcaseCard({ name, card, width = 150, compact }: { name: string; card?: CatalogueCard; width?: number; compact?: boolean }) {
  const known = useFaces();
  if (hasChosenArt(name)) return <img className="shprinted" style={{ width }} src={cardImageURL(name, "normal")} alt={name} crossOrigin="anonymous" loading="lazy" draggable={false} />;
  const stats = known?.stats(name), artist = known?.artist(name);
  return (
    <span className={`shcard ink${showcaseInk(card?.colors ?? card?.colorIdentity)} ${compact ? "compact" : ""}`} style={{ ["--u" as string]: `${width / (compact ? 104 : 171)}px`, width }}>
      <img src={showcaseArtURL(name)} alt="" crossOrigin="anonymous" loading="lazy" draggable={false} onError={(event) => { event.currentTarget.style.visibility = "hidden"; }} />
      <i className="shfade" aria-hidden="true" />
      <span className="shcost" aria-hidden="true">{manaSymbols(card?.manaCost?.split("{*}")[0]).slice(0, compact ? 5 : 9).map((symbol, i) => <ManaSymbol key={i} symbol={symbol} />)}</span>
      {compact ? <span className="shfoot"><b>{shortName(name)}</b>{stats && <em>{stats}</em>}</span> : (
        <span className="shbody">
          <b>{name}</b>
          <small>{shortType(card?.typeLine)}</small>
          <span className="shrules">{showcaseLines(card?.oracleText ?? "").map((line, i) => <span key={i}><RulesText text={line} cardName={shortName(name)} /></span>)}</span>
          <span className="shfoot"><i>{artist && `Art: ${artist}`}</i>{stats && <em>{stats}</em>}</span>
        </span>
      )}
    </span>
  );
}

/** Three cards side by side with their names, as a plan's cover. */
function ShowcaseFan({ names, catalogue }: { names: string[]; catalogue: Catalogue }) {
  return <span className="shfan">{names.slice(0, 3).map((name) => <ShowcaseCard key={name} name={name} card={catalogue.card(name)} width={84} compact />)}</span>;
}

// ---------- the gauges

const BRACKET_TONES = [[143, 214, 194], [143, 199, 232], [250, 214, 133], [255, 157, 82], [255, 122, 102]];
export function bracketTone(level: number): string {
  const at = Math.min(4, Math.max(0, level - 1)), low = Math.min(3, Math.floor(at)), by = at - low;
  return `rgb(${BRACKET_TONES[low].map((v, i) => Math.round(v + (BRACKET_TONES[low + 1][i] - v) * by)).join(" ")})`;
}
const swell = (distance: number, spread: number) => Math.exp(-((distance / spread) ** 2));

/** The small gauge beside a bracket's name. */
export function BracketSwell({ bracket, width = 84 }: { bracket: CommanderBracket; width?: number }) {
  return (
    <span className="shswell" style={{ width }} aria-hidden="true">
      {Array.from({ length: 21 }, (_, i) => {
        const level = 1 + (i / 20) * 4, s = swell(level - bracket, 0.62);
        return <i key={i} style={{ height: 4 + 11 * s, opacity: 0.24 + 0.76 * s, background: bracketTone(level) }} />;
      })}
    </span>
  );
}

const DIAL = { x: 170, y: 186, r: 112 };
const dialAngle = (level: number) => ((-92 + 46 * (level - 1)) * Math.PI) / 180;
const dialPoint = (level: number, radius: number) => [DIAL.x + Math.sin(dialAngle(level)) * radius, DIAL.y - Math.cos(dialAngle(level)) * radius] as const;

/** The bracket dial: 1 to 5 round an arc, the bars tallest where the deck sits. Drag along it, use the arrows, or pick a number. */
function BracketDial({ bracket, choose }: { bracket: CommanderBracket; choose: (bracket: CommanderBracket) => void }) {
  const [drag, setDrag] = useState<number>();
  const box = useRef<HTMLDivElement>(null);
  const level = drag ?? bracket;
  const pick = (next: number) => { if (next !== bracket) { gameAudio.play("ui-tap"); choose(CommanderBracket.clamping(next)); } };
  const move = (e: React.PointerEvent) => {
    const rect = box.current!.getBoundingClientRect(), scale = rect.width / 340;
    const degrees = (Math.atan2((e.clientX - rect.left) / scale - DIAL.x, DIAL.y - (e.clientY - rect.top) / scale) * 180) / Math.PI;
    const next = Math.min(5, Math.max(1, 1 + (degrees + 92) / 46));
    setDrag(next); pick(Math.round(next));
  };
  const [gx, gy] = dialPoint(level, DIAL.r - 13);
  return (
    <div ref={box} className="shdial" role="slider" tabIndex={0} aria-label="Bracket" aria-valuemin={1} aria-valuemax={5} aria-valuenow={bracket} aria-valuetext={CommanderBracket.title(bracket)}
      style={{ ["--tone" as string]: bracketTone(bracket) }}
      onKeyDown={(e) => { const by = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[e.key]; if (by) { e.preventDefault(); pick(Math.min(5, Math.max(1, bracket + by))); } }}
      onPointerDown={(e) => { if ((e.target as Element).tagName !== "BUTTON") { e.currentTarget.setPointerCapture(e.pointerId); move(e); } }}
      onPointerMove={(e) => { if (drag !== undefined) move(e); }} onPointerUp={() => setDrag(undefined)} onPointerCancel={() => setDrag(undefined)}>
      <svg viewBox="0 0 340 226" aria-hidden="true">
        {Array.from({ length: 69 }, (_, i) => {
          const at = 0.82 + (i / 68) * 4.36, s = swell(at - level, 0.42), whole = Math.abs(at - Math.round(at)) < 0.033;
          const [x1, y1] = dialPoint(at, DIAL.r), [x2, y2] = dialPoint(at, DIAL.r + (whole ? 13 : 8) + 26 * s);
          return <line key={i} x1={x1} y1={y1} x2={x2} y2={y2} stroke={bracketTone(at)} strokeWidth={3.5} strokeLinecap="round" opacity={0.26 + 0.74 * s} />;
        })}
        <rect x={gx - 5} y={gy - 5} width={10} height={10} rx={2} fill="#fff6e2" transform={`rotate(45 ${gx} ${gy})`} />
      </svg>
      {CommanderBracket.all.map((item) => {
        const [x, y] = dialPoint(item, DIAL.r + 54);
        return <button key={item} type="button" tabIndex={-1} className={item === bracket ? "on" : ""} style={{ left: `${(x / 340) * 100}%`, top: `${(y / 226) * 100}%` }}
          aria-label={CommanderBracket.title(item)} onClick={() => pick(item)}>{item}</button>;
      })}
      <span className="shdialname"><b>{bracket}</b><strong>{CommanderBracket.name(bracket)}</strong></span>
    </div>
  );
}

// ---------- the bracket page

const RULE_ICONS = { fast: "M13 3 6 13.5h5L10.5 21 18 10h-5.200z", combo: "M9.5 14.500l5-5M8 11l-2.5 2.500a3.5 3.5 0 0 0 5 5L13 16M16 13l2.5-2.500a3.5 3.5 0 0 0-5-5L11 8", turns: "M19 12a7 7 0 1 1-2.2-5.100M19 4v4h-4", land: "M3 19h18L15 8l-3.6 6L9 11z" };

/**
 * A deck's bracket on the dial, what that bracket allows, and what the list holds against it (iOS DeckBracketSheet). The
 * player may call the deck higher than its list shows; a bracket the list is too strong for says which cards stand in the way.
 */
export function BracketPage({ rules, report, fixed, declared, declare, commanders = [], card, takeOut, close }: {
  rules: BracketRules; report: BracketReport; fixed?: CommanderBracket; declared?: CommanderBracket;
  /** Set when the player may label this deck. */
  declare?: (bracket: CommanderBracket | undefined) => void;
  commanders?: string[]; card?: (name: string) => CatalogueCard | undefined; takeOut?: (names: string[]) => void; close: () => void;
}) {
  const effective = fixed ?? DeckBracketPreference.effective(report.minimum, declared);
  const [bracket, look] = useState(effective);
  const limits = rules.limits(bracket);
  const over = bracket >= report.minimum ? [] : rules.cardsOver(bracket, report, new Set(commanders));
  const fits = bracket === effective || DeckBracketPreference.choices(report.minimum).includes(bracket);
  const count = report.gameChangers.length, most = limits?.maxGameChangers ?? null;
  const upTo = (value: number | null | undefined) => (value === null || value === undefined ? "Allowed" : value === 0 ? "None" : `Up to ${value}`);
  const rows: [keyof typeof RULE_ICONS, string, string, number, boolean][] = [
    ["fast", "Fast mana", upTo(limits?.maxFastMana), report.fastMana.length, report.fastMana.length > (limits?.maxFastMana ?? Infinity)],
    ["combo", "Two-card combos", limits?.combos === false ? "None" : "Allowed", report.combos.length, limits?.combos === false && report.combos.length > 0],
    ["turns", "Extra turns", upTo(limits?.maxExtraTurns), report.extraTurns.length, report.extraTurns.length > (limits?.maxExtraTurns ?? Infinity)],
    ["land", "Mass land denial", limits?.massLandDenial === false ? "None" : "Allowed", report.massLandDenial.length, limits?.massLandDenial === false && report.massLandDenial.length > 0],
  ];
  return (
    <div className="shbracket" style={{ ["--tone" as string]: bracketTone(bracket) }} data-id="bracket.page">
      <BracketDial bracket={bracket} choose={look} />
      <p>{CommanderBracket.blurb(bracket)}</p>
      <section>
        <header><h3>Game Changers</h3>
          <span className={most !== null && count > most ? "bad" : "good"}>
            {most !== null && most + count > 0 && <i aria-hidden="true">{Array.from({ length: Math.max(most, Math.min(count, 8)) }, (_, i) => <u key={i} className={`${i < count ? "on" : ""} ${i < most ? "" : "bad"}`} />)}</i>}
            {most === null ? "No limit" : count > most ? `${count - most} too many` : most === 0 ? "None" : `${count} of ${most}`}</span></header>
        {count > 0 && <div className="shrail">{report.gameChangers.map((name) => <span key={name} className={over.includes(name) ? "going" : ""}><ShowcaseCard name={name} card={card?.(name)} width={96} compact /></span>)}</div>}
      </section>
      <div className="shrulesgrid">
        {rows.map(([icon, title, value, held, bad]) => (
          <span key={icon} className={bad ? "bad" : value === "None" ? "" : "good"}>
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d={RULE_ICONS[icon]} /></svg>
            <span><b>{title}</b><small>{value}{held > 0 && ` · you have ${held}`}</small></span>
          </span>
        ))}
      </div>
      <footer>
        <strong className={fits ? "good" : "bad"} role="status">{fits ? "Your deck fits" : over.length === 1 ? `${over[0]} has to go` : `${over.length} cards have to go`}</strong>
        {fits && declare && <Btn onClick={() => { declare(bracket === report.minimum ? undefined : bracket); close(); }} id="bracket.use">{`Use ${CommanderBracket.name(bracket)}`}</Btn>}
        {!fits && takeOut && over.length > 0 && <Btn onClick={() => takeOut(over)} id="bracket.takeOut">{over.length === 1 ? "Take it out" : "Take them out"}</Btn>}
      </footer>
    </div>
  );
}

// ---------- recommended

type Kind = "all" | "picks" | "upgrades" | "combos" | "creatures" | "instants" | "sorceries" | "enchantments" | "artifacts" | "planeswalkers" | "lands" | "ramp" | "cardFlow" | "interaction" | "boardWipe";
const KINDS: [Kind, string][] = [["all", "All"], ["picks", "Top picks"], ["upgrades", "Upgrades"], ["combos", "Combos"], ["creatures", "Creatures"], ["instants", "Instants"], ["sorceries", "Sorceries"],
  ["enchantments", "Enchantments"], ["artifacts", "Artifacts"], ["planeswalkers", "Planeswalkers"], ["lands", "Lands"], ["ramp", "Ramp"], ["cardFlow", "Card draw"],
  ["interaction", "Removal"], ["boardWipe", "Wipes"]];
const SHELVES: Kind[] = ["picks", "upgrades", "combos", "creatures", "instants", "sorceries", "enchantments", "artifacts", "planeswalkers", "lands"];
function holds(kind: Kind, card: CatalogueCard): boolean {
  const is = (type: string) => card.types?.includes(type) === true, land = is("LAND");
  switch (kind) {
    case "all": case "picks": return !land;
    case "upgrades": case "combos": return false;
    case "lands": return land;
    case "creatures": return is("CREATURE") && !land;
    case "instants": return is("INSTANT");
    case "sorceries": return is("SORCERY");
    case "enchantments": return is("ENCHANTMENT") && !is("CREATURE") && !land;
    case "artifacts": return is("ARTIFACT") && !is("CREATURE") && !land;
    case "planeswalkers": return is("PLANESWALKER");
    default: return !land && card.roles.includes(kind);
  }
}

const PLAN_KEY = "mm.web.deckPlans";
/** The plan the player picked for these commanders (theme ids), kept in this browser. */
export const deckPlan = (commanders: string[]): string[] => plans()[[...commanders].sort().join("|")] ?? [];

/** The recommendations, once the catalogue and the combos are in. */
export function useRecommender(catalogue?: Catalogue, combos?: ComboIndex): DeckRecommender | undefined {
  const [engine, setEngine] = useState<DeckRecommender>();
  useEffect(() => {
    if (!catalogue || !combos) return;
    let live = true;
    loadRecommendations().then((file) => { if (live) setEngine(new DeckRecommender(file, (name) => catalogue.card(name), combos)); }, () => undefined);
    return () => { live = false; };
  }, [catalogue, combos]);
  return engine;
}
const plans = (): Record<string, string[]> => { try { return JSON.parse(localStorage.getItem(PLAN_KEY) ?? "{}") as Record<string, string[]>; } catch { return {}; } };

/** Upgrades need a deck to read: before this many cards every card is still an open question. */
const UPGRADES_FROM = 20;

/**
 * What the player wants to see (Caleb, 2026-12-30: "recommend certain things we choose or want"): words, mana, colours,
 * what a card does, new cards and hidden gems. It lies on the page and folds away; what is asked for stays lit.
 */
function Filters({ filter, set, engine, commanders, colours }: {
  filter: RecommendFilter; set: (filter: RecommendFilter) => void; engine: DeckRecommender; commanders: string[]; colours: string[];
}) {
  const [open, setOpen] = useState(false);
  const [more, setMore] = useState(false);
  const wants = useMemo(() => engine.wants(commanders), [engine, commanders]);
  const asked = filterCount(filter) - (filter.text.trim() ? 1 : 0);
  const toggle = <T,>(list: T[], item: T) => (list.includes(item) ? list.filter((x) => x !== item) : [...list, item]);
  const change = (next: Partial<RecommendFilter>) => { gameAudio.play("ui-tap"); set({ ...filter, ...next }); };
  const chip = (label: string, on: boolean, press: () => void) => <button key={label} type="button" className={on ? "on" : ""} aria-pressed={on} onClick={press}>{label}</button>;
  const shown = more ? wants : wants.filter((want, index) => index < 12 || filter.wants.includes(want.id));
  return (
    <div className="shfilter" data-id="deckStudio.recommended.filter">
      <div className="shfilterhead">
        <SearchField placeholder="What do you want?" value={filter.text} onChange={(text) => set({ ...filter, text })} />
        <button type="button" className={`shfilterword ${open || asked > 0 ? "on" : ""}`} aria-expanded={open} data-id="deckStudio.recommended.filters" onClick={() => { gameAudio.play("ui-tap"); setOpen(!open); }}>
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h16M7 12h10M10 17h4" /></svg>{asked > 0 ? `Filters ${asked}` : "Filters"}</button>
        {filterCount(filter) > 0 && <button type="button" className="shfilterword" onClick={() => change(NO_FILTER)}>Clear</button>}
      </div>
      {open && (
        <div className="shfilters">
          <div className="shmana" role="group" aria-label="Mana value">{[0, 1, 2, 3, 4, 5, 6, 7].map((cost) => (
            <button key={cost} type="button" className={filter.costs.includes(cost) ? "on" : ""} aria-pressed={filter.costs.includes(cost)} aria-label={cost === 7 ? "7 or more mana" : `${cost} mana`}
              onClick={() => change({ costs: toggle(filter.costs, cost) })}><ManaSymbol symbol={String(cost)} />{cost === 7 && <b>+</b>}</button>))}
            {colours.length > 0 && <i aria-hidden="true" />}
            {[...colours, "C"].filter(() => colours.length > 0).map((colour) => (
              <button key={colour} type="button" className={filter.colours.includes(colour) ? "on" : ""} aria-pressed={filter.colours.includes(colour)} aria-label={`Color ${colour}`}
                onClick={() => change({ colours: toggle(filter.colours, colour) })}><ManaSymbol symbol={colour} /></button>))}
          </div>
          <div className="shwants" role="group" aria-label="What it does">
            {chip("New cards", filter.fresh, () => change({ fresh: !filter.fresh }))}
            {chip("Hidden gems", filter.gems, () => change({ gems: !filter.gems }))}
            {shown.map((want) => chip(want.label, filter.wants.includes(want.id), () => change({ wants: toggle(filter.wants, want.id) })))}
            <button type="button" className="shmore" onClick={() => { gameAudio.play("ui-tap"); setMore(!more); }}>{more ? "Fewer" : "More"}</button>
          </div>
        </div>
      )}
    </div>
  );
}

/**
 * Recommended (Caleb, 2026-12-30): what to add to this deck, best first, by kind, each with why (core recommend.ts). Cards
 * that would push the deck past its bracket are left out.
 */
export function Recommended({ draft, catalogue, engine, near, rules, bracket, count, add, remove, swap, inspect }: {
  draft: DeckDraft; catalogue: Catalogue; engine?: DeckRecommender; near: NearCombo[]; rules: BracketRules; bracket: CommanderBracket;
  count: (name: string) => number; add?: (name: string) => void; remove: (name: string) => void; swap?: (old: string, next: string) => void; inspect: (name: string) => void;
}) {
  const commanders = useMemo(() => DraftPresentation.commanders(draft), [draft]);
  const key = [...commanders].sort().join("|");
  const [kind, setKind] = useState<Kind>("all");
  const [filter, setFilter] = useState<RecommendFilter>(NO_FILTER);
  const [plan, setPlan] = useState<string[]>(() => deckPlan(commanders));
  const choosePlan = (id: string) => {
    gameAudio.play("ui-tap");
    const next = plan.includes(id) ? plan.filter((x) => x !== id) : [...plan, id].slice(-2);
    setPlan(next);
    localStorage.setItem(PLAN_KEY, JSON.stringify({ ...plans(), [key]: next }));
  };
  const deck = useMemo(() => draft.rows.filter((row) => DraftPresentation.section(row) === "deck").map((row) => row.cardName), [draft]);
  const input: RecommendInput = useMemo(() => {
    const held = [...deck, ...commanders];
    return { commanders, deck, plan, excluded: new Set([...rules.blocked(bracket, rules.evaluate(held), held), ...basicLandNames]) };
  }, [commanders, deck, plan, rules, bracket]);
  const ranked = useMemo(() => (engine ? { all: engine.recommend(input), picks: engine.recommend({ ...input, popular: 0.3 }) } : undefined), [engine, input]);
  const upgrades = useMemo<Upgrade[]>(() => (engine && swap && deck.length >= UPGRADES_FROM ? engine.upgrades(input) : []), [engine, input, deck, swap === undefined]); // eslint-disable-line react-hooks/exhaustive-deps
  const wanted = useMemo(() => (engine && filterCount(filter) > 0
    ? upgrades.map((u) => ({ ...u, better: u.better.filter((card) => engine.allows(card, filter)) })).filter((u) => u.better.length > 0) : upgrades), [engine, upgrades, filter]);
  const shelves = useMemo(() => {
    const out = new Map<Kind, { card: CatalogueCard; reason: string }[]>();
    if (!engine || !ranked) return out;
    const asked = filterCount(filter) > 0, keep = (list: typeof ranked.all) => (asked ? list.filter(({ card }) => engine.allows(card, filter)) : list);
    const all = keep(ranked.all), picks = keep(ranked.picks);
    for (const [id] of KINDS) {
      if (id === "all" || id === "combos" || id === "upgrades") continue;
      const from = id === "picks" ? picks : all;
      out.set(id, from.filter(({ card }) => holds(id, card)).slice(0, 60).map(({ card }) => ({ card, reason: engine.reason(card, input) })));
    }
    return out;
  }, [engine, ranked, input, filter]);
  // The covers stay put while cards go in, so only the commander decides them.
  const covers = useMemo(() => {
    if (!engine) return [];
    const used = new Set<string>();
    return engine.themes(commanders).slice(0, 6).flatMap((theme) => {
      const cover = engine.showing(theme.id, { commanders, excluded: new Set(rules.gameChangers) }).map((r) => r.card.name).filter((name) => !used.has(name)).slice(0, 3);
      if (cover.length < 3) return [];
      cover.forEach((name) => used.add(name));
      return [{ theme, cover }];
    });
  }, [engine, key, rules]); // eslint-disable-line react-hooks/exhaustive-deps
  const needs = new Map(deckNeeds(draft, catalogue).map((need) => [need.key, need]));
  const size = (id: Kind) => (id === "combos" ? (filterCount(filter) > 0 ? 0 : near.length) : id === "upgrades" ? wanted.length : id === "all" ? 1 : shelves.get(id)?.length ?? 0);

  const tile = ({ card, reason }: { card: CatalogueCard; reason: string }) => {
    const held = count(card.name) > 0;
    return (
      <div key={card.name} className="shtile">
        <button type="button" className="shopen" onClick={() => inspect(card.name)} aria-label={`Inspect ${card.name}`}><ShowcaseCard name={card.name} card={card} /></button>
        {add && <button type="button" className={`shadd ${held ? "on" : ""}`} aria-label={held ? `Remove ${card.name} from deck` : `Add ${card.name} to deck`}
          onClick={() => { gameAudio.play("ui-tap"); if (held) remove(card.name); else add(card.name); }}>
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d={held ? "M5 12.500l4.5 4.500L19 7.5" : "M12 5v14M5 12h14"} /></svg></button>}
        <small>{reason}</small>
      </div>
    );
  };
  const upgrade = ({ card: old, better }: Upgrade, whole: boolean) => (
    <div key={old.name} className="shupgrade">
      <button type="button" className="shold" onClick={() => inspect(old.name)} aria-label={`Inspect ${old.name}, in your deck`}><ShowcaseCard name={old.name} card={old} width={104} compact /></button>
      <svg className="sharrow" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12h15M13 6l6 6-6 6" /></svg>
      {better.slice(0, whole ? 3 : 1).map((card) => {
        const cheaper = (old.manaValue ?? 0) - (card.manaValue ?? 0);
        return (
          <div key={card.name} className="shtile">
            <button type="button" className="shopen" onClick={() => inspect(card.name)} aria-label={`Inspect ${card.name}`}><ShowcaseCard name={card.name} card={card} /></button>
            <button type="button" className="shadd" aria-label={`Swap ${old.name} for ${card.name}`} onClick={() => { gameAudio.play("ui-tap"); swap!(old.name, card.name); }}>
              <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 4L3.500 7.500 7 11M4 7.500h14M17 13l3.500 3.500L17 20M20 16.500H6" /></svg></button>
            <small>{cheaper > 0 ? `${cheaper} mana cheaper` : engine!.reason(card, input)}</small>
          </div>
        );
      })}
    </div>
  );
  const combo = ({ combo: item, missing }: NearCombo) => (
    <div key={item.id} className="shcombo">
      <div>{item.cards.slice(0, 3).map((name) => (
        <button key={name} type="button" className={name === missing ? "missing" : ""} onClick={() => inspect(name)} aria-label={`Inspect ${name}`}>
          <ShowcaseCard name={name} card={catalogue.card(name)} width={item.cards.length > 2 ? 82 : 116} compact /></button>
      ))}</div>
      <footer><span><b>{item.results[0]}</b>{item.cards.length === 2 && bracket < 4 && <small>Moves your deck to {CommanderBracket.name(4)}</small>}</span>
        {add && <Btn compact className="pill" onClick={() => add(missing)}>Add</Btn>}</footer>
    </div>
  );
  const shelf = (id: Kind, whole: boolean) => size(id) > 0 && (
    <section key={id} data-id={`deckStudio.recommended.shelf.${id}`}>
      <header><h3>{KINDS.find(([k]) => k === id)![1]}</h3>
        {!whole && <button type="button" onClick={() => { gameAudio.play("ui-tap"); setKind(id); }}>See all {size(id)}</button>}</header>
      <div className={whole ? (id === "upgrades" ? "shupgrades" : "shgrid") : "shrail"}>{id === "upgrades" ? wanted.slice(0, whole ? undefined : 8).map((u) => upgrade(u, whole)) : id === "combos" ? near.slice(0, whole ? undefined : 8).map(combo) : shelves.get(id)!.slice(0, whole ? undefined : 12).map(tile)}</div>
    </section>
  );
  return (
    <div className="shrec" data-id="deckStudio.recommended">
      {covers.length > 0 && (
        <div className="shrail shplans">{covers.map(({ theme, cover }) => (
          <button key={theme.id} type="button" className={plan.includes(theme.id) ? "on" : ""} aria-pressed={plan.includes(theme.id)} onClick={() => choosePlan(theme.id)}>
            <ShowcaseFan names={cover} catalogue={catalogue} /><b>{theme.label}</b></button>
        ))}</div>
      )}
      {engine && <Filters filter={filter} set={setFilter} engine={engine} commanders={commanders} colours={"WUBRG".split("").filter((c) => commanders.some((name) => catalogue.card(name)?.colorIdentity?.includes(c)))} />}
      <div className="shrail shkinds" role="radiogroup" aria-label="Kind">{KINDS.filter(([id]) => size(id) > 0).map(([id, title]) => {
        const need = id in FILL_TARGETS ? needs.get(id as NeedKey) : undefined;
        return <button key={id} type="button" role="radio" aria-checked={kind === id} className={kind === id ? "on" : ""} onClick={() => { gameAudio.play("ui-tap"); setKind(id); }}>
          {title}{need && ` ${need.have}/${need.target}`}</button>;
      })}</div>
      {!engine ? <p className="mempty">Loading cards…</p> : kind === "all" || size(kind) === 0 ? SHELVES.map((id) => shelf(id, false)) : shelf(kind, true)}
      {engine && SHELVES.every((id) => size(id) === 0) && <p className="mempty">No cards match</p>}
      <small className="mcredit">Card tags from <a href="https://tagger.scryfall.com" target="_blank" rel="noopener">Scryfall Tagger</a> (<a href="https://creativecommons.org/licenses/by/4.0/" target="_blank" rel="noopener">CC BY 4.0</a>), combos from <a href="https://commanderspellbook.com" target="_blank" rel="noopener">Commander Spellbook</a></small>
    </div>
  );
}
