/**
 * The season pass made visible (Caleb, 2026-12-02: "where do the sleeves go and how do I edit them"; 2026-12-03: "make
 * sure the rewards are worthwhile"): the seven rewards as prize cards over an XP track (Arena's mastery track: the prizes
 * stand evenly apart, the XP between two fills the gap between them), the Collection where you wear what you earned, and
 * a short ceremony the moment a reward is reached. Rules: core/seasonPass.ts.
 */
import { type CSSProperties, type ReactNode, useEffect, useLayoutEffect, useRef, useState } from "react";
import {
  chosenSleeve, type DeckLook, DeckLooks, nextReward, PASS_GILDED_DECK_KEY, PASS_GILDED_KEY, PASS_LIVING_KEY, PASS_REWARDS, PASS_SLEEVE_KEY, PASS_TABLES,
  type PassProgress, type PassReward, PassRewards, isWeekend, rewardAt, sleeveColours, sleeveName, tableUnlockAt,
} from "../../core/seasonPass";
import { CARD_BACK_URL } from "../cardArt";
import { SleeveFace } from "../SleeveFace";
import { gameAudio } from "../audio";
import { storage } from "../storage";
import { ARENA_TABLES, TABLE_TITLES, tablePlate } from "../arena/tables";
import { DeckArt } from "./DeckBox";
import { BackChevron, Btn, Caps } from "./kit";

/** A card in a season's sleeve (SleeveFace), or the plain Magic back for no sleeve; `living` once the pass gave that. */
export function SleeveCard({ season, width = 72, tilt = true, living = false }: { season?: string; width?: number; tilt?: boolean; living?: boolean }) {
  return (
    <div className={`mpasssleeve ${tilt ? "tilt" : ""} ${season ? "" : "plain"}`}
      style={{ width, height: width * 1.395, ...(season ? { ["--glow" as string]: sleeveColours(season)[1] } : {}) } as CSSProperties}>
      {season ? <SleeveFace season={season} living={living} /> : <img src={CARD_BACK_URL} alt="" draggable={false} crossOrigin="anonymous" />}
    </div>
  );
}

/** A commander's tile with its foil running: rainbow, or gold for the gilded reward; `gilt`: the gilded deck's gold edge. */
export function FoilCard({ commander, gilded, gilt = false, width = 72 }: { commander?: string; gilded: boolean; gilt?: boolean; width?: number }) {
  return (
    <div className={`mfoilcard ${gilded ? "gilded" : ""} ${gilt ? "gilt" : ""}`} style={{ width, height: width * 1.395 }}>
      {/* The whole card face, not the art crop: a card-shaped frame would zoom into the crop (and into your own picture). */}
      <DeckArt name={commander} colors={[]} version="normal" />
      <i aria-hidden="true" />
    </div>
  );
}

/** The table worlds as a small fan. */
export function TablesFan({ width = 72 }: { width?: number }) {
  const worlds = ARENA_TABLES.filter((t) => t !== "walnut");
  return (
    <div className="mtablesfan" style={{ width: width * 1.5, height: width * 1.395 }}>
      {worlds.map((table, i) => (
        <img key={table} src={tablePlate(table, "")} alt="" draggable={false}
          style={{ width, height: width * 0.62, rotate: `${(i - 1.5) * 9}deg`, translate: `${(i - 1.5) * width * 0.16}px ${Math.abs(i - 1.5) * 4}px` }} />
      ))}
    </div>
  );
}

/** One table's world as a tilted plate (the 20 and 35 XP rewards), as wide as a card stands tall. */
export function TableCard({ table, width = 72 }: { table: (typeof ARENA_TABLES)[number]; width?: number }) {
  return <div className="mtablecard" style={{ width: width * 1.3, height: width * 0.81 }}><img src={tablePlate(table, "")} alt="" draggable={false} /></div>;
}

