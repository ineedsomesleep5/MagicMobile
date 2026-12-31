"""Tests for the ranked rules, the joint fit and the season simulator (docs/RANKED_MODEL.md). Real data files, no engine, about 10 s."""
import json
import math
import random
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import deck_power as dp  # noqa: E402
import game_data as gd  # noqa: E402
import joint_fit as jf  # noqa: E402
import matchups as mu  # noqa: E402
import ranked_model as rm  # noqa: E402
import season_sim as sim  # noqa: E402

CONFIG = json.loads(dp.WEIGHTS.read_text())


class LadderTests(unittest.TestCase):
    def test_the_apps_parity_cases(self):
        """The same ladder cases iOS, Android and the web check."""
        cases = json.loads((dp.REPO / 'apps/android/core/src/test/resources/parity/ranked-cases.json').read_text())['ladder']
        names = [t.lower() for t in rm.TIERS]
        points = lambda p: 80 + p['pips'] if p['tier'] == 'mythic' else names.index(p['tier']) * 16 + (4 - p['division']) * 4 + p['pips']
        checked = 0
        for c in cases:
            if c['outcome'] == 'draw' or c.get('placementLeft') or c['before'].get('placementLeft'):
                continue
            after, _ = rm.apply(points(c['before']), 0, c['outcome'] == 'win', bracket=c['deckBracket'])
            self.assertEqual(after, points(c['after']), c['name'])
            checked += 1
        self.assertGreater(checked, 10)

    def test_placements_and_crushing_losses(self):
        points, left = 0, rm.PLACEMENTS
        for _ in range(5):
            points, left = rm.apply(points, left, True, bracket=1)
        self.assertEqual((points, left), (40, 0))  # Gold II
        self.assertEqual(rm.apply(8, 3, False, crushed=True), (8, 2))
        self.assertEqual(rm.apply(40, 0, False, crushed=True)[0], 38)
        self.assertEqual(rm.apply(56, 0, False, crushed=True)[0], 55)  # Platinum: one
        self.assertEqual(rm.apply(5, 0, False, crushed=True)[0], 5)  # Bronze: free
        self.assertEqual(rm.apply(80, 0, False)[0], 79)

    def test_the_proposed_underdog_pip_stops_at_gold(self):
        platinum = dict(bracket=2, underdog_to=rm.UNDERDOG_TO[1])
        self.assertEqual(rm.apply(50, 0, True, bracket=2)[0], 52)
        self.assertEqual(rm.apply(50, 0, True, **platinum)[0], 51)
        self.assertEqual(rm.apply(34, 0, True, bracket=1, underdog_to=rm.UNDERDOG_TO[1])[0], 37)


class TicketTests(unittest.TestCase):
    """The numbers supabase/tests/ranked_fair_match.sql expects."""

    def test_today_is_the_servers(self):
        self.assertAlmostEqual(rm.ticket(0)[0], 3.125)
        self.assertEqual(rm.ticket(64), (8.125, 6, 0))
        self.assertEqual(rm.ticket(500), (9.25, 6, 0))
        self.assertEqual(rm.ticket(0, losses=5), rm.ticket(0))  # today nothing eases
        self.assertEqual(rm.ticket(0, placing=5), rm.ticket(0))

    def test_the_proposal(self):
        self.assertEqual(rm.ticket(32, rm.PROPOSED), rm.ticket(32))  # it starts where today is
        self.assertAlmostEqual(rm.ticket(32, rm.PROPOSED, losses=2)[0], 4.825)
        self.assertEqual(rm.ticket(32, rm.PROPOSED, losses=1), rm.ticket(32))
        self.assertEqual(rm.ticket(32, rm.PROPOSED, placing=3), (8.0, 2, 15))
        self.assertEqual(rm.ticket(0, ((1, 2, 0, 0, 1),) * 7, losses=2)[0], 1.0)

    def test_retune(self):
        quiet = [(0, 0)] * 7
        self.assertEqual(rm.retune(rm.PROPOSED, quiet), rm.retune(rm.retune(rm.PROPOSED, quiet), quiet))
        new = rm.retune(rm.PROPOSED, [(0, 0), (0, 50), (700, 1000), (0, 0), (0, 0), (0, 0), (0, 0)])
        self.assertEqual(new[1][:2], (4, 5))  # too few games
        self.assertEqual(new[2][:2], (6.82, 7.82))
        self.assertEqual(new[3][:2], (6.82, 7.82))  # never below the tier under it
        most = rm.retune(rm.PROPOSED, [(0, 0)] * 5 + [(1000, 1000), (0, 1000)])
        self.assertEqual(most[5][:2], (9.0, 10.0))
        self.assertEqual(most[6][:2], (7.0, 7.0))

    def test_the_apps_pick(self):
        cases = json.loads((dp.REPO / 'apps/android/core/src/test/resources/parity/power-cases.json').read_text())
        self.assertEqual(rm.nearest([('a', 2, 5.0), ('b', 2, 5.5), ('c', 3, 5.1), ('d', 2, 9.0)], 5.2, 2, ('a',), 2), [('b', 2, 5.5), ('d', 2, 9.0)])
        self.assertEqual([list(map(float, t)) for t in cases['rankedTiers']][0], [3.0, 4.0])


