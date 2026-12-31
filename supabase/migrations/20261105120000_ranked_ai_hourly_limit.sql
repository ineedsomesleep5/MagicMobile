-- Ranked AI games: 30 an hour, up from 10. A strong player finishes a Platinum game in two to four minutes and hit 10
-- within half an hour. Past the limit the app plays games that count only on the phone, so the victory screen's pip
-- vanished once the server standing came back. Wins are backed by the game record now (mm_ranked_ai_record_check),
-- so the limit only has to stop runaway ticket requests.
create or replace function public.mm_ranked_ai_start(p_deck_bracket integer)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := public.mm_require_profile();
  v_id uuid;
begin
  if p_deck_bracket is null or p_deck_bracket not between 1 and 5 then
    raise exception 'invalid_bracket' using errcode = '22023';
  end if;
  if (select count(*) from public.ranked_ai_games where user_id = v_uid and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'too_many_games' using errcode = 'P0001';
  end if;
  delete from public.ranked_ai_games where user_id = v_uid and created_at < now() - interval '30 days';
  insert into public.ranked_ai_games (user_id, deck_bracket) values (v_uid, p_deck_bracket) returning id into v_id;
  return v_id;
end $function$;
