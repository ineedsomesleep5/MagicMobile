#!/usr/bin/env python3
"""Builds deck-recommendations.json: what the deck builder's Recommended page scores cards with, on the device.

    score = -ln(popularity place) + colours + shared themes + what the commander asks for + combos + the deck so far

All the reading of rules text happens here, so the three apps only add numbers up (iOS DeckRecommender.swift, Android
DeckRecommender.kt, web recommend.ts; parity/recommend-cases.json checks them against `recommend` below).

What it reads: the catalogue's card text (ondevice-catalogue.json), the popularity order in Scryfall's Oracle Cards bulk
file, Scryfall Tagger's community tags in its Oracle Tags bulk file (CC-BY), and Commander Spellbook's combos
(deck-combos.json). EDHREC, Moxfield and Archidekt forbid automated use of their
decks, so nothing here comes from them (docs/DECK_HELPER.md, "Recommendations").

Usage: build_recommendations.py --scryfall oracle-cards.jsonl.gz --tags oracle-tags.jsonl.gz [--measure]
`--measure` prints how much of the app's own AI decks (37 commanders) the list finds. The weights were fitted on half of
them; the half they never saw scored 41% and 59% against popularity's 29% and 39% (2026-12-30).
"""
import argparse, collections, gzip, json, math, random, re
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
resources = repo / 'apps/ios/MagicMobile/Resources'
CASES = repo / 'apps/android/core/src/test/resources/parity/recommend-cases.json'
KEEP = 14000  # the most played cards; a commander is kept whatever its place

