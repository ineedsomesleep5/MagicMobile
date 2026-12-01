/**
 * How far a new visitor gets (supabase/migrations/20261202120000_web_funnel.sql): each step goes to the server once per
 * browser, only while the server's `webFunnel` switch is on. A step marked before the profile or the switch is ready waits
 * for `flush`; sending never blocks play and never throws. Checked by test/webFunnel.test.ts.
 */
export const FUNNEL_STEPS = ["landed", "engine_ready", "play_pressed", "game_started", "turn_three", "game_finished", "named", "second_game"] as const;
export type FunnelStep = (typeof FUNNEL_STEPS)[number];
export type FunnelEntry = "deck" | "site" | "direct" | "other";

/** The website's address: a visit from it is "site", one from a deck page link is "deck". */
export const SITE_HOST = "magicmobile-downloads.vercel.app";

/** Where this visit came from, by the link alone (no path or query of the other page is kept). */
export function funnelEntry(search: string, referrer: string): FunnelEntry {
  if (new URLSearchParams(search).has("deck")) return "deck";
  if (!referrer) return "direct";
  try { return new URL(referrer).host === SITE_HOST ? "site" : "other"; } catch { return "other"; }
}

interface Store { get(key: string): string | null | undefined; set(key: string, value: string): void }

export class WebFunnel {
  private readonly waiting = new Set<FunnelStep>();
  private sending = false;

  constructor(
    /** Sends one step; true once the server has it. */
    private readonly send: (step: FunnelStep, entry?: FunnelEntry) => Promise<boolean>,
    /** Whether the switch is on and the profile is signed in. */
    private readonly ready: () => boolean,
    private readonly store: Store,
    private readonly entry: FunnelEntry,
  ) {}

  private key = (step: FunnelStep) => `mm.web.funnel.${step}`;
  private static readonly KNOWN = "mm.web.funnel.known";
  has(step: FunnelStep) { return this.store.get(this.key(step)) === "1"; }
  private get started() { return this.has("landed") || this.waiting.has("landed"); }

  /**
   * Called once the profile is known: only a browser that arrives without a name is followed (someone who already plays
   * isn't a new visitor), from its first visit on.
   */
  start(hasName: boolean) {
    if (this.started || this.store.get(WebFunnel.KNOWN) === "1") return;
    if (hasName) { this.store.set(WebFunnel.KNOWN, "1"); return; }
    this.mark("landed");
  }

  /** A later step counts only in a browser that was followed from its first visit. */
  mark(step: FunnelStep) {
    if (this.has(step) || (step !== "landed" && !this.started)) return;
    this.waiting.add(step);
    void this.flush();
  }

  /** Sends what waits, in step order; call again when the switch or the profile changes. */
  async flush() {
    if (this.sending || !this.ready()) return;
    this.sending = true;
    try {
      for (const step of FUNNEL_STEPS.filter((s) => this.waiting.has(s))) {
        let sent = false;
        try { sent = await this.send(step, step === "landed" ? this.entry : undefined); } catch { /* tried again on the next flush */ }
        if (!sent) break;
        this.store.set(this.key(step), "1");
        this.waiting.delete(step);
      }
    } finally {
      this.sending = false;
    }
  }
}
