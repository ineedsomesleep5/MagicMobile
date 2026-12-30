/**
 * Waiting at a relay table, joined or hosted (iOS RelayTablePanel, RelayWaitingRoomView, MatchRoomView): the table's
 * code (in two groups of three, with the invite link to copy while you host), who is seated (the host can remove a
 * joiner while the table fills), then the match room with each player's commander and Ready, on a glass plate over the
 * dimmed room. The host's engine runs the game; Ready sends this browser's deck.
 */
import { useEffect, useState } from "react";
import type { DeckList, DeckResolver } from "../../core/deckResolver";
import { HOUSE_RULES, type HouseRule } from "../../core/draft/packDraft";
import { houseRuleChip, TableBrackets, type TableListing, tableTagTitle, type TableTerms } from "../../core/tableBrowser";
import { TableJoinLink } from "../../core/tableChat";
import type { J } from "../../core/json";
import type { TableState } from "../../table/guestTable";
import { Btn, Caps, MetalDefs, PillSwitch, PlayButton, Question, useMenuZoom } from "./kit";
import { RoomBackdrop } from "./RoomBackdrop";

/** What the room needs from a GuestTable or a HostTable. */
export interface RoomTable {
  state: TableState;
  localPeerID?: string;
  markReady(name: string, deck: J): void;
  /** Hosts only: removes a joiner while the table fills. */
  remove?(peerID: string): void;
}

const SEAT_COLORS = ["#e8be70", "#7fb0e8", "#9fd28a", "#e88a7f"];

/** A seat's portrait: the player's initial on their seat colour, a green dot while connected; an open seat is dashed. */
export function SeatAvatar({ name, seat, connected }: { name?: string; seat: number; connected?: boolean }) {
  if (name === undefined) return <span className="mseatavatar open" aria-hidden="true" />;
  return (
    <span className="mseatavatar" aria-hidden="true" style={{ "--seat": SEAT_COLORS[seat % 4] } as React.CSSProperties}>
      {[...name.trim()][0]?.toUpperCase() ?? "?"}
      {connected !== undefined && <i className={connected ? "on" : ""} />}
    </span>
  );
}

