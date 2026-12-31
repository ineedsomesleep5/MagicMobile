import csv, re, sys, tempfile, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import ai_arena


class ArenaTests(unittest.TestCase):
    def test_every_deck_is_played_once_per_reference(self):
        shards = [s for s in ai_arena.plan() if '--against' in s['args']]
        if not shards:
            self.skipTest('no every-deck run planned')
        pools = [d for s in shards for d in re.search(r'--pool (\S+)', s['args']).group(1).split(',')]
        self.assertEqual(sorted(pools), sorted(ai_arena.every_deck()))

    def test_report_leaves_out_harness_failures_and_keeps_every_game(self):
        with tempfile.TemporaryDirectory() as folder:
            games = Path(folder) / 'games-x-1'
            games.mkdir()
            fields = ['game', 'skill_a', 'skill_b', 'deck_a', 'deck_b', 'winner', 'turns', 'seconds', 'end']
            with (games / 'a.csv').open('w', newline='') as stream:
                writer = csv.DictWriter(stream, fields)
                writer.writeheader()
                for i, (winner, end) in enumerate([('A', 'ended'), ('A', 'ended'), ('B', 'ended'), ('draw', 'turn-limit'), ('B', 'jvm-exit')]):
                    writer.writerow(dict(zip(fields, [i, 6, 3, 'one', 'two', winner, 10, 60, end])))
            text = ai_arena.report(Path(folder), Path(folder) / 'all.csv')
            self.assertIn('4 games', text)
            self.assertIn('1 more failed', text)
            self.assertIn('| x | 6 | 3 | 4 | 67% |', text)
            self.assertEqual(len((Path(folder) / 'all.csv').read_text().splitlines()), 5)

    def test_the_interval_holds_the_rate(self):
        low, high = ai_arena.wilson(55, 100)
        self.assertTrue(low < 0.55 < high and 0.44 < low and high < 0.66)


if __name__ == '__main__':
    unittest.main()
