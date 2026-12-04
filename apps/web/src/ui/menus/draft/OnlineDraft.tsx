/**
 * An online Commander Draft (Caleb, 2026-12-03: "online draft with friends"): the room (its code, who sits where, open
 * seats dashed), then the same draft screens as solo, each player drafting their own seat from the shared seed; the seats
 * along the top fill as everyone moves through the packs. When your deck is built you press Ready; once every person is
 * ready the host opens the game table and everyone joins it with their drafted deck (draftRoom.ts has the protocol).
 */
import { useEffect, useMemo, useRef, useState } from "react";
import type { AIDeck } from "../../../core/aiDeckPool";
import { AI_PERSONAS } from "../../../core/aiPersonas";
import type { Catalogue } from "../../../core/deckStudio/catalogue";
import { buildDeck, type DraftDeck, type DraftPool } from "../../../core/draft/commanderDraft";
import { aiPackDraft, type DraftStep, draftedCards, HOUSE_RULES, PACKS, packDraftOver, packDraftPool, replayPackDraft } from "../../../core/draft/packDraft";
import type { DraftRoom, DraftRoomSeat } from "../../../table/draftRoom";
import type { TableListing } from "../../../core/tableBrowser";
import { gameAudio } from "../../audio";
import { draftAIDeck } from "../DraftScreen";
import { BackChevron, Btn, Caps, PlayButton } from "../kit";
import { type DraftSeat, SeatPortrait } from "./DraftChrome";
import { PackDraftBuild } from "./PackDraftBuild";
import { PackDraftScreen } from "./PackDraftScreen";

export interface OnlineDraftPlay {
  /** Host: opens the game table for `people` (you included) plus the AI drafters; resolves with its code. */
  host: (mine: AIDeck, ai: AIDeck[], people: number) => Promise<string | undefined>;
  /** Guest: joins the host's game table with your drafted deck. */
  join: (code: string, mine: AIDeck) => void;
  /** Only AI drafters are left with you: play them here. */
  solo: (mine: AIDeck, ai: AIDeck[]) => void;
}

const seatColor = (seat: DraftRoomSeat) => (seat.ai ? AI_PERSONAS.find((p) => p.name === seat.name)?.color : undefined) ?? ["#e8be70", "#7fb0e8", "#9fd28a", "#e88a7f"][seat.seat % 4];

