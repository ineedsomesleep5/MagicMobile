# News

What is new in Magic and Commander, for the News page in `LAUNCH_PLAN.md` section 4. An item is a title, a link, a date and a
source name, plus the card or set it is about. No text or pictures from other sites are copied: the app shows a card's art
from where it always does and credits the artist.

**Status, 2026-12-31:** built and tested, nothing live. The migration is not applied, the function is not deployed, no schedule
exists, and no screen shows it. Android and the web have no reader yet.

## How it works

| Part | Where |
| --- | --- |
| Tables and `mm_news()` | `supabase/migrations/20261231120000_news.sql` |
| Reading the sources | `supabase/functions/news-refresh`: `news.ts` (parsing and comparing, pure), `refresh.ts` (one pass), `index.ts` (secret and database) |
| iPhone | `apps/ios/MagicMobile/NewsFeed.swift`; a screen calls `PlayerAccount.refreshNews()` and shows `NewsFeedStore.shared.items()` |
| Tests | `npm run test:news --prefix supabase/tests`; `NewsFeedTests` |

A schedule calls the function. Each source is read on its own; a failure is written to `last_error` and leaves its last good
items in place for up to 14 days. Every request has an 8-second limit, a size limit and the User-Agent `MagicMobile/1.0 (news)`,
and sends back the source's own ETag, so an unchanged source costs almost nothing. Scryfall calls are at least 0.6 s apart.

| Source | Gives | Read again after | Starts |
| --- | --- | --- | --- |
| `scryfall-sets` | Paper sets still to come. `publishedAt` is the release day; the app counts down to it | 20 hours | on |
| `scryfall-commanders` | Commanders in sets still to come, dated the day we first saw them | 20 hours | on |
| `scryfall-bans`, `scryfall-game-changers` | One item when cards joined or left the list since the last read. The first read only remembers the list | 20 hours | on |
| `edhrec`, `mtggoldfish` | Headlines from their public feed: title, link, date | 5 hours | **off**, permission not asked |
| `youtube` | Nothing: no reader is written | | **off**, needs an API key |
| `magicmobile`, `wizards` | What you add by hand. Wizards forbids scraping, so nothing reads its site | | on |

Shop, price and finance posts are left out by title (`SALES` in `news.ts`).

## What the apps get

`mm_news()` needs no sign-in and returns at most 40 items: pinned first, then ours (sets by release day, then the newest), then
headlines. At most 6 sets, 12 commanders and 10 of any other kind (10 headlines a source), pinned ones aside.

```json
{"v": 1, "generatedAt": "2027-01-20T12:00:00Z", "items": [
  {"id": "set:zzz", "kind": "set", "title": "A Made-up Set", "source": "scryfall-sets", "sourceName": "Scryfall",
   "url": "https://scryfall.com/sets/zzz", "publishedAt": "2027-02-05T00:00:00Z", "expiresAt": "2027-02-07T00:00:00Z",
   "setCode": "zzz", "pinned": false}]}
```

`url`, `cardName`, `artist`, `setCode` and `expiresAt` are left out when empty. Kinds: `set`, `commander`, `bans`, `game-changers`,
`headline`, and any new word (an app that doesn't know it shows plain news). New fields may appear; a change that would break
an app needs a new function name.

## Changing it (SQL editor)

```sql
-- See what is there, and how each source is doing.
select id, kind, title, pinned, hidden, expires_at from public.mm_news_items order by first_seen desc limit 50;
select id, enabled, last_ok, last_error from public.mm_news_sources order by id;

-- Hide an item for good (a refresh never brings it back), or pin one to the top.
update public.mm_news_items set hidden = true where id = 'commander:...';
update public.mm_news_items set pinned = true, expires_at = '2027-02-01' where id = '...';

-- Switch a source off: its items disappear at once and it isn't read.
update public.mm_news_sources set enabled = false where id = 'edhrec';

-- Add one by hand. It lasts 14 days unless you set expires_at (null: until you hide it). A link outside the source's domains
-- is refused with news_link_not_allowed.
insert into public.mm_news_items (id, kind, title, source, url)
values ('hand:2027-01-20-brackets', 'headline', 'Our words for what changed', 'wizards', 'https://magic.wizards.com/en/news/...');
insert into public.mm_news_items (id, kind, title, source, card_name)
values ('engine:2027-01-20', 'engine', '80 new cards are playable', 'magicmobile', 'Sol Ring');

-- Read a source again on the next run, in full.
update public.mm_news_sources set last_ok = null, etag = null, last_modified = null where id = 'scryfall-sets';
-- Accept a list the function refused as an "implausible change" (half of it changed at once): it is remembered as new, with no item.
update public.mm_news_sources set state = null, etag = null, last_modified = null, last_ok = null where id = 'scryfall-game-changers';
```

- Hide, don't delete: a deleted item comes back as new while its source still lists it.
- A refresh rewrites the title and link of the items it made. It moves dates only for sets, and never the end date of a pinned one.
- The apps carry the domain list too (`NewsItem.domains`), so links from a new source need an app build. Items without a link don't.

## Going live

1. Apply the migration.
2. Make a secret of at least 32 characters (`openssl rand -hex 32`) and set it as `NEWS_REFRESH_SECRET` in the project's function secrets.
   Without it the function answers 503 to everyone.
3. Deploy `news-refresh`. `supabase/config.toml` turns the token check off for it, because the function checks the secret itself.
4. Enable `pg_cron` and `pg_net`, keep the same secret in Vault, and schedule it:

```sql
select vault.create_secret('<the secret>', 'news_refresh_secret');
select cron.schedule('news-refresh', '17 */6 * * *', $$
  select net.http_post(
    url := 'https://pbspondpyvrjcnvwhtim.supabase.co/functions/v1/news-refresh',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-news-secret',
      (select decrypted_secret from vault.decrypted_secrets where name = 'news_refresh_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 120000)
$$);
```

5. Call it once. It answers with what each source did: `stored 8`, `unchanged`, `recent`, `off`, `no reader` or `failed: ...`. Then read `select public.mm_news();`.

## Still to decide or ask

- **Permission** from EDHREC and MTGGoldfish to show their headlines with a link (Caleb asks). Then `enabled = true`. Star City Games is in the
  plan too; it has no reader, and neither its feed nor its terms have been looked at.
- **YouTube:** a YouTube Data API key and which channels, then a reader.
- **Schedule:** every 6 hours is the suggestion. Each source has its own shortest gap, so running it more often doesn't ask Scryfall more than about once a day.
- **First run:** every commander already previewed counts as new that day (8 on 2026-12-31).