# id, what the page says about a card picked for it ('' when it says nothing by itself), pattern
THEMES = [
    ('token', 'Makes tokens', r'\bcreates? .*\btokens?\b'), ('tokenpay', 'Better with tokens', r'\btokens? you control|tokens? would be created|tokens? enters?'),
    ('counter', 'Grows with counters', r'\+1/\+1 counter'), ('prolif', 'Adds more counters', r'proliferate|poison|\binfect\b|\btoxic\b|number of counters'),
    ('lifegain', 'Gains life', r'gains? .*\blife\b|\blifelink\b'), ('drain', 'Drains life', r'loses? .*\blife\b'),
    ('sac', 'Uses sacrifice', r'\bsacrifice'), ('dies', 'Pays off when creatures die', r'\bdies\b|\bdie\b'), ('grave', 'Uses the graveyard', r'\bgraveyard'),
    ('reanim', 'Brings creatures back', r'from (?:your|a) graveyard (?:to|onto) the battlefield'), ('mill', 'Fills the graveyard', r'\bmills?\b|\bsurveil'),
    ('art', 'Likes artifacts', r'\bartifact'), ('ench', 'Likes enchantments', r'\benchantment'), ('aura', 'Works with Auras', r'\bAura'),
    ('equip', 'Works with Equipment', r'\bequip|\battached? '), ('treasure', 'Makes Treasure', r'\bTreasure'),
    ('spell', 'Rewards your spells', r'instant (?:or|and) sorcery|noncreature spell|\bmagecraft|\bprowess'), ('cast', 'Rewards casting', r'whenever (?:you|a player) casts?'),
    ('copy', 'Copies things', r'\bcop(?:y|ies)\b'), ('attack', 'Rewards attacking', r'\battacks?\b|\battacking\b'), ('hit', 'Pays off when it connects', r'combat damage to (?:a|an|one)'),
    ('extracombat', 'Another combat', r'additional combat'), ('evade', 'Hard to block', r"can't be blocked|\bmenace\b|\bninjutsu"), ('fly', 'Flies', r'\bflying\b'),
    ('haste', 'Gives speed', r'\bhaste\b'), ('trample', 'Tramples', r'\btrample\b'), ('anthem', 'Lifts your team', r'creatures you control (?:get|have|gain)|other .* you control (?:get|have)'),
    ('double', 'Doubles it', r'\bdouble|twice that many|additional time'), ('draw', 'Draws cards', r'\bdraws? '), ('wheel', 'Fresh hands', r'\bdiscards?\b'),
    ('oppdraw', 'Shares cards', r'each (?:player|opponent) (?:may )?draws|target opponent (?:draws|gains)'), ('landfall', 'Rewards lands', r'\blandfall|land you control enters|land enters'),
    ('landplay', 'More lands', r'additional land|land cards?.*onto the battlefield|play lands? from'), ('mana', 'Makes mana', r'\badds? \{|\badds? (?:one|two|three|an amount|x) '),
    ('tap', 'Uses tapping', r'\{T\}'), ('untap', 'Untaps', r'\buntap'), ('etb', 'Rewards creatures entering', r'\benters\b'), ('blink', 'Uses it again', r'\bexile .*return'),
    ('dmg', 'Deals damage', r'\bdeals? .*damage'), ('exilecast', 'Plays from exile', r'exile the top|from exile|you may (?:play|cast) (?:it|that card|them|those cards)'),
    ('bigpow', 'Rewards big creatures', r'power [4-9] or greater|greatest power|equal to its power'), ('wall', 'Likes defenders', r'\bdefender\b|\btoughness\b'),
    ('goad', 'Makes them fight', r"\bgoad|attacks? (?:each|that) combat|can't attack you"), ('steal', 'Takes their things', r"gain control|you don't own"),
    ('cheat', 'Puts big things into play', r'(?:hand|library|among them) onto the battlefield'), ('cost', 'Makes spells cheaper', r'costs? \{?\w\}? less'), ('perm', 'Works with permanents', r'permanent card'),
    ('legend', 'Likes legends', r'\blegendary (?:creature|permanent|spell)'), ('pw', 'Helps planeswalkers', r'\bplaneswalker|\bloyalty'), ('outlet', 'Turns creatures into value', r'\bsacrifice (?:a|another) [^:.]*:'),
    ('choose', 'Works with one creature type', r'choose a creature type|chosen type|creature type of your choice'), ('energy', 'Uses energy', r'\{E\}'), ('multi', 'Likes many colors', r'\bmulticolored|for each color|\bdomain\b'),
]
# What a commander can ask for by name: (word in its text, the features a card answers with, weight)
KINDS = [('ENCHANTMENT', r'\benchantment', 1), ('ARTIFACT', r'\bartifact', 1), ('INSTANT', r'\binstant', .4), ('SORCERY', r'\bsorcery', .4), ('PLANESWALKER', r'\bplaneswalker', .5)]
KEYWORDS = ['defender', 'flying', 'deathtouch', 'lifelink', 'trample', 'haste', 'menace', 'first strike', 'hexproof', 'flash', 'cascade', 'cycling', 'morph', 'kicker',
            'flashback', 'landfall', 'proliferate', 'ninjutsu', 'infect', 'toxic', 'goad', 'mutate', 'modified', 'historic', 'party']
SUBTYPES = ['Aura', 'Equipment', 'Vehicle', 'Saga', 'Treasure', 'Food', 'Clue', 'Curse', 'Shrine']
ASKS = re.compile(r"(?:whenever|for each|you control|spells? you cast|\bwith\b|number of|you may (?:cast|play)|sacrifice|equip|target)[^.\n]*", re.I)
KEYWORD_LINE = re.compile(r"^[\w' ]{3,14}(?:, [\w' ]{3,14})*$")
WEIGHTS = {'colours': 1.6, 'theme': .44, 'asks': 1, 'tribe': 2.1, 'tribeText': 1.75, 'anyTribe': .5, 'ownTribe': .5, 'combo': 4, 'deckCombo': 2.5,
           'deck': 1.2, 'fixing': .5, 'oneColour': -2.8, 'tapped': -.12}
TAG_WEIGHT = .5  # a shared Tagger tag against a shared theme
BASIC = {'Plains': 'W', 'Island': 'U', 'Swamp': 'B', 'Mountain': 'R', 'Forest': 'G'}


