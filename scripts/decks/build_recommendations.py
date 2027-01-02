#!/usr/bin/env python3
"""Builds deck-recommendations.json: what the deck builder's Recommended page scores cards with, on the device.

    score = popularity among the decks that could play it + shared themes + what the commander asks for (kinds, creature
            types, stats, colours, no text at all) + combos + the deck so far, which leads more the fuller it gets

All the reading of rules text happens here, so the three apps only add numbers up (iOS DeckRecommender.swift, Android
DeckRecommender.kt, web recommend.ts; parity/recommend-cases.json checks them against `recommend` below).

What it reads: the catalogue's card text (ondevice-catalogue.json), the popularity order in Scryfall's Oracle Cards bulk
file, Scryfall Tagger's community tags in its Oracle Tags bulk file (CC-BY), and Commander Spellbook's combos
(deck-combos.json). EDHREC, Moxfield and Archidekt forbid automated use of their
decks, so nothing here comes from them (docs/DECK_HELPER.md, "Recommendations").

New cards need nothing by hand: their text, types, stats and tags are read like any other's, and until players have had
time with a card its popularity is guessed from the cards it resembles (`Builder.settle`).

Usage: build_recommendations.py --scryfall oracle-cards.jsonl.gz --tags oracle-tags.jsonl.gz [--measure]
`--measure` prints how much of two sets of real decks the list finds: the app's AI decks (37 commanders, first built from
EDHREC averages) and Wizards' own precons, which never came from EDHREC. docs/DECK_HELPER.md keeps the results.
"""
import argparse, collections, datetime, gzip, json, math, random, re
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
resources = repo / 'apps/ios/MagicMobile/Resources'
CASES = repo / 'apps/android/core/src/test/resources/parity/recommend-cases.json'
KEEP = 14000  # the most played cards; commanders, and cards with something few others have, are kept whatever their place
FEW = 400  # what few others have: no abilities, a small creature type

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
    ('cheat', 'Puts cards into play', r'(?:hand|library|among them) onto the battlefield'), ('cost', 'Makes spells cheaper', r'costs? \{?\w\}? less'), ('perm', 'Works with permanents', r'permanent card'),
    ('legend', 'Likes legends', r'\blegendary (?:creature|permanent|spell)'), ('pw', 'Helps planeswalkers', r'\bplaneswalker|\bloyalty'), ('outlet', 'Turns creatures into value', r'\bsacrifice (?:a|another) [^:.]*:'),
    ('choose', 'Works with one creature type', r'choose a creature type|chosen type|creature type of your choice'), ('energy', 'Uses energy', r'\{E\}'), ('multi', 'Likes many colors', r'\bmulticolored|for each color|\bdomain\b'),
]
# What a commander can ask for by name: (word in its text, the features a card answers with, weight)
KINDS = [('ENCHANTMENT', r'\benchantment', 1), ('ARTIFACT', r'\bartifact', 1), ('INSTANT', r'\binstant', .4), ('SORCERY', r'\bsorcery', .4), ('PLANESWALKER', r'\bplaneswalker', .5)]
KEYWORDS = ['defender', 'flying', 'deathtouch', 'lifelink', 'trample', 'haste', 'menace', 'first strike', 'hexproof', 'flash', 'cascade', 'cycling', 'morph', 'kicker',
            'flashback', 'landfall', 'proliferate', 'ninjutsu', 'infect', 'toxic', 'goad', 'mutate', 'modified', 'historic', 'party', 'no abilities']
SUBTYPES = ['Aura', 'Equipment', 'Vehicle', 'Saga', 'Treasure', 'Food', 'Clue', 'Curse', 'Shrine']
ASKS = re.compile(r"(?:whenever|for each|you control|spells? you cast|\bwith\b|number of|you may (?:cast|play)|sacrifice|equip|target)[^.\n]*", re.I)
KEYWORD_LINE = re.compile(r"^[\w' ]{3,14}(?:, [\w' ]{3,14})*$")
WEIGHTS = {'theme': .44, 'asks': 1, 'tribe': 2.1, 'tribeText': 1.75, 'anyTribe': .5, 'ownTribe': .5, 'combo': 4, 'deckCombo': 5,
           'deck': 1.6, 'handover': .4, 'enough': 4, 'beyond': .35, 'fixing': .5, 'oneColour': -2.8, 'tapped': -.12, 'spare': -4,
           'swapGain': .8, 'swapAlike': .42}  # an upgrade: how much better it must suit the deck, and how alike the two must be
TAG_WEIGHT = .5  # a shared Tagger tag against a shared theme
# Fill's template, from what the app's AI decks and Wizards' precons hold: 37 lands, `special` of them not basic by number of
# colours; at least and at most this many of each job; and only so many cards at five mana and at six or more.
FILL = {'lands': 37, 'special': [20, 6, 14, 20, 24, 26], 'least': {'ramp': 10, 'cardFlow': 10, 'interaction': 10, 'boardWipe': 2},
        'most': {'ramp': 14, 'cardFlow': 14, 'interaction': 13, 'boardWipe': 3}, 'five': 8, 'six': 9,
        'basics': {'W': 'Plains', 'U': 'Island', 'B': 'Swamp', 'R': 'Mountain', 'G': 'Forest'}}
BASIC = {'Plains': 'W', 'Island': 'U', 'Swamp': 'B', 'Mountain': 'R', 'Forest': 'G'}


# Whoever asks for a stat also wants the cards that reward it: (stat asked for, the features of a card that pays it off)
PAYOFFS = [(r'vanilla', ('kw:no abilities',)), (r'tough|wall|tou', ('tag:toughness-matters',)), (r'pow>', ('tag:power-matters', 'bigpow')), (r'pow<', ('tag:synergy-low-power',)),
           (r'c?mv>', ('tag:high-mana-value-matters',)), (r'c?mv<', ('tag:low-mana-value-matters',)), (r'xcost', ('tag:high-x-matters',)), (r'c?col:none', ('tag:synergy-colorless',)),
           (r'c?col:multi', ('tag:synergy-multicolor',)), (r'historic', ('tag:synergy-historic',)), (r'party', ('tag:synergy-party',)), (r'outlaw', ('tag:typal-outlaw',)), (r'c?legendary', ('tag:synergy-legendary',))]
