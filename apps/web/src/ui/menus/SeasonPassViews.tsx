/**
 * The season pass made visible (Caleb, 2026-12-02: "where do the sleeves go and how do I edit them"): each reward as a
 * prize card above the track (Arena's mastery track), the track with a notch a game, the Collection where you equip what
 * you earned, and a short ceremony the moment a reward is reached. Rules: core/seasonPass.ts.
 */
import { type CSSProperties, useEffect, useState } from "react";
import {
  chosenSleeve, type DeckLook, DeckLooks, nextReward, PASS_GILDED_KEY, PASS_LENGTH, PASS_REWARDS, PASS_SLEEVE_KEY, type PassProgress, type PassReward, PassRewards,
  isWeekend, sleeveColours, sleeveName,
} from "../../core/seasonPass";
import { CARD_BACK_URL } from "../cardArt";
import { SleeveFace } from "../SleeveFace";
import { gameAudio } from "../audio";
import { storage } from "../storage";
import { ARENA_TABLES, TABLE_TITLES, tablePlate } from "../arena/tables";
import { DeckArt } from "./DeckBox";
import { BackChevron, Btn, Caps } from "./kit";

/** A card in a season's sleeve (SleeveFace), or the plain Magic back for no sleeve. */
export function SleeveCard({ season, width = 72, tilt = true }: { season?: string; width?: number; tilt?: boolean }) {
  return (
    <div className={`mpasssleeve ${tilt ? "tilt" : ""} ${season ? "" : "plain"}`}
      style={{ width, height: width * 1.395, ...(season ? { ["--glow" as string]: sleeveColours(season)[1] } : {}) } as CSSProperties}>
      {season ? <SleeveFace season={season} /> : <img src={CARD_BACK_URL} alt="" draggable={false} crossOrigin="anonymous" />}
    </div>
  );
}

/** A commander's tile with its foil running: rainbow, or gold for the gilded reward. */
export function FoilCard({ commander, gilded, width = 72 }: { commander?: string; gilded: boolean; width?: number }) {
  return (
    <div className={`mfoilcard ${gilded ? "gilded" : ""}`} style={{ width, height: width * 1.395 }}>
      {/* The whole card face, not the art crop: a card-shaped frame would zoom into the crop (and into your own picture). */}
      <DeckArt name={commander} colors={[]} version="normal" />
      <i aria-hidden="true" />
    </div>
  );
}

/** The four table worlds as a small fan. */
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

function PrizeArt({ reward, season, commander, width }: { reward: PassReward; season: string; commander?: string; width: number }) {
  if (reward === "sleeve") return <SleeveCard season={season} width={width} />;
  if (reward === "gilded") return <FoilCard commander={commander} gilded width={width} />;
  return <TablesFan width={width} />;
}

/**
 * The pass on the Ranked page: three prize cards over a gold track with a notch a game; reached prizes lift and glow,
 * the next one says how many games are left. Collection opens what you've earned.
 */
