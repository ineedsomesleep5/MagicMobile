/**
 * Commander Draft (core/draft/commanderDraft.ts) in the builder's frame (DeckStudio.tsx): the pack on the left, two cards
 * chosen a pick, your picks on the right; after the third pack, the same frame builds the deck (commander, drafted cards,
 * basics) and picks which AI drafter to play. The draft is kept as its seed and your picks, so a reload replays it.
 */
import { useEffect, useMemo, useState } from "react";
import type { AIDeck } from "../../core/aiDeckPool";
import { type Catalogue, loadCatalogue } from "../../core/deckStudio/catalogue";
import type { CuratedList } from "../../core/deckStudio/fill";
import {
  buildDeck, commanderOptions, deckProblems, deckSize, type DraftDeck, draftDeckList, draftOver, draftPool, type DraftPool, type DraftState,
  pick, pickNumber, PICKS_PER_TURN, spareCommander, splitBasics, startDraft,
} from "../../core/draft/commanderDraft";
import { gameAudio } from "../audio";
import { cardImageURL } from "../cardArt";
import { Btn, Caps, PlayButton } from "./kit";

const STORE = "mm.web.draft.v1";
const BASIC_FOR: Record<string, string> = { W: "Plains", U: "Island", B: "Swamp", R: "Mountain", G: "Forest" };
interface Saved { seed: number; turns: string[][] }

function readSaved(): Saved | undefined {
  try {
    const value = JSON.parse(localStorage.getItem(STORE) ?? "null") as Saved | null;
    return value && typeof value.seed === "number" && Array.isArray(value.turns) ? value : undefined;
  } catch { return undefined; }
}
/** Whether a draft is under way in this browser (the Play panel's plaque reads Continue). */
export const hasSavedDraft = () => readSaved() !== undefined;
function writeSaved(saved: Saved | undefined) {
  try { if (saved) localStorage.setItem(STORE, JSON.stringify(saved)); else localStorage.removeItem(STORE); } catch { /* the draft still runs */ }
}

/** Replays a saved draft; a pick that no longer fits (new cards since) starts a fresh one. */
function replay(saved: Saved, pool: DraftPool, catalogue: Catalogue): DraftState | undefined {
  let state = startDraft(pool, saved.seed);
  try { for (const turn of saved.turns) state = pick(state, turn, pool, catalogue); } catch { return undefined; }
  return state;
}

/** A drafted deck as the shell's AIDeck, so a draft game records like any other. */
export function draftAIDeck(deck: DraftDeck, name: string, id: string, catalogue: Catalogue): AIDeck {
  return { id, name, subtitle: "Commander Draft", colors: (catalogue.card(deck.commander)?.colorIdentity ?? []).join(""), commander: deck.commander,
    bracket: 2, deckList: draftDeckList(deck, name) };
}

export function DraftScreen({ curated, close, play }: {
  curated: readonly CuratedList[]; close: () => void;
  /** Your deck and the AI drafter's, both resolved with format "draft" by the shell. */
  play: (mine: AIDeck, opponent: AIDeck) => void;
}) {
  const [catalogue, setCatalogue] = useState<Catalogue>();
  const [failed, setFailed] = useState(false);
  useEffect(() => { loadCatalogue().then(setCatalogue, () => setFailed(true)); }, []);
  const pool = useMemo(() => (catalogue ? draftPool(catalogue, curated) : undefined), [catalogue, curated]);
  const [saved, setSaved] = useState<Saved | undefined>(readSaved);
  const state = useMemo(() => (pool && catalogue && saved ? replay(saved, pool, catalogue) : undefined), [pool, catalogue, saved]);
  const save = (next: Saved | undefined) => { writeSaved(next); setSaved(next); };

  if (failed) return <div className="mstudio"><p className="mempty">The cards didn't load.</p></div>;
  if (!catalogue || !pool) return <div className="mstudio"><p className="mempty">Loading cards…</p></div>;
  if (!state) {
    return (
      <div className="mstudio mdraftstart" role="dialog" aria-label="Commander Draft">
        <div className="mcard mdraftintro">
          <Caps text="Commander Draft" size={13} />
          <p>Three packs · two picks a turn · seven AI drafters</p>
          <div className="mideabuttons">
            <Btn kind="secondary" onClick={close}>Back</Btn>
            <Btn kind="primary" id="draft.start" onClick={() => { gameAudio.play("shuffle"); save({ seed: Math.floor(Math.random() * 2 ** 31), turns: [] }); }}>Start Draft</Btn>
          </div>
        </div>
      </div>
    );
  }
  return draftOver(state)
    ? <DraftBuild key={state.seed} state={state} pool={pool} catalogue={catalogue} close={close} restart={() => save(undefined)} play={play} />
    : <DraftPicks state={state} catalogue={catalogue} close={close} pick={(two) => { gameAudio.play("ui-tap"); save({ ...saved!, turns: [...saved!.turns, two] }); }} />;
}