def front(name): return name.split(' // ')[0]
def plain(text): return re.sub(r'\([^)]*\)', '', re.sub(r'<[^>]+>', '', text or ''))
def subtypes(meta):
    parts = (meta.get('typeLine') or '').split(' — ')
    return parts[1].split(' // ')[0].split() if len(parts) > 1 else []


# Tagger tags that say nothing about how a card plays (its name, art, printing or rulings), or that most cards have.
FLAVOUR = re.compile(r'alliter|namesake|unique|punny|fun ruling|vanilla|english|errat|black border|word|name|flavor|digital|untracked|unnoted|aesthetic|cycle|reference|'
                     r'joke|typo|mechanic|ruling|cheaper than mv|more expensive|activated ability|triggered ability|intervening|bear with|drawback|noncreature typal|'
                     r'symmetrical|type addition|delayed|offcolor|modal$|reprint|same as|strictly|variant|functional|mirror', re.I)
TAG_CARDS = range(8, 2501)  # a tag on fewer cards says too little, on more too much


class Builder:
    def __init__(self, scryfall, tags=None, tag_weight=TAG_WEIGHT):
        self.catalogue = json.loads((resources / 'ondevice-catalogue.json').read_bytes())
        self.meta = {n: m for n, m in self.catalogue['cardMetadata'].items() if m.get('types') and 'Basic' not in (m.get('typeLine') or '')}
        places, self.oracle = {}, {}
        with gzip.open(scryfall, 'rt', encoding='utf-8') as f:
            for line in f:
                line = line.strip().rstrip(',')
                if line.startswith('{'):
                    card = json.loads(line)
                    if card.get('oracle_id') and card.get('layout') not in ('art_series', 'token', 'double_faced_token', 'emblem'):
                        self.oracle[card['oracle_id']] = front(card['name'])
                    if card.get('edhrec_rank'):
                        name = front(card['name'])
                        places[name] = min(places.get(name, 10 ** 9), card['edhrec_rank'])
        self.order = sorted((n for n in self.meta if front(n) in places), key=lambda n: (places[front(n)], n))
        self.creatures = sorted({s for m in self.meta.values() if 'CREATURE' in m['types'] for s in subtypes(m) if len(s) > 2})
        self.word = {t: re.compile(r'\b(?:%s|%s)\b' % (t, {'Elf': 'Elves', 'Dwarf': 'Dwarves', 'Wolf': 'Wolves', 'Werewolf': 'Werewolves'}.get(t, t + 's'))) for t in self.creatures}
        self.features = [t[0] for t in THEMES] + ['is:' + k for k, _, _ in KINDS] + ['is:' + s for s in SUBTYPES] + ['kw:' + k for k in KEYWORDS] \
            + ['type:' + c for c in self.creatures] + ['names:' + c for c in self.creatures]
        self.tag_weight, self.tags = tag_weight, self.read_tags(tags) if tags else {}
        self.features += sorted({t for names in self.tags.values() for t in names})
        self.index = {f: i for i, f in enumerate(self.features)}
        self.themes = [(i, re.compile(p, re.I)) for i, (_, _, p) in enumerate(THEMES)]
        self.keywords = [(self.index['kw:' + k], k, re.compile(r'\b' + k, re.I)) for k in KEYWORDS]

    def read_tags(self, path):
        """Scryfall Tagger's oracle tags (community-made, CC-BY) by card, each with the tags above it."""
        rows = [json.loads(line.strip().rstrip(',')) for line in gzip.open(path, 'rt', encoding='utf-8') if line.strip().startswith('{')]
        by_id, cards, known = {t['id']: t for t in rows}, collections.defaultdict(set), {front(n) for n in self.meta}
        def above(tag, seen):
            for parent in tag['parent_ids']:
                if parent in by_id and parent not in seen: seen.add(parent); above(by_id[parent], seen)
            return seen
        for tag in rows:
            found = {self.oracle[t['oracle_id']] for t in tag['taggings'] if t['oracle_id'] in self.oracle} & known
            for i in above(tag, {tag['id']}): cards[i] |= found
        out = collections.defaultdict(list)
        for i, names in cards.items():
            if len(names) in TAG_CARDS and not FLAVOUR.search(by_id[i]['label']):
                for name in names: out[name].append('tag:' + by_id[i]['slug'])
        return out

    def card_features(self, name):
        meta, out = self.meta[name], []
        text = plain(meta.get('oracleText'))
        out += [i for i, p in self.themes if p.search(text)]
        out += [self.index['is:' + k] for k, _, _ in KINDS if k in meta['types']]
        subs = subtypes(meta)
        out += [self.index['is:' + s] for s in SUBTYPES if s in subs or re.search(r'\b' + s, text)]
        out += [i for i, _, p in self.keywords if p.search(text)]
        out += [self.index['type:' + s] for s in dict.fromkeys(subs) if 'type:' + s in self.index and ('CREATURE' in meta['types'] or 'KINDRED' in meta['types'])]
        words = set(re.findall(r'[A-Z][a-z]+', text))
        out += [self.index['names:' + c] for c in self.creatures if (c in words or any(w.startswith(c[:3]) for w in words)) and self.word[c].search(text)]
        # A land's tags ("utility land") pull lands in for the wrong reason: measured, they lose two points.
        return out if 'LAND' in meta['types'] else out + sorted(self.index[t] for t in self.tags.get(front(name), []))

    def commander(self, name):
        """The themes a commander shares, and what it asks for by name: [feature, weight]."""
        meta = self.meta[name]
        text = '\n'.join(l for l in plain(meta.get('oracleText')).split('\n') if not KEYWORD_LINE.match(l.strip()))
        asks, wants = ' '.join(ASKS.findall(text)), {}
        avoided = set(re.findall(r'non(\w+)', asks.lower()))
        for kind, pattern, weight in KINDS:
            if kind.lower() not in avoided and re.search(pattern, asks, re.I): wants[self.index['is:' + kind]] = weight * WEIGHTS['asks']
        for sub in SUBTYPES:
            if re.search(r'\b' + sub, asks): wants[self.index['is:' + sub]] = 1.4 * WEIGHTS['asks']
        for i, word, _ in self.keywords:
            if re.search(r'\b' + word, asks, re.I): wants[i] = WEIGHTS['asks']
        named = [c for c in self.creatures if self.word[c].search(text)]
        for c in named: wants[self.index['type:' + c]] = WEIGHTS['tribe']; wants[self.index['names:' + c]] = WEIGHTS['tribeText']
        if named: wants[self.index['choose']] = WEIGHTS['anyTribe']
        else:
            for c in subtypes(meta):
                if 'names:' + c in self.index and c != 'Human': wants[self.index['names:' + c]] = WEIGHTS['ownTribe']
        return [i for i, p in self.themes if p.search(text)] + sorted(self.index[t] for t in self.tags.get(front(name), [])), sorted((i, round(w, 2)) for i, w in wants.items())

    def land(self, name):
        """Colours a land makes or fetches, and whether it always enters tapped."""
        meta = self.meta[name]
        text, line = plain(meta.get('oracleText')), meta.get('typeLine') or ''
        made = set(re.findall(r'\{([WUBRG])\}', ' '.join(re.findall(r'adds? [^.]*', text, re.I)))) | {c for b, c in BASIC.items() if b in line}
        if re.search(r'any color|color identity', text, re.I): made |= set('WUBRG')
        if 'search your library' in text.lower():
            made |= {c for b, c in BASIC.items() if b in text}
            if 'basic land' in text.lower(): made |= set('WUBRG')
        return ''.join(c for c in 'WUBRG' if c in made), bool(re.search(r'enters (?:the battlefield )?tapped(?! unless)', text, re.I))

    def build(self):
        leads = lambda m: ('LEGENDARY' in (m.get('typeLine') or '').upper() and 'CREATURE' in m['types']) or 'can be your commander' in (m.get('oracleText') or '')
        kept = [n for i, n in enumerate(self.order) if i < KEEP or leads(self.meta[n])]
        kept += sorted(n for n in self.meta if leads(self.meta[n]) and n not in set(self.order))  # new enough to have no place yet
        rows, count = [], collections.Counter()
        for place, name in enumerate(kept, 1):
            features = self.card_features(name); count.update(features)
            row = [name, features]
            if leads(self.meta[name]): row.append(list(self.commander(name)))
            elif 'LAND' in self.meta[name]['types']: row.append(list(self.land(name)))
            rows.append(row)
        used = {i for r in rows for i in r[1]} | {i for r in rows if len(r) > 2 and isinstance(r[2][0], list) for i in r[2][0] + [w[0] for w in r[2][1]]}
        remap = {old: new for new, old in enumerate(sorted(used))}
        for r in rows:
            r[1] = [remap[i] for i in r[1]]
            if len(r) > 2 and isinstance(r[2][0], list): r[2] = [[remap[i] for i in r[2][0]], [[remap[i], w] for i, w in r[2][1]]]
        labels = {t[0]: t[1] for t in THEMES}
        features = []
        for i in sorted(used):
            f = self.features[i]; rarity = round(math.log(len(rows) / max(1, count[i])) * (1 if i < len(THEMES) else self.tag_weight), 2) if i < len(THEMES) or f.startswith('tag:') else 0
            features.append([f, labels.get(f, ''), rarity])
        return {'schemaVersion': 1, 'source': 'Card text, Scryfall popularity order, Scryfall Tagger tags (CC-BY)', 'catalogueHash': self.catalogue['catalogueHash'],
                'weights': WEIGHTS, 'features': features, 'cards': rows}


