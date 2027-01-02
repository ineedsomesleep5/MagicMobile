import { PGlite } from '@electric-sql/pglite';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

// The social, ranked, friend-challenge, public-profile, ranked-referee and ranked-record-points migrations on a minimal Supabase stand-in: auth.users, auth.uid() and the
// original profiles table. No production rows, keys or tokens; nothing touches the live project.
const db = new PGlite();
const migration = name => readFile(new URL(`../migrations/${name}`, import.meta.url), 'utf8');
try {
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create table auth.users(id uuid primary key,aud text,role text,email text);
    create function auth.uid() returns uuid language sql stable as
      $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema auth to authenticated;
    create table public.profiles (
      id uuid primary key references auth.users(id) on delete cascade,
      display_name text not null check (char_length(display_name) between 1 and 50),
      created_at timestamptz not null default now(),
      updated_at timestamptz not null default now());
    alter table public.profiles enable row level security;
  `);
  await db.exec(await migration('20260928120000_social_profiles_friends.sql'));
  await db.exec(await migration('20261004120000_ranked_ladder.sql'));
  await db.exec(await migration('20261004180000_friend_challenges.sql'));
  await db.exec(await migration('20261007120000_public_profiles.sql'));
  await db.exec(await readFile(new URL('./ranked_ladder.sql', import.meta.url), 'utf8'));
  await db.exec(await readFile(new URL('./friend_challenges.sql', import.meta.url), 'utf8'));
  await db.exec(await readFile(new URL('./public_profiles.sql', import.meta.url), 'utf8'));
  // The referee replaces mm_ranked_report/publish, so the tests above run against the functions they were written for.
  await db.exec(await readFile(new URL('./ranked_referee_before.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261015120000_ranked_referee.sql'));
  await db.exec(await readFile(new URL('./ranked_referee.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261015180000_ranked_record_points.sql'));
  await db.exec(await readFile(new URL('./ranked_record_points.sql', import.meta.url), 'utf8'));
  // Ladder option B (Caleb's choice, 2026-10-15) replaces mm_ranked_apply: the referee suite above ran on the old steps.
  await db.exec(await migration('20261015200000_ladder_option_b.sql'));
  await db.exec(await readFile(new URL('./ladder_option_b.sql', import.meta.url), 'utf8'));
  // Game records (Phase 5): built here with node's own SHA-256, so the SQL hash chain is checked against an independent
  // implementation of GameRecord.head (docs/cloud/game-record.md).
  await db.exec(await migration('20261016120000_ranked_ai_records.sql'));
  await db.exec('create table public.test_records(name text primary key, record jsonb not null); grant select on public.test_records to authenticated');
  for (const [name, record] of Object.entries(gameRecords())) {
    await db.query('insert into public.test_records values ($1, $2)', [name, JSON.stringify(record)]);
  }
  await db.exec(await readFile(new URL('./ranked_ai_records.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261016180000_ranked_leaderboard.sql'));
  await db.exec(await readFile(new URL('./ranked_leaderboard.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261017180000_friend_messages.sql'));
  await db.exec(await readFile(new URL('./friend_messages.sql', import.meta.url), 'utf8'));
  for (const name of ['20261026120000_ranked_ai_turns.sql', '20261026130000_ranked_ai_check.sql', '20261026200000_ranked_ai_tuning.sql']) {
    await db.exec(await migration(name));
  }
  await db.exec(await readFile(new URL('./ranked_ai_tuning.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261026210000_ranked_ai_no_cap.sql'));
  await db.exec(await readFile(new URL('./ranked_ai_no_cap.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261026220000_ranked_crushing_loss.sql'));
  await db.exec(await readFile(new URL('./ranked_crushing_loss.sql', import.meta.url), 'utf8'));
  // The leaderboard's streaks, season end and champions read the quarterly seasons.
  await db.exec(await migration('20261026140000_quarterly_seasons.sql'));
  await db.exec(await migration('20261027000000_leaderboard_streaks_champions.sql'));
  await db.exec(await readFile(new URL('./leaderboard_streaks_champions.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261027010000_app_config.sql'));
  await db.exec(await readFile(new URL('./app_config.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261029220000_ranked_diamond_retune.sql'));
  await db.exec(await readFile(new URL('./ranked_diamond_retune.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261101120000_ranked_placements.sql'));
  await db.exec(await readFile(new URL('./ranked_placements.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261030180000_profile_awards.sql'));
  await db.exec(await migration('20261101180000_trophies.sql'));
  await db.exec(await readFile(new URL('./trophies.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261102120000_game_heat.sql'));
  await db.exec(await readFile(new URL('./game_heat.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261203120000_season_pass_trophy.sql'));
  await db.exec(await readFile(new URL('./season_pass_trophy.sql', import.meta.url), 'utf8'));

  // The pass counted on the server, and XP given by hand (Caleb, 2027-01-01).
  await db.exec(await migration('20270102051747_season_pass_server.sql'));
  await db.exec(await readFile(new URL('./season_pass_server.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261203130000_table_browser.sql'));
  await db.exec(await readFile(new URL('./table_browser.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261230180000_table_tags.sql'));
  await db.exec(await readFile(new URL('./table_tags.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261202130000_ranked_trust.sql'));
  await db.exec(await migration('20261230120000_bracket_update.sql'));
  await db.exec(await readFile(new URL('./bracket_update.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261231190140_ranked_fair_match.sql'));
  await db.exec(await readFile(new URL('./ranked_fair_match.sql', import.meta.url), 'utf8'));
  const applySource = async () => (await db.query("select prosrc from pg_proc where oid = 'public.mm_ranked_apply(uuid, text, integer, text, uuid, uuid, boolean)'::regprocedure")).rows[0].prosrc;
  const applyBefore = await applySource();
  await db.exec(await migration('20261231190455_ranked_fast_wins.sql'));
  await db.exec(await readFile(new URL('./ranked_fast_wins.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261231191324_ranked_keep_games.sql'));
  await db.exec(await readFile(new URL('./ranked_keep_games.sql', import.meta.url), 'utf8'));
  await db.exec(await migration('20261231193814_ranked_counter.sql'));
  if (await applySource() !== applyBefore) throw new Error('mm_ranked_apply is not back to what it was before the fast-win rule');
  await db.exec(await readFile(new URL('./ranked_counter.sql', import.meta.url), 'utf8'));
  // Not live yet (docs/GAME_DATA.md).
  await db.exec(await readFile(new URL('../pending/game_facts.sql', import.meta.url), 'utf8'));
  await db.exec(await readFile(new URL('./game_facts.sql', import.meta.url), 'utf8'));
  // The SQL game_data.py prints: the decks (the pending file is its output), the one-off fill (twice: the second adds nothing), and its queries.
  const printed = command => execFileSync('python3', [fileURLToPath(new URL('../../scripts/ranked/game_data.py', import.meta.url)), command], { encoding: 'utf8' });
  const deckFacts = await readFile(new URL('../pending/ai_deck_facts.sql', import.meta.url), 'utf8');
  if (deckFacts !== printed('decks')) throw new Error('supabase/pending/ai_deck_facts.sql is stale: run game_data.py decks');
  await db.exec(deckFacts);
  const [before, after] = (await readFile(new URL('./game_facts_backfill.sql', import.meta.url), 'utf8')).split('-- Second half');
  await db.exec(before);
  await db.exec(printed('backfill'));
  await db.exec(printed('backfill'));
  const decks = (await db.query(printed('player-decks'))).rows, people = (await db.query(printed('export'))).rows;
  if (decks.length !== 1 || people.length !== 2 || people[0].player !== 'player1') throw new Error('game_data.py queries: ' + JSON.stringify([decks, people]));
  await db.exec(after);
  console.log('PASS PGlite: ranked queue pairing (rank, bracket, protocol, blocks), host/guest table hand-off, late cancel, reports');
  console.log('PASS PGlite: ranked cards for friends and profile cards, blocked players hidden, no direct table access, account deletion');
  console.log('PASS PGlite: friend challenges (friends only, same-tier ranked with season rollover, replace, accept/decline/expiry, ranked reports, blocks, no direct access)');
  console.log('PASS PGlite: public profiles (visibility public/friends/private, blocks, live prefix search with limits and index, recorded games with caps and rate limit, rank history and opponent names, no direct access, anon refused)');
  console.log('PASS PGlite: ranked referee (published standings carried over, one capped seed, agreeing reports count, disputes and capped pairs do not, lone reports time out, AI tickets with minimum time, daily cap and abandonment, streak and underdog bonuses, season rollover, publish keeps only cosmetics, no direct access, account deletion)');
  console.log('PASS PGlite: ranked record points (server points stored for ranked games, phone claims ignored, none before a seed, for quick/casual games or an earlier month, rollover first, imported standings, re-sends unchanged, public rank history, anon refused)');
  console.log('PASS PGlite: ladder option B (Arena steps per tier, Bronze losses free, tier floors with Mythic falling to Diamond, no streak bonus, underdog kept, card mirrored, still internal)');
  console.log('PASS PGlite: ranked AI records (seeded tickets with the tier skill, a valid record counts, tampered/reseeded/unknown-build/easier-AI/wrong-winner/conceded/short/too-fast/missing records settle unverified, losses need none, older tickets unchanged, records kept, no direct access, anon refused)');
  console.log('PASS PGlite: ranked leaderboard (server standings order, current season with games only, public/friends-only/private and blocks respected both ways, friends scope, online flags, own row kept past the limit, limit cap, bad scope, anon refused)');
  console.log('PASS PGlite: leaderboard streaks, season end and champions (last season\'s visible top three, October one month then quarters)');
  console.log('PASS PGlite: app config (a notice aimed by platform and build, name fixes and switches as stored, the table out of reach, anon may read)');
  console.log('PASS PGlite: friend messages (friends only, trimmed 1-500 chars, unread and read state, conversations newest first, pages, 20/minute limit, message reports, blocks hide both ways, no direct access, helpers internal, anon refused, account deletion)');
  console.log('PASS PGlite: ranked AI tuning (server table per tier, Power rising through the divisions, mistakes from division IV to I, tickets carry and store them, records match the ticket or the skill standard, table internal)');
  console.log('PASS PGlite: no daily cap on ranked AI wins (a thirteenth win in a day counts)');
  console.log('PASS PGlite: crushing losses (the AI kept 30+ life: two pips, its life kept; a close loss or no record: one; Bronze still free)');
  console.log('PASS PGlite: Diamond retune (a tier may set its AI skill; Diamond skill 6 at Power 8–9, Mythic 9.25, other tiers keep the ladder skill, tickets carry and store it, an older app\'s skill-5 win counts, skill 4 does not)');
  console.log('PASS PGlite: placements (five games, two divisions a win, Gold II at most, Platinum IV after Mythic, no seed past them, hidden from the leaderboard until placed)');
  console.log('PASS PGlite: the season pass on the server (each season of the signed-in player, XP given by hand, the trophy, closed to other players)');
  console.log('PASS PGlite: trophies (rules read games and placements, players without a standing earn, the shelf in order with earned marks, a new row just appears)');
  console.log('PASS PGlite: heat reports (stored once, unknown numbers dropped, no player can read them, bad reports refused, newest 500 kept, rate limit, summary filters, gone with the profile)');
  console.log('PASS PGlite: season pass trophy (100 XP in the season, 2 a win and 1 otherwise, Friday-noon-to-Monday-noon UTC weekends doubled while the switch is on, earlier games ignored, helper internal)');
  console.log('PASS PGlite: table browser (public tables listed while fresh with a seat open, your own left out, bad input refused, nameless players list nothing, no direct reads; online count; event card shown while it runs)');
  console.log('PASS PGlite: bracket update (the December 2026 lists and limits read from a record\'s deck, the AI\'s deck ignored)');
  console.log('PASS PGlite: PENDING game facts (off by default, every value checked, the server\'s account of a ranked game, limits, unreadable, gone with the profile; Quick Match levels from the server; the weekly step with its guards, one Power at most, stopping itself after two wrong moves)');
  console.log('PASS PGlite: ranked games kept; ranked counter (the pays-nothing rule gone and mm_ranked_apply as before it, fast wins pay in full, a harder ticket after three in ten, never when eased or placing)');
  console.log('PASS PGlite: ranked fair match (off changes nothing, placements row, easier after two real losses, weekly retune, underdog to Gold, widening search)');
  console.log('PASS PGlite: fast wins (off changes nothing; three by turn 5 in ten games pay, the next pays nothing; slower wins, people, placements and losses as always)');
  console.log('Scope: single-process PostgreSQL; auth.uid is a test stub; no live writes, no concurrent-session proof.');
} catch (error) {
  console.error('FAIL', error.message, error.detail ?? '', error.where ?? '', error.hint ?? '', error.position ?? '', error.routine ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}

// GameRecord.head: h0 = H(setup), hi = H(hi-1 ‖ "\n" ‖ entry), head = H(hn ‖ "\n" ‖ end).
function head(setup, entries, end) {
  const sha = data => createHash('sha256').update(data).digest();
  let h = sha(Buffer.from(setup, 'utf8'));
  for (const entry of [...entries, end]) h = sha(Buffer.concat([h, Buffer.from('\n' + entry, 'utf8')]));
  return h.toString('hex');
}

// A human (seat 0) beats a skill-1 AI (seat 1) on turn 6, on the test engine build and seed. Variants change one thing.
function gameRecords() {
  const build = 'sha256:' + 'ab'.repeat(32);
  const record = ({ seed = '-4123456789012345678', engineBuild = build, ai = { aiSkill: 1, aiSearchDepth: 2, aiMistakePercent: 15 },
                    winners = ['me'], turn = 6, extra = [],
                    seats = [{ seatId: 'me', life: 31, lost: false, left: false }, { seatId: 'ai1', life: 0, lost: true, left: false }] } = {}) => {
    const setup = JSON.stringify({ engine: { protocol: 1, upstream: 'dac400b', catalogueHash: 'c', engineBuild }, seed,
      players: ['u0', 'u1'], seats: [{ seatId: 'me', name: 'Me', controller: 'human', deck: { commander: 'x' } },
                                     { seatId: 'ai1', name: 'AI', controller: 'ai', deck: { commander: 'y' }, ...ai }] });
    const entries = [];
    const marks = [];
    for (let t = 1; t <= turn; t++) {
      marks.push(`${t} ${entries.length} ${(0x1000 + t).toString(16).padStart(8, '0')}`);
      entries.push(t % 2 ? '0h b0' : '1Q 0', '1A Forest/0 P', '1Q 1', '0h u' + t);
    }
    entries.push(...extra);
    const end = JSON.stringify({ state: 'ended', turn, winners, entries: entries.length, digest: '1a4f4c0a', engineErrors: 0, seats });
    return { format: 'magicmobile-game-record', version: 1, setup, entries, marks, end, head: head(setup, entries, end) };
  };
  const valid = record();
  return {
    valid,
    tampered: { ...valid, entries: valid.entries.map((e, i) => (i === 3 ? '0h u9' : e)) },
    reseeded: record({ seed: '42' }),
    unknown_build: record({ engineBuild: 'sha256:' + 'cd'.repeat(32) }),
    easier_ai: record({ ai: { aiSkill: 1, aiSearchDepth: 2, aiMistakePercent: 50 } }),
    // Diamond retune: an older app's Diamond AI (skill 5) and one two tiers easier (skill 4).
    diamond_skill5: record({ ai: { aiSkill: 5, aiSearchDepth: 5, aiMistakePercent: 0 }, turn: 8 }),
    diamond_skill4: record({ ai: { aiSkill: 4, aiSearchDepth: 4, aiMistakePercent: 0 }, turn: 8 }),
    wrong_winner: record({ winners: ['ai1'] }),
    ai_conceded: record({ extra: ['1c 0'] }),
    short: record({ turn: 2 }),
    long: record({ turn: 60 }),
    broken: { ...valid, broken: 'unsupported value' },
    skill_two: record({ ai: { aiSkill: 2, aiSearchDepth: 3, aiMistakePercent: 15 } }),
    tuned: record({ ai: { aiSkill: 1, aiSearchDepth: 2, aiMistakePercent: 12 } }),
    crushed: record({ winners: ['ai1'], seats: [{ seatId: 'me', life: 0, lost: true, left: false }, { seatId: 'ai1', life: 34, lost: false, left: false }] }),
    close_loss: record({ winners: ['ai1'], seats: [{ seatId: 'me', life: 0, lost: true, left: false }, { seatId: 'ai1', life: 8, lost: false, left: false }] }),
  };
}
