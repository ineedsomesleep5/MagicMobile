// The news function's parsing, comparing and refreshing (supabase/functions/news-refresh), with made-up answers. No network.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  cardListChange, cleanLink, cleanTitle, commanderItems, headlineItems, isSalesPost, MAX_FEED_CHARS, parseFeed, setItems,
} from '../functions/news-refresh/news.ts';
import { refresh, SCRYFALL_GAP_MS, USER_AGENT } from '../functions/news-refresh/refresh.ts';

const NOW = new Date('2027-01-20T12:00:00Z');
const DOMAINS = ['example-news.com'];
const link = (path) => `https://www.example-news.com/${path}`;
const rssItem = (title, path = title, date = 'Tue, 19 Jan 2027 09:00:00 +0000') =>
  `<item><title>${title}</title><link>${link(path)}</link><pubDate>${date}</pubDate><description>Body text we never keep</description></item>`;
const rss = (...items) => `<?xml version="1.0"?><rss version="2.0"><channel><title>Site</title><link>${link('')}</link>${items.join('')}</channel></rss>`;
const headlines = (xml) => headlineItems(parseFeed(xml), 'edhrec', DOMAINS, NOW);
const oracle = (n) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const card = (n, extra = {}) => ({
  oracle_id: oracle(n), name: `Made-up Hero ${n}`, artist: `Painter ${n}`, layout: 'normal', set: 'zzz', set_type: 'expansion',
  border_color: 'black', legalities: { commander: 'not_legal' }, scryfall_uri: `https://scryfall.com/card/zzz/${n}/hero?utm_source=api`, ...extra,
});

test('RSS: only title, link and date survive', () => {
  const [item, ...rest] = headlines(rss(rssItem('Ten Ways to Win With Squirrels', 'squirrels?utm_source=rss&amp;p=2#top')));
  assert.deepEqual(rest, []);
  assert.match(item.id, /^edhrec:[0-9a-f]{16}$/);
  assert.deepEqual({ ...item, id: '' }, { id: '', kind: 'headline', title: 'Ten Ways to Win With Squirrels', url: link('squirrels?p=2'),
    publishedAt: '2027-01-19T09:00:00.000Z', expiresAt: '2027-02-02T09:00:00.000Z' });
});

test('Atom: the alternate link, published before updated, other namespaces ignored', () => {
  const items = headlines(`<feed xmlns="http://www.w3.org/2005/Atom"><title>Site</title><link rel="self" href="${link('feed')}"/>
    <entry><media:title>Wrong</media:title><updated>2027-01-20T10:00:00Z</updated><published>2027-01-18T10:00:00Z</published>
    <link rel="edit" href="${link('edit')}"/><link rel='alternate' href='${link('a')}'/><title type="html"><![CDATA[Goblins &amp; Friends]]></title>
    <content><![CDATA[<item><title>Not an item</title></item>]]></content></entry></feed>`);
  assert.deepEqual(items.map((item) => [item.title, item.url, item.publishedAt]), [['Goblins & Friends', link('a'), '2027-01-18T10:00:00.000Z']]);
});

test('malformed XML gives the whole entries and nothing else', () => {
  assert.deepEqual(headlines(rss(rssItem('Whole')).replace('</channel></rss>', '<item><title>Cut off</ti')).map((i) => i.title), ['Whole']);
  assert.deepEqual(headlines(rss('<item><title>Never closed', rssItem('After'))).map((i) => i.title), ['After']);
  assert.deepEqual(headlines(rss('</b></nothing>', rssItem('Stray tags'))).map((i) => i.title), ['Stray tags']);
  assert.deepEqual(headlines(rss(rssItem('Before'), '<item a="never ends>', rssItem('Lost'))).map((i) => i.title), ['Before']);
  assert.deepEqual(headlines(rss()), []);
});

test('something that is not a feed is a failed read', () => {
  for (const body of ['', 'plain words', '<html><body><item><title>x</title></item></body></html>', '{"error": true}']) {
    assert.throws(() => parseFeed(body), /not a feed/);
  }
});

