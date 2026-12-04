/**
 * Drafting pack by pack (core/draft/packDraft.ts), laid out after Caleb's Manafold screenshots in our own look: "Pack 3 of
 * 13" with the pack dots, the players' portraits and the timer ring across the top; the pack in the middle (sealed, torn
 * open, its cards dealt from the stack that slid out of it, then flipping in best-last with a glow in their tier's colour);
 * "Deck", the keep dots and "Pick 5 more" at
 * the bottom. Hold any card to read it. The state is only the seed and the steps, so a reload replays the draft.
 */
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import type { Catalogue } from "../../../core/deckStudio/catalogue";
import {
  autoStep, bestKeep, type BoosterChoice, cardTier, chooseCommander, type DraftStep, keepCards, keepCount, PACKS,
  type PackDraftPool, type PackDraftState, packStage, replayPackDraft, themeTitle,
} from "../../../core/draft/packDraft";
import { gameAudio } from "../../audio";
import { cardImageURL } from "../../cardArt";
import { Btn, CloseButton } from "../kit";
import { Pack3DView } from "./BoosterPack";
import type { PackRect } from "./Pack3D";
import { type DraftSeat, KeepDots, PackDots, SeatRow, TimerRing, useCountdown } from "./DraftChrome";
import { CardReader, PremiumCard } from "./PremiumCard";

/** The deal: each card leaves the stack `gap` seconds after the one before and takes `fly` to reach its place. */
const DEAL = { fly: 0.5, gap: (cards: number) => (cards > 6 ? 0.045 : 0.07) };
const dealSeconds = (cards: number) => DEAL.fly + (cards - 1) * DEAL.gap(cards);

/** Seconds each step gets with the pick timer on; "More time" adds MORE once a pack. */
export const DRAFT_TIMES = { commander: 60, booster: 25, keep: 60, more: 20 };

export interface PackDraftSettings { seed: number; seat: number; timer: boolean }

