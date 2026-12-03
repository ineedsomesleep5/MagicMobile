-- How far new visitors get in the browser game (Caleb, 2026-12-01: "drop-off tracking"). Each browser sends each step once:
-- the page opened, the engine loaded, Play pressed, a game on the board, turn three, the game's end, a name chosen, a second
-- game. Keyed by the visitor's anonymous account, so deleting that account deletes its steps; no device, place or address is
-- kept. The web sends steps only while the `webFunnel` switch is on (app_settings 'switches'). docs/SERVER_CONTROLS.md
-- "Web drop-off" has the report.

create table if not exists public.web_funnel (
  user_id uuid not null references auth.users (id) on delete cascade,
  step text not null check (step in ('landed', 'engine_ready', 'play_pressed', 'game_started', 'turn_three', 'game_finished', 'named', 'second_game')),
  -- Where the visit came from, on the first step only: a website deck page, the website, nowhere (typed or shared), elsewhere.
  entry text check (entry in ('deck', 'site', 'direct', 'other')),
  created_at timestamptz not null default now(),
  primary key (user_id, step)
);

create index if not exists web_funnel_recent on public.web_funnel (created_at desc);

alter table public.web_funnel enable row level security;
revoke all on public.web_funnel from public, anon, authenticated;

-- One step for the signed-in (often anonymous) visitor; a repeat is ignored. True once stored or already there.
create or replace function public.mm_web_step(p_step text, p_entry text default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_signed_in' using errcode = '28000'; end if;
  insert into public.web_funnel (user_id, step, entry)
  values (v_uid, p_step, case when p_step = 'landed' then p_entry end)
  on conflict (user_id, step) do nothing;
  return true;
exception when check_violation then
  raise exception 'invalid_step' using errcode = '22023';
end $$;

revoke all on function public.mm_web_step(text, text) from public, anon;
grant execute on function public.mm_web_step(text, text) to authenticated;

-- Off until Caleb turns it on (and the privacy page says so): a missing switch would be on.
update public.app_settings set value = value || '{"webFunnel": false}', updated_at = now()
 where key = 'switches' and not (value ? 'webFunnel');