export function SeasonPassTrack({ pass, doubleWeekends, commander, openCollection }: {
  pass: PassProgress; doubleWeekends: boolean; commander?: string; openCollection: () => void;
}) {
  const shown = Math.min(pass.points, PASS_LENGTH);
  const next = nextReward(pass.points);
  const doubled = doubleWeekends && isWeekend(Date.now());
  return (
    <section className="mpass msurface mrise" data-id="ranked.hall.pass" style={{ animationDelay: ".14s" }} aria-label={`Season pass, ${shown} of ${PASS_LENGTH} games`}>
      <header className="mpasshead">
        <div>
          <Caps text="Season pass" />
          <p>{next ? <>{next.left} {next.left === 1 ? "game" : "games"} to <b>{next.title}</b></> : <>Every reward this season is yours</>}</p>
        </div>
        <span className="grow" />
        {doubled && <span className="mpassweekend">2× weekend</span>}
        <button type="button" className="mrankedlink" data-id="ranked.hall.collection" onClick={openCollection}>Collection</button>
        <strong>{shown}<small>/{PASS_LENGTH}</small></strong>
      </header>
      <div className="mpassprizes">
        {PASS_REWARDS.map((r) => {
          const reached = pass.points >= r.at;
          return (
            <button key={r.reward} type="button" className={`mprize ${reached ? "on" : ""} ${next?.reward === r.reward ? "next" : ""}`}
              style={{ left: `${(r.at / PASS_LENGTH) * 100}%` }} onClick={() => { gameAudio.play("ui-open"); openCollection(); }}
              aria-label={`${r.title}, ${reached ? "earned" : `at ${r.at} games`}`}>
              <div className="mprizeart"><PrizeArt reward={r.reward} season={pass.season} commander={commander} width={104} />
                <i className={reached ? "mprizecheck" : "mprizelock"} aria-hidden="true" /></div>
              <span>{r.title}</span>
              <small>{reached ? "Earned" : `${r.at - pass.points} ${r.at - pass.points === 1 ? "game" : "games"}`}</small>
            </button>
          );
        })}
      </div>
      <div className="mpasstrack" style={{ ["--fill" as string]: `${(shown / PASS_LENGTH) * 100}%` }} aria-hidden="true">
        <i className="mpassfill" />
        <i className="mpassmark" />
        <div className="mpassnotches">{Array.from({ length: PASS_LENGTH - 1 }, (_, i) => <b key={i} className={i + 1 < shown ? "on" : ""} />)}</div>
        {PASS_REWARDS.map((r) => (
          <span key={r.reward} className={`mpassnode ${pass.points >= r.at ? "on" : ""}`} style={{ left: `${(r.at / PASS_LENGTH) * 100}%` }}>
            <em><span>{pass.points >= r.at ? "✓" : r.at}</span></em>
          </span>
        ))}
      </div>
    </section>
  );
}

/**
 * The Collection: what the pass gave you and what you wear. Sleeves (one a season, or none), the gilded foil, and the
 * table you play on once you may choose it. Choices stay in this browser.
 */
