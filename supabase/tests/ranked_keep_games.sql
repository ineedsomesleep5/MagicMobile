-- supabase/migrations/*_ranked_keep_games.sql: starting a ranked game keeps the old ones.
insert into auth.users(id,aud,role,email) values ('da300000-0000-0000-0000-000000000001','authenticated','authenticated','keep1@example.invalid');
insert into public.profiles(id, display_name, username) values ('da300000-0000-0000-0000-000000000001', 'KeepOne', 'KeepOne');
insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at)
values ('da300000-0000-0000-0000-000000000001', 2, now() - interval '90 days', 'win', 'counted', now() - interval '90 days');
set local role authenticated;
select set_config('request.jwt.claim.sub','da300000-0000-0000-0000-000000000001',true);
select public.mm_ranked_ai_start2(2);
reset role;
do $t$ begin
  if (select count(*) from public.ranked_ai_games where user_id = 'da300000-0000-0000-0000-000000000001') <> 2 then raise exception 'an old game was deleted'; end if;
end $t$;