/** The gilded deck (100 XP): your commander and two cards behind it in gold, the season's trophy at their foot. */
export function GildedDeck({ commander, width = 72 }: { commander?: string; width?: number }) {
  const back = (rotate: number, x: number) => (
    <div className="mgiltback" style={{ width: width * 0.9, height: width * 0.9 * 1.395, rotate: `${rotate}deg`, translate: `${x * width}px 4px` }}>
      <img src={CARD_BACK_URL} alt="" draggable={false} crossOrigin="anonymous" />
    </div>
  );
  return (
    <div className="mgildeddeck" style={{ width: width * 1.3, height: width * 1.395 }}>
      {back(-11, -0.2)}{back(9, 0.2)}
      <FoilCard commander={commander} gilded gilt width={width} />
      <svg className="mpasstrophy" viewBox="0 0 24 24" aria-hidden="true" style={{ width: width * 0.42 }}>
        <defs><linearGradient id="mpasscup" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#fff1c4" /><stop offset=".5" stopColor="#e8b955" /><stop offset="1" stopColor="#8a5a14" /></linearGradient></defs>
        <path fill="url(#mpasscup)" stroke="#2a1700" strokeWidth=".6" d="M6 3h12v2h3v2.5a4.5 4.5 0 0 1-4.1 4.5A6 6 0 0 1 13 15.7V18h3v3H8v-3h3v-2.3A6 6 0 0 1 7.1 12 4.5 4.5 0 0 1 3 7.5V5h3V3zm0 4H5v.5a2.5 2.5 0 0 0 1.4 2.25A6 6 0 0 1 6 8V7zm12 0v1a6 6 0 0 1-.4 1.75A2.5 2.5 0 0 0 19 7.5V7h-1z" />
      </svg>
    </div>
  );
}

function PrizeArt({ reward, season, commander, width }: { reward: PassReward; season: string; commander?: string; width: number }) {
  switch (reward) {
    case "sleeve": return <SleeveCard season={season} width={width} />;
    case "livingSleeve": return <SleeveCard season={season} width={width} living />;
    case "gilded": return <FoilCard commander={commander} gilded width={width} />;
    case "gildedDeck": return <GildedDeck commander={commander} width={width} />;
    case "tables": return <TablesFan width={width * 0.74} />;
    default: return <TableCard table={PASS_TABLES[reward] as (typeof ARENA_TABLES)[number]} width={width} />;
  }
}

/** Where a prize sits on the track (percent): evenly apart, a column each. */
const prizeSpot = (i: number) => ((i + 0.5) / PASS_REWARDS.length) * 100;
/** The track's fill for your XP: the XP between two prizes fills the gap between them; past the last, the whole track. */
export function trackFill(points: number): number {
  let from = 0, at = 0;
  for (let i = 0; i < PASS_REWARDS.length; i += 1) {
    const r = PASS_REWARDS[i];
    if (points < r.at) return at + ((Math.max(0, points) - from) / (r.at - from)) * (prizeSpot(i) - at);
    from = r.at; at = prizeSpot(i);
  }
  return 100;
}
const xp = (n: number) => `${n} XP`;

/**
 * The pass on the Ranked page: seven prize cards over a gold XP track; reached prizes glow with a check, the next one
 * breathes and says how much XP is left. On a phone the row scrolls, opened at the next prize. Collection opens what you
 * earned.
 */