export function GuestRoom({ table, name, deck, resolver, leave, hosting, waitingFor, cancelWait, drafted, rules, terms, list, bracket, commander, startPublic }: {
  table: RoomTable; name: string; deck: DeckList; resolver: DeckResolver; leave: () => void;
  /** House rules: from the table browser's listing when joining, chosen here when hosting. */
  rules?: HouseRule[];
  /** The table's brackets and mood, from its listing or chosen when hosting. */
  terms?: TableTerms;
  /** Hosts only: lists the table in the table browser (undefined takes it off). */
  list?: (listing: TableListing | undefined) => void;
  /** The host's deck bracket, shown on its listing. */
  bracket?: number;
  /** The host's commander, for the listing's art. */
  commander?: string;
  /** Hosts only: the table starts listed (hosted from the table browser). */
  startPublic?: boolean;
  /** A Commander Draft table: the deck plays in the engine's "draft" format and readies by itself (everyone already pressed Ready at the draft). */
  drafted?: boolean;
  /** This browser hosts the table. */
  hosting?: boolean;
  /** A challenge sent from this table, waiting for the friend's answer. */
  waitingFor?: string;
  cancelWait?: () => void;
}) {
  const [error, setError] = useState<string>();
  const [copied, setCopied] = useState(false);
  const [removing, setRemoving] = useState<{ id: string; name: string }>();
  const state = table.state;
  const room = state.room;
  const zoom = useMenuZoom();
  // The host may list the table publicly with house rules while seats are open.
  const [isPublic, setPublic] = useState(startPublic === true);
  const [hostRules, setHostRules] = useState<HouseRule[]>(() => (hosting ? rules ?? [] : []));
  const shownRules = hosting ? hostRules : rules ?? [];
  const open = Math.max(0, state.seatsWanted - state.seatsTaken);
  const listing: TableListing | undefined = hosting && isPublic && state.tableCode && !room && !waitingFor && state.seatsTaken > 0 && open > 0
    ? { code: state.tableCode, kind: "game", seats: state.seatsWanted, openSeats: Math.min(3, open), rules: hostRules,
        players: state.waiting.slice(1).map((peer) => peer.name).filter((n) => n.trim().length > 0), ...(bracket !== undefined ? { bracket } : {}), ...terms,
        ...(commander ? { commander } : {}) }
    : undefined;
  const listingKey = listing ? `${listing.code}|${listing.openSeats}|${listing.rules.join(",")}|${(listing.players ?? []).join(",")}` : "";
  useEffect(() => { list?.(listing); }, [listingKey]);
  useEffect(() => () => list?.(undefined), []);
  const ready = () => {
    setError(undefined);
    try {
      const resolved = resolver.resolve(deck);
      table.markReady(name, drafted ? { ...(resolved as Record<string, J>), format: "draft" } : resolved);
    } catch (failure) { setError(failure instanceof Error ? failure.message : String(failure)); }
  };
  useEffect(() => { if (drafted && room && !room.localReady) ready(); }, [drafted, room !== undefined, room?.localReady]);
  const link = state.tableCode ? TableJoinLink.url(state.tableCode) : undefined;
  const code = state.tableCode ? `${state.tableCode.slice(0, 3)} ${state.tableCode.slice(3)}` : undefined;
  return (
    <div className="mroot" style={{ zoom }}>
      <MetalDefs />
      <RoomBackdrop dim={0.55} />
      <div className="mguest">
        <div className="mcard mguestcard" data-id={hosting ? "relay.host.room" : "relay.guest.room"}>
          <h1>{code ? `Table ${code}` : hosting ? "Opening a table…" : "Online table"}</h1>
          <p className="mguestatus" aria-live="polite">{error ?? (waitingFor ? `Waiting for ${waitingFor} to answer…` : state.status)}</p>
          {hosting && link && !room && !waitingFor && (
            <div className="mguestlink">
              <Btn kind="secondary" compact className="pill" id="relay.copyLink"
                onClick={() => { void navigator.clipboard?.writeText(link).then(() => { setCopied(true); window.setTimeout(() => setCopied(false), 1500); }); }}>
                {copied ? "Link copied" : "Copy invite link"}
              </Btn>
            </div>
          )}
          {hosting && !room && !waitingFor && state.tableCode && (
            <div className="mguestpublic">
              <PillSwitch label="Who can join" value={isPublic ? "public" : "friends"} onChange={(v) => setPublic(v === "public")}
                options={[{ value: "friends", label: "Code only", id: "relay.host.private" }, { value: "public", label: "Public", id: "relay.host.public" }]} />
            </div>
          )}
          {(terms?.brackets || (terms?.tags?.length ?? 0) > 0) && (
            <div className="mguestrules" data-id="relay.room.terms">
              {terms!.brackets && <span className="mrulechip on">{TableBrackets.title(terms!.brackets)}</span>}
              {(terms!.tags ?? []).map((tag) => <span key={tag} className="mrulechip on">{tableTagTitle(tag)}</span>)}
            </div>
          )}
          {(shownRules.length > 0 || (hosting && isPublic && !room)) && (
            <div className="mguestrules" data-id="relay.room.rules">
              {(hosting && isPublic && !room ? HOUSE_RULES.map((r) => r.id) : shownRules).map((id) => {
                const on = shownRules.includes(id);
                return hosting && isPublic && !room
                  ? <button key={id} type="button" className={`mrulechip ${on ? "on" : ""}`} aria-pressed={on} data-id={`relay.rule.${id}`}
                      onClick={() => setHostRules((old) => (on ? old.filter((r) => r !== id) : [...old, id]))}>{houseRuleChip(id)}</button>
                  : <span key={id} className="mrulechip on">{houseRuleChip(id)}</span>;
              })}
            </div>
          )}
          <Caps text={room ? "Match room" : "Seated"} />
          <ul className="mguestseats">
            {room ? room.players.map((player, index) => (
              <li key={player.id}>
                <SeatAvatar name={player.name} seat={index} />
                <span className="grow"><b>{player.name}</b><small>{player.commanders.join(" · ") || (player.isReady ? "Ready" : "Choosing a deck…")}</small></span>
                {player.isHost && <em>Host</em>}
                <em className={player.isReady ? "ready" : ""}>{player.isReady ? "Ready" : "Waiting"}</em>
              </li>
            )) : <>
              {state.waiting.map((peer, index) => (
                <li key={peer.id}>
                  <SeatAvatar name={peer.name} seat={index} connected={peer.connected} />
                  <span className="grow"><b>{peer.name}</b></span>
                  {index === 0 && <em>Host</em>}
                  {peer.id === table.localPeerID && <em className="ready">You</em>}
                  {hosting && table.remove && index > 0 && peer.id !== table.localPeerID && (
                    <Btn kind="secondary" compact className="pill" onClick={() => setRemoving({ id: peer.id, name: peer.name })}>Remove</Btn>
                  )}
                </li>
              ))}
              {Array.from({ length: state.waiting.length > 0 ? open : 0 }, (_, i) => (
                <li key={`open-${i}`} className="open"><SeatAvatar seat={state.waiting.length + i} /><span className="grow"><b>Open seat</b></span></li>
              ))}
            </>}
          </ul>
          {room?.aiSummary && <p className="mnote">{room.aiSummary}</p>}
          <div className="mguestactions">
            {waitingFor && cancelWait ? <Btn kind="secondary" onClick={cancelWait}>Cancel challenge</Btn> : <Btn kind="secondary" onClick={leave}>Leave</Btn>}
            {room && <div className="mguestready"><PlayButton size={18} disabled={room.localReady} onClick={ready}>{room.localReady ? "Ready" : "Ready up"}</PlayButton></div>}
          </div>
        </div>
      </div>
      {removing && (
        <Question title={`Remove ${removing.name}?`} action="Remove" danger onCancel={() => setRemoving(undefined)}
          onConfirm={() => { table.remove?.(removing.id); setRemoving(undefined); }} />
      )}
    </div>
  );
}