PAYOFF_WEIGHT = 2.5
KEYWORD_WEIGHT = .5  # times how rare the keyword is
STAT_WEIGHT = .7  # times how rare the stat is: "no abilities" says more about a card than "costs 3 or less"
COLOURS = {'white': 'W', 'blue': 'U', 'black': 'B', 'red': 'R', 'green': 'G', 'colorless': 'none', 'multicolored': 'multi'}
GROUPS = {'party': {'Cleric', 'Rogue', 'Warrior', 'Wizard'}, 'outlaw': {'Assassin', 'Mercenary', 'Pirate', 'Rogue', 'Warlock'}}
SETTLED = 180  # days until a card's own popularity is trusted alone
UNBANNED = {'Griselbrand', 'Sylvan Primordial'}  # 2026-12-14, newer than the bulk file of 2026-12-02


# How a commander wins says more than the words it shares with other cards (Caleb, 2027-01-02: "everything should almost rotate
# around your commander"). Each style: what in its text shows it (points), from how many points it counts, and what it wants.
THIS = r"\{this\}"
STYLES = {
    # It wins by itself, so it wants to be bigger, safer and harder to block.
    'voltron': ([(rf'{THIS} deals combat damage to (?:a|an|one|that)\b', 2), (r'Auras? (?:and Equipment )?attached to (?:it|\{this\})|attacks alone|\bequipped creature', 2), (r'^double strike|, double strike', 2),
                 (rf"{THIS} gets \+|counters? on (?:it|{THIS})", 1), (rf'{THIS} attacks', 1), (r'gains double strike', 1), (r"^(?:[\w ,]*, )?(?:hexproof|shroud|indestructible|ward|protection from)|this turn, \{this\} has indestructible|has indestructible", 1),
                 (rf"{THIS} can't be blocked|^(?:[\w ,]*, )?(?:trample|menace)", .5), (r'^(?:[\w ,]*, )?flying', .5), ('big', 1)], 2,
                {'is:Equipment': 1.5, 'is:Aura': .6, 'tag:gives-double-strike': 1, 'tag:gives-evasion': .7, 'tag:protects-creature': .7, 'tag:quick-equip': .6, 'tag:synergy-equipment': .5, 'tag:extra-combat-phase': .5}),
    # It pays for spells, so it wants spells, cheap ones and ones that replace themselves.
    'spells': ([(r'(?:cast|copy)[^.]*\b(?:instant|sorcery|noncreature)\b', 1)], 1,
               {'is:INSTANT': 1.2, 'is:SORCERY': 1.2, 'tag:cantrip': .8, 'tag:synergy-instant': .6, 'tag:synergy-sorcery': .6, 'tag:cost-reducer-instant-sorcery': .8, 'tag:copy-spell': .4}),
    # It burns people outside combat, so it wants more of it and whatever grows from it.
    'burn': ([(r'\bdeals? [^.]*damage to (?:each (?:opponent|player|of your opponents)|any target|that player|target (?:player|opponent))', 1)], 1,
             {'tag:synergy-burn': 2, 'tag:damage-increaser': 2}),
    # It multiplies or rewards attacks, so it wants creatures that do something when they attack, and another go.
    'attacks': ([(r'attacking causes a triggered|whenever (?:you attack|(?:a|another|one or more) (?:other )?creatures? you control attacks?(?! alone))', 1)], 1,
                {'tag:attack-trigger': .7, 'tag:extra-combat-phase': 1, 'tag:multiple-bodies': .5, 'tag:repeatable-creature-tokens': .5}),
    # It puts costly things into play for nothing, so it wants costly things.
    'cheat': ([(r'creature card[^.]*from your hand onto the battlefield', 1)], 1, {'stat:cmv>=6': 1}),
    'lifegain': ([(r'whenever you gain life', 1)], 1, {'tag:repeatable-lifegain': 1.2, 'kw:lifelink': .8}),
}
STYLE_WEIGHT = .75
NOT_TYPES = re.compile(r'More Than Meets the Eye', re.I)


def styles(text, size=(None, None)):
    """What a commander's way of winning asks for: {feature: weight}."""
    out = {}
    lines = [l.strip() for l in text.split('\n')]
    for signs, least, wants in STYLES.values():
        points = sum(worth for sign, worth in signs if ((size[0] or 0) >= 5 if sign == 'big' else any(re.search(sign, l, re.I) for l in lines)))
        if points >= least:
            for f, w in wants.items(): out[f] = max(out.get(f, 0), w)
    # One that names Auras and not Equipment is dressed in Auras.
    if 'is:Equipment' in out and re.search(r'\bAura', text) and not re.search(r'\bEquip', text, re.I): out['is:Equipment'], out['is:Aura'] = .4, 1.5
    return out


def stat_label(stat):
    """What the page says about a card picked for a stat."""
    kind, _, value = stat.partition(':')
    name = {v: k for k, v in COLOURS.items()}.get(value, '')
    if m := re.match(r'(c?)(pow|tou|mv)([<>])=(\d)', stat):
        what, more = {'pow': 'Power', 'tou': 'Toughness', 'mv': 'Costs'}[m[2]], 'or more' if m[3] == '>' else 'or less'
        return f'{what} {m[4]} {more}'
    return {'vanilla': 'Has no abilities, as wanted', 'tough': 'Tougher than it is strong', 'wall': 'Very tough for its power', 'odd': 'Has an odd mana value', 'even': 'Has an even mana value',
            'historic': 'Historic', 'party': 'Joins your party', 'outlaw': 'An outlaw', 'legendary': 'Legendary', 'clegendary': 'A legendary creature', 'xcost': 'Has X in its cost',
            'creature': 'A creature to cast'}.get(kind) or (f'{name.capitalize()} creature' if kind == 'ccol' else f'{name.capitalize()} card')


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


