/**
 * Commander Draft from the Play panel: "Create a draft" (pack draft or Classic; solo, private or public; 2–4 players; the
 * pick timer; house rules that leave strategies out of every pack), then the draft, then the deck, then the game. A solo
 * pack draft is kept as its settings and steps (`mm.web.draft.v2`), so a reload carries on; Classic keeps its own
 * (DraftScreen.tsx). Online drafts run through DraftRoom (draftRoom.ts) and come back here for the screens.
 */
import type { TableListing } from "../../../core/tableBrowser";
import type React from "react";
import { useEffect, useMemo, useRef, useState } from "react";
import { DraftRoom } from "../../../table/draftRoom";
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
import { BackChevron, Btn, Caps, PlayButton } from "../kit";
import { Pack3DView } from "./BoosterPack";
import type { DraftSeat } from "./DraftChrome";
import { OnlineDraft, type OnlineDraftPlay } from "./OnlineDraft";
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

export function DraftHub({ curated, youName, close, play, online, resumeClassic, joinCode, list }: {
  curated: readonly CuratedList[];
  youName: string;
  close: () => void;
  /** Your deck against the AI drafters' decks, all in the engine's "draft" format. */
  play: (mine: AIDeck, opponents: AIDeck[]) => void;
  /** Online drafts: how the finished decks reach a game table; undefined hides Private and Public. */
  online?: OnlineDraftPlay;
  /** A Classic draft is under way: open it straight away. */
  resumeClassic?: boolean;
  /** A public room picked in the table browser: join it at once. */
  joinCode?: string;
  /** Lists a public room in the table browser while it fills (undefined takes it off). */
  list?: (listing: TableListing | undefined) => void;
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
  const [room, setRoom] = useState<DraftRoom>();
  // A room picked in the table browser is joined once, on opening.
  const joinedFromBrowser = useRef(false);
  useEffect(() => {
    if (!joinCode || !online || joinedFromBrowser.current) return;
    joinedFromBrowser.current = true;
    const next = new DraftRoom(); next.join(joinCode, youName); setRoom(next);
  }, []);
  const [publicRoom, setPublicRoom] = useState(false);
  useEffect(() => () => room?.close(), [room]);
  const leaveRoom = () => { room?.leave(); setRoom(undefined); };

  const base = useMemo(() => (catalogue ? draftPool(catalogue, curated) : undefined), [catalogue, curated]);
  const pool = useMemo(() => (catalogue && base && saved ? packDraftPool(base, catalogue, saved.rules) : undefined), [catalogue, base, saved?.rules.join(",")]);
  const state = useMemo(() => (pool && catalogue && saved ? replayPackDraft(pool, catalogue, saved.seed, saved.seat, saved.steps) : undefined), [pool, catalogue, saved]);
  // The AI drafters' whole drafts: known from the seed, revealed as you go.
  const rivals = useMemo(() => (pool && catalogue && saved
    ? personasFor(saved.seed, saved.players - 1).map((persona, i) => ({ persona, state: aiPackDraft(pool, catalogue, saved.seed, i + 1) })) : []), [pool, catalogue, saved?.seed, saved?.players]);

  if (classic) return <DraftScreen curated={curated} close={() => setClassic(false)} play={(mine, opponent) => play(mine, [opponent])} />;
  if (failed) return <div className="mstudio"><p className="mempty">The cards didn't load.</p></div>;
  if (!catalogue || !base) return <div className="mstudio"><p className="mempty">Loading cards…</p></div>;

  if (room && online) {
    return <OnlineDraft room={room} catalogue={catalogue} base={base} youName={youName} still={still} play={online} leave={leaveRoom}
      list={publicRoom ? list : undefined} />;
  }
  if (!saved) {
    return <DraftLobby options={options} setOptions={setOptions} canHost={online !== undefined} back={close} still={still}
      join={(code) => { const next = new DraftRoom(); next.join(code, youName); setPublicRoom(false); setRoom(next); }}
      start={() => {
        if (options.format === "classic") { setClassic(true); return; }
        if (options.lobby !== "solo" && online) {
          const next = new DraftRoom();
          void next.host(youName, { seed: Math.floor(Math.random() * 2 ** 31), players: options.players, rules: options.rules, timer: options.timer, aiFill: options.aiFill });
          setPublicRoom(options.lobby === "public");
          setRoom(next);
          return;
        }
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

/** Line icons for the lobby's tiles (24-unit strokes). */
const ICON = {
  packs: "M7 3h10l1 2-1 2v12l1 2H6l1-2V7L6 5zM7 7h10M9.5 12.5l2.5-3 2.5 3-2.5 3z",
  classic: "M4 7.5 12 4l8 3.5-8 3.5zM4 12l8 3.5 8-3.5M4 16.5 12 20l8-3.5",
  public: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3.5 9h17M3.5 15h17M12 3c-2.6 2.6-3.6 5.6-3.6 9s1 6.4 3.6 9M12 3c2.6 2.6 3.6 5.6 3.6 9s-1 6.4-3.6 9",
  private: "M7 11V8a5 5 0 0 1 10 0v3M5.5 11h13v9.5h-13zM12 14.5v3",
  solo: "M12 4a3.6 3.6 0 1 1 0 7.2A3.6 3.6 0 0 1 12 4zM5 20.5c.6-4 3.4-6.3 7-6.3s6.4 2.3 7 6.3",
} as const;

function Tile({ on, onClick, icon, title, id, children }: { on: boolean; onClick: () => void; icon?: keyof typeof ICON; title: string; id: string; children?: React.ReactNode }) {
  return (
    <button type="button" role="radio" aria-checked={on} className={`ptile ${on ? "on" : ""}`} data-id={id}
      onClick={() => { gameAudio.play("ui-tap"); onClick(); }}>
      {icon && <svg viewBox="0 0 24 24" aria-hidden="true"><path d={ICON[icon]} /></svg>}
      {children}
      <b>{title}</b>
    </button>
  );
}

function Switch({ title, on, onChange, id }: { title: string; on: boolean; onChange: (on: boolean) => void; id: string }) {
  return (
    <button type="button" role="switch" aria-checked={on} className={`pswitch ${on ? "on" : ""}`} data-id={id}
      onClick={() => { gameAudio.play("ui-toggle"); onChange(!on); }}>
      <span>{title}</span><i aria-hidden="true" />
    </button>
  );
}

/** "Create a draft": the draft's own stage, its pack turning on the left (tap it to start), every choice as a tile on the right. */
export function DraftLobby({ options, setOptions, canHost, back, start, join, still }: {
  options: DraftOptions; setOptions: (o: DraftOptions) => void; canHost: boolean; back: () => void; start: () => void;
  /** Joins a friend's draft by its code. */
  join?: (code: string) => void;
  still: boolean;
}) {
  const set = (patch: Partial<DraftOptions>) => setOptions({ ...options, ...patch });
  const [code, setCode] = useState("");
  const validCode = /^[A-Z0-9]{6}$/.test(code);
  const packs = options.format === "packs";
  const lobby = canHost ? options.lobby : "solo";
  const online = packs && lobby !== "solo";
  const label = online ? "Open the Lobby" : "Start Draft";
  return (
    <div className="pdraft plobby" role="dialog" aria-label="Create a draft" data-id="draft.lobby">
      <header className="pdrafthead">
        <BackChevron onBack={back} />
        <div className="pdrafttitle"><h2>Create a Draft</h2></div>
        {canHost && join && (
          <div className="pjoin">
            <input className="mcode" value={code} maxLength={6} placeholder="CODE" spellCheck={false} aria-label="Draft code" data-id="draft.joinCode"
              onChange={(e) => setCode(e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ""))}
              onKeyDown={(e) => { if (e.key === "Enter" && validCode) join(code); }} />
            <Btn kind="secondary" compact className="pill" id="draft.join" disabled={!validCode} onClick={() => join(code)}>Join</Btn>
          </div>
        )}
      </header>
      <main className="plobbybody mscroll">
        <div className="plobbyhero">
          <div className="plobbypack">
            <Pack3DView key={options.format} mode="choose" still={still} onChoose={start}
              items={[packs ? { look: "commander", title: "Commander Draft", count: "13 packs", id: "draft.heroPack" }
                : { look: "roll", title: "Classic Draft", count: "3 packs", id: "draft.heroPack" }]} />
          </div>
          {!packs && <p className="mnote">Three 20-card packs, two picks a turn, passed around seven AI drafters.</p>}
        </div>
        <div className="plobbyopts">
          <section>
            <Caps text="Format" />
            <div className="ptiles" role="radiogroup" aria-label="Format">
              <Tile id="draft.format.packs" icon="packs" title="13 Packs" on={packs} onClick={() => set({ format: "packs" })} />
              <Tile id="draft.format.classic" icon="classic" title="Classic" on={!packs} onClick={() => set({ format: "classic" })} />
            </div>
          </section>
          {packs && <>
            {canHost && (
              <section>
                <Caps text="Lobby" />
                <div className="ptiles" role="radiogroup" aria-label="Lobby">
                  <Tile id="draft.lobbyKind.public" icon="public" title="Public" on={lobby === "public"} onClick={() => set({ lobby: "public" })} />
                  <Tile id="draft.lobbyKind.private" icon="private" title="Private" on={lobby === "private"} onClick={() => set({ lobby: "private" })} />
                  <Tile id="draft.lobbyKind.solo" icon="solo" title="Solo" on={lobby === "solo"} onClick={() => set({ lobby: "solo" })} />
                </div>
              </section>
            )}
            <section>
              <Caps text="Players" />
              <div className="ptiles" role="radiogroup" aria-label="Players">
                {([2, 3, 4] as const).map((n) => (
                  <Tile key={n} id={`draft.players.${n}`} title={`${n} Players`} on={options.players === n} onClick={() => set({ players: n })}>
                    <span className="pseatdots" aria-hidden="true">{Array.from({ length: n }, (_, i) => <i key={i} className={i === 0 ? "you" : ""} />)}</span>
                  </Tile>
                ))}
              </div>
            </section>
            <section className="pswitches">
              {online && <Switch id="draft.aiFill" title="AI fills empty seats" on={options.aiFill} onChange={(aiFill) => set({ aiFill })} />}
              <Switch id="draft.timer" title="Pick timer" on={options.timer} onChange={(timer) => set({ timer })} />
            </section>
            <section>
              <Caps text="Leave out of every pack" />
              <div className="prules" data-id="draft.rules">
                {HOUSE_RULES.map((rule) => {
                  const on = options.rules.includes(rule.id);
                  return (
                    <button key={rule.id} type="button" className={`prule ${on ? "on" : ""}`} aria-pressed={on} data-id={`draft.rule.${rule.id}`}
                      onClick={() => { gameAudio.play("ui-toggle"); set({ rules: on ? options.rules.filter((r) => r !== rule.id) : [...options.rules, rule.id] }); }}>
                      <svg viewBox="0 0 24 24" aria-hidden="true">{on ? <path d="M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM5.6 5.6l12.8 12.8" /> : <path d="M12 6v12M6 12h12" />}</svg>
                      {rule.title}
                    </button>
                  );
                })}
              </div>
            </section>
          </>}
        </div>
      </main>
      <footer className="pdraftfoot plobbyfoot">
        <span className="grow" />
        <PlayButton size={19} id="draft.start" onClick={start}>{label}</PlayButton>
      </footer>
    </div>
  );
}
