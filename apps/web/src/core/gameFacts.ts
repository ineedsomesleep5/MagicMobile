/**
 * What one finished game says about how the game plays (mm_game_facts; docs/GAME_DATA.md): the AI it met, how it ended and what the
 * player's deck leans on, so Ranked and Quick Match can be tuned from real games. No card names but the commander's, no deck list,
 * nobody's name. Kept with the game only while the server's `gameFacts` switch is on. Ports: GameUploader.swift, GameUploader.kt;
 * parity/game-facts-cases.json checks all three.
 */
import type { DeckStyle } from "./aiDeckPool";
import type { J } from "./json";
import { type GameSnapshot, viewerID } from "./models";
import type { MatchRecord } from "./playerRecord";
import type { RankOutcome } from "./rankLadder";

export type GameEnding = "combat" | "drain" | "commander" | "poison" | "decked" | "effect" | "conceded" | "left";

export interface GameFacts {
  /** Quick Match's level; missing for Advanced and other modes. */
  level?: string;
  ended?: GameEnding;
  wentFirst?: boolean;
  mulligans?: number;
  life?: number;
  foeLife?: number;
  aiDeck?: string;
  /** The revision of the ai-decks.json in play. */
  deckFile?: number;
  aiPower?: number;
  aiMistakes?: number;
  style?: DeckStyle;
}

/** The side that lost, as the last snapshot shows it. */
export interface Loser { life: number; poison?: number; commanderDamage?: number; library: number; gone?: boolean }

/** `inCombat`: the game's last step was a combat step. */
export function ending(game: { outcome: RankOutcome; left?: boolean; conceded?: boolean; inCombat?: boolean; loser?: Loser }): GameEnding | undefined {
  const { outcome, loser } = game;
  if (outcome === "draw") return undefined;
  if (outcome === "loss" && game.left) return "left";
  if (outcome === "loss" && game.conceded) return "conceded";
  if (!loser) return undefined;
  if ((loser.poison ?? 0) >= 10) return "poison";
  if ((loser.commanderDamage ?? 0) >= 21) return "commander";
  if (loser.life <= 0) return game.inCombat ? "combat" : "drain";
  if (loser.library === 0) return "decked";
  return loser.gone ? "conceded" : "effect";
}

/**
 * What a game's facts need from while it is played: who went first, the hands seen and a concession. A game picked up later than its
 * first turn leaves those unknown.
 */
export class GameWatch {
  private gameID = "";
  private hands = 0;
  private lastHand?: string;
  wentFirst?: boolean;
  conceded = false;

  get mulligans(): number | undefined { return this.hands === 0 ? undefined : this.hands - 1; }

  /**
   * `viewerActive`: whether the active player is the viewer; XMage names the starting player active while the opening hands are
   * kept. `hand`: the open mulligan question, by its prompt.
   */
  note(game: string, turn: number, viewerActive?: boolean, hand?: string): void {
    if (game !== this.gameID) { this.gameID = game; this.hands = 0; this.lastHand = undefined; this.wentFirst = undefined; this.conceded = false; }
    if (turn > 1) return;
    if (viewerActive !== undefined) this.wentFirst = viewerActive;
    if (hand !== undefined && hand !== this.lastHand) { this.lastHand = hand; this.hands += 1; }
  }

  see(snapshot: GameSnapshot): void {
    const prompt = snapshot.promptEnvelopeV2;
    const asks = prompt?.confirmation !== undefined && /mulligan/i.test(prompt.message);
    this.note(snapshot.id, snapshot.turn, snapshot.activePlayerId === undefined ? undefined : snapshot.activePlayerId === viewerID(snapshot), asks ? prompt.id : undefined);
  }