export function PackDraftScreen({ catalogue, pool, settings, steps, setSteps, others, youName, leave, still, voice }: {
  catalogue: Catalogue; pool: PackDraftPool; settings: PackDraftSettings;
  steps: DraftStep[]; setSteps: (steps: DraftStep[]) => void;
  /** The other players, AI or friends. */
  others: DraftSeat[];
  youName: string;
  leave: () => void;
  still: boolean;
  voice?: { on: boolean; toggle: () => void };
}) {
  const state = useMemo(() => replayPackDraft(pool, catalogue, settings.seed, settings.seat, steps), [pool, catalogue, settings.seed, settings.seat, steps]);
  const stage = state ? packStage(state) : "done";
  /** The pack on screen: sealed until torn, then its cards flip in. Keyed by pack so a new one starts sealed. */
  const [torn, setTorn] = useState<string>();
  const packKey = state ? `${state.pack}-${stage === "keep" ? "k" : stage}` : "x";
  const sealed = (stage === "commander" || stage === "keep") && torn !== packKey;
  const [revealed, setRevealed] = useState(false);
  useEffect(() => { setRevealed(false); }, [torn, packKey]);
  /** Where the opened pack's card stack stood: the cards are dealt from there to their places, face down. */
  const [deal, setDeal] = useState<PackRect>();
  useEffect(() => setDeal(undefined), [packKey]);
  const grid = useRef<HTMLDivElement>(null);
  const [chosen, setChosen] = useState<string[]>([]);
  useEffect(() => setChosen([]), [packKey]);
  const [reading, setReading] = useState<{ name: string; held: boolean }>();
  const [deckOpen, setDeckOpen] = useState(false);
  const [moreUsed, setMoreUsed] = useState<number>();

  // The flips end on their own; after the last one, cards answer taps. Plain cards flip first, then blue, then gold after a
  // beat; until then the better cards' backs glow in their colour, so you see what is coming (Caleb, 2026-12-03).
  const showing = !sealed && stage !== "booster" && state !== undefined;
  const shown = state ? (stage === "commander" ? state.commanderPack : state.opened?.cards ?? []) : [];
  const lead = deal && !still ? dealSeconds(shown.length) : 0;
  const flips = useMemo(() => {
    const rank = { plain: 0, blue: 1, gold: 2 } as const;
    const step = stage === "commander" ? 0.22 : 0.16;
    const tiers = shown.map((name) => cardTier(pool, name));
    const order = tiers.map((tier, i) => ({ tier, i })).sort((a, b) => rank[a.tier] - rank[b.tier] || a.i - b.i);
    const delays: number[] = [];
    let at = 0.12 + lead;
    order.forEach(({ tier, i }, k) => {
      if (k > 0 && tier !== order[k - 1]!.tier) at += tier === "gold" ? 0.55 : 0.2;
      delays[i] = at; at += tier === "gold" ? 0.5 : step;
    });
    return { delays, end: at + 0.6, golds: order.filter((o) => o.tier === "gold").map((o) => delays[o.i]!) };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pool, stage, shown.join("|"), lead]);
  // Deal: every card starts on the stack (first out on top) and flies to its place, measured before the first paint.
  useLayoutEffect(() => {
    const el = grid.current;
    if (!deal || still || !el) return;
    const cards = [...el.children] as HTMLElement[];
    const gap = DEAL.gap(cards.length);
    const cx = deal.left + deal.width / 2, cy = deal.top + deal.height / 2;
    const flights = cards.map((card, i) => {
      const box = card.getBoundingClientRect();
      const dx = cx - (box.left + box.width / 2), dy = cy - (box.top + box.height / 2), scale = deal.width / box.width;
      card.style.zIndex = String(cards.length - i);
      const flight = card.animate([{ transform: `translate(${dx}px, ${dy}px) scale(${scale})` }, { transform: "none" }],
        { duration: DEAL.fly * 1000, delay: i * gap * 1000, easing: "cubic-bezier(.2,.75,.25,1)", fill: "backwards" });
      const done = () => { card.style.zIndex = ""; };
      flight.onfinish = done; flight.oncancel = done;
      return flight;
    });
    const sounds = flights.map((_, i) => window.setTimeout(() => gameAudio.play("card-draw"), (i * gap + DEAL.fly * 0.6) * 1000));
    return () => { flights.forEach((f) => f.cancel()); sounds.forEach((t) => window.clearTimeout(t)); };
  }, [deal, still]);
  useEffect(() => {
    if (!showing || revealed) return;
    const timer = window.setTimeout(() => setRevealed(true), still ? 0 : flips.end * 1000);
    const sounds = still ? [] : flips.golds.map((at) => window.setTimeout(() => gameAudio.play("spell-big"), (at + 0.25) * 1000));
    return () => { window.clearTimeout(timer); sounds.forEach((t) => window.clearTimeout(t)); };
  }, [showing, revealed, flips, still]);

  const push = (step: DraftStep) => setSteps([...steps, step]);
  const advance = (next: PackDraftState) => setSteps(next.steps);
  const seconds = !settings.timer || !state || stage === "done" ? undefined : DRAFT_TIMES[stage];
  const clock = useCountdown(seconds, packKey, sealed || reading !== undefined || deckOpen, () => {
    if (!state) return;
    // Time's up: keep what you chose and fill the rest with the best cards, or take the best commander, or a booster.
    if (stage === "keep") {
      const need = keepCount(state);
      const fill = [...chosen, ...bestKeep(state, pool).filter((n) => !chosen.includes(n))].slice(0, need);
      advance(keepCards(state, fill, pool, catalogue));
    } else if (stage === "commander" && chosen[0]) advance(chooseCommander(state, chosen[0], pool, catalogue));
    else advance(autoStep(state, pool, catalogue));
  });

  if (!state) return <div className="pdraft"><p className="mempty">This draft no longer matches the cards. Start a new one.</p><Btn kind="secondary" onClick={leave}>Leave</Btn></div>;

  const need = stage === "commander" ? 1 : keepCount(state);
  const cards = stage === "commander" ? state.commanderPack : state.opened?.cards ?? [];
  const toggle = (name: string) => {
    if (!revealed) return;
    if (chosen.includes(name)) { gameAudio.play("ui-toggle"); setChosen(chosen.filter((n) => n !== name)); return; }
    if (need === 1) { gameAudio.play("card-pickup"); setChosen([name]); return; }
    if (chosen.length >= need) { gameAudio.play("ui-error"); return; }
    gameAudio.play("card-pickup");
    setChosen([...chosen, name]);
  };
  const confirm = () => {
    gameAudio.play("ui-confirm");
    if (stage === "commander") push({ kind: "commander", name: chosen[0] });
    else push({ kind: "keep", names: chosen });
  };
  const choose = (choice: BoosterChoice) => { push({ kind: "booster", choice }); };
  const lineFor = stage === "commander" ? "Choose a commander" : stage === "booster" ? "Choose a booster" : `Keep ${need}`;
  const you: DraftSeat = { id: "you", name: youName, commander: state.commander, progress: (state.pack - 1) / PACKS, kind: "you" };
  const pickedTitle = state.opened ? (state.opened.rolled ? `${themeTitle(state.opened.theme)} · Rolled` : themeTitle(state.opened.theme)) : "Commanders";
  const reveal = () => { if (!revealed) { setRevealed(true); setDeal(undefined); } };

  return (
    <div className={`pdraft ${still ? "still" : ""}`} role="dialog" aria-label="Commander Draft" data-id="draft.screen">
      <header className="pdrafthead">
        <div className="pdrafttitle">
          <h2>Pack {Math.min(state.pack, PACKS)} of {PACKS} <span>· {lineFor}</span></h2>
          <PackDots total={PACKS} current={state.pack} />
        </div>
        <SeatRow seats={[you, ...others]} />
        <div className="pdraftclock">
          {seconds !== undefined && <TimerRing left={clock.left} total={seconds + (moreUsed === state.pack ? DRAFT_TIMES.more : 0)} />}
          {seconds !== undefined && moreUsed !== state.pack && (
            <Btn kind="secondary" compact className="pill" id="draft.moreTime" onClick={() => { setMoreUsed(state.pack); clock.add(DRAFT_TIMES.more); }}>More time</Btn>
          )}
          {voice && (
            <button type="button" className={`pmic ${voice.on ? "on" : ""}`} aria-pressed={voice.on} aria-label={voice.on ? "Mute" : "Talk"} onClick={voice.toggle}>
              <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3" />{!voice.on && <path d="M4 4l16 16" />}</svg>
            </button>
          )}
          <CloseButton label="Leave the draft" id="draft.leave" onClose={leave} />
        </div>
      </header>

      <main className="pdraftstage" onPointerDown={() => { if (!sealed && stage !== "booster") reveal(); }}>
        {stage === "booster" && (
          <Pack3DView mode="choose" still={still}
            items={[...(state.offers ?? []).map((theme) => ({ look: theme, title: themeTitle(theme), count: "12 cards · keep 5", id: `draft.booster.${theme}` })),
              { look: "roll" as const, title: "Roll for One", count: "One gold card", id: "draft.booster.roll" }]}
            onChoose={(i) => choose(state.offers?.[i] ?? "roll")} />
        )}
        {sealed && (
          <div className="pseal">
            <Pack3DView key={packKey} mode="tear" still={still}
              items={[{ look: stage === "commander" ? "commander" : state.opened!.theme, title: pickedTitle,
                count: stage === "commander" ? "Six commanders" : "12 cards · keep 5" }]}
              opened={(from) => { setTorn(packKey); setDeal(from); if (still) setRevealed(true); }} />
          </div>
        )}
        {!sealed && stage !== "booster" && (
          <div ref={grid} className={`pgrid ${stage === "commander" ? "commanders" : "pack12"}`} data-id="draft.cards">
            {cards.map((name, i) => (
              <PremiumCard key={name} name={name} tier={cardTier(pool, name)} selected={chosen.includes(name)}
                dim={revealed && chosen.length >= need && need > 1 && !chosen.includes(name)}
                delay={revealed ? 0 : flips.delays[i] ?? 0} id={`draft.card.${i}`}
                onClick={() => { reveal(); toggle(name); }} onRead={(n, held) => setReading({ name: n, held })} />
            ))}
          </div>
        )}
        {!sealed && stage !== "booster" && !revealed && !still && <p className="phint floating">Tap anywhere to speed it up</p>}
      </main>

      <footer className="pdraftfoot">
        <Btn kind="secondary" compact className="pill" id="draft.deck" onClick={() => setDeckOpen(true)}>Deck {state.picks.length + (state.commander ? 1 : 0)}</Btn>
        {stage !== "booster" && !sealed && <KeepDots need={need} chosen={chosen.length} />}
        <span className="grow" />
        {stage !== "booster" && !sealed && (
          <Btn kind="primary" id="draft.keep" disabled={chosen.length !== need} onClick={confirm}>
            {chosen.length === need ? (stage === "commander" ? `Keep ${chosen[0]}` : `Keep these ${need}`) : stage === "commander" ? "Choose one" : `Pick ${need - chosen.length} more`}
          </Btn>
        )}
      </footer>

      {deckOpen && <DeckDrawer state={state} catalogue={catalogue} close={() => setDeckOpen(false)} read={(n) => setReading({ name: n, held: false })} />}
      {reading && <CardReader name={reading.name} held={reading.held} text={catalogue.card(reading.name)?.oracleText} typeLine={catalogue.card(reading.name)?.typeLine}
        close={() => setReading(undefined)} />}
    </div>
  );
}

