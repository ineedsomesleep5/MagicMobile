/**
 * An online Commander Draft (Caleb, 2026-12-03): friends draft the 13 packs together over the table relay, each from the
 * same seed and their own seat (packDraft.ts), so no cards travel; the room only carries who sits where, how far everyone
 * has drafted and who is ready. The host's browser is the room: it seats people in join order, starts the draft (AI
 * drafters fill the empty seats when the host allows it), turns a player who leaves into an AI drafter, and once every
 * person is ready it opens the game table and sends its code. The game itself is an ordinary relay table (hostTable.ts)
 * with the drafted decks in the engine's "draft" format.
 */
import { personasFor } from "../core/aiPersonas";
import type { HouseRule } from "../core/draft/packDraft";
import { arr, bool, get, int, type J, str } from "../core/json";
import { RelayTransport } from "../relay/relayTransport";

export const DRAFT_ROOM_VERSION = 1;

export interface DraftRoomSettings { seed: number; players: 2 | 3 | 4; rules: HouseRule[]; timer: boolean; aiFill: boolean }
/** A seat at the draft: a person (their relay peer) or an AI drafter. `pack` is the pack they are on (13 when done). */
export interface DraftRoomSeat { seat: number; name: string; peer?: string; ai: boolean; pack: number; ready: boolean; connected: boolean }
export type DraftRoomStage = "opening" | "lobby" | "drafting" | "failed";
export interface DraftRoomState {
  stage: DraftRoomStage;
  hosting: boolean;
  code?: string;
  settings?: DraftRoomSettings;
  seats: DraftRoomSeat[];
  /** This browser's seat once the draft starts. */
  mySeat?: number;
  /** The game table's code, once the host opens it. */
  tableCode?: string;
  error?: string;
}

const RULES = new Set<string>(["landDestruction", "stax", "extraTurns", "combos", "theft", "chaos"]);

/** A room packet from the host, checked field by field (a guest trusts nothing else). */
export function readRoomPacket(value: J): { settings: DraftRoomSettings; seats: DraftRoomSeat[]; started: boolean } | undefined {
  if (int(get(value, "v")) !== DRAFT_ROOM_VERSION || str(get(value, "k")) !== "room") return undefined;
  const s = get(value, "settings");
  const seed = int(get(s, "seed")); const players = int(get(s, "players"));
  const rules = (arr(get(s, "rules")) ?? []).map((r) => str(r)).filter((r): r is HouseRule => r !== undefined && RULES.has(r));
  if (seed === undefined || seed < 0 || seed > 2 ** 32 || (players !== 2 && players !== 3 && players !== 4)) return undefined;
  const seats = (arr(get(value, "seats")) ?? []).flatMap((row): DraftRoomSeat[] => {
    const seat = int(get(row, "seat")); const name = str(get(row, "name")); const pack = int(get(row, "pack")) ?? 0;
    if (seat === undefined || seat < 0 || seat >= players || !name || name.length > 40) return [];
    return [{ seat, name, peer: str(get(row, "peer")), ai: bool(get(row, "ai")) === true, pack: Math.max(0, Math.min(13, pack)),
      ready: bool(get(row, "ready")) === true, connected: bool(get(row, "connected")) !== false }];
  });
  return { settings: { seed, players, rules, timer: bool(get(s, "timer")) !== false, aiFill: bool(get(s, "aiFill")) !== false }, seats,
    started: bool(get(value, "started")) === true };
}

export class DraftRoom {
  state: DraftRoomState = { stage: "opening", hosting: false, seats: [] };
  version = 0;
  /** Host: every person is ready; open the game table and call `announceTable`. */
  onAllReady?: () => void;
  private listeners = new Set<() => void>();
  private relay?: RelayTransport;
  private hostPeer?: string;
  private started = false;
  private allReadySent = false;
  private closing = false;

  constructor(private readonly makeRelay: () => RelayTransport = () => new RelayTransport()) {}