class PersonalTests(unittest.TestCase):
    def test_win_chance(self):
        self.assertAlmostEqual(rm.win_chance(1, 0, 1, 0), 0.5)
        self.assertGreater(rm.win_chance(1, 0, 1, 0, 0.4, True), 0.59)
        self.assertGreater(rm.win_chance(1, 0.5, 1, -0.5), rm.win_chance(1, 0, 1, 0))

    def test_choose_hits_the_target_without_repeats(self):
        rng = random.Random(1)
        decks = [(i, 2, rng.gauss(0, 0.6)) for i in range(40)]
        opponents = rm.Opponents(decks, [-1.1, -0.5, -0.2, 0, 0.2])
        for _ in range(200):
            recent = [rng.randrange(40) for _ in range(4)]
            difficulty, deck, level = opponents.choose(2, 0.1, recent, rng.random)
            self.assertNotIn(deck, recent)
            self.assertLess(abs(difficulty - 0.1), 0.35)
            self.assertTrue(1 <= level <= 3)
        self.assertLess(opponents.choose(0, 9, (), rng.random)[0], 9)  # out of reach: the hardest there is

    def test_a_rating_finds_the_player(self):
        rng, strength, known = random.Random(5), 0.0, 0.0
        for _ in range(150):
            chance = rm.sigmoid(strength - 0.2)
            strength, known = rm.rate(strength, known, chance, rng.random() < rm.sigmoid(1.2 - 0.2))
        self.assertAlmostEqual(strength, 1.2, delta=0.7)

    def test_pairing_widens(self):
        self.assertFalse(rm.may_pair(8, 12, 2, 2, 0))
        self.assertTrue(rm.may_pair(8, 12, 2, 3, 7))
        self.assertTrue(rm.may_pair(8, 16, 2, 5, 19))
        self.assertFalse(rm.may_pair(8, 17, 2, 2, 99))


class FitTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = jf.load(CONFIG)
        cls.fit = jf.joint(cls.data)
        cls.rows = {r['id']: r for r in jf.deck_table(cls.data, cls.fit, CONFIG)}

    def test_laplace_matches_a_known_answer(self):
        """Two coins: the prior is wide, so the answer is the log-odds and 1 / sqrt(n p (1-p))."""
        fit = jf.laplace([((('a', 1.0),), 60, 40), ((('b', 1.0),), 50, 50)], {'a': (0, 50), 'b': (0, 50)})
        self.assertAlmostEqual(fit['x']['a'], math.log(1.5), places=3)
        self.assertAlmostEqual(fit['x']['b'], 0, places=6)
        self.assertAlmostEqual(fit['cov']('a', 'a'), 1 / 24, places=3)
        self.assertAlmostEqual(fit['cov']('a', 'b'), 0, places=9)

    def test_joint_fit_recovers_invented_decks_and_people(self):
        rng, truth = random.Random(2), {'a': 0.8, 'b': 0.0, 'c': -0.8}
        rows = []
        for _ in range(1500):
            x, y = rng.sample(sorted(truth), 2)
            won = rng.random() < rm.sigmoid(truth[x] - truth[y])
            rows.append((jf.merge([(('deck', x), 1.0), (('deck', y), -1.0)]), int(won), int(not won)))
        for _ in range(600):
            d = rng.choice('abc')
            won = rng.random() < rm.sigmoid(0.5 - truth[d])
            rows.append((jf.merge([(('people',), 1.0), (('deck', d), -1.0), (('shift', d), -1.0)]), int(won), int(not won)))
        fit = jf.laplace(rows, jf.build(rows, dict.fromkeys('abc', 0.0), jf.PRIORS))
        self.assertAlmostEqual(fit['x'][('deck', 'a')] - fit['x'][('deck', 'c')], 1.6, delta=0.3)

    def test_ranges_are_honest(self):
        """Many AI games narrow a deck's strength for the AI, but not past what people may make of it."""
        many, few = self.rows['grave-danger'], self.rows['ai-lord-windgrace-core']
        self.assertGreater(many['aiGames'], 10 * few['aiGames'])
        self.assertLess(many['aiSE'], few['aiSE'] / 2)
        for r in self.rows.values():
            self.assertLessEqual(r['peopleSE'], jf.ceiling(r['aiSE']) + 0.02, r['id'])
        self.assertLess(self.rows['ai-gishath-suns-avatar-exhibition']['peopleSE'], few['peopleSE'])

    def test_people_and_totals_add_up(self):
        won, lost = map(sum, zip(*self.data['records'].values()))
        self.assertEqual(won + lost, sum(g for _, g in self.data['totals'].values()))
        self.assertEqual(self.data['totals']['draconic-destruction'], [9, 12])

    def test_games_needed(self):
        self.assertEqual(jf.games_needed(0.1, 0.2), 0)
        n = jf.games_needed(0.4, 0.2)
        self.assertAlmostEqual((0.4 ** -2 + 0.22 * n) ** -0.5, 0.2, delta=0.002)

    def test_the_next_arena_is_whole_blocks_and_skips_planned_games(self):
        rows = list(self.rows.values())
        plan = jf.next_arena(rows, 1)
        for run in plan['runs']:
            decks, against = (run['args'].split(flag)[1].split()[0].split(',') for flag in ('--pool ', '--against '))
            self.assertEqual(run['games'] % (4 * len(decks) * len(against)), 0)
            self.assertFalse(set(decks) & set(against))
        everything = {r['id']: 10 ** 6 for r in rows}
        self.assertEqual(jf.next_arena(rows, 1, planned=everything)['runs'], [])
        self.assertLess(sum(r['games'] for r in jf.next_arena(rows, 1, planned=dict.fromkeys(everything, 24))['runs']), sum(r['games'] for r in plan['runs']))

    def test_the_simulator_uses_this_fit(self):
        """ranked-model.json is `joint_fit.py export`: after new games, run it again."""
        self.assertEqual(json.loads(json.dumps(jf.model(self.data, self.fit, CONFIG))), json.loads(jf.MODEL.read_text()))


class CounterTests(unittest.TestCase):
    """Decks that answer the player's: the same cases iOS, Android and the web check."""
    cases = json.loads((dp.REPO / 'apps/android/core/src/test/resources/parity/counter-cases.json').read_text())

    def test_a_deck_is_counted_as_the_apps_count_it(self):
        rows = [(c['quantity'], c.get('typeLine'), c.get('oracleText'), c.get('manaValue'), ()) for c in self.cases['style']['cards']
                if c['section'] != 'sideboard' and not c.get('unknown')]
        found = mu.counts(rows)
        self.assertEqual({k: found[k] for k in mu.STYLES}, self.cases['style']['expect'])

    def test_the_pick(self):
        counter = self.cases['counter']
        for c in self.cases['harder']:
            self.assertAlmostEqual(mu.harder(counter, c['style'], c['deck']), c['expect'], places=8)
        decks = [(d['id'], d['commander'], d['bracket'], d['power']) for d in self.cases['decks']]
        for c in self.cases['picks']:
            style = c.get('style')
            near = mu.pick(decks, c['target'], c['maxBracket'], c.get('avoid'), c['recent'], c['closest'], counter if style else None, style)
            self.assertEqual(near[min(c['roll'], len(near) - 1)][0], c['expect'], c['name'])

    def test_the_shipped_numbers_come_from_the_script(self):
        """`power.counter` in ai-decks.json is `matchups.py --write`: after new games or decks, run it again."""
        found = mu.deck_counts(dp.load_decks(), dp.Cards())
        rows, _ = jf.ai_rows(set(found))
        shipped = json.loads(mu.DECKS.read_text())['power']['counter']
        self.assertEqual(json.loads(json.dumps(mu.block(found, mu.fit(rows, found, mu.WIDTH)['x']))), shipped)
        self.assertEqual(set(shipped['decks']), {d['id'] for d in dp.load_decks()})

    def test_invented_matchups_are_found(self):
        """Forty decks whose gear loses to removal: the fit finds it, with its sign, and little else."""
        rng = random.Random(4)
        found = {f'd{i}': {n: rng.randrange(0, 20) for n in (*mu.STYLES, 'removal', 'wipes', 'speed')} for i in range(40)}
        style, answer = mu.norms(found, mu.STYLES), mu.norms(found, mu.ANSWERS)
        lean = lambda d, n, norm: mu.far(found[d][n], norm[n])
        rows = []
        for _ in range(4000):
            a, b = rng.sample(sorted(found), 2)
            x = -0.2 * (lean(a, 'gear', style) * lean(b, 'removal', answer) - lean(b, 'gear', style) * lean(a, 'removal', answer))
            won = rng.random() < rm.sigmoid(x)
            rows.append((jf.merge([(('deck', a), 1.0), (('deck', b), -1.0)]), int(won), int(not won)))
        x = mu.fit(rows, found, 0.1)['x']
        self.assertAlmostEqual(x[('pair', 'gear', 'removal')], -0.2, delta=0.08)
        self.assertLess(max(abs(v) for k, v in x.items() if k[0] == 'pair' and k[1:] != ('gear', 'removal')), 0.1)


