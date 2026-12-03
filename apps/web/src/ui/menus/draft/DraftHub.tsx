/**
 * Commander Draft from the Play panel: "Create a draft" (pack draft or Classic; solo, private or public; 2–4 players; the
 * pick timer; house rules that leave strategies out of every pack), then the draft, then the deck, then the game. A solo
 * pack draft is kept as its settings and steps (`mm.web.draft.v2`), so a reload carries on; Classic keeps its own
 * (DraftScreen.tsx). Online drafts run through DraftRoom (draftRoom.ts) and come back here for the screens.
 */
import { useEffect, useMemo, useState } from "react";
import type { AIDeck } from "../../../core/aiDeckPool";
import { personasFor } from "../../../core/aiPersonas";
import { type Catalogue, loadCatalogue } from "../../../core/deckStudio/catalogue";
import type { CuratedList } from "../../../core/deckStudio/fill";
import { buildDeck, type DraftDeck, draftPool } from "../../../core/draft/commanderDraft";
import {
  aiPackDraft, type DraftStep, draftedCards, HOUSE_RULES, type HouseRule, PACKS, packDraftOver, packDraftPool, replayPackDraft,
} from "../../../core/draft/packDraft";
import { gameAudio } from "../../audio";
import { useReducedMotion } from "../../motion";
import { draftAIDeck, DraftScreen, hasSavedDraft } from "../DraftScreen";
import { BackChevron, Btn, Caps, Checkbox, PlayButton, Segmented } from "../kit";
import type { DraftSeat } from "./DraftChrome";
import { PackDraftBuild } from "./PackDraftBuild";
import { PackDraftScreen } from "./PackDraftScreen";
import "./draft.css";

const STORE = "mm.web.draft.v2";
const SETTINGS = "mm.web.draft.settings";

export type LobbyKind = "solo" | "private" | "public";
export interface DraftOptions { format: "packs" | "classic"; lobby: LobbyKind; players: 2 | 3 | 4; aiFill: boolean; timer: boolean; rules: HouseRule[] }
export interface SavedPackDraft { v: 2; seed: number; seat: number; players: number; rules: HouseRule[]; timer: boolean; steps: DraftStep[]; deck?: DraftDeck }

const read = <T,>(key: string): T | undefined => { try { return JSON.parse(localStorage.getItem(key) ?? "null") ?? undefined; } catch { return undefined; } };
const write = (key: string, value: unknown) => { try { if (value === undefined) localStorage.removeItem(key); else localStorage.setItem(key, JSON.stringify(value)); } catch { /* the draft still runs */ } };

/** Whether a draft of either kind is under way (the Play panel's plaque reads Continue). */
export const hasAnyDraft = () => readPackDraft() !== undefined || hasSavedDraft();
export const readPackDraft = (): SavedPackDraft | undefined => {
  const saved = read<SavedPackDraft>(STORE);
  return saved && saved.v === 2 && typeof saved.seed === "number" && Array.isArray(saved.steps) ? saved : undefined;
};
const defaultOptions = (): DraftOptions => ({ format: "packs", lobby: "solo", players: 2, aiFill: true, timer: true, rules: [], ...(read<Partial<DraftOptions>>(SETTINGS) ?? {}) });

export function DraftHub({ curated, youName, close, play, online, resumeClassic }: {
  curated: readonly CuratedList[];
  youName: string;
  close: () => void;
  /** Your deck against the AI drafters' decks, all in the engine's "draft" format. */
  play: (mine: AIDeck, opponents: AIDeck[]) => void;
  /** Opens an online draft lobby with these options (signed in); undefined hides Private and Public. */
  online?: (options: DraftOptions) => void;
  /** A Classic draft is under way: open it straight away. */
  resumeClassic?: boolean;
}) {
  const [catalogue, setCatalogue] = useState<Catalogue>();
  const [failed, setFailed] = useState(false);
  useEffect(() => { loadCatalogue().then(setCatalogue, () => setFailed(true)); }, []);
  const [saved, setSavedRaw] = useState<SavedPackDraft | undefined>(readPackDraft);
  const setSaved = (next: SavedPackDraft | undefined) => { write(STORE, next); setSavedRaw(next); };
  const [classic, setClassic] = useState(resumeClassic === true);
  const [options, setOptionsRaw] = useState<DraftOptions>(defaultOptions);
  const setOptions = (next: DraftOptions) => { write(SETTINGS, next); setOptionsRaw(next); };
  const still = useReducedMotion();

  const base = useMemo(() => (catalogue ? draftPool(catalogue, curated) : undefined), [catalogue, curated]);
  const pool = useMemo(() => (catalogue && base && saved ? packDraftPool(base, catalogue, saved.rules) : undefined), [catalogue, base, saved?.rules.join(",")]);
  const state = useMemo(() => (pool && catalogue && saved ? replayPackDraft(pool, catalogue, saved.seed, saved.seat, saved.steps) : undefined), [pool, catalogue, saved]);
  // The AI drafters' whole drafts: known from the seed, revealed as you go.
  const rivals = useMemo(() => (pool && catalogue && saved
    ? personasFor(saved.seed, saved.players - 1).map((persona, i) => ({ persona, state: aiPackDraft(pool, catalogue, saved.seed, i + 1) })) : []), [pool, catalogue, saved?.seed, saved?.players]);

  if (classic) return <DraftScreen curated={curated} close={() => setClassic(false)} play={(mine, opponent) => play(mine, [opponent])} />;
  if (failed) return <div className="mstudio"><p className="mempty">The cards didn't load.</p></div>;
  if (!catalogue || !base) return <div className="mstudio"><p className="mempty">Loading cards…</p></div>;

  if (!saved) {
    return <DraftLobby options={options} setOptions={setOptions} canHost={online !== undefined} back={close}
      start={() => {
        if (options.format === "classic") { setClassic(true); return; }
        if (options.lobby !== "solo" && online) { online(options); return; }
        gameAudio.play("shuffle");
        setSaved({ v: 2, seed: Math.floor(Math.random() * 2 ** 31), seat: 0, players: options.players, rules: options.rules, timer: options.timer, steps: [] });
      }} />;
  }
  if (!pool || !state) {
    return <div className="mstudio mdraftstart"><div className="mcard mdraftintro"><p>This draft no longer matches the cards.</p>
      <Btn kind="primary" onClick={() => setSaved(undefined)}>New Draft</Btn></div></div>;
  }
  const mine = state.pack - 1;
  const others: DraftSeat[] = rivals.map(({ persona, state: theirs }) => ({
    id: persona.id, name: persona.name, kind: "ai", color: persona.color,
    // They draft alongside you: their commander shows once you have chosen yours.
    commander: state.commander ? theirs.commander : undefined, progress: Math.min(PACKS, mine + 0.5) / PACKS,
  }));
  if (!packDraftOver(state)) {
    return <PackDraftScreen catalogue={catalogue} pool={pool} settings={{ seed: saved.seed, seat: saved.seat, timer: saved.timer }} steps={saved.steps}
      setSteps={(steps) => setSaved({ ...saved, steps })} others={others} youName={youName} still={still}
      leave={close} />;
  }
  const opponents = rivals.map(({ persona, state: theirs }, i) => {
    const deck = buildDeck(draftedCards(theirs), base, catalogue, theirs.commander);
    return deck ? draftAIDeck(deck, persona.name, `draft-ai-${i + 1}`, catalogue) : undefined;
  }).filter((d): d is AIDeck => d !== undefined);
  return <PackDraftBuild catalogue={catalogue} base={base} pool={pool} state={state} deck={saved.deck} setDeck={(deck) => setSaved({ ...saved, deck })}
    opponents={rivals.map(({ persona, state: theirs }) => ({ id: persona.id, name: persona.name, kind: "ai" as const, color: persona.color, commander: theirs.commander, progress: 1 }))}
    restart={() => setSaved(undefined)} close={close}
    play={(deck) => play(draftAIDeck(deck, `Draft · ${deck.commander}`, "draft-you", catalogue), opponents)} />;
}