AGAINST = re.compile(r"(?:destroy|exile|counter|blocked by|can't block|blocks?|damage to|opponents? controls?|opponents? cast|protection from)[^.,;]{0,40}$", re.I)
YOURS = re.compile(r"you control|you (?:may )?cast|cast|your (?:graveyard|hand|library)|onto the battlefield|among them|enters|another|others? |each creature|all creatures|sacrifice|copy|from exile|"
                   r"have (?:cascade|flash|convoke)|cost|exiled this way|revealed", re.I)


def stat_asks(text):
    """What a commander's text wants of a card's numbers, colours and kind: {stat: strength}. A sentence about what
    opponents have, or what to destroy, asks for nothing."""
    out = {}
    def want(stat, strength=1.0): out[stat] = max(out.get(stat, 0), strength)
    for sentence in re.split(r'(?<=[.\n])\s*', text):
        sentence = re.sub(r'\bcreates?\b[^.]*?\btokens?\b', 'makes a token', sentence, flags=re.I)
        if not YOURS.search(sentence) and 'no abilities' not in sentence: continue
        def finds(pattern): return [m for m in re.finditer(pattern, sentence) if not AGAINST.search(sentence[:m.start()])]
        for m in finds(r'\b(power|toughness) (\d+) or (greater|less)'):
            n, more = int(m[2]), m[3] == 'greater'
            if more: want(f"{'pow' if m[1] == 'power' else 'tou'}>={max(2, min(n, 7))}")
            elif m[1] == 'power': want(f'pow<={min(n, 4)}')
        for m in finds(r'(creature)?(?: cards?| spells?)?(?: you control| you cast)?(?: with| that costs?)? ?(?:total )?mana value (\d+) or (greater|less)'):
            n, kind = int(m[2]), 'c' if m[1] else ''
            want(f'{kind}mv>={min(max(n, 3), 8)}' if m[3] == 'greater' else f'{kind}mv<={min(n, 4)}')
        if finds(r'no abilities'): want('vanilla', 1.6)
        if finds(r'toughness (?:greater than|rather than)|equal to (?:its|their) toughness|total toughness|greatest toughness'): want('tough'); want('wall', .7)
        if finds(r"(?:greatest|total|highest) power|equal to (?:its|that creature's|the sacrificed creature's) power"): want('pow>=5', .8)
        if finds(r"(?:that|the) (?:exiled |revealed )?(?:card|spell)'s mana value|greatest mana value|equal to its mana value"): want('mv>=6', .6)
        for m in finds(r'\b(white|blue|black|red|green|colorless|multicolored)(?: and/or \w+| or \w+)? (?:\w+ )?(creature|spell|permanent|instant|card|artifact)'):
            colour = COLOURS[m[1]]
            want(('ccol:' if m[2] == 'creature' else 'col:') + colour, 1.2 if len(colour) > 1 else .8)
        for word in ('odd', 'even'):
            if 'mana value' in sentence and finds(rf'\b{word}\b'): want(word)
        for group in ('historic', *GROUPS):
            if finds(rf'\b{group}\b'): want(group)
        if finds(r'\blegendary creatures?\b'): want('clegendary', .8)
        elif finds(r'\blegendary (?:permanent|spell|card)'): want('legendary', .8)
        if finds(r'\{X\} in (?:its|their) mana cost|with \{X\}'): want('xcost')
        if finds(r'(?<!non)\bcreature (?:spells?|cards?)\b'): want('creature', 1.2)
    return out


