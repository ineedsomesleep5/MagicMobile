/**
 * The deck after a pack draft: your commander, every card you kept as big cards (in the deck lit, out of it dimmed; click to
 * swap, hold to read), basics to 60, and who you'll play. The deck starts auto-built (commanderDraft.buildDeck) and your
 * changes are kept with the draft.
 */
import { useMemo, useState } from "react";
import type { Catalogue } from "../../../core/deckStudio/catalogue";
import { buildDeck, type DraftDeck, deckProblems, deckSize, type DraftPool, splitBasics } from "../../../core/draft/commanderDraft";
import { cardTier, draftedCards, type PackDraftPool, type PackDraftState } from "../../../core/draft/packDraft";
import { gameAudio } from "../../audio";
import { Btn, Caps, PlayButton } from "../kit";
import { type DraftSeat, SeatPortrait } from "./DraftChrome";
import { CardReader, PremiumCard } from "./PremiumCard";
import { groupPicks } from "./PackDraftScreen";

const BASIC_FOR: Record<string, string> = { W: "Plains", U: "Island", B: "Swamp", R: "Mountain", G: "Forest" };

export function PackDraftBuild({ catalogue, base, pool, state, deck: savedDeck, setDeck, opponents, restart, close, play, playLabel = "Play", waiting }: {
  catalogue: Catalogue; base: DraftPool; pool: PackDraftPool; state: PackDraftState;
  deck?: DraftDeck; setDeck: (deck: DraftDeck) => void;
  opponents: DraftSeat[];
  restart?: () => void; close: () => void;
  play: (deck: DraftDeck) => void;
  /** Online: "Ready" and who you're waiting for. */
  playLabel?: string; waiting?: string;
}) {
  const picks = useMemo(() => draftedCards(state), [state]);
  const auto = () => buildDeck(picks, base, catalogue, state.commander);
  const deck = savedDeck ?? auto();
  const [reading, setReading] = useState<{ name: string; held: boolean }>();
  if (!deck) return <div className="mstudio"><p className="mempty">No commander</p></div>;
  const identity = catalogue.card(deck.commander)?.colorIdentity ?? [];
  const inDeck = (name: string) => deck.cards.includes(name);
  const problems = deckProblems(deck, catalogue);
  const size = deckSize(deck);
  const toggle = (name: string) => {
    gameAudio.play(inDeck(name) ? "ui-toggle" : "card-pickup");
    setDeck({ ...deck, cards: inDeck(name) ? deck.cards.filter((n) => n !== name) : [...deck.cards, name] });
  };
  const basics = Object.keys(BASIC_FOR).filter((c) => identity.includes(c)).map((c) => BASIC_FOR[c]);
  const setBasic = (basic: string, delta: number) => setDeck({ ...deck, basics: { ...deck.basics, [basic]: Math.max(0, (deck.basics[basic] ?? 0) + delta) } });
  const groups = groupPicks(state.picks, catalogue);
  return (
    <div className="pdraft pbuild" role="dialog" aria-label="Build your draft deck" data-id="draft.build">
      <header className="pdrafthead">
        <div className="pdrafttitle"><h2>Your Deck <span>· {size} of 60</span></h2></div>
        <div className="pseats" aria-label="At the table">{opponents.map((seat) => <SeatPortrait key={seat.id} seat={seat} />)}</div>
        <div className="pdraftclock">
          {restart && <Btn kind="secondary" compact className="pill" onClick={restart}>New Draft</Btn>}
          <Btn kind="secondary" compact className="pill" id="draft.auto" onClick={() => { const next = auto(); if (next) setDeck(next); }}>Auto-build</Btn>
        </div>
      </header>
      <main className="pbuildbody mscroll">
        <aside className="pbuildside">
          <PremiumCard name={deck.commander} tier="gold" onRead={(n, held) => setReading({ name: n, held })} />
          <div className="pbasics">
            <Caps text={`Basic lands · ${Object.values(deck.basics).reduce((a, b) => a + b, 0)}`} size={9.5} />
            {(basics.length > 0 ? basics : ["Wastes"]).map((basic) => (
              <div key={basic} className="mdeckline">
                <span className="grow"><b>{deck.basics[basic] ?? 0}</b><span>{basic}</span></span>
                <button type="button" className="mstep" aria-label={`Remove one ${basic}`} onClick={() => setBasic(basic, -1)}>−</button>
                <button type="button" className="mstep" aria-label={`Add one ${basic}`} onClick={() => setBasic(basic, 1)}>+</button>
              </div>
            ))}
            {size !== 60 && <Btn kind="secondary" compact className="pill" onClick={() => setDeck({ ...deck, basics: splitBasics(59 - deck.cards.length, identity, deck.cards, catalogue) })}>Basics to 60</Btn>}
            {problems.map((problem) => <p key={problem} className="mnote warn">{problem}</p>)}
          </div>
        </aside>
        <div className="pbuildcards">
          {groups.map(({ key, names }) => (
            <section key={key}>
              <Caps text={`${key} · ${names.filter(inDeck).length} of ${names.length}`} size={10} />
              <div className="pgrid build">
                {names.map((name) => <PremiumCard key={name} name={name} tier={cardTier(pool, name)} pressed={inDeck(name)} dim={!inDeck(name)}
                  onClick={() => toggle(name)} onRead={(n, held) => setReading({ name: n, held })} />)}
              </div>
            </section>
          ))}
        </div>
      </main>
      <footer className="pdraftfoot">
        <Btn kind="secondary" compact className="pill" onClick={close}>Leave</Btn>
        {waiting && <span className="mnote">{waiting}</span>}
        <span className="grow" />
        <div className="pplay"><PlayButton size={18} id="draft.play" disabled={problems.length > 0} onClick={() => play(deck)}>{playLabel}</PlayButton></div>
      </footer>
      {reading && <CardReader name={reading.name} held={reading.held} text={catalogue.card(reading.name)?.oracleText} typeLine={catalogue.card(reading.name)?.typeLine}
        close={() => setReading(undefined)} />}
    </div>
  );
}