function DraftPicks({ state, catalogue, close, pick: take }: { state: DraftState; catalogue: Catalogue; close: () => void; pick: (two: string[]) => void }) {
  const [chosen, setChosen] = useState<string[]>([]);
  useEffect(() => setChosen([]), [state]);
  const need = Math.min(PICKS_PER_TURN, state.packs[0].length);
  const { pack, pick: number } = pickNumber(state);
  const toggle = (name: string) => setChosen((now) => now.includes(name) ? now.filter((n) => n !== name) : now.length < need ? [...now, name] : [now[1] ?? now[0], name].slice(-need));
  return (
    <div className="mstudio" role="dialog" aria-label="Commander Draft">
      <div className="mbuilder">
        <section className="mbuilderleft mcard">
          <div className="mfilterline">
            <Caps text={`Pack ${pack} · Pick ${number}`} size={12} />
            <span className="grow" />
            <Btn kind="primary" compact className="pill" id="draft.pick" disabled={chosen.length !== need} onClick={() => take(chosen)}>
              {chosen.length === need ? `Take ${need === 1 ? "it" : "both"}` : `Choose ${need - chosen.length}`}
            </Btn>
          </div>
          <div className="mbuildergrid mscroll">
            <div className="msleeves" data-id="draft.pack">
              {state.packs[0].map((name) => (
                <button key={name} type="button" className={`mdraftcard ${chosen.includes(name) ? "on" : ""}`} aria-pressed={chosen.includes(name)}
                  aria-label={name} onClick={() => toggle(name)} onDoubleClick={() => need === 1 && take([name])}>
                  <img src={cardImageURL(name, "normal")} alt="" crossOrigin="anonymous" loading="lazy" draggable={false} />
                </button>
              ))}
            </div>
          </div>
        </section>
        <PicksColumn picks={state.picks[0]} catalogue={catalogue} close={close} />
      </div>
    </div>
  );
}

/** Your picks so far: commanders first, then by colour, with copies. */
function PicksColumn({ picks, catalogue, close }: { picks: string[]; catalogue: Catalogue; close: () => void }) {
  const groups = useMemo(() => {
    const counts = new Map<string, number>();
    for (const name of picks) counts.set(name, (counts.get(name) ?? 0) + 1);
    const label = (name: string) => {
      const card = catalogue.card(name);
      if (commanderOptions([name], catalogue).length > 0) return "Commanders";
      if (card?.types?.includes("LAND")) return "Lands";
      const identity = card?.colorIdentity ?? [];
      return identity.length === 0 ? "Colorless" : identity.length > 1 ? "Multicolor" : ({ W: "White", U: "Blue", B: "Black", R: "Red", G: "Green" } as Record<string, string>)[identity[0]];
    };
    const order = ["Commanders", "White", "Blue", "Black", "Red", "Green", "Multicolor", "Colorless", "Lands"];
    const out = new Map<string, [string, number][]>();
    for (const [name, count] of counts) { const key = label(name); out.set(key, [...(out.get(key) ?? []), [name, count]]); }
    return order.filter((key) => out.has(key)).map((key) => ({ key, rows: out.get(key)! }));
  }, [picks, catalogue]);
  return (
    <section className="mbuildercol mcard" data-id="draft.picks">
      <header className="mbuilderhead"><Caps text={`Your picks · ${picks.length}`} /><span className="grow" /><Btn kind="secondary" compact className="pill" onClick={close}>Leave</Btn></header>
      <div className="mdecklist mscroll">
        {picks.length === 0 && <p className="mempty">No picks yet</p>}
        {groups.map(({ key, rows }) => (
          <div key={key}>
            <div className="mdeckgroup"><Caps text={key} size={9.5} /><b>{rows.reduce((n, [, c]) => n + c, 0)}</b></div>
            {rows.map(([name, count]) => <div key={name} className="mdeckline"><span className="grow"><b>{count}</b><span>{name}</span></span></div>)}
          </div>
        ))}
      </div>
    </section>
  );
}

