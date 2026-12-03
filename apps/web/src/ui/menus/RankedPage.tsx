/**
 * Ranked's front room as Arena's Season Rewards (iOS Ranked/RankedHallViews.swift): "Ranked" with the season's end in
 * ember and Play Ranked beside it, a stair of tier plaques from Bronze to Mythic (what each allows, which you reached,
 * yours edged in gold), your current rank in its own column with its glow, and your past seasons. The ladder lives in
 * this browser's record, which takes the server's standing when you have a profile; the live leaderboard opens beside it.
 */
import type { PlayerRecordStore } from "../../core/playerRecord";
import { RankLadder, RankPosition, RankState, RankTier } from "../../core/rankLadder";
import type { PassProgress } from "../../core/seasonPass";
import { SeasonPassTrack } from "./SeasonPassViews";
import { Caps, PlayButton } from "./kit";
import { RankBadge } from "./PlayPanel";
import { RankEmblem } from "./TopBar";

const TINT: Record<RankTier, string> = {
  bronze: "204,128,69", silver: "204,212,224", gold: "255,204,92", platinum: "140,230,219", diamond: "128,191,255", mythic: "255,115,56",
};

function seasonEnds(season: string) {
  const end = RankLadder.seasonEnd(season);
  if (!end) return RankLadder.seasonName(season);
  const days = Math.max(0, Math.ceil((end.getTime() - Date.now()) / 86_400_000));
  return days <= 1 ? "Season ends tomorrow" : `Season ends in ${days} days`;
}

export function RankedPage({ rank, play, leaderboard, profile, pass, doubleWeekends, commander, openCollection }: {
  rank: RankState; record: PlayerRecordStore; play: () => void; leaderboard: () => void; profile: () => void;
  pass: PassProgress; doubleWeekends: boolean; commander?: string; openCollection: () => void;
}) {
  const placing = RankState.isPlacing(rank);
  const shown = RankState.shownPosition(rank);
  const tier = shown.tier;
  const reachedIndex = RankTier.index(tier);
  return (
    <div className="mranked">
      <header className="mrankedhead mrise">
        <div className="grow">
          <h1>Ranked</h1>
          <span className="mrankedends">{seasonEnds(rank.season)}</span>
        </div>
        <button type="button" className="mrankedlink" data-id="ranked.hall.leaderboard" onClick={leaderboard}>Leaderboard</button>
        <button type="button" className="mrankedlink" data-id="ranked.hall.profile" onClick={profile}>Profile</button>
      </header>
      <div className="mrankedbody">
        {/* One hero (Caleb, 2026-12-02 "how can the UI look better"): your rank, lit, with the one action under it. */}
        <div className="mrankedright msurface mrise" style={{ animationDelay: ".08s" }} data-id="ranked.hall.standing">
          <Caps text="Current rank" />
          <div className="mrankglowwrap" style={{ ["--tint" as string]: TINT[tier] }}>
            <i className="mrankglow" />
            <RankBadge position={shown} size={104} unplaced={placing} />
          </div>
          <b className="mranktitle">{RankState.shownTitle(rank)}</b>
          <div className="mrankstats">
            <span><b>{rank.wins}</b><small>WINS</small></span>
            <span><b>{rank.losses}</b><small>LOSSES</small></span>
            {placing
              ? <span><b>{RankLadder.placementMatches - RankState.placementLeft(rank) + 1}/{RankLadder.placementMatches}</b><small>PLACEMENT</small></span>
              : <span><b>{RankPosition.title(rank.peak)}</b><small>PEAK</small></span>}
          </div>
          <div className="mrankedplay"><PlayButton size={18} id="ranked.hall.play" onClick={play}>Play Ranked</PlayButton></div>
        </div>
        <div className="mrankedleft mscroll">
          <SeasonPassTrack pass={pass} doubleWeekends={doubleWeekends} commander={commander} openCollection={openCollection} />
          {/* The ladder as one row of emblems, Bronze to Mythic, yours marked; what each allows under its name. */}
          <div className="mtierrow msurface mrise" data-id="ranked.hall.tiers" style={{ animationDelay: ".18s" }}>
            {RankTier.all.map((step, index) => {
              const reached = index <= reachedIndex, current = step === tier;
              return (
                <div key={step} className={`mtierstep ${reached ? "on" : ""} ${current ? "current" : ""}`}
                  title={`${RankTier.name(step)}: decks up to Bracket ${RankTier.maxDeckBracket(step)}`}>
                  {current && <em>You</em>}
                  <span className="mtierstepart"><RankEmblem tier={step} size={current ? 58 : 46} /></span>
                  <b>{RankTier.name(step)}</b>
                  <small>Bracket {RankTier.maxDeckBracket(step)}</small>
                </div>
              );
            })}
          </div>
          <div className="mseasons mrise" data-id="ranked.hall.seasons" style={{ animationDelay: ".22s" }}>
            <Caps text="Past seasons" />
            {rank.history.length === 0 ? <p>First season</p> : (
              <div className="mseasonchips">
                {rank.history.slice(0, 6).map((season) => (
                  <div key={season.season} className="mseasonchip">
                    <RankEmblem tier={season.final.tier} size={44} />
                    <b>{RankPosition.title(season.final)}</b>
                    <small>{RankLadder.seasonName(season.season)}</small>
                    <em>{season.wins}–{season.losses}</em>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