  subscribe(listener: () => void) { this.listeners.add(listener); return () => { this.listeners.delete(listener); }; }
  private set(patch: Partial<DraftRoomState>) { this.state = { ...this.state, ...patch }; this.version += 1; this.listeners.forEach((l) => l()); }
  private fail(error: string) { this.set({ stage: "failed", error }); }

  get localPeer() { return this.relay?.localPeerID; }
  /** People (not AI) still at the draft. */
  get people() { return this.state.seats.filter((s) => !s.ai && s.connected); }

  async host(name: string, settings: DraftRoomSettings) {
    const relay = this.makeRelay();
    this.relay = relay;
    this.set({ stage: "opening", hosting: true, settings, seats: [], error: undefined });
    let table: { code: string; hostKey: string };
    try { table = await relay.createTable(settings.players); } catch (error) { this.fail(error instanceof Error ? error.message : String(error)); return; }
    relay.events = {
      onRoster: () => this.hostRoster(),
      onPacket: (text, from) => this.hostPacket(text, from),
      onDisconnect: (peer) => this.hostGone(peer),
      onError: (message) => this.fail(message),
    };
    relay.connect(table.code, name, table.hostKey);
    this.set({ stage: "lobby", code: table.code });
  }

  join(code: string, name: string) {
    const relay = this.makeRelay();
    this.relay = relay;
    this.set({ stage: "opening", hosting: false, code: code.toUpperCase(), seats: [], error: undefined });
    relay.events = {
      onPacket: (text, from) => this.guestPacket(text, from),
      onDisconnect: (peer) => { if (peer === this.hostPeer && !this.state.tableCode) this.fail("The host left the draft."); },
      onError: (message) => this.fail(message),
    };
    relay.connect(code, name);
  }

  // Host

  private hostRoster() {
    const relay = this.relay; const settings = this.state.settings;
    if (!relay || !settings) return;
    if (this.started) {
      // Late joiners are turned away; a returning person keeps their seat.
      for (const peer of relay.peers) if (!this.state.seats.some((s) => s.peer === peer.id)) relay.remove(peer.id);
      this.set({ seats: this.state.seats.map((s) => (s.peer ? { ...s, connected: relay.peers.some((p) => p.id === s.peer && p.connected) || s.peer === relay.localPeerID } : s)) });
    } else {
      const seats = relay.peers.slice(0, settings.players).map((peer, seat): DraftRoomSeat => (
        { seat, name: peer.name, peer: peer.id, ai: false, pack: 0, ready: false, connected: peer.connected || peer.id === relay.localPeerID }));
      this.set({ seats, mySeat: seats.find((s) => s.peer === relay.localPeerID)?.seat });
    }
    this.broadcast();
  }

  /** Host: the draft begins with the people here; AI drafters take the empty seats when allowed. */
  start() {
    const settings = this.state.settings; const relay = this.relay;
    if (!this.state.hosting || !settings || !relay || this.started) return;
    const people = this.state.seats.filter((s) => !s.ai);
    if (people.length < 2 && !settings.aiFill) return;
    const players = (settings.aiFill ? settings.players : Math.max(2, people.length)) as 2 | 3 | 4;
    const personas = personasFor(settings.seed, players);
    const seats: DraftRoomSeat[] = Array.from({ length: players }, (_, seat) => people[seat]
      ?? { seat, name: personas[seat]!.name, ai: true, pack: 0, ready: true, connected: true });
    this.started = true;
    this.set({ stage: "drafting", settings: { ...settings, players }, seats, mySeat: seats.find((s) => s.peer === relay.localPeerID)?.seat });
    this.broadcast();
  }

  private hostPacket(text: string, from: string) {
    let value: J;
    try { value = JSON.parse(text) as J; } catch { return; }
    if (str(get(value, "k")) !== "pick") return;
    const pack = Math.max(0, Math.min(13, int(get(value, "pack")) ?? 0));
    this.set({ seats: this.state.seats.map((s) => (s.peer === from ? { ...s, pack, ready: bool(get(value, "ready")) === true } : s)) });
    this.broadcast();
    this.checkReady();
  }

