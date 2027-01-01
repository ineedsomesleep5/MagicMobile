-- The news (20261231120000_news.sql): what the apps may read, what they may not touch, and the owner's switches.
set local role anon;
do $t$
begin
  if public.mm_news()->'items' <> '[]'::jsonb or public.mm_news()->>'v' <> '1' then raise exception 'empty: %', public.mm_news(); end if;
  begin perform 1 from public.mm_news_items; raise exception 'items readable'; exception when insufficient_privilege then null; end;
  begin perform 1 from public.mm_news_sources; raise exception 'sources readable'; exception when insufficient_privilege then null; end;
  begin insert into public.mm_news_items (id, kind, title, source) values ('x', 'note', 'x', 'magicmobile'); raise exception 'anon wrote'; exception when insufficient_privilege then null; end;
  begin perform public.mm_news_store('edhrec', '[]'); raise exception 'anon stored'; exception when insufficient_privilege then null; end;
  begin perform public.mm_news_fail('edhrec', 'x'); raise exception 'anon failed'; exception when insufficient_privilege then null; end;
end $t$;
set local role authenticated;
do $t$
begin
  perform public.mm_news();
  begin update public.mm_news_items set hidden = true; raise exception 'player wrote'; exception when insufficient_privilege then null; end;
  begin perform public.mm_news_store('edhrec', '[]'); raise exception 'player stored'; exception when insufficient_privilege then null; end;
end $t$;

-- The function's role: reads the sources, writes only through the two functions.
set local role service_role;
do $t$
declare
  v_set text := '[{"id": "set:aaa", "kind": "set", "title": "Set A", "url": "https://scryfall.com/sets/aaa", "publishedAt": "%s", "expiresAt": "%s", "setCode": "aaa"}]';
  r jsonb;
begin
  if (select count(*) from public.mm_news_sources where enabled and id in ('edhrec', 'mtggoldfish', 'youtube')) <> 0 then raise exception 'must start off'; end if;
  begin insert into public.mm_news_items (id, kind, title, source) values ('x', 'note', 'x', 'magicmobile'); raise exception 'wrote directly'; exception when insufficient_privilege then null; end;
  perform public.mm_news_store('scryfall-sets', format(v_set, now() + interval '30 days', now() + interval '32 days')::jsonb, 'tag', 'day', '{"cards": {}}');
  perform public.mm_news_store('scryfall-sets', format(v_set, now() + interval '40 days', now() + interval '42 days')::jsonb, 'tag2');
  if (select etag || coalesce(last_modified, '-') || state::text from public.mm_news_sources where id = 'scryfall-sets') <> 'tag2-{"cards": {}}' then raise exception 'marks'; end if;
  perform public.mm_news_fail('scryfall-sets', repeat('x', 999));
  if (select char_length(last_error) from public.mm_news_sources where id = 'scryfall-sets') <> 300 then raise exception 'error text'; end if;
  r := public.mm_news()->'items';
  if jsonb_array_length(r) <> 1 or r->0->>'sourceName' <> 'Scryfall' or r->0 ? 'cardName'
     or (r->0->>'publishedAt')::timestamptz < now() + interval '39 days' or r->0->>'publishedAt' !~ '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' then raise exception 'set moved: %', r; end if;
  -- One bad link and nothing of that read is kept.
  begin
    perform public.mm_news_store('edhrec', '[{"id": "edhrec:1", "kind": "headline", "title": "Good", "url": "https://edhrec.com/a", "publishedAt": "2026-01-01"},
      {"id": "edhrec:2", "kind": "headline", "title": "Bad", "url": "https://evil.test/a", "publishedAt": "2026-01-01"}]');
    raise exception 'bad link kept';
  exception when invalid_parameter_value then null; end;
  begin perform public.mm_news_store('nobody', '[]'); raise exception 'unknown source'; exception when invalid_parameter_value then null; end;
end $t$;
reset role;

