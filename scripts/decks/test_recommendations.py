"""python3 -m unittest scripts/decks/test_recommendations.py: what a commander's text is read to want, and the shipped file."""
import json, sys, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_recommendations import Recommender, resources, stat_asks


class Asks(unittest.TestCase):
    def test_reads_numbers_colours_and_no_text(self):
        for text, want in (('Creatures you control with no abilities get +1/+1.', 'vanilla'), ('Creature spells you cast with power 4 or greater cost {2} less to cast.', 'pow>=4'),
                           ('Return target creature card with power 2 or less from your graveyard to the battlefield.', 'pow<=2'), ('Spells you cast with mana value 6 or greater have cascade.', 'mv>=6'),
                           ('Whenever you cast a historic spell, draw a card.', 'historic'), ('Each creature you control assigns combat damage equal to its toughness rather than its power.', 'tough'),
                           ('Whenever another black creature you control enters, you gain 1 life.', 'ccol:B')):
            self.assertIn(want, stat_asks(text), text)

    def test_what_opponents_have_is_not_wanted(self):
        for text in ('Whenever you cast a spell, destroy target creature with power 4 or greater.', "This creature can't be blocked by creatures with power 2 or less. Whenever it attacks, draw a card.",
                     '{T}: Create X 1/1 red Goblin creature tokens, where X is the number of Goblins you control.'):
            self.assertEqual(stat_asks(text), {}, text)


class Shipped(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        read = lambda name: json.loads((resources / name).read_bytes())
        cls.catalogue, cls.data = read('ondevice-catalogue.json'), read('deck-recommendations.json')
        cls.engine = Recommender(cls.data, cls.catalogue['cardMetadata'], read('deck-combos.json'))

    def test_lists_match_the_cards_the_engine_plays(self):
        for name in ('deck-recommendations.json', 'deck-combos.json', 'card-faces.json', 'card-prices.json'):
            self.assertEqual(json.loads((resources / name).read_bytes())['catalogueHash'], self.catalogue['catalogueHash'], f'{name} is older than the cards: run scripts/decks/refresh.py')

    def test_cards_without_text_are_found_by_what_they_are(self):
        meta = self.catalogue['cardMetadata']
        picks = [n for n in self.engine.recommend(['Ruxa, Patient Professor'], popular=.3) if 'LAND' not in meta[n]['types']][:20]
        self.assertGreater(sum(not meta[n].get('oracleText') for n in picks), 14, picks)

    def test_banned_cards_are_left_out(self):
        names = {row[0] for row in self.data['cards']}
        self.assertFalse(names & {'Mana Crypt', 'Dockside Extortionist', 'Jeweled Lotus', 'Black Lotus'})


if __name__ == '__main__':
    unittest.main()