class Recommender:
    """The reference scoring. The apps' ports follow it line for line."""
    def __init__(self, data, meta, combos):
        self.w, self.features, self.meta = data['weights'], data['features'], meta
        self.rows = {front(r[0]): (place, r) for place, r in enumerate(data['cards'], 1)}
        self.partners = collections.defaultdict(dict)
        for place, (_, cards, _, _) in enumerate(combos['combos']):
            names = [front(combos['cards'][i]) for i in cards]
            for a in names:
                for b in names:
                    if a != b: self.partners[a][b] = self.partners[a].get(b, 0) + 1 / (1 + place / 3000)

    def scores(self, commanders, deck=(), plan=()):
        w, leads = self.w, [self.rows[front(c)] for c in commanders if front(c) in self.rows]
        identity = {c for name in commanders for c in self.meta[name]['colorIdentity']}
        themes = {i for _, r in leads if len(r) > 2 for i in r[2][0]} | set(plan)
        asks = {}
        for _, r in leads:
            if len(r) > 2:
                for i, value in r[2][1]: asks[i] = max(asks.get(i, 0), value)
        have = {front(n) for n in deck} | {front(n) for n in commanders}
        lean = self.lean(deck)
        out = {}
        for name, (place, row) in self.rows.items():
            meta = self.meta[row[0]]
            if name in have or not set(meta['colorIdentity']) <= identity: continue
            parts = {'popular': -math.log(place)}
            features, colours = row[1], len(meta['colorIdentity'])
            shared = [i for i in features if i in themes]
            parts['theme'] = w['theme'] * sum(self.features[i][2] for i in shared) / math.sqrt(4 + sum(1 for i in features if self.features[i][2]))
            parts['asks'] = min(5, sum(asks.get(i, 0) for i in features))
            if 'LAND' in meta['types']:
                made, tapped = row[2] if len(row) > 2 and isinstance(row[2][0], str) else ('', False)
                useless = made and not set(made) & identity
                made = len(set(made) & identity)
                if useless: parts['colours'] = w['oneColour']
                elif len(identity) > 1: parts['colours'] = w['fixing'] * made / len(identity) if made > 1 else w['oneColour']
                if tapped: parts['colours'] = parts.get('colours', 0) + w['tapped']
            elif colours > 1: parts['colours'] = w['colours'] * colours / len(identity)
            combo = sum(self.partners.get(front(c), {}).get(name, 0) for c in commanders)
            near = sum(self.partners.get(c, {}).get(name, 0) for c in have) - combo
            parts['combo'] = w['combo'] * math.log1p(combo) + w['deckCombo'] * math.log1p(max(0, near))
            if lean: parts['deck'] = w['deck'] * sum(lean.get(i, 0) for i in features) / math.sqrt(4 + len(features))
            out[row[0]] = parts
        return out

    def lean(self, deck):
        """What the deck so far does more than most cards do, once it has ten nonland cards."""
        cards = [self.rows[front(n)][1] for n in deck if front(n) in self.rows and 'LAND' not in self.meta[self.rows[front(n)][1][0]]['types']]
        if len(cards) < 10: return {}
        count = collections.Counter(i for r in cards for i in r[1])
        total = len(self.rows)
        if not hasattr(self, 'usual'): self.usual = collections.Counter(i for _, r in self.rows.values() for i in r[1])
        lift = {i: math.log((n + 1) / (len(cards) * self.usual[i] / total + 1)) for i, n in count.items()}
        return {i: v for i, v in lift.items() if v > .4}

    def reason(self, name, commanders, deck=(), plan=()):
        """One short line on why a card is here: a combo first, then what the commander wants, then its job."""
        row, meta = self.rows[front(name)][1], self.meta[name]
        near = {front(c) for c in (*commanders, *deck)}
        partners = sorted((-v, n) for n, v in self.partners.get(front(name), {}).items() if n in near and v >= .4)
        if partners: return 'Combos with ' + partners[0][1].split(',')[0]
        if 'LAND' in meta['types']:
            identity = {c for n in commanders for c in self.meta[n]['colorIdentity']}
            full = self.rows[front(name)][1]
            made = len(set(full[2][0]) & identity) if len(full) > 2 and isinstance(full[2][0], str) else 0
            return 'Makes all your colors' if len(identity) > 1 and made == len(identity) else 'Makes two of your colors' if made > 1 else 'A land that does more'
        wants = collections.defaultdict(float)
        for r in [self.rows[front(c)][1] for c in commanders if front(c) in self.rows]:
            if len(r) > 2:
                for i in r[2][0]: wants[i] = max(wants[i], self.features[i][2])
                for i, value in r[2][1]: wants[i] += 3 * value
        for i in plan: wants[i] += 6
        said = sorted((-wants[i], i) for i in row[1] if i in wants and (self.features[i][1] or self.features[i][0].startswith('type:')))
        def say(i): return self.features[i][1] or 'On theme: ' + self.features[i][0][5:]
        if said and -said[0][0] >= 3: return say(said[0][1])
        for role, label in (('boardWipe', 'Clears the table'), ('interaction', 'Answers a threat'), ('ramp', 'Gets you mana sooner'), ('cardFlow', 'Finds more cards'), ('protection', 'Keeps your team safe')):
            if role in (meta.get('roles') or []): return label
        if said and -said[0][0] >= 1: return say(said[0][1])
        return 'Fits your colors'

    def recommend(self, commanders, deck=(), plan=(), popular=1):
        """Best first. `popular` below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3)."""
        scored = self.scores(commanders, deck, plan)
        return sorted(scored, key=lambda n: (-round(sum(scored[n].values()) - (1 - popular) * scored[n]['popular'], 6), n))