class Builder:
    def __init__(self, scryfall, tags=None, tag_weight=TAG_WEIGHT):
        self.catalogue = json.loads((resources / 'ondevice-catalogue.json').read_bytes())
        self.meta = {n: m for n, m in self.catalogue['cardMetadata'].items() if m.get('types') and 'Basic' not in (m.get('typeLine') or '')}
        places, self.oracle, self.sizes, self.printed, self.banned, self.known = {}, {}, {}, {}, set(), {}
        with gzip.open(scryfall, 'rt', encoding='utf-8') as f:
            for line in f:
                line = line.strip().rstrip(',')
                if line.startswith('{'):
                    card = json.loads(line)
                    if card.get('oracle_id') and card.get('layout') not in ('art_series', 'token', 'double_faced_token', 'emblem'):
                        name = front(card['name'])
                        self.oracle[card['oracle_id']] = name
                        face = card if 'power' in card else (card.get('card_faces') or [{}])[0]
                        if 'power' in face: self.sizes[name] = tuple(float(face[k]) if re.fullmatch(r'-?\d+(\.\d+)?', face[k]) else None for k in ('power', 'toughness'))
                        if not card.get('reprint'): self.printed[name] = (datetime.date.fromisoformat(card['released_at']), card.get('rarity'))
                        if (card.get('legalities') or {}).get('commander') != 'legal' and name not in UNBANNED: self.banned.add(name)
                    if card.get('edhrec_rank'):
                        name = front(card['name'])
                        places[name] = min(places.get(name, 10 ** 9), card['edhrec_rank'])
        # The day the bulk file was made, from its name, so the same files always build the same list.
        stamp = re.search(r'(20\d\d)(\d\d)(\d\d)', Path(scryfall).name)
        self.today = datetime.date(*map(int, stamp.groups())) if stamp else max(d for d, _ in self.printed.values())
        known = set(self.oracle.values()) - self.banned
        self.meta = {n: m for n, m in self.meta.items() if front(n) in known}
        self.order = sorted((n for n in self.meta if front(n) in places), key=lambda n: (places[front(n)], n))
        self.creatures = sorted({s for m in self.meta.values() if 'CREATURE' in m['types'] for s in subtypes(m) if len(s) > 2})
        self.word = {t: re.compile(r'\b(?:%s|%s)\b' % (t, {'Elf': 'Elves', 'Dwarf': 'Dwarves', 'Wolf': 'Wolves', 'Werewolf': 'Werewolves'}.get(t, t + 's'))) for t in self.creatures}
        self.features = [t[0] for t in THEMES] + ['is:' + k for k, _, _ in KINDS] + ['is:' + s for s in SUBTYPES] + ['kw:' + k for k in KEYWORDS] \
            + ['type:' + c for c in self.creatures] + ['names:' + c for c in self.creatures]
        self.tag_weight, self.tags = tag_weight, self.read_tags(tags) if tags else {}
        self.features += sorted({t for names in self.tags.values() for t in names})
        self.index = {f: i for i, f in enumerate(self.features)}
        self.themes = [(i, re.compile(p, re.I)) for i, (_, _, p) in enumerate(THEMES)]
        self.leads = [n for n, m in self.meta.items() if ('LEGENDARY' in (m.get('typeLine') or '').upper() and 'CREATURE' in m['types']) or 'can be your commander' in (m.get('oracleText') or '')]
        self.stats = {n: self.card_stats(n) for n in self.meta}
        self.wants = {n: stat_asks(plain(self.meta[n].get('oracleText'))) for n in self.leads}
        counts = collections.Counter(s for stats in self.stats.values() for s in stats)
        self.rare = {s: math.log(len(self.stats) / counts[s]) for s in sorted({s for w in self.wants.values() for s in w}) if counts[s]}
        texts = [plain(m.get('oracleText')) for m in self.meta.values()]
        self.scarce = {i: math.log(len(texts) / max(1, sum(bool(p.search(t)) for t in texts))) for i, _, p in ((self.index['kw:' + k], k, re.compile(r'\b' + k, re.I)) for k in KEYWORDS)}
        for s in self.rare: self.index['stat:' + s] = len(self.features); self.features.append('stat:' + s)
        self.keywords = [(self.index['kw:' + k], k, re.compile(r'\b' + k, re.I)) for k in KEYWORDS]

    def card_stats(self, name):
        """A card's numbers, colours and kind, which is all there is to go on when it has no text."""
        meta, out = self.meta[name], set()
        types, line, subs, colours, mv = meta['types'], meta.get('typeLine') or '', set(subtypes(meta)), meta.get('colors') or [], meta.get('manaValue') or 0
        if 'LAND' in types: return out
        kinds = ['', 'c'] if 'CREATURE' in types else ['']
        if 'CREATURE' in types:
            out.add('creature')
            power, tough = self.sizes.get(front(name), (None, None))
            if power is not None: out |= {f'pow>={n}' for n in range(2, 8) if power >= n} | {f'pow<={n}' for n in range(5) if power <= n}
            if tough is not None: out |= {f'tou>={n}' for n in range(2, 8) if tough >= n}
            if None not in (power, tough): out |= {s for s, by in (('tough', 1), ('wall', 3)) if tough >= power + by}
            if not plain(meta.get('oracleText')).strip(): out.add('vanilla')
        for kind in kinds:
            out |= {f'{kind}mv>={n}' for n in range(3, 9) if mv >= n} | {f'{kind}mv<={n}' for n in range(5) if mv <= n} | {f'{kind}col:{c}' for c in colours}
            if len(colours) != 1: out.add(f"{kind}col:{'multi' if colours else 'none'}")
        out.add('odd' if mv % 2 else 'even')
        if 'Legendary' in line: out |= {'legendary', 'historic'} | ({'clegendary'} if 'CREATURE' in types else set())
        if 'ARTIFACT' in types or 'Saga' in subs: out.add('historic')
        out |= {group for group, members in GROUPS.items() if subs & members}
        if '{X}' in (meta.get('manaCost') or ''): out.add('xcost')
        return out

    def settle(self):
        """The popularity order with the newest cards moved to where cards like them stand, less so as they age."""
        place = {n: math.log(i) for i, n in enumerate(self.order, 1)}
        age = lambda n: (self.today - self.printed[front(n)][0]).days if front(n) in self.printed else SETTLED
        def traits(n):
            meta = self.meta[n]
            return {*self.card_features(n), *(('type', t) for t in meta['types']), ('mv', min(8, int(meta.get('manaValue') or 0))), ('colours', len(meta['colorIdentity'])),
                    ('rarity', self.printed.get(front(n), (0, 'rare'))[1])}
        fresh = sorted(n for n in self.meta if (n not in place or age(n) < SETTLED))
        known = {n: traits(n) for n in self.order if age(n) >= SETTLED}
        having = collections.defaultdict(list)
        for n, own in known.items():
            for t in own: having[t].append(n)
        worth = {t: 1.4 if isinstance(t, tuple) and t[0] != 'rarity' else 6 if isinstance(t, tuple) else math.log(len(known) / len(cards)) for t, cards in having.items()}
        size = {n: math.sqrt(sum(worth[t] for t in own)) for n, own in known.items()}
        self.guesses = {}
        for n in fresh:
            # The telling traits pick who to compare with; everything then says how alike they are.
            alike, own = collections.Counter(), traits(n)
            for t in own:
                if len(having.get(t, ())) <= 1500:
                    for other in having.get(t, ()): alike[other] += worth[t]
            some = [o for o, _ in alike.most_common(300)] or self.order[len(self.order) // 2:][:300]
            near = sorted(((sum(worth[t] for t in own & known[o]) / size[o], o) for o in some if o in known), reverse=True)[:40]
            total = sum(v ** 4 for v, _ in near)
            self.guesses[n] = sum(v ** 4 * place[o] for v, o in near) / total
        trusted = {n: min(1, max(0, age(n)) / SETTLED) if n in place else 0 for n in fresh}
        at = {**place, **{n: min(place.get(n, 99), trusted[n] * place.get(n, 0) + (1 - trusted[n]) * self.guesses[n]) for n in fresh}}
        return sorted(at, key=lambda n: (at[n], n))

    def reach(self):
        """-ln of the share of decks that could play a card, by its colours: a five-colour card is seen less only because
        fewer decks may run it (EDHREC's lift counts "potential decks" the same way). Commanders weigh by how played they are."""
        place = {n: i for i, n in enumerate(self.order, 1)}
        decks = [(set(self.meta[n]['colorIdentity']), 1 / (200 + place.get(n, 30000))) for n in self.leads]
        total = sum(w for _, w in decks)
        out = {}
        for bits in range(32):
            colours = ''.join(c for i, c in enumerate('WUBRG') if bits >> i & 1)
            out[colours] = round(-math.log(sum(w for own, w in decks if set(colours) <= own) / total), 3)
        return out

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
        if name not in self.known: self.known[name] = self.read_card(name)
        return self.known[name]

    def read_card(self, name):
        meta, out = self.meta[name], []
        text = plain(meta.get('oracleText'))
        out += [i for i, p in self.themes if p.search(text) and not (THEMES[i][0] == 'landplay' and 'its controller' in text)]
        out += [self.index['is:' + k] for k, _, _ in KINDS if k in meta['types']]
        subs = subtypes(meta)
        out += [self.index['is:' + s] for s in SUBTYPES if s in subs or re.search(r'\b' + s, text)]
        out += [i for i, _, p in self.keywords if p.search(text)]
        out += [self.index['type:' + s] for s in dict.fromkeys(subs) if 'type:' + s in self.index and ('CREATURE' in meta['types'] or 'KINDRED' in meta['types'])]
        words = set(re.findall(r'[A-Z][a-z]+', text))
        out += [self.index['names:' + c] for c in self.creatures if (c in words or any(w.startswith(c[:3]) for w in words)) and self.word[c].search(text)]
        out += [self.index['stat:' + s] for s in self.rare if s in self.stats[name]]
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
            if re.search(r'\b' + word, asks, re.I): wants[i] = max(WEIGHTS['asks'], KEYWORD_WEIGHT * self.scarce[i])
        # A type it only makes tokens of isn't a tribe it asks for: Talrand makes Drakes and wants spells.
        said = re.sub(r'\bcreates?\b[^.\n]*?\btokens?\b', '', NOT_TYPES.sub('', text), flags=re.I)
        named = [c for c in self.creatures if self.word[c].search(said)]
        for c in self.creatures:
            if c not in named and self.word[c].search(NOT_TYPES.sub('', text)): wants[self.index['type:' + c]] = wants[self.index['names:' + c]] = WEIGHTS['ownTribe']
        for c in named: wants[self.index['type:' + c]] = WEIGHTS['tribe']; wants[self.index['names:' + c]] = WEIGHTS['tribeText']
        if named: wants[self.index['choose']] = WEIGHTS['anyTribe']
        else:
            for c in subtypes(meta):
                if 'names:' + c in self.index and c != 'Human': wants[self.index['names:' + c]] = WEIGHTS['ownTribe']
        for f, w in styles(plain(meta.get('oracleText')), self.sizes.get(front(name), (None, None))).items():
            if f in self.index: wants[self.index[f]] = max(wants.get(self.index[f], 0), w * STYLE_WEIGHT)
        for stat, strength in self.wants[name].items():
            if stat in self.rare: wants[self.index['stat:' + stat]] = strength * STAT_WEIGHT * self.rare[stat]
        for pattern, features in PAYOFFS:
            strength = max((v for stat, v in self.wants[name].items() if re.match(pattern, stat)), default=0)
            for f in features:
                if strength and f in self.index: wants[self.index[f]] = max(wants.get(self.index[f], 0), PAYOFF_WEIGHT * strength)
        # What the commander is counts too: a huge body with nothing to say wants cards that use its size.
        if self.sizes.get(front(name), (0, 0))[0] is not None and self.sizes.get(front(name), (0, 0))[0] >= 7:
            for f, w in (('bigpow', 1.5), ('tag:fling', 2), ('tag:power-matters', 1.5), ('tag:power-doubler', 1.5), ('evade', 1), ('trample', 1)):
                if f in self.index: wants[self.index[f]] = max(wants.get(self.index[f], 0), w)
        return [i for i, p in self.themes if p.search(text)] + sorted(self.index[t] for t in self.tags.get(front(name), [])), sorted((i, round(w, 2)) for i, w in wants.items())

    def land(self, name):
        """Colours a land makes or fetches, and whether it always enters tapped."""
        meta = self.meta[name]
        text, line = plain(meta.get('oracleText')), meta.get('typeLine') or ''
        made = set(re.findall(r'\{([WUBRG])\}', ' '.join(re.findall(r'adds? [^.]*', text, re.I)))) | {c for b, c in BASIC.items() if b in line}
        made |= {c for b, c in BASIC.items() if re.search(r'lands?[^.]* (?:is|are) (?:an? )?' + b, text)}  # Urborg
        if re.search(r'any color|color identity', text, re.I): made |= set('WUBRG')
        if 'search your library' in text.lower():
            made |= {c for b, c in BASIC.items() if b in text}
            if 'basic land' in text.lower(): made |= set('WUBRG')
        return ''.join(c for c in 'WUBRG' if c in made), bool(re.search(r'enters (?:the battlefield )?tapped(?! unless)', text, re.I))

    def build(self):
        leads, order = set(self.leads), self.settle()
        # A commander may ask for something so rare that the cards with it are played by hardly anyone else.
        counts = collections.Counter(s for stats in self.stats.values() for s in stats)
        rare = {s for s in self.rare if counts[s] <= FEW}
        creatures = collections.Counter(s for m in self.meta.values() if 'CREATURE' in m['types'] for s in subtypes(m))
        small = {c for n in self.leads for c in self.creatures if creatures[c] <= FEW // 4 and self.word[c].search(plain(self.meta[n].get('oracleText')))}
        special = lambda n: rare & self.stats[n] or ('CREATURE' in self.meta[n]['types'] and small & set(subtypes(self.meta[n])))
        kept = [n for i, n in enumerate(order) if i < KEEP or n in leads or special(n)]
        rows, count = [], collections.Counter()
        for place, name in enumerate(kept, 1):
            features = self.card_features(name); count.update(features)
            row = [name, features]
            if name in leads: row.append(list(self.commander(name)))
            elif 'LAND' in self.meta[name]['types']: row.append(list(self.land(name)))
            rows.append(row)
        used = {i for r in rows for i in r[1]} | {i for r in rows if len(r) > 2 and isinstance(r[2][0], list) for i in r[2][0] + [w[0] for w in r[2][1]]}
        remap = {old: new for new, old in enumerate(sorted(used))}
        for r in rows:
            r[1] = [remap[i] for i in r[1]]
            if len(r) > 2 and isinstance(r[2][0], list): r[2] = [[remap[i] for i in r[2][0]], [[remap[i], w] for i, w in r[2][1]]]
        labels = {**{t[0]: t[1] for t in THEMES}, **{'stat:' + s: stat_label(s) for s in self.rare}}
        features = []
        for i in sorted(used):
            f = self.features[i]; rarity = round(math.log(len(rows) / max(1, count[i])) * (1 if i < len(THEMES) else self.tag_weight), 2) if i < len(THEMES) or f.startswith('tag:') else 0
            features.append([f, labels.get(f, ''), rarity])
        return {'schemaVersion': 2, 'source': 'Card text, Scryfall popularity order, Scryfall Tagger tags (CC-BY)', 'catalogueHash': self.catalogue['catalogueHash'],
                'weights': WEIGHTS, 'fill': FILL, 'fresh': [i for i, n in enumerate(kept) if front(n) in self.printed and (self.today - self.printed[front(n)][0]).days < SETTLED], 'reach': self.reach(), 'features': features, 'cards': rows}


COLOURED = re.compile(r'\badds? [^.]*(?:\{[WUBRG]\}|any (?:one )?color|any type)', re.I)


class Recommender:
    """The reference scoring. The apps' ports follow it line for line."""
    def __init__(self, data, meta, combos):
        self.w, self.reach, self.features, self.meta = data['weights'], data['reach'], data['features'], meta
        self.rows = {front(r[0]): (place, r) for place, r in enumerate(data['cards'], 1)}
        self.partners = collections.defaultdict(dict)
        for place, (_, cards, _, _) in enumerate(combos['combos']):
            names = [front(combos['cards'][i]) for i in cards]
            for a in names:
                for b in names:
                    if a != b: self.partners[a][b] = self.partners[a].get(b, 0) + 1 / (1 + place / 3000)

        self.busy = {name: sum(others.values()) for name, others in self.partners.items()}

    def scores(self, commanders, deck=(), plan=(), held=False, combos=True):
        """Each playable card's parts. `held` also scores the cards already in the deck."""
        w, leads = self.w, [self.rows[front(c)] for c in commanders if front(c) in self.rows]
        identity = {c for name in commanders for c in self.meta[name]['colorIdentity']}
        themes = {i for _, r in leads if len(r) > 2 for i in r[2][0]} | set(plan)
        asks = {}
        for _, r in leads:
            if len(r) > 2:
                for i, value in r[2][1]: asks[i] = max(asks.get(i, 0), value)
        have = {front(n) for n in deck} | {front(n) for n in commanders}
        lean, played = self.lean(deck)
        leads_named = {front(c) for c in commanders}
        # The fuller the deck, the more it speaks for itself: a deck may ignore what its commander usually does.
        voice = 1 - w['handover'] * min(1, played / 60)
        out = {}
        for name, (place, row) in self.rows.items():
            meta = self.meta[row[0]]
            if (name in have and not (held and name not in leads_named)) or not set(meta['colorIdentity']) <= identity: continue
            parts = {'popular': self.reach[''.join(c for c in 'WUBRG' if c in meta['colorIdentity'])] - math.log(place)}
            features = row[1]
            shared = [i for i in features if i in themes]
            parts['theme'] = voice * w['theme'] * sum(self.features[i][2] for i in shared) / math.sqrt(4 + sum(1 for i in features if self.features[i][2]))
            asked = sum(asks.get(i, 0) for i in features)
            parts['asks'] = voice * (min(asked, w['enough']) + w['beyond'] * max(0, asked - w['enough']))
            if 'LAND' in meta['types']:
                made, tapped = row[2] if len(row) > 2 and isinstance(row[2][0], str) else ('', False)
                useless = made and not set(made) & identity
                made = len(set(made) & identity)
                if useless: parts['colours'] = w['oneColour']
                elif len(identity) > 1: parts['colours'] = w['fixing'] * made / len(identity) if made > 1 else w['oneColour']
                # A land for several colours is only a plain land in a deck of one.
                if len(identity) == 1 and len(row[2][0] if len(row) > 2 and isinstance(row[2][0], str) else '') > 1: parts['colours'] = parts.get('colours', 0) + w['spare']
                if tapped: parts['colours'] = parts.get('colours', 0) + w['tapped']
            combo = sum(self.partners.get(front(c), {}).get(name, 0) for c in commanders)
            # A card in hundreds of combos says little about any one partner, so each deck card has one vote to share out.
            near = sum(self.partners[c].get(name, 0) / (1 + self.busy[c]) for c in have if c in self.busy and c not in leads_named)
            parts['combo'] = 0 if not combos else voice * w['combo'] * math.log1p(combo) + w['deckCombo'] * math.log1p(max(0, near))
            if lean: parts['deck'] = w['deck'] * sum(lean.get(i, 0) for i in features) / math.sqrt(4 + len(features))
            out[row[0]] = parts
        return out

    def lean(self, deck):
        """What the deck so far does more than most cards do, once it has ten nonland cards."""
        cards = [self.rows[front(n)][1] for n in deck if front(n) in self.rows and 'LAND' not in self.meta[self.rows[front(n)][1][0]]['types']]
        if len(cards) < 10: return {}, 0
        count = collections.Counter(i for r in cards for i in r[1])
        total = len(self.rows)
        if not hasattr(self, 'usual'): self.usual = collections.Counter(i for _, r in self.rows.values() for i in r[1])
        lift = {i: math.log((n + 1) / (len(cards) * self.usual[i] / total + 1)) for i, n in count.items()}
        return {i: v for i, v in lift.items() if v > .4}, len(cards)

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

    JOBS = ('boardWipe', 'interaction', 'ramp', 'cardFlow', 'protection')

    def heft(self, feature):
        """How much sharing a feature makes two cards alike."""
        name, _, rarity = self.features[feature]
        return rarity or (.8 if name.startswith(('type:', 'is:')) else .6 if name.startswith('kw:') else 0)

    def upgrades(self, commanders, deck, plan=()):
        """For each card in the deck, up to three that do the same job and suit this deck better, the clearest gain first:
        same first job, both creatures or neither, at most one mana dearer, and alike in what they do. Being played more is never
        enough by itself (Caleb, 2027-01-02: it swapped Master of Barbs out of an Ingris deck): the new card must suit the
        commander at least as well, do every job the old one does, and something it doesn't or for less mana."""
        w, meta = self.w, self.meta
        total = {n: sum(p.values()) for n, p in self.scores(commanders, deck, plan, held=True).items() if 'LAND' not in meta[n]['types']}
        bond = {n: round(sum(p.values()) - p['popular'], 6) for n, p in self.scores(commanders, (), plan).items()}
        kind = {n: (self.job(n), 'CREATURE' in meta[n]['types']) for n in total}
        jobs = {n: set(meta[n].get('roles') or []) for n in total}
        # Mana in colours is never given up for mana without.
        fixes = {n: 'ramp' in jobs[n] and bool(COLOURED.search(meta[n].get('oracleText') or '')) for n in total}
        size = lambda n: math.sqrt(sum(self.heft(i) ** 2 for i in self.rows[front(n)][1][1])) or 1
        held, out = {front(n) for n in (*deck, *commanders)}, []
        for old in sorted({self.rows[front(n)][1][0] for n in deck if front(n) in self.rows}):
            if old not in total: continue
            own, found, cost = set(self.rows[front(old)][1][1]), [], meta[old].get('manaValue') or 0
            for new, score in total.items():
                gain, price = score - total[old], meta[new].get('manaValue') or 0
                if gain < w['swapGain'] or kind[new] != kind[old] or front(new) in held or price > cost + 1 or bond[new] < bond[old] or not jobs[old] <= jobs[new] or (fixes[old] and not fixes[new]): continue
                does = self.rows[front(new)][1][1]
                if price >= cost and all(i in own for i in does if self.features[i][2]): continue
                alike = sum(self.heft(i) ** 2 for i in does if i in own) / size(old) / size(new)
                if alike >= w['swapAlike']: found.append((round(gain * alike, 6), new))
            found.sort(key=lambda f: (-f[0], f[1]))
            if found: out.append((found[0][0], old, [n for _, n in found[:3]]))
        return [(old, new) for _, old, new in sorted(out, key=lambda o: (-o[0], o[1]))]

    def job(self, name):
        """A card's first job; a tutor finds cards."""
        roles = self.meta[name].get('roles') or []
        return next((j for j in self.JOBS if j in roles), 'cardFlow' if 'tutor' in roles else '')

    def blocked(self, rules, bracket, deck):
        """BracketRules.blocked: the cards that would push this deck past its bracket."""
        limits = next(b for b in rules['brackets'] if b['level'] == bracket)
        names, out = {n for c in deck for n in (c, front(c))}, set()
        if not limits['massLandDenial']: out |= set(rules['massLandDenial'])
        for cards, most in (('gameChangers', limits['maxGameChangers']), ('fastMana', limits['maxFastMana']), ('extraTurns', limits['maxExtraTurns'])):
            if most is not None and len(names & set(rules[cards])) >= most: out |= set(rules[cards])
        if not limits['combos']:
            for combo in rules['combos']:
                missing = [c for c in combo if c not in names]
                if len(missing) == 1: out.add(missing[0])
        return out

    def fill(self, commanders, deck, plan, rules, bracket):
        """The rest of the hundred, [name, copies]. The cards are ranked once, from the commander and what the player chose:
        ranking again after each pick lets Fill learn from itself, and it runs away (40 ramp cards in one deck). They are taken
        best first inside FILL: at least so many of each job, never too many, not too many costly ones, within the bracket."""
        meta, basics = self.meta, set(FILL['basics'].values()) | {'Wastes'}
        is_land = lambda n: n in basics or 'LAND' in (meta.get(n, {}).get('types') or [])
        identity = [c for c in 'WUBRG' if any(c in meta[n]['colorIdentity'] for n in commanders)]
        room, held = 100 - len(commanders) - len(deck), [*commanders, *deck]
        have = collections.Counter()
        def count(name):
            card = meta.get(name)
            if is_land(name): have['lands'] += 1; have['special'] += name not in basics; return
            if not card: return
            for job in FILL['least']: have[job] += job in (card.get('roles') or [])
            mana = card.get('manaValue') or 0
            have['five'] += mana == 5; have['six'] += mana >= 6
        for name in deck: count(name)
        wanted = {self.features[i][0] for c in commanders if front(c) in self.rows and len(self.rows[front(c)][1]) > 2 for i in [*self.rows[front(c)][1][2][0], *[a for a, _ in self.rows[front(c)][1][2][1]]]} | {self.features[i][0] for i in plan}
        big = any(w.startswith(('stat:mv>=', 'stat:cmv>=', 'stat:pow>=')) or w == 'cheat' for w in wanted)
        walkers = bool(wanted & {'pw', 'is:PLANESWALKER'})
        # Where the bracket has no two-card combos, a deck that chases longer ones isn't in its spirit either.
        chase = next(b for b in rules['brackets'] if b['level'] == bracket)['combos']
        ranked, stop, out = self.recommend(commanders, deck, plan, combos=chase), self.blocked(rules, bracket, held), []
        def take(name):
            nonlocal stop
            out.append([name, 1]); held.append(name); count(name); stop = self.blocked(rules, bracket, held)
        spells = room - max(0, FILL['lands'] - have['lands'])
        for name in ranked:
            if spells <= 0: break
            card = meta[name]
            if is_land(name) or name in stop or front(name) in stop or ('PLANESWALKER' in card['types'] and not walkers): continue
            jobs, mana = [j for j in FILL['least'] if j in (card.get('roles') or [])], card.get('manaValue') or 0
            short = {j: FILL['least'][j] - have[j] for j in FILL['least'] if have[j] < FILL['least'][j]}
            if spells <= sum(short.values()) and not any(j in short for j in jobs): continue
            if any(have[j] >= FILL['most'][j] for j in jobs): continue
            if not big and (mana >= 6 and have['six'] >= FILL['six'] or mana == 5 and have['five'] >= FILL['five']): continue
            take(name); spells -= 1
        room -= len(out)
        for name in ranked:
            if room <= 0 or have['lands'] >= FILL['lands'] or have['special'] >= FILL['special'][len(identity)]: break
            if is_land(name) and name not in basics and name not in stop and front(name) not in stop: take(name); room -= 1
        if room > 0:
            pips = collections.Counter(s for n in held for s in re.findall('[WUBRG]', meta.get(n, {}).get('manaCost') or '') if s in identity)
            if not identity: return out + [['Wastes', room]]
            weight = [max(1, pips[c]) for c in identity]
            counts = [room * w // sum(weight) for w in weight]
            order = sorted(range(len(identity)), key=lambda i: (-(room * weight[i] / sum(weight) - counts[i]), i))
            for k in range(room - sum(counts)): counts[order[k % len(order)]] += 1
            out += [[FILL['basics'][c], n] for c, n in zip(identity, counts) if n]
        return out

    def recommend(self, commanders, deck=(), plan=(), popular=1, combos=True):
        """Best first. `popular` below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3)."""
        scored = self.scores(commanders, deck, plan, combos=combos)
        return sorted(scored, key=lambda n: (-round(sum(scored[n].values()) - (1 - popular) * scored[n]['popular'], 6), n))


def measure(builder):
    combos, meta = json.loads((resources / 'deck-combos.json').read_bytes()), builder.meta
    engine = Recommender(builder.build(), meta, combos)
    land = lambda n: 'LAND' in meta[n]['types']
    for title, file in (("the app's AI decks", 'ai-decks.json'), ("Wizards' precons", 'official-precons.json')):
        want = collections.defaultdict(set)
        for deck in json.loads((resources / file).read_bytes())['decks']:
            if front(deck.get('commander') or '') in engine.rows: want[deck['commander']] |= {e['name'] for e in deck['entries'] if e['name'] in meta and e['name'] != deck['commander']}
        rows = collections.defaultdict(list)
        for c in sorted(want):
            mine = sorted(n for n in want[c] if not land(n)); random.Random(7).shuffle(mine)
            lands = {n for n in want[c] if land(n)}
            scored = engine.scores([c]); total = {n: sum(p.values()) for n, p in scored.items()}
            ranked = sorted((n for n in total if not land(n)), key=lambda n: -total[n])
            picks = sorted(ranked, key=lambda n: -(total[n] - .7 * scored[n]['popular']))[:24]
            popular = sorted(ranked, key=lambda n: engine.rows[front(n)][0])[:200]
            rows['popularity alone, in the top 200'].append(len(set(popular) & set(mine)) / len(mine))
            rows['the deck in the top 200'].append(len(set(ranked[:200]) & set(mine)) / len(mine))
            rows['top 60 that are in the deck'].append(len(set(ranked[:60]) & set(mine)) / 60)
            rows['Top picks that are in the deck'].append(len(set(picks) & set(mine)) / 24)
            if lands: rows['lands in the top 20'].append(len(set(sorted((n for n in total if land(n)), key=lambda n: -total[n])[:20]) & lands) / min(20, len(lands)))
            same = [n for n in builder.order[:6000] if n in builder.leads and n != c and set(meta[n]['colorIdentity']) == set(meta[c]['colorIdentity'])]
            for label, leader in (('the rest, 30 cards in', c), ('the rest, 30 cards in, under another commander', random.Random(len(rows)).choice(same) if same else None)):
                if leader and len(mine) > 42:
                    left = set(mine[30:]) - {leader}
                    rows[label].append(len(set([n for n in engine.recommend([leader], mine[:30]) if not land(n)][:200]) & left) / len(left))
        print(title, f'({len(want)} commanders)')
        for label, values in rows.items(): print(f'  {label:48}{sum(values) / len(values):.0%}')


def cases(engine):
    rules = json.loads((resources / 'commander-brackets.json').read_bytes())
    """A few decks and the names every port must return, in order."""
    out = []
    precon = next(d for d in json.loads((resources / 'official-precons.json').read_bytes())['decks'] if d['name'] == 'Wretched Ranks')
    for commanders, deck, plan in [(['Ghoulcaller Gisa'], [e['name'] for e in precon['entries'] if e['section'] == 'deck'], []), (['Krenko, Mob Boss'], [], []), (["Sythis, Harvest's Hand"], [], []), (["Y'shtola, Night's Blessed"], ['Vito, Thorn of the Dusk Rose'], ['drain']),
                                   (['Arcades, the Strategist'], [], []), (['Kozilek, the Great Distortion'], [], []), (['Ruxa, Patient Professor'], [], []), (['Yargle and Multani'], [], []),
                                   # A Goblin deck under a commander that never mentions them: the deck should win.
                                   (['Magnus the Red'], ['Goblin Warchief', 'Goblin Chieftain', 'Krenko, Mob Boss', 'Goblin Matron', 'Skirk Prospector', 'Siege-Gang Commander', 'Goblin Rabblemaster', 'Legion Warboss',
                                                         'Goblin Trashmaster', 'Pashalik Mons', 'Goblin Instigator', 'Impact Tremors', 'Purphoros, God of the Forge', 'Goblin Bombardment', 'Mountain'], []),
                                   (['Jadzia Dax, Living Legacy'], ['Hardened Scales', 'Branching Evolution', 'Kami of Whispered Hopes', 'Kalonian Hydra', 'Evolution Sage', 'Forgotten Ancient',
                                                                    'Doubling Season', 'Cultivate', 'Beast Within', 'The Ozolith', 'Forest'], [])]:
        ids = [next(i for i, f in enumerate(engine.features) if f[0] == p) for p in plan]
        ranked = engine.recommend(commanders, deck, ids); scored = engine.scores(commanders, deck, ids)
        out.append({'commanders': commanders, 'deck': deck, 'plan': plan, 'top': ranked[:40], 'picks': engine.recommend(commanders, deck, ids, .3)[:24], 'lands': [n for n in ranked if 'LAND' in engine.meta[n]['types']][:12],
                    'score': round(sum(scored[ranked[0]].values()), 4), 'upgrades': engine.upgrades(commanders, deck, ids)[:12] if len(deck) > 40 else [],
                    'fill': engine.fill(commanders, deck, ids, rules, 2), 'fillHigh': engine.fill(commanders, deck, ids, rules, 4),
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
