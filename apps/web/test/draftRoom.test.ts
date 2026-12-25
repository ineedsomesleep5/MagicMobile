/**
 * The online Commander Draft room (draftRoom.ts) on a fake relay hub: a host and a guest fill the room, AI drafters take
 * the empty seat, progress and Ready travel both ways, the host hears "everyone is ready" once and passes the game
 * table's code on, a person who drops mid-draft becomes an AI drafter, and a host that closes while opening the table
 * still sends the code first. Plus the lobby's deck check for the engine's "draft" format. No network or engine.
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { DeckResolver } from "../src/core/deckResolver";
import type { J } from "../src/core/json";
import type { RelayEvents, RelayPeer } from "../src/relay/relayTransport";
import { DraftRoom, type DraftRoomSettings, readRoomPacket } from "../src/table/draftRoom";
import { Lobby } from "../src/table/lobby";

class Hub {
  relays = new Map<string, HubRelay>();
  sent: { from: string; to: string; text: string }[] = [];
  peers(): RelayPeer[] { return [...this.relays.values()].map((r) => ({ id: r.localPeerID!, name: r.name, connected: true })); }
  roster() { const peers = this.peers(); for (const relay of this.relays.values()) relay.events.onRoster?.(peers, false); }
  deliver(from: string, to: string, text: string) {
    this.sent.push({ from, to, text });
    queueMicrotask(() => this.relays.get(to)?.events.onPacket?.(text, from));
  }
  gone(id: string) {
    this.relays.delete(id);
    queueMicrotask(() => { for (const relay of this.relays.values()) relay.events.onDisconnect?.(id); this.roster(); });
  }
}

class HubRelay {
  events: RelayEvents = {};
  localPeerID?: string;
  name = "";
  removed: string[] = [];
  constructor(private readonly hub: Hub, private readonly id: string) {}
  get peers() { return this.hub.peers(); }
  async createTable() { return { code: "DRF234", hostKey: "secret" }; }
  connect(_code: string, name: string) {
    this.name = name; this.localPeerID = this.id;
    this.hub.relays.set(this.id, this);
    this.hub.roster();
  }
  send(text: string, to: string) { this.hub.deliver(this.id, to, text); }
  remove(peer: string) { this.removed.push(peer); }
  disconnect() { if (this.hub.relays.get(this.id) === this) this.hub.gone(this.id); this.events = {}; }
}

const flush = async () => { for (let i = 0; i < 40; i += 1) await Promise.resolve(); };
const settings: DraftRoomSettings = { seed: 4242, players: 3, rules: [], timer: true, aiFill: true };

async function hostAndGuest(options: Partial<DraftRoomSettings> = {}) {
  const hub = new Hub();
  const host = new DraftRoom(() => new HubRelay(hub, "peer-host") as never);
  const guest = new DraftRoom(() => new HubRelay(hub, "peer-webby") as never);
  await host.host("Caleb", { ...settings, ...options });
  guest.join("drf234", "Webby");
  await flush();
  return { hub, host, guest };
}

afterEach(() => { vi.useRealTimers(); });

describe("DraftRoom", () => {
  it("fills the room and starts with an AI drafter in the empty seat", async () => {
    const { host, guest } = await hostAndGuest();
    expect(host.state.code).toBe("DRF234");
    expect(guest.state.code).toBe("DRF234");
    expect(guest.state.stage).toBe("lobby");
    expect(guest.state.seats.map((s) => s.name)).toEqual(["Caleb", "Webby"]);
    expect(guest.state.mySeat).toBe(1);

    host.start();
    await flush();
    expect(host.state.stage).toBe("drafting");
    expect(guest.state.stage).toBe("drafting");
    expect(guest.state.seats).toHaveLength(3);
    expect(guest.state.seats[2]).toMatchObject({ seat: 2, ai: true, ready: true });
    expect(guest.state.settings).toEqual(host.state.settings);
  });

  it("starts without AI only when two people are there", async () => {
    const hub = new Hub();
    const alone = new DraftRoom(() => new HubRelay(hub, "peer-host") as never);
    await alone.host("Caleb", { ...settings, aiFill: false });
    alone.start();
    expect(alone.state.stage).toBe("lobby");

    const { host, guest } = await hostAndGuest({ aiFill: false });
    host.start();
    await flush();
    expect(guest.state.seats.map((s) => s.ai)).toEqual([false, false]);
    expect(host.state.settings?.players).toBe(2);
  });

  it("hears everyone ready once, then sends the game table's code", async () => {
    const { host, guest } = await hostAndGuest();
    const ready = vi.fn();
    host.onAllReady = ready;
    host.start();
    await flush();

    guest.report(5, false);
    await flush();
    expect(host.state.seats[1]).toMatchObject({ pack: 5, ready: false });

    host.report(13, true);
    await flush();
    expect(ready).not.toHaveBeenCalled();
    guest.report(13, true);
    await flush();
    expect(ready).toHaveBeenCalledTimes(1);
    guest.report(13, true);
    await flush();
    expect(ready).toHaveBeenCalledTimes(1);

    host.announceTable("TBL777");
    await flush();
    expect(guest.state.tableCode).toBe("TBL777");
  });

  it("lets everyone try Ready again when the table does not open", async () => {
    const { host, guest } = await hostAndGuest();
    const ready = vi.fn();
    host.onAllReady = ready;
    host.start();
    await flush();
    host.report(13, true); guest.report(13, true);
    await flush();
    host.readyFailed();
    host.report(13, true);
    await flush();
    expect(ready).toHaveBeenCalledTimes(2);
  });

  it("turns a person who leaves mid-draft into an AI drafter", async () => {
    const { host, guest } = await hostAndGuest();
    const ready = vi.fn();
    host.onAllReady = ready;
    host.start();
    await flush();
    host.report(13, true);
    guest.leave();
    await flush();
    expect(host.state.seats[1]).toMatchObject({ name: "Webby", ai: true, ready: true });
    expect(host.people).toHaveLength(1);
    expect(ready).toHaveBeenCalledTimes(1);
  });

  it("turns away people who arrive after the draft starts", async () => {
    const { hub, host } = await hostAndGuest({ players: 2 });
    host.start();
    await flush();
    const late = new DraftRoom(() => new HubRelay(hub, "peer-late") as never);
    late.join("DRF234", "Late");
    await flush();
    expect(host.state.seats.map((s) => s.name)).toEqual(["Caleb", "Webby"]);
    expect((hub.relays.get("peer-host") as HubRelay).removed).toContain("peer-late");
  });

  it("tells a guest when the host leaves before the game", async () => {
    const { host, guest } = await hostAndGuest();
    host.leave();
    await flush();
    expect(guest.state.stage).toBe("failed");
  });

  it("keeps a closing host in the room until the table's code is sent", async () => {
    vi.useFakeTimers();
    const { hub, host, guest } = await hostAndGuest();
    host.onAllReady = () => undefined;
    host.start();
    await flush();
    host.report(13, true); guest.report(13, true);
    await flush();
    host.close();
    expect(hub.relays.has("peer-host")).toBe(true);
    host.announceTable("TBL777");
    await flush();
    expect(guest.state.tableCode).toBe("TBL777");
    vi.advanceTimersByTime(4000);
    await flush();
    expect(hub.relays.has("peer-host")).toBe(false);
  });

  it("closes at once when nothing is waiting to be sent", async () => {
    const { hub, guest } = await hostAndGuest();
    guest.close();
    await flush();
    expect(hub.relays.has("peer-webby")).toBe(false);
  });

  it("reads only well-formed room packets", () => {
    const seats = [{ seat: 0, name: "Caleb", peer: "p", ai: false, pack: 2, ready: false, connected: true }];
    expect(readRoomPacket({ k: "room", v: 1, settings: settings as unknown as J, started: true, seats } as J)).toMatchObject({ started: true, seats: [{ name: "Caleb" }] });
    expect(readRoomPacket({ k: "room", v: 1, settings: { seed: "x" }, started: false, seats } as J)).toBeUndefined();
    expect(readRoomPacket("nonsense" as J)).toBeUndefined();
  });
});

describe("Lobby decks", () => {
  const resolver = new DeckResolver(readFileSync(join(__dirname, "..", "public/generated/printings.tsv"), "utf8"));
  const precons = JSON.parse(readFileSync(join(__dirname, "..", "public/generated/precons.json"), "utf8"));
  const deck = resolver.resolve(precons.decks[0]) as Record<string, J>;

  it("accepts a drafted deck in the engine's draft format and nothing else", () => {
    expect(() => Lobby.validateSubmission({ name: "Caleb", deck: deck as J })).not.toThrow();
    expect(() => Lobby.validateSubmission({ name: "Caleb", deck: { ...deck, format: "draft" } as J })).not.toThrow();
    expect(() => Lobby.validateSubmission({ name: "Caleb", deck: { ...deck, format: "vintage" } as J })).toThrow();
  });
});