export function SeasonPassTrack({ pass, doubleWeekends, commander, openCollection }: {
  pass: PassProgress; doubleWeekends: boolean; commander?: string; openCollection: () => void;
}) {
  const next = nextReward(pass.points);
  const doubled = doubleWeekends && isWeekend(Date.now());
  const rail = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const scroller = rail.current, prize = scroller?.querySelector<HTMLElement>(".mprize.next");
    if (scroller && prize && scroller.scrollWidth > scroller.clientWidth) scroller.scrollLeft = prize.offsetLeft - scroller.clientWidth / 2 + prize.offsetWidth / 2;
  }, []);
  return (
    <section className="mpass msurface mrise" data-id="ranked.hall.pass" style={{ animationDelay: ".14s" }} aria-label={`Season pass, ${xp(pass.points)}`}>
      <header className="mpasshead">
        <div>
          <Caps text="Season pass" />
          <p>{next ? <>{xp(next.left)} to <b>{next.title}</b></> : <>Every reward this season is yours</>}</p>
        </div>
        <span className="grow" />
        {doubled && <span className="mpassweekend" data-id="ranked.hall.pass.double">2× XP</span>}
        <button type="button" className="mrankedlink" data-id="ranked.hall.collection" onClick={openCollection}>Collection</button>
        <strong data-id="ranked.hall.pass.xp">{pass.points}<small>XP</small></strong>
      </header>
      <div className="mpassscroll mscroll" ref={rail}>
        <div className="mpassrail">
          <div className="mpassprizes">
            {PASS_REWARDS.map((r) => {
              const reached = pass.points >= r.at;
              return (
                <button key={r.reward} type="button" className={`mprize ${reached ? "on" : ""} ${next?.reward === r.reward ? "next" : ""}`}
                  data-id={`ranked.hall.pass.${r.reward}`} onClick={() => { gameAudio.play("ui-open"); openCollection(); }}
                  aria-label={`${r.title}, ${reached ? "earned" : `at ${xp(r.at)}`}`}>
                  <div className="mprizeart"><span className="mprizebox"><PrizeArt reward={r.reward} season={pass.season} commander={commander} width={66} />
                    <i className={reached ? "mprizecheck" : "mprizelock"} aria-hidden="true" /></span></div>
                  <span>{r.title}</span>
                  <small>{reached ? "Earned" : `${xp(r.at - pass.points)} to go`}</small>
                </button>
              );
            })}
          </div>
          <div className="mpasstrack" style={{ ["--fill" as string]: `${trackFill(pass.points)}%` }} aria-hidden="true">
            <i className="mpassfill" />
            <i className="mpassmark" />
            {PASS_REWARDS.map((r, i) => (
              <span key={r.reward} className={`mpassnode ${pass.points >= r.at ? "on" : ""}`} style={{ left: `${prizeSpot(i)}%` }}>
                <em><span>{pass.points >= r.at ? "✓" : r.at}</span></em>
              </span>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/** A choice in the Collection: worn (gold ring), free to wear, or locked with the XP it opens at. */
function Choice({ id, on, lockedAt, small = false, table = false, label, onPick, children }: {
  id: string; on: boolean; lockedAt?: number; small?: boolean; table?: boolean; label: string; onPick: () => void; children: ReactNode;
}) {
  const locked = lockedAt !== undefined;
  return (
    <button type="button" className={`${table ? "mcollectiontable" : "mcollectionitem"} ${small ? "small" : ""} ${on && !locked ? "on" : ""} ${locked ? "locked" : ""}`}
      disabled={locked} data-id={id} aria-pressed={on && !locked} onClick={() => { gameAudio.play("ui-tap"); onPick(); }}>
      {children}{locked && <i className="mprizelock" aria-hidden="true" />}
      <span>{label}</span>{locked ? <small>At {xp(lockedAt)}</small> : on && !table && <em>Wearing</em>}
    </button>
  );
}

const tableArt = (table: string) => table === "random" ? <div className="mrandomtable">?</div> : table === "default" ? <div className="mrandomtable">★</div>
  : <img src={tablePlate(table as (typeof ARENA_TABLES)[number], "")} alt="" draggable={false} />;
const tableName = (table: string) => table === "random" ? "Random" : table === "default" ? "Default" : TABLE_TITLES[table as (typeof ARENA_TABLES)[number]];

/** A two-way finish (off or the reward), with its switch kept in this browser (on unless turned off). */
function useFinish(key: string): [boolean, (on: boolean) => void] {
  const [on, setOn] = useState(() => storage.get(key) !== "off");
  return [on, (next) => { setOn(next); storage.set(key, next ? "on" : "off"); }];
}

/**
 * The Collection: what the pass gave you and what you wear. Sleeves (one a season, or none) and their light, the
 * commander's finish, the deck's finish, and the table you play on in Quick Match and Ranked. Choices stay in this browser.
 */
export function CollectionPage({ pass, commander, tablePick, setTablePick, onBack }: {
  pass: PassProgress; commander?: string; tablePick: string; setTablePick: (table: string) => void; onBack: () => void;
}) {
  const rewards = new PassRewards(storage);
  const owns = (reward: Exclude<PassReward, "sleeve">) => rewards.has(reward) || pass.reached.includes(reward);
  const earned = rewards.sleeves();
  const [sleeve, setSleeve] = useState(() => storage.get(PASS_SLEEVE_KEY));
  const [gilded, setGilded] = useFinish(PASS_GILDED_KEY);
  const [living, setLiving] = useFinish(PASS_LIVING_KEY);
  const [gildedDeck, setGildedDeck] = useFinish(PASS_GILDED_DECK_KEY);
  const wearing = chosenSleeve(earned, sleeve);
  const wear = (value: string) => { setSleeve(value); storage.set(PASS_SLEEVE_KEY, value); };
  const thisSeasonSleeve = earned.includes(pass.season);
  const owned = rewards.tables(ARENA_TABLES, pass.reached);
  const pickedTable = owned.includes(tablePick) ? tablePick : undefined;
  const previewTable = (pickedTable ?? "walnut") as (typeof ARENA_TABLES)[number];
  const lockedAt = (reward: Exclude<PassReward, "sleeve">) => (owns(reward) ? undefined : rewardAt(reward));
  const isLiving = owns("livingSleeve") && living, isGilded = owns("gilded") && gilded, isGildedDeck = owns("gildedDeck") && gildedDeck;
  return (
    <div className="mcollection" data-id="collection">
      <header className="mcollectionhead mrise">
        <BackChevron onBack={onBack} />
        <h1>Collection</h1>
        <span className="grow" />
        <strong className="mcollectionxp" data-id="collection.xp">{xp(pass.points)}</strong>
      </header>
      <div className="mcollectionmain">
      <div className="mcollectionbody mscroll">
        <section className="mrise" style={{ animationDelay: ".05s" }}>
          <Caps text="Sleeves" />
          <div className="mcollectiongrid">
            <Choice id="collection.sleeve.none" on={!wearing} label="No sleeve" onPick={() => wear("off")}><SleeveCard width={92} /></Choice>
            {earned.map((season) => (
              <Choice key={season} id={`collection.sleeve.${season}`} on={wearing === season} label={sleeveName(season)} onPick={() => wear(season)}>
                <SleeveCard season={season} width={92} living={isLiving} />
              </Choice>
            ))}
            {!thisSeasonSleeve && (
              <Choice id={`collection.sleeve.${pass.season}`} on={false} lockedAt={rewardAt("sleeve")} label={sleeveName(pass.season)} onPick={() => undefined}>
                <SleeveCard season={pass.season} width={92} tilt={false} />
              </Choice>
            )}
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".08s" }}>
          <Caps text="Sleeve light" />
          <div className="mcollectiongrid">
            <Choice id="collection.living.off" on={!isLiving} label="Still" onPick={() => setLiving(false)}><SleeveCard season={wearing ?? pass.season} width={92} /></Choice>
            <Choice id="collection.living.on" on={isLiving} lockedAt={lockedAt("livingSleeve")} label="Living" onPick={() => setLiving(true)}>
              <SleeveCard season={wearing ?? pass.season} width={92} living={owns("livingSleeve")} />
            </Choice>
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".1s" }}>
          <Caps text="Commander finish" />
          <div className="mcollectiongrid">
            <Choice id="collection.finish.foil" on={!isGilded} label="Foil" onPick={() => setGilded(false)}><FoilCard commander={commander} gilded={false} width={92} /></Choice>
            <Choice id="collection.finish.gilded" on={isGilded} lockedAt={lockedAt("gilded")} label="Gilded foil" onPick={() => setGilded(true)}>
              <FoilCard commander={commander} gilded width={92} />
            </Choice>
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".12s" }}>
          <Caps text="Deck finish" />
          <div className="mcollectiongrid">
            <Choice id="collection.deck.plain" on={!isGildedDeck} label="Plain" onPick={() => setGildedDeck(false)}>
              <div className="mgildeddeck plain" style={{ width: 92 * 1.3, height: 92 * 1.395 }}><FoilCard commander={commander} gilded={false} width={92} /></div>
            </Choice>
            <Choice id="collection.deck.gilded" on={isGildedDeck} lockedAt={lockedAt("gildedDeck")} label="Gilded deck" onPick={() => setGildedDeck(true)}>
              <GildedDeck commander={commander} width={92} />
            </Choice>
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".15s" }}>
          <Caps text="Table" />
          <div className="mcollectiongrid tables">
            {["random", ...ARENA_TABLES].map((table) => (
              <Choice key={table} id={`collection.table.${table}`} table on={table === "random" ? !pickedTable : table === pickedTable}
                lockedAt={table === "random" || owned.includes(table) ? undefined : tableUnlockAt(table)} label={tableName(table)} onPick={() => setTablePick(table)}>
                {tableArt(table)}
              </Choice>
            ))}
          </div>
        </section>
      </div>
      {/* What you wear, on your table (Arena's cosmetics preview): the sleeved library beside your commander's finish. */}
      <aside className="mcollectionpreview msurface mrise" style={{ animationDelay: ".08s" }} aria-label="Wearing">
        <Caps text="Wearing" />
        <div className="mcollectionstage" style={{ backgroundImage: `url(${tablePlate(previewTable, "")})` }}>
          <div><SleeveCard season={wearing} width={128} living={isLiving} /><span>{wearing ? sleeveName(wearing) : "No sleeve"}</span></div>
          <div><FoilCard commander={commander} gilded={isGilded} gilt={isGildedDeck} width={128} /><span>{isGildedDeck ? "Gilded deck" : isGilded ? "Gilded foil" : "Foil"}</span></div>
        </div>
        <b className="mcollectiontablename">{pickedTable ? TABLE_TITLES[previewTable] : "Random table"}</b>
      </aside>
      </div>
    </div>
  );
}