def measure(builder, only=None):
    combos = json.loads((resources / 'deck-combos.json').read_bytes())
    want = collections.defaultdict(set)
    for deck in json.loads((resources / 'ai-decks.json').read_bytes())['decks']: want[deck['commander']] |= {e['name'] for e in deck['entries']}
    names, meta = sorted(n for n in want if n in builder.meta), builder.meta
    random.Random(4).shuffle(names)
    engine = Recommender(builder.build(), meta, combos)
    def run(commanders, known=0):
        rows = []
        for c in commanders:
            mine = sorted(n for n in want[c] if n in meta and n != c); random.Random(7).shuffle(mine)
            deck, left = mine[:known], set(mine[known:])
            ranked = engine.recommend([c], deck); spells = [n for n in ranked if 'LAND' not in meta[n]['types']]; lands = [n for n in ranked if 'LAND' in meta[n]['types']]
            a, b = {n for n in left if 'LAND' not in meta[n]['types']}, {n for n in left if 'LAND' in meta[n]['types']}
            rows.append((sum(n in a for n in spells[:60]) / 60, sum(n in a for n in spells[:200]) / max(1, len(a)), sum(n in b for n in lands[:20]) / max(1, min(20, len(b)))))
        return [sum(c) / len(rows) for c in zip(*rows)]
    show = lambda t, v: print(f'{t:44} top 60 in the decks {v[0]:.0%}, deck found in top 200 {v[1]:.0%}, lands {v[2]:.0%}')
    if only: return only, run(names), run(names, 30)
    keep = dict(engine.w); engine.w = {k: 0 for k in keep}
    show('popularity alone', run_without_asks(engine, run, names)); engine.w = keep
    show('this list, commander only', run(names)); show('this list, 30 cards already in the deck', run(names, 30))