/** Your deck so far, grouped by what the cards are, with a small mana curve. */
export function DeckDrawer({ state, catalogue, close, read }: { state: PackDraftState; catalogue: Catalogue; close: () => void; read: (name: string) => void }) {
  const groups = useMemo(() => groupPicks(state.picks, catalogue), [state.picks, catalogue]);
  const curve = useMemo(() => {
    const out = Array.from({ length: 8 }, () => 0);
    for (const name of state.picks) {
      const card = catalogue.card(name);
      if (card?.types?.includes("LAND")) continue;
      out[Math.min(7, Math.round(card?.manaValue ?? 0))] += 1;
    }
    return out;
  }, [state.picks, catalogue]);
  const top = Math.max(1, ...curve);
  return (
    <div className="pdrawerdim" onClick={close}>
      <aside className="pdrawer mcard" role="dialog" aria-label="Your deck" onClick={(e) => e.stopPropagation()} data-id="draft.deckDrawer">
        <header><h3>Your deck · {state.picks.length + (state.commander ? 1 : 0)}</h3><CloseButton onClose={close} /></header>
        {state.commander && (
          <button type="button" className="pdrawercmd" onClick={() => read(state.commander!)}>
            <img src={cardImageURL(state.commander, "art_crop")} alt="" crossOrigin="anonymous" />
            <span><small>Commander</small><b>{state.commander}</b></span>
          </button>
        )}
        <div className="pcurve" aria-label="Mana curve">
          {curve.map((n, i) => <span key={i}><i style={{ height: `${(n / top) * 100}%` }} /><small>{i === 7 ? "7+" : i}</small></span>)}
        </div>
        <div className="pdrawerlist mscroll">
          {state.picks.length === 0 && <p className="mempty">Nothing kept yet</p>}
          {groups.map(({ key, names }) => (
            <div key={key}>
              <div className="mdeckgroup"><span className="mcaps" style={{ fontSize: 9.5 }}>{key}</span><b>{names.length}</b></div>
              {names.map((name) => <button key={name} type="button" className="mdeckline" onClick={() => read(name)}><span className="grow"><span>{name}</span></span></button>)}
            </div>
          ))}
        </div>
      </aside>
    </div>
  );
}

export function groupPicks(picks: readonly string[], catalogue: Catalogue) {
  const order = ["Creatures", "Instants", "Sorceries", "Artifacts", "Enchantments", "Planeswalkers", "Lands", "Other"];
  const label = (name: string) => {
    const types = catalogue.card(name)?.types ?? [];
    return types.includes("LAND") ? "Lands" : types.includes("CREATURE") ? "Creatures" : types.includes("PLANESWALKER") ? "Planeswalkers"
      : types.includes("INSTANT") ? "Instants" : types.includes("SORCERY") ? "Sorceries" : types.includes("ARTIFACT") ? "Artifacts"
        : types.includes("ENCHANTMENT") ? "Enchantments" : "Other";
  };
  const out = new Map<string, string[]>();
  for (const name of picks) out.set(label(name), [...(out.get(label(name)) ?? []), name]);
  return order.filter((key) => out.has(key)).map((key) => ({ key, names: out.get(key)!.sort() }));
}