export function CollectionPage({ pass, commander, tablePick, setTablePick, onBack }: {
  pass: PassProgress; commander?: string; tablePick: string; setTablePick: (table: string) => void; onBack: () => void;
}) {
  const rewards = new PassRewards(storage);
  const earned = rewards.sleeves();
  const [sleeve, setSleeve] = useState(() => storage.get(PASS_SLEEVE_KEY));
  const [gilded, setGilded] = useState(() => storage.get(PASS_GILDED_KEY) !== "off");
  const wearing = chosenSleeve(earned, sleeve);
  const hasGilded = rewards.has("gilded");
  const hasTables = rewards.has("tables");
  const wear = (value: string) => { gameAudio.play("ui-tap"); setSleeve(value); storage.set(PASS_SLEEVE_KEY, value); };
  const thisSeasonSleeve = earned.includes(pass.season);
  const previewTable = (hasTables && ARENA_TABLES.includes(tablePick as never) ? tablePick : "walnut") as (typeof ARENA_TABLES)[number];
  return (
    <div className="mcollection" data-id="collection">
      <header className="mcollectionhead mrise">
        <BackChevron onBack={onBack} />
        <h1>Collection</h1>
      </header>
      <div className="mcollectionmain">
      <div className="mcollectionbody mscroll">
        <section className="mrise" style={{ animationDelay: ".05s" }}>
          <Caps text="Sleeves" />
          <p className="mcollectionnote">Your library wears it in every game.</p>
          <div className="mcollectiongrid">
            <button type="button" className={`mcollectionitem ${!wearing ? "on" : ""}`} onClick={() => wear("off")} data-id="collection.sleeve.none">
              <SleeveCard width={92} />
              <span>No sleeve</span>{!wearing && <em>Wearing</em>}
            </button>
            {earned.map((season) => (
              <button key={season} type="button" className={`mcollectionitem ${wearing === season ? "on" : ""}`} onClick={() => wear(season)}
                data-id={`collection.sleeve.${season}`}>
                <SleeveCard season={season} width={92} />
                <span>{sleeveName(season)}</span>{wearing === season && <em>Wearing</em>}
              </button>
            ))}
            {!thisSeasonSleeve && (
              <div className="mcollectionitem locked" aria-label={`${sleeveName(pass.season)}, at 10 games`}>
                <SleeveCard season={pass.season} width={92} tilt={false} /><i className="mprizelock" aria-hidden="true" />
                <span>{sleeveName(pass.season)}</span><small>{Math.max(0, 10 - pass.points)} games to go</small>
              </div>
            )}
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".1s" }}>
          <Caps text="Commander finish" />
          <div className="mcollectiongrid">
            <button type="button" className={`mcollectionitem ${!hasGilded || !gilded ? "on" : ""}`} data-id="collection.finish.foil"
              onClick={() => { gameAudio.play("ui-tap"); setGilded(false); storage.set(PASS_GILDED_KEY, "off"); }}>
              <FoilCard commander={commander} gilded={false} width={92} />
              <span>Foil</span>{(!hasGilded || !gilded) && <em>Wearing</em>}
            </button>
            <button type="button" className={`mcollectionitem ${hasGilded && gilded ? "on" : ""} ${hasGilded ? "" : "locked"}`} disabled={!hasGilded}
              data-id="collection.finish.gilded"
              onClick={() => { gameAudio.play("ui-tap"); setGilded(true); storage.set(PASS_GILDED_KEY, "on"); }}>
              <FoilCard commander={commander} gilded width={92} />{!hasGilded && <i className="mprizelock" aria-hidden="true" />}
              <span>Gilded foil</span>{hasGilded ? gilded && <em>Wearing</em> : <small>At 25 games</small>}
            </button>
          </div>
        </section>
        <section className="mrise" style={{ animationDelay: ".15s" }}>
          <Caps text="Table" />
          <p className="mcollectionnote">{hasTables ? "The table you play on in Quick Match and Ranked." : "Choose your table in Quick Match and Ranked at 50 games."}</p>
          <div className="mcollectiongrid tables">
            {["random", ...ARENA_TABLES].map((table) => {
              const on = (tablePick === table) || (table === "random" && !ARENA_TABLES.includes(tablePick as never));
              return (
                <button key={table} type="button" className={`mcollectiontable ${on && hasTables ? "on" : ""} ${hasTables ? "" : "locked"}`} disabled={!hasTables}
                  data-id={`collection.table.${table}`} onClick={() => { gameAudio.play("ui-tap"); setTablePick(table); }}>
                  {table === "random" ? <div className="mrandomtable">?</div>
                    : <img src={tablePlate(table as (typeof ARENA_TABLES)[number], "")} alt="" draggable={false} />}
                  <span>{table === "random" ? "Random" : TABLE_TITLES[table as (typeof ARENA_TABLES)[number]]}</span>
                </button>
              );
            })}
          </div>
        </section>
      </div>
      {/* What you wear, on your table (Arena's cosmetics preview): the sleeved library beside your commander's finish. */}
      <aside className="mcollectionpreview msurface mrise" style={{ animationDelay: ".08s" }} aria-label="Wearing">
        <Caps text="Wearing" />
        <div className="mcollectionstage" style={{ backgroundImage: `url(${tablePlate(previewTable, "")})` }}>
          <div><SleeveCard season={wearing} width={128} /><span>{wearing ? sleeveName(wearing) : "No sleeve"}</span></div>
          <div><FoilCard commander={commander} gilded={hasGilded && gilded} width={128} /><span>{hasGilded && gilded ? "Gilded foil" : "Foil"}</span></div>
        </div>
        <b className="mcollectiontablename">{hasTables && ARENA_TABLES.includes(tablePick as never) ? TABLE_TITLES[previewTable] : "Random table"}</b>
      </aside>
      </div>
    </div>
  );
}