class GameDataTests(unittest.TestCase):
    """The SQL itself runs in supabase/tests (verify-ranked.mjs)."""

    def test_shapes_count_known_cards_and_skip_the_rest(self):
        sql = gd.shapes_sql([{'ticket': "t'1", 'cards': [{'name': 'Llanowar Elves', 'quantity': 3}, {'name': 'Rancor', 'quantity': 1}, {'name': 'No Such Card', 'quantity': 9}]}])
        self.assertIn("('t''1'::uuid, 3, 0, 1, 4, 0)", sql)

    def test_the_server_knows_every_deck(self):
        self.assertEqual((dp.REPO / 'supabase/pending/ai_deck_facts.sql').read_text().count("\n  ('"), len(dp.load_decks()) + len(mu.STYLES))

    def test_an_export_with_the_ai_level_reaches_the_fit(self):
        rows = jf.human_rows({('p', 'c', 'grave-danger', (1, 15)): [3, 1], ('p', 'c', 'grave-danger', None): [1, 1]}, 1.0)
        self.assertIn((('skill', 1), -1.0), rows[0][0])
        self.assertIn((('mistakes',), 1.5), rows[0][0])
        self.assertIn((('unknown level',), -1.0), rows[1][0])


class SeasonTests(unittest.TestCase):
    def test_one_seed_is_one_season(self):
        a, b = (sim.play(sim.proposal, players=300).report() for _ in range(2))
        self.assertEqual(a, b)
        self.assertNotEqual(a, sim.play(sim.proposal, players=300, seed=5).report())

    def test_the_proposal_is_nearer_the_targets_and_personal_choice_breaks_the_order(self):
        today, proposal = sim.play(sim.today, players=2500), sim.play(sim.proposal, players=2500)
        personal = sim.play(sim.RULES['personal: nearest the target for this player'], players=2500)
        self.assertLess(sim.off_target(proposal), sim.off_target(today))
        self.assertLess(proposal.report()['streak5'], today.report()['streak5'])
        self.assertLess(personal.report()['order'], today.report()['order'] - 0.15)

    def test_spearman_shares_ranks(self):
        self.assertAlmostEqual(sim.spearman([1, 2, 3], [10, 20, 30]), 1)
        self.assertAlmostEqual(sim.spearman([1, 1, 2, 2], [1, 2, 1, 2]), 0)

    def test_losing_streaks(self):
        self.assertEqual(sim.runs([0, 0, 0, 0, 0, 1, 0, 0, 0, 0], 4), 2)
        self.assertEqual(sim.runs([0, 0, 0, 0, 0, 1, 0, 0, 0, 0], 5), 1)

    def test_everybody_finds_someone_in_a_crowd(self):
        busy, quiet = sim.queue(30, 'widening', 120), sim.queue(0.1, 'widening', 20000)
        self.assertGreater(busy['people'], 0.9)
        self.assertLess(quiet['people'], 0.2)


if __name__ == '__main__':
    unittest.main()
