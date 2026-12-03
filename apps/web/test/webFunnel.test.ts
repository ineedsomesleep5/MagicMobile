/** New-visitor drop-off steps (src/core/webFunnel.ts; supabase/migrations/20261202120000_web_funnel.sql). */
import { describe, expect, it } from "vitest";
import { type FunnelEntry, type FunnelStep, funnelEntry, WebFunnel } from "../src/core/webFunnel";

function setup({ on = true, fails = new Set<FunnelStep>() } = {}) {
  const store = new Map<string, string>();
  const sent: string[] = [];
  const state = { on };
  const funnel = new WebFunnel(async (step: FunnelStep, entry?: FunnelEntry) => {
    if (fails.has(step)) return false;
    sent.push(entry ? `${step}:${entry}` : step);
    return true;
  }, () => state.on, { get: (k) => store.get(k), set: (k, v) => void store.set(k, v) }, "deck");
  return { funnel, sent, store, state, settle: () => new Promise((r) => setTimeout(r, 0)) };
}

describe("web drop-off steps", () => {
  it("follows a visitor who arrives without a name, once per step, the entry on the first", async () => {
    const { funnel, sent, settle } = setup();
    funnel.start(false);
    funnel.mark("engine_ready");
    funnel.mark("engine_ready");
    await settle();
    funnel.mark("play_pressed");
    await settle();
    expect(sent).toEqual(["landed:deck", "engine_ready", "play_pressed"]);
  });

  it("leaves someone who already has a name alone, for good", async () => {
    const { funnel, sent, store, settle } = setup();
    funnel.start(true);
    funnel.mark("game_started");
    await settle();
    expect(sent).toEqual([]);
    expect(store.get("mm.web.funnel.known")).toBe("1");
    funnel.start(false);
    await settle();
    expect(sent).toEqual([]);
  });

  it("waits for the switch, then sends in step order; a failed send is tried again", async () => {
    const fails = new Set<FunnelStep>(["landed"]);
    const { funnel, sent, state, settle } = setup({ on: false, fails });
    funnel.start(false);
    funnel.mark("game_started");
    await funnel.flush();
    expect(sent).toEqual([]);
    state.on = true;
    await funnel.flush();
    expect(sent).toEqual([]);
    fails.clear();
    await funnel.flush();
    await settle();
    expect(sent).toEqual(["landed:deck", "game_started"]);
  });

  it("tells a deck page, the website, a shared link and elsewhere apart by the link alone", () => {
    expect(funnelEntry("?deck=precon%3Atoken-triumph", "")).toBe("deck");
    expect(funnelEntry("", "https://magicmobile-downloads.vercel.app/decks/")).toBe("site");
    expect(funnelEntry("", "")).toBe("direct");
    expect(funnelEntry("", "https://www.reddit.com/r/EDH/")).toBe("other");
  });
});
