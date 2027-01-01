-- News (docs/NEWS.md): what is new in Magic and Commander, without copying anyone's text or pictures. An item is a title,
-- a link, a date and a source name, plus the card or set it is about. The news-refresh edge function fills it on a
-- schedule; the owner adds, hides and pins with plain SQL. Row level security is on, there are no policies and no client
-- grants: apps read only through mm_news().

create table if not exists public.mm_news_sources (
  id text primary key check (id ~ '^[a-z][a-z0-9-]{1,39}$'),
  name text not null check (char_length(name) between 1 and 40),
  -- Off: the function doesn't read it and its items disappear from the apps at once.
  enabled boolean not null default false,
  -- Links must be https on one of these domains or their subdomains. The apps carry the same list (NewsItem.domains).
  domains text[] not null default '{}',
  last_ok timestamptz,
  etag text,
  last_modified text,
  last_error text,
  -- What the source said last time, for the two card lists that are compared (ban list, Game Changers).
  state jsonb
);

create table if not exists public.mm_news_items (
  id text primary key check (char_length(id) between 1 and 120),
  -- set, commander, bans, game-changers, headline, or any new word: the apps show kinds they don't know as plain news.
  kind text not null check (kind ~ '^[a-z][a-z-]{1,23}$'),
  title text not null check (char_length(title) between 1 and 140 and title !~ '[[:cntrl:]]'),
  source text not null references public.mm_news_sources (id),
  url text check (char_length(url) <= 500),
  -- For a set this is its release day, which the apps count down to.
  published_at timestamptz not null default now(),
  card_name text check (char_length(card_name) between 1 and 200),
  artist text check (char_length(artist) between 1 and 120),
  set_code text check (set_code ~ '^[a-z0-9]{2,8}$'),
  pinned boolean not null default false,
  hidden boolean not null default false,
  expires_at timestamptz default now() + interval '14 days',
  first_seen timestamptz not null default now()
);
create index if not exists mm_news_items_source on public.mm_news_items (source);

alter table public.mm_news_sources enable row level security;
alter table public.mm_news_items enable row level security;
revoke all on public.mm_news_sources, public.mm_news_items from public, anon, authenticated;

-- A link outside its source's domains is refused when it is written, so a mistyped one shows up at once.
create or replace function public.mm_news_check_link() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_host text := substring(new.url from '^https://([a-z0-9.-]+)([/?#]|$)');
begin
  if new.url is null then return new; end if;
  if v_host is null or new.url ~ '[[:space:][:cntrl:]]' or not exists (
       select 1 from public.mm_news_sources s, unnest(s.domains) d
        where s.id = new.source and (v_host = d or right(v_host, char_length(d) + 1) = '.' || d)) then
    raise exception 'news_link_not_allowed: % for %', new.url, new.source using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.mm_news_check_link() from public, anon, authenticated;
drop trigger if exists mm_news_check_link on public.mm_news_items;
create trigger mm_news_check_link before insert or update of url, source on public.mm_news_items
  for each row execute function public.mm_news_check_link();

insert into public.mm_news_sources (id, name, enabled, domains) values
  -- Written by hand.
  ('magicmobile', 'MagicMobile', true, '{}'),
  ('wizards', 'Wizards of the Coast', true, '{magic.wizards.com}'),
  -- Read by news-refresh.
  ('scryfall-sets', 'Scryfall', true, '{scryfall.com}'),
  ('scryfall-commanders', 'Scryfall', true, '{scryfall.com}'),
  ('scryfall-bans', 'Scryfall', true, '{scryfall.com}'),
  ('scryfall-game-changers', 'Scryfall', true, '{scryfall.com}'),
  -- Off until each site has said yes (docs/NEWS.md).
  ('edhrec', 'EDHREC', false, '{edhrec.com}'),
  ('mtggoldfish', 'MTGGoldfish', false, '{mtggoldfish.com}'),
  -- Off: no reader yet, it needs a YouTube Data API key.
  ('youtube', 'Magic on YouTube', false, '{youtube.com}')
on conflict (id) do nothing;

