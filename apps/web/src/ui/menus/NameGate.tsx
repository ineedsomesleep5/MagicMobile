/**
 * The first thing a player without a name sees (iOS NameGateView, Android menus/NameGate.kt; Caleb, 2026-10-29: "make
 * them have to login"): a name for every table, or sign in to the Google account that already has one. Covers the menus
 * until the profile has a name; offline, or with the profile server down, the menus open as before (needsName is false).
 * On the web a visitor may play one game against the AI first (`playFirst`, Caleb 2026-12-01): the game takes the
 * screen, and leaving it brings the gate back.
 */
import { useState } from "react";
import { PlayerAccountRules } from "../../core/account";
import { account, signInWithGoogle, useAccount } from "./accountSession";
import { Btn, PlayButton } from "./kit";

/** The profile is reachable but has no name yet. */
export const needsName = (state: { phase: string; username?: string }) => state.phase === "ready" && state.username === undefined;

export function NameGate({ playFirst, mayPlay, loading, deckName }: { playFirst?: () => void; mayPlay?: boolean;
  /** How far the engine's download is (0–1) while Play now waits for it; undefined once ready or when it failed. */
  loading?: number;
  /** The deck a website deck page sent the visitor here to play. */
  deckName?: string }) {
  const a = useAccount();
  const [name, setName] = useState("");
  const [saving, setSaving] = useState(false);
  // The `?preview` table (previewHost.ts) and the autoplay driver (`?debug`, scripts/play.mjs) are for looking at the board;
  // naming a profile there would make a real one.
  const query = new URLSearchParams(location.search);
  if (!needsName(a.state) || (import.meta.env.DEV && (query.has("preview") || query.has("debug")))) return null;
  const busy = saving || a.state.isSigningIn;
  const valid = PlayerAccountRules.isValidUsername(name);
  const save = () => {
    if (!valid || busy) return;
    setSaving(true);
    void account.claim(name).finally(() => setSaving(false));
  };
  return (
    <div className="mnamegate" role="dialog" aria-modal="true" aria-label="Choose your name" data-id="nameGate">
      <div className="mnamegate-body">
        {playFirst && (
          <div className="mnamegate-play" style={{ ["--load" as string]: loading ?? 1 }} data-loading={loading !== undefined && !mayPlay ? "" : undefined}>
            <PlayButton id="nameGate.playNow" disabled={!mayPlay || busy} onClick={playFirst}>
              {loading !== undefined && !mayPlay ? `Getting the table ready… ${Math.round(loading * 100)}%` : deckName ? `Play ${deckName}` : "Play now"}
            </PlayButton>
          </div>
        )}
        <h2>Choose your name</h2>
        <form className="mcard mnamegate-card" onSubmit={(event) => { event.preventDefault(); save(); }}>
          <input autoFocus aria-label="Player name" placeholder="Player name" value={name} maxLength={20} autoCapitalize="none" autoCorrect="off"
            spellCheck={false} data-id="nameGate.field"
            onChange={(event) => setName(event.target.value.replace(/[^A-Za-z0-9_]/g, "").slice(0, 20))} />
          <p className={a.state.notice ? "warn" : undefined} role="status">{a.state.notice ?? "3–20 letters, numbers or underscores"}</p>
          <Btn kind="primary" id="nameGate.continue" disabled={!valid || busy} onClick={save}>Continue</Btn>
        </form>
        <div className="mnamegate-signin">
          <span className="mcaps">ALREADY HAVE A PROFILE?</span>
          <Btn kind="secondary" id="nameGate.google" disabled={busy}
            onClick={() => { void signInWithGoogle().catch(() => account.setNotice(PlayerAccountRules.message("error"))); }}>Sign in with Google</Btn>
        </div>
      </div>
    </div>
  );
}