export function OnlineDraft({ room, catalogue, base, youName, still, play, leave, list }: {
  room: DraftRoom; catalogue: Catalogue; base: DraftPool; youName: string; still: boolean; play: OnlineDraftPlay; leave: () => void;
  /** A public room: listed in the table browser while it fills. */
  list?: (listing: TableListing | undefined) => void;
}) {
  const [, setVersion] = useState(0);
  useEffect(() => room.subscribe(() => setVersion((v) => v + 1)), [room]);
  const s = room.state;
  const settings = s.settings;
  const peopleIn = s.seats.filter((x) => !x.ai).length;
  const openSeats = settings ? settings.players - peopleIn : 0;
  // The others seated (the host is seat 0), shown on the listing's card.
  const seated = s.seats.filter((x) => !x.ai && x.seat !== 0).map((x) => x.name).filter((n) => n.trim().length > 0);
  const listed = list && s.hosting && s.stage === "lobby" && s.code && settings && openSeats > 0
    ? `${s.code}|${settings.players}|${openSeats}|${settings.rules.join(",")}|${seated.join(",")}` : "";
  useEffect(() => {
    if (!list) return;
    list(listed && settings && s.code ? { code: s.code, kind: "draft", seats: settings.players, openSeats, rules: settings.rules, players: seated } : undefined);
  }, [listed]);
  useEffect(() => () => list?.(undefined), []);
  const [steps, setSteps] = useState<DraftStep[]>([]);
  const [deck, setDeck] = useState<DraftDeck>();
  const [ready, setReady] = useState(false);
  const pool = useMemo(() => (settings ? packDraftPool(base, catalogue, settings.rules) : undefined), [base, catalogue, settings?.rules.join(",")]);
  const seat = s.mySeat;
  const state = useMemo(() => (pool && settings && seat !== undefined && s.stage === "drafting" ? replayPackDraft(pool, catalogue, settings.seed, seat, steps) : undefined),
    [pool, catalogue, settings?.seed, seat, steps, s.stage]);
  // The AI drafters' whole drafts, from the seed.
  const aiSeats = s.seats.filter((x) => x.ai).map((x) => x.seat).join(",");
  const rivals = useMemo(() => {
    if (!pool || !settings || s.stage !== "drafting") return new Map<number, ReturnType<typeof aiPackDraft>>();
    return new Map(s.seats.filter((x) => x.ai).map((x) => [x.seat, aiPackDraft(pool, catalogue, settings.seed, x.seat)] as const));
  }, [pool, catalogue, settings?.seed, aiSeats, s.stage]);

  const done = state ? packDraftOver(state) : false;
  useEffect(() => { if (state) room.report(done ? PACKS : state.pack - 1, ready); }, [room, state?.pack, done, ready]);

  const myDeck = (built: DraftDeck) => draftAIDeck(built, `Draft · ${built.commander}`, "draft-you", catalogue);
  const aiDecks = () => s.seats.filter((x) => x.ai).flatMap((x, i) => {
    const theirs = rivals.get(x.seat);
    const built = theirs ? buildDeck(draftedCards(theirs), base, catalogue, theirs.commander) : undefined;
    return built ? [draftAIDeck(built, x.name, `draft-ai-${i + 1}`, catalogue)] : [];
  });
  // The host opens the game once every person is ready (the latest deck, through a ref).
  const latest = useRef({ deck, aiDecks, play });
  latest.current = { deck, aiDecks, play };
  useEffect(() => {
    room.onAllReady = () => {
      const { deck: built, aiDecks: ai, play: go } = latest.current;
      if (!built) { room.readyFailed(); return; }
      const people = room.people.length;
      if (people < 2) { go.solo(myDeck(built), ai()); return; }
      void go.host(myDeck(built), ai(), people).then((code) => { if (code) room.announceTable(code); else room.readyFailed(); });
    };
    return () => { room.onAllReady = undefined; };
  }, [room]);
  // A guest joins the table once the host sends its code.
  const joined = useRef(false);
  useEffect(() => {
    if (s.hosting || !s.tableCode || !deck || joined.current) return;
    joined.current = true;
    play.join(s.tableCode, myDeck(deck));
  }, [s.tableCode, s.hosting, deck]);

  if (s.stage === "failed") {
    return (
      <div className="pdraft plobby" role="dialog" aria-label="Draft lobby" data-id="draft.room">
        <header className="pdrafthead"><BackChevron onBack={leave} /><div className="pdrafttitle"><h2>Draft Lobby</h2></div></header>
        <main className="proombody"><p className="mnote warn">{s.error ?? "The draft closed."}</p></main>
        <footer className="pdraftfoot plobbyfoot"><span className="grow" /><Btn kind="secondary" onClick={leave}>Back</Btn></footer>
      </div>
    );
  }
  if (s.stage !== "drafting" || !state || !pool || seat === undefined) return <RoomLobby room={room} leave={leave} />;

  const others: DraftSeat[] = s.seats.filter((x) => x.seat !== seat).map((x) => ({
    id: `seat-${x.seat}`, name: x.name, kind: x.ai ? "ai" : "friend", color: seatColor(x),
    commander: x.ai && state.commander ? rivals.get(x.seat)?.commander : undefined, progress: x.pack / PACKS,
  }));
  if (!done) {
    return <PackDraftScreen catalogue={catalogue} pool={pool} settings={{ seed: settings!.seed, seat, timer: settings!.timer }} steps={steps}
      setSteps={setSteps} others={others} youName={youName} still={still} leave={leave} />;
  }
  const waitingFor = s.seats.filter((x) => !x.ai && x.seat !== seat && !x.ready).map((x) => x.name);
  return <PackDraftBuild catalogue={catalogue} base={base} pool={pool} state={state} deck={deck} setDeck={(next) => { if (!ready) setDeck(next); }}
    opponents={others.map((o) => ({ ...o, progress: 1 }))} close={leave}
    playLabel={ready ? "Waiting" : "Ready"}
    waiting={ready ? (waitingFor.length ? `Waiting for ${waitingFor.join(", ")}` : s.hosting ? "Opening the table…" : "Waiting for the host…") : undefined}
    play={(built) => { if (ready) return; gameAudio.play("ui-confirm"); setDeck(built); setReady(true); }} />;
}