/** "Create a draft" (the Manafold layout Caleb liked, in our glass): every choice on one page. */
export function DraftLobby({ options, setOptions, canHost, back, start }: {
  options: DraftOptions; setOptions: (o: DraftOptions) => void; canHost: boolean; back: () => void; start: () => void;
}) {
  const set = (patch: Partial<DraftOptions>) => setOptions({ ...options, ...patch });
  const packs = options.format === "packs";
  const online = packs && options.lobby !== "solo";
  return (
    <div className="mstudio pdraftlobby" role="dialog" aria-label="Create a draft" data-id="draft.lobby">
      <div className="mcard plobby mscroll">
        <header className="plobbyhead"><BackChevron onBack={back} /><h1>Create a Draft</h1></header>
        <section>
          <Caps text="Format" />
          <Segmented id="draft.format" options={[{ value: "packs", label: "13 Packs" }, { value: "classic", label: "Classic" }]} value={options.format}
            onChange={(format) => set({ format })} stretch />
        </section>
        {packs && <>
          <section>
            <Caps text="Card pool" />
            <div className="plobbypool"><b>MagicMobile decks</b><small>Every card the app's decks play</small></div>
          </section>
          <section>
            <Caps text="Lobby" />
            <Segmented id="draft.lobbyKind" options={[{ value: "public", label: "Public" }, { value: "private", label: "Private" }, { value: "solo", label: "Solo" }]}
              value={canHost ? options.lobby : "solo"} onChange={(lobby) => set({ lobby })} stretch />
            {!canHost && <p className="mnote">Sign in to draft with other people.</p>}
          </section>
          <section>
            <Caps text="Players" />
            <Segmented id="draft.players" options={[{ value: 2, label: "2" }, { value: 3, label: "3" }, { value: 4, label: "4" }]} value={options.players}
              onChange={(players) => set({ players })} stretch />
          </section>
          <section className="plobbytoggles">
            {online && <Checkbox id="draft.aiFill" title="AI fills empty seats" on={options.aiFill} onChange={(aiFill) => set({ aiFill })} />}
            <Checkbox id="draft.timer" title="Pick timer" on={options.timer} onChange={(timer) => set({ timer })} />
          </section>
          <section>
            <Caps text="Leave out of every pack" />
            <div className="prules" data-id="draft.rules">
              {HOUSE_RULES.map((rule) => {
                const on = options.rules.includes(rule.id);
                return (
                  <button key={rule.id} type="button" className={`prule ${on ? "on" : ""}`} aria-pressed={on} data-id={`draft.rule.${rule.id}`}
                    onClick={() => { gameAudio.play("ui-toggle"); set({ rules: on ? options.rules.filter((r) => r !== rule.id) : [...options.rules, rule.id] }); }}>
                    {on && <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5l14 14M19 5 5 19" /></svg>}{rule.title}
                  </button>
                );
              })}
            </div>
          </section>
        </>}
        {!packs && <p className="mnote">Three 20-card packs, two picks a turn, passed around seven AI drafters.</p>}
        <footer className="plobbyfoot">
          <PlayButton size={19} id="draft.start" onClick={start}>{online && canHost ? "Open the Lobby" : "Start Draft"}</PlayButton>
        </footer>
      </div>
    </div>
  );
}