-- The apps' one read: at most 40 items as {v, generatedAt, items}. Pinned first, then our own (sets by release day, then
-- the newest), then other sites' headlines. Each kind has a limit, so a preview season can't push everything else out.
create or replace function public.mm_news() returns jsonb
language sql stable security definer set search_path = '' as $$
  with visible as (
    select i.*, s.name as source_name, i.kind = 'headline' as is_headline,
           case when i.kind = 'set' then extract(epoch from i.published_at) else -extract(epoch from i.published_at) end as place
      from public.mm_news_items i join public.mm_news_sources s on s.id = i.source
     where s.enabled and not i.hidden and (i.expires_at is null or i.expires_at > now())
       -- A source that has been failing for 14 days has nothing current to say.
       and (i.pinned or s.last_ok is null or s.last_ok > now() - interval '14 days')
  ), ranked as (
    select v.*, row_number() over (partition by v.pinned, v.kind, case when v.is_headline then v.source end
                                   order by v.place, v.id) as nth
      from visible v
  ), chosen as (
    select r.*, row_number() over (order by r.pinned desc, r.is_headline, r.kind <> 'set', r.place, r.id) as spot
      from ranked r
     where r.pinned or r.nth <= case r.kind when 'set' then 6 when 'commander' then 12 else 10 end
     order by spot limit 40
  )
  select jsonb_build_object(
    'v', 1,
    'generatedAt', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'items', coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'id', id, 'kind', kind, 'title', title, 'source', source, 'sourceName', source_name, 'url', url,
      'publishedAt', to_char(published_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
      'cardName', card_name, 'artist', artist, 'setCode', set_code, 'pinned', pinned,
      'expiresAt', to_char(expires_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
    )) order by spot), '[]'::jsonb))
  from chosen
$$;
revoke all on function public.mm_news() from public;
grant execute on function public.mm_news() to anon, authenticated;

-- One good read of a source, all or nothing. Only the server calls it. A known item keeps its first_seen, pinned and
-- hidden, and its dates too unless it is a set, whose release day can move.
create or replace function public.mm_news_store(p_source text, p_items jsonb, p_etag text default null,
                                                p_last_modified text default null, p_state jsonb default null) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_count integer;
begin
  insert into public.mm_news_items as i (id, kind, title, source, url, published_at, card_name, artist, set_code, expires_at)
  select x.id, x.kind, x.title, p_source, x.url, x."publishedAt", x."cardName", x.artist, x."setCode", x."expiresAt"
    from jsonb_to_recordset(coalesce(p_items, '[]'::jsonb)) as x(id text, kind text, title text, url text,
         "publishedAt" timestamptz, "cardName" text, artist text, "setCode" text, "expiresAt" timestamptz)
  on conflict (id) do update set
    title = excluded.title, url = excluded.url, card_name = excluded.card_name, artist = excluded.artist, set_code = excluded.set_code,
    published_at = case when i.kind = 'set' then excluded.published_at else i.published_at end,
    expires_at = case when i.kind = 'set' and not i.pinned then excluded.expires_at else i.expires_at end
  where i.source = p_source;
  get diagnostics v_count = row_count;
  update public.mm_news_sources
     set last_ok = now(), last_error = null, etag = p_etag, last_modified = p_last_modified, state = coalesce(p_state, state)
   where id = p_source;
  if not found then raise exception 'unknown_news_source' using errcode = '22023'; end if;
  -- Long after a card has come out or a headline has left its feed, so nothing hidden can come back as new.
  delete from public.mm_news_items where expires_at < now() - interval '400 days' and not pinned;
  return v_count;
end $$;

-- A failed read: only the reason changes, so the last good items stay.
create or replace function public.mm_news_fail(p_source text, p_error text) returns void
language sql security definer set search_path = '' as $$
  update public.mm_news_sources set last_error = left(to_char(now() at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' ' || p_error, 300)
   where id = p_source
$$;

revoke all on function public.mm_news_store(text, jsonb, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.mm_news_fail(text, text) from public, anon, authenticated;
do $grant$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    revoke all on public.mm_news_sources, public.mm_news_items from service_role;
    grant select on public.mm_news_sources to service_role;
    grant execute on function public.mm_news() to service_role;
    grant execute on function public.mm_news_store(text, jsonb, text, text, jsonb) to service_role;
    grant execute on function public.mm_news_fail(text, text) to service_role;
  end if;
end
$grant$;