/** A reward reached: the prize turns in on its own light, its name, and where it shows. */
export function PassCeremony({ reward, season, commander, onClose, openCollection }: {
  reward: PassReward; season: string; commander?: string; onClose: () => void; openCollection: () => void;
}) {
  useEffect(() => { gameAudio.play("victory"); }, []);
  const title = PASS_REWARDS.find((r) => r.reward === reward)!.title;
  const where = reward === "sleeve" ? "Your library wears it in every game." : reward === "gilded"
    ? "Your commander's foil turns to gold on the table." : "Pick your table in Quick Match and Ranked.";
  return (
    <div className="mpassceremony" role="dialog" aria-modal="true" aria-label={title} data-id="pass.ceremony">
      <div className="mpassceremonylight" aria-hidden="true" />
      <Caps text="Season pass reward" />
      <div className="mpassceremonyprize"><PrizeArt reward={reward} season={season} commander={commander} width={150} /></div>
      <h2>{reward === "sleeve" ? sleeveName(season) : title}</h2>
      <p>{where}</p>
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
export function DeckLookSheet({ deckID, deckName, commander, pass, tablesUnlocked, onClose }: {
  deckID: string; deckName: string; commander?: string; pass: PassProgress; tablesUnlocked: boolean; onClose: () => void;
}) {
  const looks = new DeckLooks(storage);
  const earned = new PassRewards(storage).sleeves();
  const [look, setLook] = useState(() => looks.get(deckID));
  const change = (patch: DeckLook) => { gameAudio.play("ui-tap"); looks.set(deckID, patch); setLook(looks.get(deckID)); };
  const wearing = looks.sleeve(deckID, earned, storage.get(PASS_SLEEVE_KEY));
  const thisSeason = earned.includes(pass.season);
  const shownTable = (tablesUnlocked && ARENA_TABLES.includes(look.table as never) ? look.table : "walnut") as (typeof ARENA_TABLES)[number];
  useEffect(() => {
    const key = (event: KeyboardEvent) => { if (event.key === "Escape") onClose(); };
    window.addEventListener("keydown", key);
    return () => window.removeEventListener("keydown", key);
  }, [onClose]);
  const sleeveItem = (value: string | undefined, label: string, face: string | undefined, on: boolean) => (
    <button key={label} type="button" className={`mcollectionitem small ${on ? "on" : ""}`} onClick={() => change({ sleeve: value })}
      data-id={`decklook.sleeve.${value ?? "default"}`}>
      <SleeveCard season={face} width={64} tilt={false} /><span>{label}</span>
    </button>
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
                  <div className="mcollectionitem small locked" aria-label={`${sleeveName(pass.season)}, at 10 games`}>
                    <SleeveCard season={pass.season} width={64} tilt={false} /><i className="mprizelock" aria-hidden="true" />
                    <span>{sleeveName(pass.season)}</span><small>{Math.max(0, 10 - pass.points)} games</small>
                  </div>
                )}
              </div>
            </section>
            <section>
              <Caps text="Table" />
              {!tablesUnlocked && <p className="mcollectionnote">Unlocks at 50 season pass games.</p>}
              <div className="mcollectiongrid tables">
                {[undefined, "random", ...ARENA_TABLES].map((table) => {
                  const on = look.table === table;
                  return (
                    <button key={table ?? "default"} type="button" className={`mcollectiontable small ${on && tablesUnlocked ? "on" : ""} ${tablesUnlocked ? "" : "locked"}`}
                      disabled={!tablesUnlocked} data-id={`decklook.table.${table ?? "default"}`} onClick={() => change({ table })}>
                      {table === undefined ? <div className="mrandomtable">★</div> : table === "random" ? <div className="mrandomtable">?</div>
                        : <img src={tablePlate(table as (typeof ARENA_TABLES)[number], "")} alt="" draggable={false} />}
                      <span>{table === undefined ? "Default" : table === "random" ? "Random" : TABLE_TITLES[table as (typeof ARENA_TABLES)[number]]}</span>
                    </button>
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
