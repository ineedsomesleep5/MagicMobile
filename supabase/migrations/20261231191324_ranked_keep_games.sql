-- A player's ranked games against the AI are no longer deleted after 30 days (Caleb, 2026-12-31: the game needs its own data to tune itself).
-- All 467 rows were past that age and would have gone, with their records, at each player's next ranked game. They still go with the profile.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ai_start(integer)'::regprocedure);
  v_old text := '  delete from public.ranked_ai_games where user_id = v_uid and created_at < now() - interval ''30 days'';
';
begin
  if position(v_old in v_def) = 0 then raise exception 'mm_ranked_ai_start changed'; end if;
  execute replace(v_def, v_old, '');
end $$;
create index if not exists ranked_ai_games_user_time_idx on public.ranked_ai_games (user_id, created_at desc);