function DraftBuild({ state, pool, catalogue, close, restart, play }: {
  state: DraftState; pool: DraftPool; catalogue: Catalogue; close: () => void; restart: () => void; play: (mine: AIDeck, opponent: AIDeck) => void;
}) {
  // A drafter that took no commander gets one nobody drafted.
  const picks = useMemo(() => {
    const mine = state.picks[0];
    const spare = commanderOptions(mine, catalogue).length === 0 ? spareCommander(state, pool) : undefined;
    return spare ? [...mine, spare] : mine;
  }, [state, pool, catalogue]);
  const [deck, setDeck] = useState<DraftDeck | undefined>(() => buildDeck(picks, pool, catalogue));
  const rivals = useMemo(() => state.picks.slice(1).map((list, i) => {
    const built = buildDeck(list, pool, catalogue) ?? buildDeck([...list, spareCommander(state, pool) ?? ""], pool, catalogue);
    return built ? draftAIDeck(built, `Drafter ${i + 2}`, `draft-ai-${i + 2}`, catalogue) : undefined;
  }).filter((d): d is AIDeck => d !== undefined), [state, pool, catalogue]);
  const [rival, setRival] = useState(0);
  if (!deck) return <p className="mempty">No commander</p>;
  const identity = catalogue.card(deck.commander)?.colorIdentity ?? [];
  const inDeck = (name: string) => deck.cards.filter((n) => n === name).length;
  const owned = (name: string) => picks.filter((n) => n === name).length;
  const fits = (name: string) => (catalogue.card(name)?.colorIdentity ?? ["?"]).every((c) => identity.includes(c));
  const pool_ = [...new Set(picks)].filter((name) => name !== deck.commander).sort((a, b) => Number(fits(b)) - Number(fits(a)) || a.localeCompare(b));
  const problems = deckProblems(deck, catalogue);
  const size = deckSize(deck);
  const toggle = (name: string) => {
    if (!fits(name)) return;
    const cards = inDeck(name) < owned(name) ? [...deck.cards, name] : deck.cards.filter((n) => n !== name);
    setDeck({ ...deck, cards });
  };
  const lead = (name: string) => setDeck(buildDeck(picks, pool, catalogue, name) ?? deck);
  const basics = Object.keys(BASIC_FOR).filter((c) => identity.includes(c)).map((c) => BASIC_FOR[c]);
  const setBasic = (basic: string, delta: number) => setDeck({ ...deck, basics: { ...deck.basics, [basic]: Math.max(0, (deck.basics[basic] ?? 0) + delta) } });
  const fillBasics = () => {
    const room = 60 - 1 - deck.cards.length;
    setDeck({ ...deck, basics: splitBasics(room, identity, deck.cards, catalogue) });
  };
  const mine = draftAIDeck(deck, `Draft · ${deck.commander}`, "draft-you", catalogue);
  return (
    <div className="mstudio" role="dialog" aria-label="Build your draft deck">
      <div className="mbuilder">
        <section className="mbuilderleft mcard">
          <div className="mfilterline">
            <Caps text="Your pool" size={12} />
            <span className="grow" />
            <Btn kind="secondary" compact className="pill" onClick={() => setDeck(buildDeck(picks, pool, catalogue, deck.commander) ?? deck)}>Auto-build</Btn>
          </div>
          <div className="mbuildergrid mscroll">
            <div className="msleeves" data-id="draft.pool">
              {pool_.map((name) => (
                <button key={name} type="button" className={`mdraftcard ${inDeck(name) > 0 ? "on" : ""} ${fits(name) ? "" : "off"}`} aria-pressed={inDeck(name) > 0}
                  aria-label={`${name}, ${inDeck(name)} of ${owned(name)} in deck`} onClick={() => toggle(name)}>
                  <img src={cardImageURL(name, "normal")} alt="" crossOrigin="anonymous" loading="lazy" draggable={false} />
                  {owned(name) > 1 && <b className="mdraftcount">{inDeck(name)}/{owned(name)}</b>}
                </button>
              ))}
            </div>
          </div>
        </section>
        <section className="mbuildercol mcard" data-id="draft.deck">
          <header className="mbuilderhead"><Caps text={`Deck · ${size}/60`} /><span className="grow" />
            <Btn kind="secondary" compact className="pill" onClick={restart}>New draft</Btn></header>
          <div className="mdecklist mscroll">
            <Caps text="Commander" size={9.5} />
            <div className="mneeds">
              {[...new Set([deck.commander, ...commanderOptions(picks, catalogue)])].slice(0, 6).map((name) => (
                <button key={name} type="button" className={name === deck.commander ? "on" : ""} onClick={() => lead(name)}>{name}</button>
              ))}
            </div>
            <div className="mdeckgroup"><Caps text="Basic lands" size={9.5} /><b>{Object.values(deck.basics).reduce((a, b) => a + b, 0)}</b></div>
            {(basics.length > 0 ? basics : ["Wastes"]).map((basic) => (
              <div key={basic} className="mdeckline">
                <span className="grow"><b>{deck.basics[basic] ?? 0}</b><span>{basic}</span></span>
                <button type="button" className="mstep" aria-label={`Remove one ${basic}`} onClick={() => setBasic(basic, -1)}>−</button>
                <button type="button" className="mstep" aria-label={`Add one ${basic}`} onClick={() => setBasic(basic, 1)}>+</button>
              </div>
            ))}
            {size !== 60 && <Btn kind="secondary" compact className="pill" onClick={fillBasics}>Basics to 60</Btn>}
            {problems.map((problem) => <p key={problem} className="mnote warn">{problem}</p>)}
            <Caps text="Opponent" size={9.5} />
            <div className="mneeds">
              {rivals.map((r, i) => <button key={r.id} type="button" className={i === rival ? "on" : ""} onClick={() => setRival(i)}>{r.commander}</button>)}
            </div>
          </div>
          <footer className="mbuilderfoot">
            <Btn kind="secondary" compact className="mbuilderdone" onClick={close}>Done</Btn>
            <div className="mbuilderplay"><PlayButton size={17} id="draft.play" disabled={problems.length > 0 || !rivals[rival]} onClick={() => play(mine, rivals[rival])}>Play</PlayButton></div>
          </footer>
        </section>
      </div>
    </div>
  );
}
