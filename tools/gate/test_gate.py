#!/usr/bin/env python3
"""Tests of the gate scripts: a cell is ✅ only when a test really ran green (docs/spec/tools/gate.md).
Run: python3 tools/gate/test_gate.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import instrument2junit  # noqa: E402
import hypium2junit  # noqa: E402

PY = sys.executable


def row(**over):
    """One inventory row of pen.md T1, with nothing found unless `over` says so."""
    r = {
        'tool': 'Pen', 'spec': 'pen.md', 'behaviour': 'T1 latency', 'todo': '',
        'core': {'found': [], 'missing': [], 'ran': {}, 'cell': ''},
        'apple': {'found': [], 'missing': [], 'only': {}, 'runs': {}, 'per_test': {}, 'prs': [], 'cell': ''},
        'android': {'found': [], 'missing': [], 'fqn': {}, 'jvm': {}, 'instrumented': {}, 'prs': [], 'cell': ''},
        'harmony': {'found': [], 'missing': [], 'ran': {}, 'cell': ''},
    }
    for k, v in over.items():
        r[k].update(v)
    return r


def render(rows, *flags, previous=None, files=None):
    """Runs render.py on `rows`; returns {column: cell} of the first row and the Summary line."""
    with tempfile.TemporaryDirectory() as d:
        inv = os.path.join(d, 'inventory.json')
        json.dump(rows, open(inv, 'w'))
        args = [PY, os.path.join(HERE, 'render.py'), inv, os.path.join(d, 'gate.md'), 'abc', '2026-11-25']
        if previous:
            open(os.path.join(d, 'prev.md'), 'w').write(previous)
            args += ['--previous', os.path.join(d, 'prev.md')]
        for name, text in (files or {}).items():
            open(os.path.join(d, name), 'w').write(text)
        args += [a.replace('@', d + '/') for a in flags]
        subprocess.run(args, check=True, capture_output=True)
        out = open(os.path.join(d, 'gate.md')).read()
    cols = ['Behaviour', 'Core', 'iPad', 'iPhone', 'Android JVM', 'Android tablet', 'Android phone', 'HarmonyOS']
    line = next(l for l in out.splitlines() if l.startswith('| T1 latency'))
    cells = dict(zip(cols, [c.strip() for c in line.strip().strip('|').split('|')]))
    summary = next(l for l in out.splitlines() if l.startswith('| [Pen]'))
    return cells, [c.strip() for c in summary.strip().strip('|').split('|')]


PREVIOUS = """## Pen ([pen.md](pen.md))

| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |
|---|---|---|---|---|---|---|---|
| T1 latency | ✅ 1 24 Nov | ✅ 20 Nov · stub | 🟡 1 not run · stub | — | — | — | — |
"""


class Render(unittest.TestCase):
    def test_a_new_failure_is_not_kept_green(self):
        r = row(apple={'found': [['PenToolTests', 'testA', 'unit', 'stub']],
                       'per_test': {'PenToolTests.testA': {'iPad': ['Failed', '2026-11-25']}}})
        cells, _ = render([r], previous=PREVIOUS)
        self.assertTrue(cells['iPad'].startswith('❌'), cells['iPad'])

    def test_a_skipped_test_is_not_green(self):
        r = row(apple={'found': [['PenToolTests', 'testA', 'unit', 'stub']],
                       'per_test': {'PenToolTests.testA': {'iPad': ['Skipped', '2026-11-25']}}},
                android={'found': [['PenToolTest', 'a', 'instrumented', 'app']],
                         'instrumented': {'PenToolTest.a': {'Tablet': ['Skipped', '2026-11-25']}}})
        cells, _ = render([r])
        self.assertFalse(cells['iPad'].startswith('✅'), cells['iPad'])
        self.assertIn('skipped', cells['iPad'])
        self.assertFalse(cells['Android tablet'].startswith('✅'), cells['Android tablet'])

    def test_one_passed_and_one_skipped_is_one_of_two(self):
        r = row(apple={'found': [['PenToolTests', 'testA', 'unit', 'stub'], ['PenToolTests', 'testB', 'unit', 'stub']],
                       'per_test': {'PenToolTests.testA': {'iPad': ['Passed', '2026-11-25']},
                                    'PenToolTests.testB': {'iPad': ['Skipped', '2026-11-25']}}})
        cells, _ = render([r])
        self.assertTrue(cells['iPad'].startswith('✅ 1/2'), cells['iPad'])

    def test_a_core_test_needs_a_run(self):
        cells, _ = render([row(core={'found': ['a_test'], 'ran': {'a_test': 'not run'}})])
        self.assertFalse(cells['Core'].startswith('✅'), cells['Core'])
        cells, _ = render([row(core={'found': ['a_test'], 'ran': {'a_test': 'ok'}})])
        self.assertTrue(cells['Core'].startswith('✅'), cells['Core'])

    def test_a_skipped_jvm_test_is_not_green(self):
        r = row(android={'found': [['PenRulesTest', 'a', 'jvm', 'logic']], 'jvm': {'PenRulesTest.a': 'Skipped'}})
        cells, _ = render([r])
        self.assertFalse(cells['Android JVM'].startswith('✅'), cells['Android JVM'])

    def test_flaky_lines_match_however_they_are_written(self):
        r = row(apple={'found': [['PenToolTests', 'testA', 'unit', 'stub']],
                       'per_test': {'PenToolTests.testA': {'iPad': ['Passed', '2026-11-25']}}},
                android={'found': [['PenToolTest', 'a', 'instrumented', 'app']],
                         'instrumented': {'PenToolTest.a': {'Tablet': ['Passed', '2026-11-25']}}})
        flaky = 'InksteadTests/PenToolTests/testA\norg.inkstead.app.editor.PenToolTest#a\n'
        cells, _ = render([r], '--flaky', '@flaky.txt', files={'flaky.txt': flaky})
        self.assertIn('flaky', cells['iPad'])
        self.assertIn('flaky', cells['Android tablet'])

    def test_a_failed_device_check_keeps_the_summary_from_green(self):
        r = row(apple={'found': [['PenToolTests', 'testA', 'unit', 'stub']],
                       'per_test': {'PenToolTests.testA': {'iPad': ['Passed', '2026-11-25']}}})
        checks = '## Results\n\n| Step | Device | Gate | Result | Date | Note |\n|---|---|---|---|---|---|\n' \
                 '| I1 | iPad | pen.md T1 | not good | 2026-11-25 | |\n'
        cells, summary = render([r], '--devices', '@checks.md', files={'checks.md': checks})
        self.assertIn('📱❌', cells['iPad'])
        self.assertEqual(summary[3], '0', summary)


class Instrument(unittest.TestCase):
    def test_a_crash_between_tests_is_an_error(self):
        out = []
        for i in range(3):
            out += [f'INSTRUMENTATION_STATUS: class=a.B', f'INSTRUMENTATION_STATUS: numtests=8',
                    f'INSTRUMENTATION_STATUS: test=t{i}', 'INSTRUMENTATION_STATUS_CODE: 1',
                    f'INSTRUMENTATION_STATUS: class=a.B', f'INSTRUMENTATION_STATUS: numtests=8',
                    f'INSTRUMENTATION_STATUS: test=t{i}', 'INSTRUMENTATION_STATUS_CODE: 0']
        out += ['INSTRUMENTATION_RESULT: shortMsg=Process crashed.', 'INSTRUMENTATION_CODE: 0']
        results = instrument2junit.parse('\n'.join(out))
        self.assertEqual(sum(1 for r in results if r[2] == 'Passed'), 3)
        self.assertTrue(any(r[2] == 'Error' for r in results), results)

    def test_fewer_tests_than_announced_is_an_error(self):
        out = ['INSTRUMENTATION_STATUS: class=a.B', 'INSTRUMENTATION_STATUS: numtests=2',
               'INSTRUMENTATION_STATUS: test=t0', 'INSTRUMENTATION_STATUS_CODE: 1',
               'INSTRUMENTATION_STATUS: class=a.B', 'INSTRUMENTATION_STATUS: numtests=2',
               'INSTRUMENTATION_STATUS: test=t0', 'INSTRUMENTATION_STATUS_CODE: 0', 'INSTRUMENTATION_CODE: -1']
        results = instrument2junit.parse('\n'.join(out))
        self.assertTrue(any(r[2] == 'Error' for r in results), results)

    def test_the_sample_still_parses(self):
        instrument2junit.self_test()

    def test_the_hypium_sample_still_parses(self):
        hypium2junit.self_test()


class Evidence(unittest.TestCase):
    def test_the_device_is_the_last_part_of_the_file_name(self):
        with tempfile.TemporaryDirectory() as root:
            d = os.path.join(root, 'wt', 'android', 'build', 'gate-runs', 'Tablet')
            os.makedirs(d)
            open(os.path.join(d, 'TEST-PhoneNewFabTest-Tablet.xml'), 'w').write(
                '<testsuite name="a.PhoneNewFabTest" timestamp="2026-11-25T03:00:00">'
                '<testcase classname="a.PhoneNewFabTest" name="t"/></testsuite>')
            out = os.path.join(root, 'evidence.json')
            env = dict(os.environ, GATE_ROOT=root, GATE_COMMITTED=os.path.join(root, 'none'))
            subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out], check=True, capture_output=True, env=env)
            devices = {r['device'] for r in json.load(open(out))}
            self.assertEqual(devices, {'Tablet'})


    @staticmethod
    def _xml(d, cls, device):
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, f'TEST-{cls}-{device}.xml'), 'w').write(
            f'<testsuite name="a.{cls}" timestamp="2026-11-25T03:00:00"><testcase classname="a.{cls}" name="t"/></testsuite>')

    def test_runs_from_worktrees_anywhere_count(self):
        """GATE_ROOTS and --root add places: a folder of worktrees or one worktree (as in a scratchpad)."""
        with tempfile.TemporaryDirectory() as home, tempfile.TemporaryDirectory() as scratch:
            self._xml(os.path.join(home, 'wt-a', 'android', 'build', 'gate-runs', 'Tablet'), 'ATest', 'Tablet')
            self._xml(os.path.join(scratch, 'wt-main', 'android', 'build', 'gate-runs', 'Phone'), 'BTest', 'Phone')
            other = os.path.join(scratch, 'elsewhere', 'wt-x')
            self._xml(os.path.join(other, 'android', 'build', 'gate-runs', 'Phone'), 'CTest', 'Phone')
            out = os.path.join(home, 'evidence.json')
            env = dict(os.environ, GATE_ROOT=home, GATE_ROOTS=scratch, GATE_COMMITTED=os.path.join(home, 'none'))
            subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out, '--root', other], check=True,
                           capture_output=True, env=env)
            found = {r['cls']: r['worktree'] for r in json.load(open(out))}
            self.assertEqual(set(found), {'ATest', 'BTest', 'CTest'})
            self.assertEqual(found['ATest'], 'wt-a')
            # A worktree outside the usual folder is named by its path, so two wt-mains never mix.
            self.assertTrue(found['BTest'].endswith('wt-main') and found['BTest'] != 'wt-main', found)

    def test_a_worktree_counts_once_however_it_is_named(self):
        with tempfile.TemporaryDirectory() as home:
            self._xml(os.path.join(home, 'wt-a', 'android', 'build', 'gate-runs', 'Tablet'), 'ATest', 'Tablet')
            out = os.path.join(home, 'evidence.json')
            env = dict(os.environ, GATE_ROOT=home, GATE_ROOTS=os.path.join(home, 'wt-a'), GATE_COMMITTED=os.path.join(home, 'none'))
            r = subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out, '--root', home], check=True,
                               capture_output=True, env=env, text=True)
            self.assertIn('1 worktree', r.stderr)

    def test_retries_do_not_count(self):
        """run-ios.sh keeps a retry's bundle under build/gate-runs/retries/: a pass there is flaky, not green."""
        with tempfile.TemporaryDirectory() as home:
            for d in ('apple/build/gate-runs/iPhone/A.xcresult', 'build/gate-runs/retries/iPhone/A.retry.t.xcresult'):
                os.makedirs(os.path.join(home, 'wt-a', d))
            out = os.path.join(home, 'evidence.json')
            r = subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out, '--committed', os.path.join(home, 'none')],
                               check=True, capture_output=True, env=dict(os.environ, GATE_ROOT=home), text=True)
            self.assertIn('1 xcresult bundle', r.stderr)