-- The owner. A link must belong to its source.
do $t$
declare v_url text;
begin
  if exists (select 1 from public.mm_news_items where source = 'edhrec') then raise exception 'half a read was kept'; end if;
  foreach v_url in array array['http://magic.wizards.com/a', 'https://wizards.com.evil.test/', 'https://evilmagic.wizards.com.test/', 'https://a@magic.wizards.com/',
      'https://magic.wizards.com:1/', 'https://magic.wizards.com\@evil.test/', 'https://magic.wizards.com/a b', 'javascript:alert(1)', 'https://xmagic.wizards.com/'] loop
    begin
      insert into public.mm_news_items (id, kind, title, source, url) values ('bad', 'headline', 'x', 'wizards', v_url);
      raise exception 'link kept: %', v_url;
    exception when invalid_parameter_value then null; end;
  end loop;
end $t$;
insert into public.mm_news_items (id, kind, title, source, url) values ('hand:1', 'headline', 'By hand', 'wizards', 'https://magic.wizards.com/en/news/a');
insert into public.mm_news_items (id, kind, title, source) values ('note:1', 'note', 'Our own', 'magicmobile');
insert into public.mm_news_items (id, kind, title, source, expires_at) values ('note:old', 'note', 'Over', 'magicmobile', now() - interval '1 second');

create function pg_temp.shown() returns text language sql as
  $$ select coalesce(string_agg(x->>'id', ' ' order by n), '') from jsonb_array_elements(public.mm_news()->'items') with ordinality as t(x, n) $$;
do $t$
begin
  if pg_temp.shown() <> 'set:aaa note:1 hand:1' then raise exception 'order: %', pg_temp.shown(); end if;
  update public.mm_news_items set pinned = true where id = 'hand:1';
  if pg_temp.shown() <> 'hand:1 set:aaa note:1' then raise exception 'pin: %', pg_temp.shown(); end if;
  update public.mm_news_items set hidden = true where id = 'set:aaa';
  perform public.mm_news_store('scryfall-sets', '[{"id": "set:aaa", "kind": "set", "title": "Set A", "publishedAt": "2099-01-01", "expiresAt": "2099-01-03"}]');
  if pg_temp.shown() <> 'hand:1 note:1' then raise exception 'a refresh brought back a hidden item: %', pg_temp.shown(); end if;
  update public.mm_news_items set hidden = false where id = 'set:aaa';
  update public.mm_news_sources set enabled = false where id = 'wizards';
  if pg_temp.shown() <> 'set:aaa note:1' then raise exception 'source off: %', pg_temp.shown(); end if;
  update public.mm_news_sources set last_ok = now() - interval '15 days' where id = 'scryfall-sets';
  if pg_temp.shown() <> 'note:1' then raise exception 'stale source: %', pg_temp.shown(); end if;
end $t$;

-- A commander keeps the day it was first seen, and a busy season leaves room for the rest.
do $t$
declare v_items jsonb; v_first timestamptz;
begin
  select jsonb_agg(jsonb_build_object('id', 'commander:' || n, 'kind', 'commander', 'title', 'Hero ' || n, 'publishedAt', now() - n * interval '1 minute',
                                      'expiresAt', now() + interval '1 day')) into v_items from generate_series(1, 60) n;
  perform public.mm_news_store('scryfall-commanders', v_items);
  select published_at into v_first from public.mm_news_items where id = 'commander:1';
  perform public.mm_news_store('scryfall-commanders', '[{"id": "commander:1", "kind": "commander", "title": "Hero One", "publishedAt": "2099-01-01", "expiresAt": "2099-01-01"}]');
  if (select published_at <> v_first or title <> 'Hero One' or expires_at > now() + interval '2 days' from public.mm_news_items where id = 'commander:1') then raise exception 'first seen moved'; end if;
  if pg_temp.shown() not like '%note:1%' or jsonb_array_length(public.mm_news()->'items') <> 13 then raise exception 'crowded: %', pg_temp.shown(); end if;
  update public.mm_news_items set pinned = true where source = 'scryfall-commanders';
  if jsonb_array_length(public.mm_news()->'items') <> 40 then raise exception 'more than 40'; end if;
end $t$;