/** The room before the draft: its code to share, the seats (open ones dashed), the house rules, and the host's Start. */
function RoomLobby({ room, leave }: { room: DraftRoom; leave: () => void }) {
  const s = room.state;
  const settings = s.settings;
  const [copied, setCopied] = useState(false);
  const players = settings?.players ?? 2;
  const people = s.seats.filter((x) => !x.ai);
  const canStart = s.hosting && (people.length >= 2 || settings?.aiFill === true);
  const seats = Array.from({ length: players }, (_, i): { seat: DraftSeat; host: boolean } => {
    const x = s.seats.find((y) => y.seat === i);
    return x ? { seat: { id: `seat-${i}`, name: x.name, kind: x.seat === s.mySeat ? "you" : "friend", color: seatColor(x), progress: 1 }, host: i === 0 }
      : { seat: { id: `open-${i}`, name: "Open seat", kind: "open", progress: 0 }, host: false };
  });
  const copy = () => {
    if (!s.code) return;
    void navigator.clipboard?.writeText(s.code).then(() => { setCopied(true); window.setTimeout(() => setCopied(false), 1500); }, () => undefined);
  };
  return (
    <div className="pdraft plobby" role="dialog" aria-label="Draft lobby" data-id="draft.room">
      <header className="pdrafthead">
        <BackChevron onBack={leave} />
        <div className="pdrafttitle"><h2>Draft Lobby <span>· {people.length} of {players}</span></h2></div>
        <div className="proomcode">
          <small>Code</small>
          <b data-id="draft.room.code">{s.code ?? "······"}</b>
          {s.code && <Btn kind="secondary" compact className="pill" onClick={copy}>{copied ? "Copied" : "Copy"}</Btn>}
        </div>
      </header>
      <main className="proombody mscroll">
        <div className="proomseats" data-id="draft.room.seats">
          {seats.map(({ seat, host }) => (
            <div key={seat.id} className={`proomseat ${seat.kind}`}>
              <SeatPortrait seat={seat} size={96} />
              <b>{seat.kind === "you" ? `${seat.name} (you)` : seat.name}</b>
              <small>{host ? "Host" : seat.kind === "open" ? (settings?.aiFill ? "AI if empty" : "Waiting") : "Ready to draft"}</small>
            </div>
          ))}
        </div>
        {settings && settings.rules.length > 0 && (
          <section className="proomrules">
            <Caps text="Left out of every pack" />
            <div className="prules">{settings.rules.map((id) => <span key={id} className="prule on">{HOUSE_RULES.find((r) => r.id === id)?.title ?? id}</span>)}</div>
          </section>
        )}
      </main>
      <footer className="pdraftfoot plobbyfoot">
        {!s.hosting && <p className="mnote proomwait" data-id="draft.room.waiting"><i aria-hidden="true" />{s.stage === "opening" ? "Joining…" : "Waiting for the host to start"}</p>}
        <span className="grow" />
        {s.hosting && <PlayButton size={19} id="draft.room.start" disabled={!canStart} onClick={() => { gameAudio.play("shuffle"); room.start(); }}>Start Draft</PlayButton>}
      </footer>
    </div>
  );
}