test('huge and hostile input stays quick', () => {
  assert.throws(() => parseFeed('x'.repeat(MAX_FEED_CHARS + 1)), /too large/);
  assert.throws(() => parseFeed(`<rss>${'<a>'.repeat(1000)}`), /too deeply/);
  const started = performance.now();
  const fill = (part) => part.repeat(Math.floor((MAX_FEED_CHARS - 200) / part.length));
  for (const part of ['<', '<!--', '</a>', '<a "', '<![CDATA[', '&amp;', '<item><title>']) {
    try { parseFeed(`<rss><channel><item><title>${fill(part)}`); } catch { /* refused is fine */ }
  }
  assert.equal(headlines(rss(...Array.from({ length: 5000 }, (_, i) => rssItem(`Post ${i}`)))).length, 20);
  cleanTitle(fill('<script>'));
  cleanTitle(fill('&amp;lt;b'));
  assert.ok(performance.now() - started < 5000, `took ${performance.now() - started} ms`);
});

test('wrong dates are dropped, a slightly early one counts as now', () => {
  const dated = (date) => headlines(rss(rssItem('Dated', 'd', date)));
  for (const date of ['', 'yesterday', '2027-13-45', 'Fri, 01 Jan 2100 00:00:00 GMT', 'Thu, 01 Jan 1970 00:00:00 GMT', '2027-01-06T11:59:59Z']) {
    assert.deepEqual(dated(date), [], date);
  }
  assert.equal(dated('2027-01-21T02:00:00Z')[0].publishedAt, NOW.toISOString());
});

test('a link counts once, and only https on the source’s own domain', () => {
  assert.deepEqual(headlines(rss(rssItem('First', 'same'), rssItem('Second', 'same?utm_medium=rss'), rssItem('Third', 'same#part'))).map((i) => i.title), ['First']);
  assert.equal(cleanLink(' https://example-news.com/a ', DOMAINS), 'https://example-news.com/a');
  for (const bad of ['http://example-news.com/a', 'https://example-news.com.evil.test/', 'https://evil-example-news.com/', 'javascript:alert(1)',
    'https://user@example-news.com/', 'https://example-news.com@evil.test/', 'https://example-news.com:8443/', 'https://evil.test\\@example-news.com/',
    '//example-news.com/a', '/a', '', `https://example-news.com/${'a'.repeat(600)}`]) {
    assert.equal(cleanLink(bad, DOMAINS), null, bad);
  }
});

test('a hostile title comes out as plain words', () => {
  assert.equal(cleanTitle('<b>New</b> <i>Cards</i>: a look<br/>ahead'), 'New Cards: a look ahead');
  assert.equal(cleanTitle('Hi<script>steal()</script> there'), 'Hi there');
  assert.equal(cleanTitle('&lt;img src=x onerror=alert(1)&gt;Hello'), 'Hello');
  assert.equal(cleanTitle('&amp;lt;script&amp;gt;x&amp;lt;/script&amp;gt;Twice'), 'Twice');
  assert.equal(cleanTitle('<\u200bscript>hidden</script>Shown <img src='), 'Shown');
  assert.equal(cleanTitle('\u202eGnp\u0000.exe\u2066 \ud800ok\n\tline'), 'Gnp.exe ok line');
  assert.equal(cleanTitle('Decks &#8211; under &lt; $50 &#x1F409; &bogus; &#0;&#9999999;'), 'Decks – under < $50 🐉 &bogus;');
  const long = cleanTitle('dragon 🐉 '.repeat(60));
  assert.ok(Array.from(long).length <= 140 && long.endsWith('…'), long);
  assert.equal(Array.from(cleanTitle('🐉'.repeat(500))).length, 140);
  assert.deepEqual(headlines(rss(rssItem('<![CDATA[<p></p>]]>'))), [], 'nothing readable, no item');
});

test('shop and finance posts are left out', () => {
  for (const title of ['Winter Sale: 20% Off Sleeves', 'This Week’s Best Deals', 'Price Spikes to Watch', 'MTG Finance Weekly', 'Five Specs for Spring', 'Preorder Now']) {
    assert.ok(isSalesPost(title), title);
  }
  for (const title of ['Budget Dragons Under $50', 'Price of Progress in Commander', 'A Special Guest', 'How to Deal With Tokens', 'Wholesale Destruction']) {
    assert.ok(!isSalesPost(title), title);
  }
  assert.deepEqual(headlines(rss(rssItem('Huge Sale', 's'), rssItem('Elf Primer', 'e'))).map((i) => i.title), ['Elf Primer']);
});