/** Where each reward shows, said once in its ceremony. */
const REWARD_WHERE: Record<PassReward, string> = {
  sleeve: "Your library wears it in every game.",
  tableVolcano: "Pick it in Quick Match and Ranked.",
  gilded: "Your commander's foil turns to gold.",
  tableUtopia: "Pick it in Quick Match and Ranked.",
  tables: "Pick any table in Quick Match and Ranked.",
  livingSleeve: "Your sleeve's light now moves.",
  gildedDeck: "Gold on every card you play, and the season's trophy on your profile.",
};

/** A reward reached: the prize turns in on its own light, its name, and where it shows. */
export function PassCeremony({ reward, season, commander, onClose, openCollection }: {
  reward: PassReward; season: string; commander?: string; onClose: () => void; openCollection: () => void;
}) {
  useEffect(() => { gameAudio.play("victory"); }, []);
  const title = PASS_REWARDS.find((r) => r.reward === reward)!.title;
  return (
    <div className="mpassceremony" role="dialog" aria-modal="true" aria-label={title} data-id="pass.ceremony">
      <div className="mpassceremonylight" aria-hidden="true" />
      <Caps text="Season pass reward" />
      <div className="mpassceremonyprize"><PrizeArt reward={reward} season={season} commander={commander} width={150} /></div>
      <h2>{reward === "sleeve" ? sleeveName(season) : title}</h2>
      <p>{REWARD_WHERE[reward]}</p>
      <div className="mpassceremonyways">
        <Btn kind="secondary" onClick={onClose} id="pass.ceremony.close">Continue</Btn>
        <Btn onClick={() => { onClose(); openCollection(); }} id="pass.ceremony.collection">Open Collection</Btn>
      </div>
    </div>
  );
}

