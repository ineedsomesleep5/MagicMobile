/**
 * Ranked's front room as Arena's Season Rewards (iOS Ranked/RankedHallViews.swift): "Ranked" with the season's end in
 * ember and Play Ranked beside it, a stair of tier plaques from Bronze to Mythic (what each allows, which you reached,
 * yours edged in gold), your current rank in its own column with its glow, and your past seasons. The ladder lives in
 * this browser's record, which takes the server's standing when you have a profile; the live leaderboard opens beside it.
 */
import type { PlayerRecordStore } from "../../core/playerRecord";
import { RankLadder, RankPosition, RankState, RankTier } from "../../core/rankLadder";
import { isWeekend, PASS_LENGTH, PASS_REWARDS, type PassProgress } from "../../core/seasonPass";
import { Caps, Pill, PlayButton } from "./kit";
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

/**
 * The free season pass: every game this season moves the bar (weekend games twice), with its three rewards on it. Arena's
 * mastery track, shortened to what the browser has: a sleeve, a gilded foil, the table of your choice.
 */
function SeasonPass({ pass, doubleWeekends }: { pass: PassProgress; doubleWeekends: boolean }) {
  const fill = Math.min(1, pass.points / PASS_LENGTH);
  const doubled = doubleWeekends && isWeekend(Date.now());
  return (
    <div className="mpass mrise" data-id="ranked.hall.pass" style={{ animationDelay: ".14s" }}>
      <div className="mpasshead">
        <Caps text="Season pass" />
        <span className="grow" />
        {doubled && <span className="mpassweekend">Double progress weekend</span>}
        <b>{Math.min(pass.points, PASS_LENGTH)}<small> / {PASS_LENGTH} games</small></b>
      </div>
      <div className="mpasstrack" role="progressbar" aria-valuemin={0} aria-valuemax={PASS_LENGTH} aria-valuenow={Math.min(pass.points, PASS_LENGTH)}
        aria-label="Season pass games">
        <i style={{ width: `${fill * 100}%` }} />
        {PASS_REWARDS.map((r) => {
          const reached = pass.points >= r.at;
          return (
            <span key={r.reward} className={`mpassnode ${reached ? "on" : ""}`} style={{ left: `${(r.at / PASS_LENGTH) * 100}%` }}>
              <em><span>{reached ? "✓" : r.at}</span></em>
              <small>{r.title}</small>
            </span>
          );
        })}
      </div>
    </div>
  );
}

export function RankedPage({ rank, play, leaderboard, profile, pass, doubleWeekends }: {
  rank: RankState; record: PlayerRecordStore; play: () => void; leaderboard: () => void; profile: () => void;
  pass: PassProgress; doubleWeekends: boolean;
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
        <div className="mrankedplay"><PlayButton size={16} id="ranked.hall.play" onClick={play}>Play Ranked</PlayButton></div>
        <Pill id="ranked.hall.leaderboard" onClick={leaderboard}>Leaderboard</Pill>
        <Pill id="ranked.hall.profile" onClick={profile}>Profile</Pill>
      </header>
      <div className="mrankedbody">
        <div className="mrankedleft mscroll">
          <div className="mtierstair" data-id="ranked.hall.tiers">
            {RankTier.all.map((step, index) => {
              const reached = index <= reachedIndex, current = step === tier;
              return (
                <div key={step} className={`mtierplaque mrise ${reached ? "" : "dim"} ${current ? "current" : ""}`}
                  style={{ width: 300 + index * 26, animationDelay: `${0.1 + index * 0.04}s` }}>
                  <RankEmblem tier={step} size={34} />
                  <span className="grow"><b>{RankTier.name(step)}</b><small>Decks up to Bracket {RankTier.maxDeckBracket(step)}</small></span>
                  {current ? <Caps text="You" size={9} /> : reached ? <i className="mtiercheck">✓</i> : null}
                </div>
              );
            })}
          </div>
          <SeasonPass pass={pass} doubleWeekends={doubleWeekends} />
          <div className="mseasons" data-id="ranked.hall.seasons">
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
        <div className="mrankedright mrise" style={{ animationDelay: ".08s" }} data-id="ranked.hall.standing">
          <Caps text="Current rank" />
          <div className="mrankglowwrap">
            <i className="mrankglow" style={{ ["--tint" as string]: TINT[tier] }} />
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
        </div>
      </div>
    </div>
  );
}