test('sets: paper ones still to come, with their Commander decks folded in', () => {
  const set = (code, released_at, extra = {}) => ({ code, name: `Set ${code}`, released_at, set_type: 'expansion', digital: false, scryfall_uri: `https://scryfall.com/sets/${code}`, ...extra });
  const items = setItems({ data: [set('bbb', '2027-04-09'), set('aaa', '2027-01-20'), set('aac', '2027-01-20', { set_type: 'commander', parent_set_code: 'aaa' }),
    set('ccc', '2027-02-01', { set_type: 'commander' }), set('old', '2027-01-19'), set('dig', '2027-05-01', { digital: true }), set('tok', '2027-05-01', { set_type: 'token' }),
    set('bad', '2027-02-31'), set('no!', '2027-03-01'), null, 7] }, NOW);
  assert.deepEqual(items.map((i) => [i.id, i.publishedAt]), [['set:aaa', '2027-01-20T00:00:00.000Z'], ['set:ccc', '2027-02-01T00:00:00.000Z'], ['set:bbb', '2027-04-09T00:00:00.000Z']]);
  assert.equal(items[0].expiresAt, '2027-01-22T00:00:00.000Z');
  assert.throws(() => setItems({ object: 'error' }, NOW), /not a Scryfall list/);
});

test('commanders: joke, banned and digital cards are left out, two-sided ones go by their front', () => {
  const items = commanderItems([card(1), card(1), card(2, { security_stamp: 'acorn' }), card(3, { legalities: { commander: 'banned' } }), card(4, { digital: true }),
    card(5, { name: 'Front Hero // Back Beast', artist: 'A & B', layout: 'transform', card_faces: [{ artist: 'Front Painter' }, {}] }), { name: 'No id' }], NOW);
  assert.deepEqual(items.map((i) => [i.title, i.cardName, i.artist, i.url]), [
    ['New commander: Made-up Hero 1', 'Made-up Hero 1', 'Painter 1', 'https://scryfall.com/card/zzz/1/hero'],
    ['New commander: Front Hero', 'Front Hero', 'Front Painter', 'https://scryfall.com/card/zzz/5/hero']]);
});

test('card lists: an item only when something changed', () => {
  const cards = [1, 2, 3, 4, 5].map((n) => card(n));
  const first = cardListChange('bans', null, cards, NOW);
  assert.deepEqual(first.items, [], 'the first read only remembers');
  assert.deepEqual(cardListChange('bans', first.state, [...cards].reverse(), NOW).items, []);
  assert.deepEqual(cardListChange('bans', first.state, [card(1, { name: 'Renamed' }), ...cards.slice(1)], NOW).items, [], 'a new name is the same card');

  const changed = cardListChange('bans', first.state, [...cards.slice(1), card(6)], NOW);
  assert.deepEqual(changed.items.map((i) => [i.title, i.cardName, i.url]), [
    ['Banned in Commander: Made-up Hero 6', 'Made-up Hero 6', 'https://scryfall.com/card/zzz/6/hero'],
    ['Unbanned in Commander: Made-up Hero 1', 'Made-up Hero 1', 'https://scryfall.com/search?q=banned%3Acommander']]);
  assert.deepEqual(cardListChange('bans', changed.state, [...cards.slice(1), card(6)], NOW).items, []);

  const many = Array.from({ length: 40 }, (_, i) => card(100 + i));
  const base = cardListChange('game-changers', null, many, NOW).state;
  const [grown] = cardListChange('game-changers', base, [...many, ...Array.from({ length: 15 }, (_, i) => card(200 + i))], NOW).items;
  assert.match(grown.title, /^New Game Changers: Made-up Hero 200, .* and \d+ more$/);
  assert.ok(Array.from(grown.title).length <= 140);

  assert.throws(() => cardListChange('bans', first.state, [], NOW), /empty/);
  assert.throws(() => cardListChange('game-changers', base, many.slice(0, 10), NOW), /implausible/);
});

// The whole pass, with a pretend network and database.

const source = (id, extra = {}) => ({ id, enabled: true, domains: ['scryfall.com'], last_ok: null, etag: null, last_modified: null, state: null, ...extra });
const list = (cards, extra = {}) => new Response(JSON.stringify({ object: 'list', data: cards, has_more: false, ...extra }), { headers: { etag: 'W/"new"' } });

function world(sources, answer) {
  const log = { requests: [], slept: [], stored: {}, failed: {} };
  return { log, run: () => refresh({
    now: () => NOW,
    sleep: async (ms) => { log.slept.push(ms); },
    sources: async () => sources,
    fetch: async (url, options) => { log.requests.push({ url, ...options }); return answer(url, options); },
    store: async (id, reading) => { log.stored[id] = reading; },
    fail: async (id, reason) => { log.failed[id] = reason; },
  }) };
}