/**
 * A deck's own look, from the Decks page (Caleb, 2026-12-02: "edit your sleeve and mat in the deck tab"): its sleeve and its
 * table, each "Default" to follow the Collection. Saved at once (DeckLooks); games with this deck wear them.
 */
export function DeckLookSheet({ deckID, deckName, commander, pass, ownedTables, onClose }: {
  deckID: string; deckName: string; commander?: string; pass: PassProgress; ownedTables: readonly string[]; onClose: () => void;
}) {
  const looks = new DeckLooks(storage);
  const earned = new PassRewards(storage).sleeves();
  const [look, setLook] = useState(() => looks.get(deckID));
  const change = (patch: DeckLook) => { looks.set(deckID, patch); setLook(looks.get(deckID)); };
  const wearing = looks.sleeve(deckID, earned, storage.get(PASS_SLEEVE_KEY));
  const thisSeason = earned.includes(pass.season);
  const shownTable = (look.table && ownedTables.includes(look.table) ? look.table : "walnut") as (typeof ARENA_TABLES)[number];
  useEffect(() => {
    const key = (event: KeyboardEvent) => { if (event.key === "Escape") onClose(); };
    window.addEventListener("keydown", key);
    return () => window.removeEventListener("keydown", key);
  }, [onClose]);
  const sleeveItem = (value: string | undefined, label: string, face: string | undefined, on: boolean) => (
    <Choice key={label} id={`decklook.sleeve.${value ?? "default"}`} small on={on} label={label} onPick={() => change({ sleeve: value })}>
      <SleeveCard season={face} width={64} tilt={false} />
    </Choice>
  );
  return (
    <div className="mlookscrim" role="presentation" onClick={onClose}>
      <div className="mlooksheet msurface mrise" role="dialog" aria-modal="true" aria-label={`${deckName}: sleeve and table`} data-id="decklook"
        onClick={(event) => event.stopPropagation()}>
        <header>
          <div className="grow"><Caps text="Deck look" /><h2>{deckName}</h2></div>
          <BackChevron onBack={onClose} />
        </header>
        <div className="mlookbody">
          <div className="mlookchoices">
            <section>
              <Caps text="Sleeve" />
              <div className="mcollectiongrid">
                {sleeveItem(undefined, "Default", chosenSleeve(earned, storage.get(PASS_SLEEVE_KEY)), look.sleeve === undefined)}
                {sleeveItem("off", "No sleeve", undefined, look.sleeve === "off")}
                {earned.map((season) => sleeveItem(season, sleeveName(season), season, look.sleeve === season))}
                {!thisSeason && (
                  <Choice id={`decklook.sleeve.${pass.season}`} small on={false} lockedAt={rewardAt("sleeve")} label={sleeveName(pass.season)} onPick={() => undefined}>
                    <SleeveCard season={pass.season} width={64} tilt={false} />
                  </Choice>
                )}
              </div>
            </section>
            <section>
              <Caps text="Table" />
              <div className="mcollectiongrid tables">
                {["default", "random", ...ARENA_TABLES].map((table) => {
                  const value = table === "default" ? undefined : table;
                  const free = table === "default" || (table === "random" ? ownedTables.length > 0 : ownedTables.includes(table));
                  return (
                    <Choice key={table} id={`decklook.table.${table}`} table small on={look.table === value}
                      lockedAt={free ? undefined : table === "random" ? rewardAt("tableVolcano") : tableUnlockAt(table)} label={tableName(table)} onPick={() => change({ table: value })}>
                      {tableArt(table)}
                    </Choice>
                  );
                })}
              </div>
            </section>
          </div>
          <div className="mcollectionstage" style={{ backgroundImage: `url(${tablePlate(shownTable, "")})` }}>
            <div><SleeveCard season={wearing} width={104} /><span>{wearing ? sleeveName(wearing) : "No sleeve"}</span></div>
            <div><FoilCard commander={commander} gilded={false} width={104} /><span>Commander</span></div>
          </div>
        </div>
      </div>
    </div>
  );
}