  /** The facts a finished game's last snapshot adds. How it ended and the other side's life are only told for two players. */
  facts(snapshot: GameSnapshot, outcome: RankOutcome): GameFacts {
    const viewer = viewerID(snapshot), known = snapshot.id === this.gameID;
    const me = snapshot.players.find((p) => p.playerId === viewer), foes = snapshot.players.filter((p) => p.playerId !== viewer);
    const foe = foes.length === 1 ? foes[0] : undefined;
    let loser: Loser | undefined;
    if (me && foe) {
      const [lost, won] = outcome === "win" ? [foe, me] : [me, foe];
      const hits = [...(won.commanders ?? []).map((c) => c.damageToPlayers?.[lost.playerId] ?? 0), won.commanderDamage?.[lost.playerId] ?? 0];
      loser = { life: lost.life, poison: lost.poison, commanderDamage: Math.max(...hits), library: lost.zones.libraryCount ?? lost.zones.library.length,
        gone: lost === foe && lost.hasLeft === true && lost.isHuman !== false };
    }
    const ended = ending({ outcome, conceded: known && this.conceded, inCombat: /combat|damage/i.test(`${snapshot.phase} ${snapshot.step ?? ""}`), loser });
    return {
      ...(ended ? { ended } : {}), ...(known && this.wentFirst !== undefined ? { wentFirst: this.wentFirst } : {}),
      ...(known && this.mulligans !== undefined ? { mulligans: this.mulligans } : {}), ...(me ? { life: me.life } : {}), ...(foe ? { foeLife: foe.life } : {}),
    };
  }
}

/** mm_game_facts's parameters; undefined for a game without facts. The browser has no build number to send. */
export function factsReport(match: MatchRecord): Record<string, J> | undefined {
  if (!match.facts) return undefined;
  const { style, ...facts } = match.facts, person = match.opponents.some((o) => !o.isAI);
  const row: Record<string, unknown> = {
    opponents: Math.min(3, Math.max(1, match.opponents.length)), person, bracket: match.deckBracket, turns: match.turns > 0 ? Math.min(1000, match.turns) : undefined,
    seconds: match.durationSeconds, commander: match.commander?.slice(0, 160), ticket: match.rankedTicket, aiSkill: person ? undefined : match.aiSkill, ...facts, ...style,
  };
  return {
    p_client_id: match.id, p_played_at: new Date(match.date).toISOString(), p_platform: "web", p_build: null, p_mode: match.mode, p_result: match.outcome,
    p_facts: Object.fromEntries(Object.entries(row).filter(([, value]) => value !== undefined)) as J,
  };
}

const STYLES_KEY = "mm.web.deckStyles";
type Shelf = Pick<Storage, "getItem" | "setItem">;
const styleName = (deck: { entries: { name: string; quantity: number; section: string }[] }) => {
  const text = deck.entries.map((e) => `${e.quantity} ${e.name} ${e.section}`).sort().join("\n");
  let hash = 0;
  for (let i = 0; i < text.length; i++) hash = (Math.imul(hash, 31) + text.charCodeAt(i)) | 0;
  return `${(hash >>> 0).toString(36)}-${text.length}`;
};

/** What each deck leans on, kept so the card catalogue is only fetched for a deck that is new or changed. */
export const deckStyles = {
  all(shelf?: Shelf): Record<string, DeckStyle> { try { return JSON.parse(shelf?.getItem(STYLES_KEY) ?? "{}") as Record<string, DeckStyle>; } catch { return {}; } },
  kept(deck: Parameters<typeof styleName>[0], shelf: Shelf | undefined = globalThis.localStorage): DeckStyle | undefined { return deckStyles.all(shelf)[styleName(deck)]; },
  keep(deck: Parameters<typeof styleName>[0], style: DeckStyle, shelf: Shelf | undefined = globalThis.localStorage): void {
    const rows = [...Object.entries(deckStyles.all(shelf)), [styleName(deck), style] as const].slice(-60);
    try { shelf?.setItem(STYLES_KEY, JSON.stringify(Object.fromEntries(rows))); } catch { /* counted again next time */ }
  },
};