test('refresh: one failing source leaves the others alone', async () => {
  const { log, run } = world([source('scryfall-commanders'), source('scryfall-bans'), source('scryfall-sets'), source('edhrec', { domains: DOMAINS })], (url) => {
    if (url.includes('commander%20game')) throw new Error('timed out');
    if (url.includes('banned')) return list([card(1), card(2)]);
    if (url.endsWith('/sets')) return new Response('<html>', { status: 200 });
    return new Response(rss(rssItem('Elf Primer')));
  });
  const report = await run();
  assert.equal(report['scryfall-commanders'], 'failed: timed out');
  assert.equal(report['scryfall-bans'], 'stored 0');
  assert.match(report['scryfall-sets'], /^failed: /);
  assert.equal(report.edhrec, 'stored 1');
  assert.deepEqual(Object.keys(log.failed), ['scryfall-commanders', 'scryfall-sets']);
  assert.deepEqual(Object.keys(log.stored), ['scryfall-bans', 'edhrec']);
  assert.equal(log.stored['scryfall-bans'].etag, 'W/"new"');
  for (const request of log.requests) {
    assert.equal(request.headers['User-Agent'], USER_AGENT);
    assert.equal(request.redirect, 'manual');
    assert.ok(request.signal instanceof AbortSignal);
  }
});

test('refresh: off, unread and recently read sources are not asked', async () => {
  const { log, run } = world([source('edhrec', { enabled: false }), source('youtube'), source('constructor'), source('scryfall-sets', { last_ok: '2027-01-20T01:00:00Z' })], () => assert.fail('no request'));
  assert.deepEqual(await run(), { edhrec: 'off', youtube: 'no reader', constructor: 'no reader', 'scryfall-sets': 'recent' });
  assert.deepEqual(log.stored, {});
});

test('refresh: Scryfall is asked at most twice a second and left alone once it says so', async () => {
  assert.ok(SCRYFALL_GAP_MS >= 500);
  const all = ['scryfall-bans', 'scryfall-commanders', 'scryfall-game-changers', 'scryfall-sets'].map((id) => source(id));
  const calm = world(all, (url) => url.endsWith('/sets') ? list([]) : url.includes('banned') && url.endsWith('page=1') ? list([card(1)], { has_more: true }) : list([card(2)]));
  await calm.run();
  assert.equal(calm.log.requests.length, 5);
  assert.deepEqual(calm.log.slept, Array(4).fill(SCRYFALL_GAP_MS));
  assert.equal(calm.log.stored['scryfall-bans'].etag, null, 'a list of two pages is always read again');

  const busy = world(all, () => new Response('{}', { status: 429 }));
  await busy.run();
  assert.equal(busy.log.requests.length, 1);
  assert.equal(Object.keys(busy.log.failed).length, 4);
});

test('refresh: unchanged answers keep what is there, and moved or oversized ones fail', async () => {
  const marks = { etag: '"old"', last_modified: 'Tue, 19 Jan 2027 09:00:00 GMT' };
  const same = world([source('edhrec', { domains: DOMAINS, ...marks }), source('scryfall-bans', marks)], (url, { headers }) =>
    headers['If-None-Match'] ? new Response(null, { status: 304 }) : list([card(1)]));
  assert.deepEqual(await same.run(), { edhrec: 'unchanged', 'scryfall-bans': 'stored 0' });
  assert.deepEqual(same.log.stored.edhrec, { items: [], etag: '"old"', lastModified: marks.last_modified });
  assert.equal(same.log.requests[0].headers['If-Modified-Since'], marks.last_modified);

  const moved = world([source('edhrec'), source('mtggoldfish')], (url) => url.includes('edhrec') ?
    new Response(null, { status: 301, headers: { location: 'https://evil.test/' } }) : new Response('x'.repeat(MAX_FEED_CHARS + 1)));
  assert.deepEqual(await moved.run(), { edhrec: 'failed: answered 301', mtggoldfish: 'failed: answer too large' });
});

test('refresh: no upcoming commander is an answer, a missing ban list is not', async () => {
  const none = () => new Response('{"object":"error","code":"not_found"}', { status: 404 });
  assert.deepEqual(await world([source('scryfall-commanders'), source('scryfall-bans')], none).run(),
    { 'scryfall-commanders': 'stored 0', 'scryfall-bans': 'failed: empty card list' });
});