class Committed(unittest.TestCase):
    """Evidence is committed per run (docs/spec/tools/evidence/), so a regen anywhere keeps everyone's runs."""

    @staticmethod
    def _run(d, cls, failed=False, stamp='2026-11-25T03:00:00', commit='abc1234'):
        os.makedirs(d, exist_ok=True)
        body = '<failure message="no"/>' if failed else ''
        open(os.path.join(d, f'TEST-{cls}-Phone.xml'), 'w').write(
            f'<testsuite name="a.{cls}" timestamp="{stamp}"><testcase classname="a.{cls}" name="t">{body}</testcase>'
            f'<testcase classname="a.{cls}" name="u"/></testsuite>')
        json.dump({'commit': commit, 'core': True}, open(os.path.join(d, 'run.json'), 'w'))

    def _record(self, run, store):
        subprocess.run([PY, os.path.join(HERE, 'record.py'), run, '--out', store], check=True, capture_output=True)

    def _evidence(self, home, store):
        out = os.path.join(home, 'evidence.json')
        subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out, '--committed', store], check=True,
                       capture_output=True, env=dict(os.environ, GATE_ROOT=home))
        return {(r['cls'], r['method']): r for r in json.load(open(out))}

    def test_a_recorded_run_counts_without_its_worktree(self):
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            self._run(os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone'), 'ATest', failed=True)
            self._record(os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone'), store)
            files = os.listdir(store)
            self.assertEqual(len(files), 1, files)
            self.assertIn('Phone', files[0])
            self.assertIn('abc1234', files[0])
            rec = json.load(open(os.path.join(store, files[0])))
            self.assertEqual((rec['platform'], rec['device'], rec['commit'], rec['core']), ('android', 'Phone', 'abc1234', True))
            # The worktree is gone; its run still counts.
            ev = self._evidence(home, store)
            self.assertEqual(ev[('ATest', 't')]['result'], 'Failed')
            self.assertEqual(ev[('ATest', 'u')]['result'], 'Passed')
            self.assertEqual(ev[('ATest', 't')]['date'], '2026-11-25')
            self.assertIn('abc1234', ev[('ATest', 't')]['worktree'])

    def test_a_harmony_run_is_recorded_as_harmony_in_a_file_of_its_own(self):
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            run = os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone')
            self._run(run, 'ATest')
            self._record(run, store)
            hrun = os.path.join(wt, 'harmony', 'build', 'gate-runs', 'Phone')
            os.makedirs(hrun)
            open(os.path.join(hrun, 'TEST-PenWriting-HarmonyPhone.xml'), 'w').write(
                '<testsuite name="PenWriting" timestamp="2026-11-25T03:00:00">'
                '<testcase classname="PenWriting" name="aStrokeLands"/></testsuite>')
            json.dump({'commit': 'abc1234', 'core': True}, open(os.path.join(hrun, 'run.json'), 'w'))
            self._record(hrun, store)
            files = sorted(os.listdir(store))
            self.assertEqual(len(files), 2, files)
            recs = [json.load(open(os.path.join(store, f))) for f in files]
            self.assertEqual(sorted((r['platform'], r['device']) for r in recs), [('android', 'Phone'), ('harmony', 'Phone')])
            self.assertTrue(any('HarmonyPhone' in f for f in files), files)

    def test_recording_again_keeps_the_newer_result(self):
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            run = os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone')
            self._run(run, 'ATest', failed=True, stamp='2026-11-25T03:00:00')
            self._record(run, store)
            self._run(run, 'ATest', failed=False, stamp='2026-11-25T05:00:00')
            self._record(run, store)
            self._run(run, 'ATest', failed=True, stamp='2026-11-25T04:00:00')
            self._record(run, store)
            self.assertEqual(len(os.listdir(store)), 1)
            self.assertEqual(self._evidence(home, store)[('ATest', 't')]['result'], 'Passed')

    def test_a_newer_local_run_wins_over_a_committed_one(self):
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            self._run(os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone'), 'ATest', stamp='2026-11-24T03:00:00')
            self._record(os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone'), store)
            self._run(os.path.join(home, 'wt-b', 'android', 'build', 'gate-runs', 'Phone'), 'ATest', failed=True,
                      stamp='2026-11-26T03:00:00')
            self.assertEqual(self._evidence(home, store)[('ATest', 't')]['result'], 'Failed')

    def test_a_retry_in_an_old_folder_keeps_the_old_results_commit(self):
        """--retry-failed in a folder from an earlier commit: each result goes under the commit it ran on."""
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            run = os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone')
            os.makedirs(run)
            # Ran on an older commit, before the runners kept sessions.
            for cls, stamp in (('OldTest', '2026-11-24T03:00:00'), ('RetriedTest', '2026-11-24T03:05:00')):
                open(os.path.join(run, f'TEST-{cls}-Phone.xml'), 'w').write(
                    f'<testsuite name="a.{cls}" timestamp="{stamp}"><testcase classname="a.{cls}" name="t">'
                    f'<failure message="x"/></testcase></testsuite>')
            # The retry: a new session at 05:00 on another commit, which runs RetriedTest again.
            import datetime as dt
            started = int(dt.datetime.fromisoformat('2026-11-24T05:00:00').timestamp())
            open(os.path.join(run, 'sessions.jsonl'), 'w').write(
                json.dumps({'commit': 'new5678', 'core': True, 'started': started}) + '\n')
            open(os.path.join(run, 'TEST-RetriedTest-Phone.xml'), 'w').write(
                '<testsuite name="a.RetriedTest" timestamp="2026-11-24T05:02:00">'
                '<testcase classname="a.RetriedTest" name="t"/></testsuite>')
            subprocess.run([PY, os.path.join(HERE, 'record.py'), run, '--out', store, '--commit', 'old1234'],
                           check=True, capture_output=True)
            files = {f: json.load(open(os.path.join(store, f))) for f in os.listdir(store)}
            by_commit = {r['commit']: {t[0] for t in r['tests']} for r in files.values()}
            self.assertEqual(by_commit, {'old1234': {'OldTest'}, 'new5678': {'RetriedTest'}}, files.keys())
            self.assertTrue(next(r for r in files.values() if r['commit'] == 'new5678')['core'])

    def test_the_store_is_small(self):
        """One line per test, no paths or logs: a run of 300 tests stays a few kilobytes."""
        with tempfile.TemporaryDirectory() as wt, tempfile.TemporaryDirectory() as home:
            store = os.path.join(home, 'store')
            run = os.path.join(wt, 'android', 'build', 'gate-runs', 'Phone')
            os.makedirs(run)
            cases = ''.join(f'<testcase classname="a.BigTest" name="t{i}"/>' for i in range(300))
            open(os.path.join(run, 'TEST-BigTest-Phone.xml'), 'w').write(
                f'<testsuite name="a.BigTest" timestamp="2026-11-25T03:00:00">{cases}</testsuite>')
            self._record(run, store)
            f = os.path.join(store, os.listdir(store)[0])
            self.assertLess(os.path.getsize(f), 300 * 60)
            self.assertNotIn(wt, open(f).read())


class DoneMarkers(unittest.TestCase):
    """A class marked done by a run on another commit runs again (run-ios.sh, run-android.sh, run-harmony.sh)."""

    def _done_here(self, script, marker, commit):
        fn = subprocess.run(['sed', '-n', '/^done_here()/,/^}/p', os.path.join(HERE, script)],
                            capture_output=True, text=True).stdout
        self.assertIn('done_here', fn, script)
        return subprocess.run(['bash', '-c', f'set -uo pipefail\nCOMMIT={commit}\n{fn}\ndone_here "$1"', 'x', marker]
                              ).returncode == 0

    def test_a_marker_counts_only_on_its_own_commit(self):
        for script in ('run-ios.sh', 'run-android.sh', 'run-harmony.sh'):
            with tempfile.TemporaryDirectory() as d:
                m = os.path.join(d, 'A.done')
                open(m, 'w').write('0 12 abc12345\n')
                self.assertTrue(self._done_here(script, m, 'abc12345'), script)
                self.assertFalse(self._done_here(script, m, 'def67890'), script)
                # A marker from before markers had a commit: run again.
                open(m, 'w').write('0 12\n')
                self.assertFalse(self._done_here(script, m, 'abc12345'), script)


class RunCommit(unittest.TestCase):
    """The commit a run is made with: regen's own files don't count as a change, and a different change is a
    different commit (run-ios.sh, run-android.sh and run-harmony.sh)."""

    def _repo(self, d):
        def git(*a):
            subprocess.run(['git', '-C', d, *a], check=True, capture_output=True)
        git('init', '-q')
        git('config', 'user.email', 'gate@example.invalid')
        git('config', 'user.name', 'Gate')
        os.makedirs(os.path.join(d, 'docs/spec/tools/evidence'))
        os.makedirs(os.path.join(d, 'app'))
        for f, t in (('docs/spec/tools/gate.md', 'gate\n'), ('tools-runs.txt', ''), ('app/Pen.kt', 'pen\n')):
            os.makedirs(os.path.dirname(os.path.join(d, f)) or d, exist_ok=True)
            open(os.path.join(d, f), 'w').write(t)
        os.makedirs(os.path.join(d, 'tools/gate'))
        open(os.path.join(d, 'tools/gate/runs.json'), 'w').write('{}\n')
        git('add', '-A')
        git('commit', '-q', '-m', 'start')
        return subprocess.run(['git', '-C', d, 'rev-parse', '--short=8', 'HEAD'], capture_output=True, text=True).stdout.strip()

    def _commit(self, script, repo):
        fn = subprocess.run(['sed', '-n', '/^run_commit()/,/^}/p', os.path.join(HERE, script)],
                            capture_output=True, text=True).stdout
        self.assertIn('run_commit', fn, script)
        # The scripts reach the helper through $GATE (tools/gate of the repo they run from).
        return subprocess.run(['bash', '-c', f'set -uo pipefail\nREPO={repo}\nGATE={HERE}\n{fn}\nrun_commit'],
                              capture_output=True, text=True).stdout.strip()

    def test_regen_does_not_make_every_class_run_again(self):
        for script in ('run-ios.sh', 'run-android.sh', 'run-harmony.sh'):
            with tempfile.TemporaryDirectory() as d:
                head = self._repo(d)
                self.assertEqual(self._commit(script, d), head, script)
                # regen.sh and record.py write these after a run: still the same commit.
                open(os.path.join(d, 'docs/spec/tools/gate.md'), 'w').write('gate, remade\n')
                open(os.path.join(d, 'tools/gate/runs.json'), 'w').write('{"x": 1}\n')
                open(os.path.join(d, 'docs/spec/tools/evidence/2026-11-24-Pixel-abc.json'), 'w').write('{}\n')
                self.assertEqual(self._commit(script, d), head, script)

    def test_a_different_change_is_a_different_commit(self):
        for script in ('run-ios.sh', 'run-android.sh', 'run-harmony.sh'):
            with tempfile.TemporaryDirectory() as d:
                head = self._repo(d)
                open(os.path.join(d, 'app/Pen.kt'), 'w').write('pen, one way\n')
                one = self._commit(script, d)
                self.assertTrue(one.startswith(head + '+'), (script, one))
                self.assertEqual(self._commit(script, d), one, script)
                open(os.path.join(d, 'app/Pen.kt'), 'w').write('pen, another way\n')
                other = self._commit(script, d)
                self.assertTrue(other.startswith(head + '+'), (script, other))
                self.assertNotEqual(one, other, script)
                # A new file that isn't committed yet is a change too.
                open(os.path.join(d, 'app/Pen.kt'), 'w').write('pen\n')
                open(os.path.join(d, 'app/Brush.kt'), 'w').write('brush\n')
                self.assertTrue(self._commit(script, d).startswith(head + '+'), script)


class RunAndroid(unittest.TestCase):
    """run-android.sh's check that the APK carries the native core."""

    def _has_core(self, script, apk):
        fn = subprocess.run(['sed', '-n', '/^apk_has_core()/,/^}/p', os.path.join(HERE, 'run-android.sh')],
                            capture_output=True, text=True).stdout
        return subprocess.run(['bash', '-c', f'set -uo pipefail\n{fn}\n{script}', 'x', apk]).returncode == 0

    def test_a_big_apk_with_the_core_has_the_core(self):
        import zipfile
        with tempfile.TemporaryDirectory() as d:
            apk = os.path.join(d, 'app.apk')
            with zipfile.ZipFile(apk, 'w') as z:
                z.writestr('lib/arm64-v8a/libinkstead_ffi.so', b'x')
                for i in range(20000):  # enough listing that a pipe to `grep -q` breaks
                    z.writestr(f'res/drawable/r{i}.xml', b'')
            self.assertTrue(self._has_core('apk_has_core "$1"', apk))
            # What run-android.sh did before: under pipefail, false although the library is there.
            self.assertFalse(self._has_core("unzip -l \"$1\" 2>/dev/null | grep -q 'libinkstead_ffi.so'", apk))
            empty = os.path.join(d, 'none.apk')
            with zipfile.ZipFile(empty, 'w') as z:
                z.writestr('classes.dex', b'')
            self.assertFalse(self._has_core('apk_has_core "$1"', empty))


class Inventory(unittest.TestCase):
    def test_a_skipped_jvm_test_reads_as_skipped(self):
        with tempfile.TemporaryDirectory() as repo:
            os.makedirs(os.path.join(repo, 'docs/spec/tools'))
            open(os.path.join(repo, 'docs/spec/tools/pen.md'), 'w').write(
                '# Pen\n\n## Tests\n\n| Behaviour | Core | Apple | Android | To write in Phase 2 |\n|---|---|---|---|---|\n'
                '| T1 latency | | | `PenRulesTest.aRule` | |\n')
            src = os.path.join(repo, 'android/app/src/test/java/a')
            os.makedirs(src)
            open(os.path.join(src, 'PenRulesTest.kt'), 'w').write(
                'package a\n\nclass PenRulesTest {\n    @Test\n    fun aRule() {}\n}\n')
            res = os.path.join(repo, 'results')
            os.makedirs(res)
            open(os.path.join(res, 'TEST-a.PenRulesTest.xml'), 'w').write(
                '<testsuite><testcase classname="a.PenRulesTest" name="aRule"><skipped/></testcase></testsuite>')
            open(os.path.join(repo, 'ev.json'), 'w').write('[]')
            open(os.path.join(repo, 'prs.json'), 'w').write('[]')
            out = os.path.join(repo, 'inv.json')
            subprocess.run([PY, os.path.join(HERE, 'inventory.py'), repo, os.path.join(repo, 'ev.json'),
                            os.path.join(repo, 'prs.json'), '/dev/null', res, '/dev/null', out], check=True, capture_output=True)
            pen = next(r for r in json.load(open(out)) if r['spec'] == 'pen.md')
            self.assertEqual(pen['android']['jvm'], {'PenRulesTest.aRule': 'Skipped'})


if __name__ == '__main__':
    unittest.main(verbosity=1)