def run_without_asks(engine, run, names):
    saved = engine.rows
    engine.rows = {n: (p, r[:2] + ([[[], []]] if len(r) > 2 and isinstance(r[2][0], list) else r[2:])) for n, (p, r) in saved.items()}
    try: return run(names)
    finally: engine.rows = saved


def cases(engine):
    """A few decks and the names every port must return, in order."""
    out = []
    for commanders, deck, plan in [(['Krenko, Mob Boss'], [], []), (["Sythis, Harvest's Hand"], [], []), (["Y'shtola, Night's Blessed"], ['Vito, Thorn of the Dusk Rose'], ['drain']),
                                   (['Arcades, the Strategist'], [], []), (['Kozilek, the Great Distortion'], [], []),
                                   (['Jadzia Dax, Living Legacy'], ['Hardened Scales', 'Branching Evolution', 'Kami of Whispered Hopes', 'Kalonian Hydra', 'Evolution Sage', 'Forgotten Ancient',
                                                                    'Doubling Season', 'Cultivate', 'Beast Within', 'The Ozolith', 'Forest'], [])]:
        ids = [next(i for i, f in enumerate(engine.features) if f[0] == p) for p in plan]
        ranked = engine.recommend(commanders, deck, ids); scored = engine.scores(commanders, deck, ids)
        out.append({'commanders': commanders, 'deck': deck, 'plan': plan, 'top': ranked[:40], 'picks': engine.recommend(commanders, deck, ids, .3)[:24], 'lands': [n for n in ranked if 'LAND' in engine.meta[n]['types']][:12],
                    'score': round(sum(scored[ranked[0]].values()), 4),
                    'reasons': [engine.reason(n, commanders, deck, ids) for n in ranked[:40]]})
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--scryfall', type=Path, required=True)
    parser.add_argument('--tags', type=Path, required=True, help="Scryfall's Oracle Tags bulk file")
    parser.add_argument('--measure', action='store_true')
    args = parser.parse_args()
    builder = Builder(args.scryfall, args.tags)
    if args.measure: return measure(builder)
    data = builder.build()
    text = json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    (resources / 'deck-recommendations.json').write_text(text)
    engine = Recommender(json.loads(text), builder.meta, json.loads((resources / 'deck-combos.json').read_bytes()))
    CASES.write_text(json.dumps(cases(engine), ensure_ascii=False, indent=1) + '\n')
    print(f"{len(data['cards'])} cards, {len(data['features'])} features, {len(text) / 1e6:.2f} MB")


if __name__ == '__main__':
    main()