  /** A person who leaves mid-draft becomes an AI drafter at their seat, from the pack they reached. */
  private hostGone(peer: string) {
    if (!this.started) { this.hostRoster(); return; }
    this.set({ seats: this.state.seats.map((s) => (s.peer === peer ? { ...s, peer: undefined, ai: true, ready: true, connected: true } : s)) });
    this.broadcast();
    this.checkReady();
  }

  private checkReady() {
    if (!this.state.hosting || this.allReadySent || this.state.stage !== "drafting") return;
    const people = this.state.seats.filter((s) => !s.ai);
    if (people.length > 0 && people.every((s) => s.ready)) { this.allReadySent = true; this.onAllReady?.(); }
  }

  /** Host: the game table is open; everyone joins it with their drafted deck. */
  announceTable(code: string) {
    this.set({ tableCode: code });
    for (const seat of this.state.seats) if (seat.peer && seat.peer !== this.relay?.localPeerID) this.sendTo(seat.peer, { k: "table", v: DRAFT_ROOM_VERSION, code });
    if (this.closing) globalThis.setTimeout(() => this.leave(), 4000);
  }

  /** The game table could not open: everyone can try Ready again. */
  readyFailed() { this.allReadySent = false; if (this.closing) this.leave(); }

  private broadcast() {
    const relay = this.relay; const settings = this.state.settings;
    if (!relay || !settings) return;
    const packet = { k: "room", v: DRAFT_ROOM_VERSION, settings, started: this.started,
      seats: this.state.seats.map(({ seat, name, peer, ai, pack, ready, connected }) => ({ seat, name, peer, ai, pack, ready, connected })) };
    for (const peer of relay.peers) if (peer.id !== relay.localPeerID && peer.connected) this.sendTo(peer.id, packet);
  }

  private sendTo(peer: string, packet: unknown) { try { this.relay?.send(JSON.stringify(packet), peer); } catch { /* the relay reports the failure */ } }

  // Guest

  private guestPacket(text: string, from: string) {
    let value: J;
    try { value = JSON.parse(text) as J; } catch { return; }
    if (this.hostPeer !== undefined && from !== this.hostPeer) return;
    const kind = str(get(value, "k"));
    if (kind === "table") {
      const code = str(get(value, "code"));
      if (code && /^[A-Z0-9]{4,8}$/.test(code)) this.set({ tableCode: code });
      return;
    }
    const room = readRoomPacket(value);
    if (!room) return;
    this.hostPeer = from;
    const local = this.relay?.localPeerID;
    const mine = room.seats.find((s) => s.peer === local)?.seat;
    // A guest's own progress is theirs: the host's copy lags a packet behind.
    const own = this.state.seats.find((s) => s.seat === mine);
    const seats = room.seats.map((s) => (s.seat === mine && own ? { ...s, pack: own.pack, ready: own.ready } : s));
    this.set({ stage: room.started ? "drafting" : "lobby", settings: room.settings, seats, mySeat: mine });
  }

  // Everyone

  /** Your progress: the pack you are on, and whether your deck is ready to play. */
  report(pack: number, ready: boolean) {
    const mine = this.state.mySeat;
    if (mine === undefined) return;
    this.set({ seats: this.state.seats.map((s) => (s.seat === mine ? { ...s, pack, ready } : s)) });
    if (this.state.hosting) { this.broadcast(); this.checkReady(); } else if (this.hostPeer) this.sendTo(this.hostPeer, { k: "pick", v: DRAFT_ROOM_VERSION, pack, ready });
  }

  /**
   * Leaves once nothing is left to send. The draft screen closes as the game opens, but a host still opening the game table
   * has to pass its code on first (announceTable), so the room stays a moment longer.
   */
  close() {
    if (!this.state.hosting || !this.allReadySent) { this.leave(); return; }
    this.closing = true;
    this.listeners.clear();
    globalThis.setTimeout(() => this.leave(), this.state.tableCode ? 4000 : 60_000);
  }

  leave() {
    this.relay?.disconnect();
    this.relay = undefined;
    this.listeners.clear();
  }
}
