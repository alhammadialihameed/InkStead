#!/usr/bin/env python3
"""Tests of the gate scripts: a cell is ✅ only when a test really ran green (docs/spec/tools/gate.md).
Run: python3 tools/gate/test_gate.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import instrument2junit  # noqa: E402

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


class Evidence(unittest.TestCase):
    def test_the_device_is_the_last_part_of_the_file_name(self):
        with tempfile.TemporaryDirectory() as root:
            d = os.path.join(root, 'wt', 'android', 'build', 'gate-runs', 'Tablet')
            os.makedirs(d)
            open(os.path.join(d, 'TEST-PhoneNewFabTest-Tablet.xml'), 'w').write(
                '<testsuite name="a.PhoneNewFabTest" timestamp="2026-11-25T03:00:00">'
                '<testcase classname="a.PhoneNewFabTest" name="t"/></testsuite>')
            out = os.path.join(root, 'evidence.json')
            env = dict(os.environ, GATE_ROOT=root)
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
            env = dict(os.environ, GATE_ROOT=home, GATE_ROOTS=scratch)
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
            env = dict(os.environ, GATE_ROOT=home, GATE_ROOTS=os.path.join(home, 'wt-a'))
            r = subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out, '--root', home], check=True,
                               capture_output=True, env=env, text=True)
            self.assertIn('1 worktree', r.stderr)

    def test_retry_bundles_are_looked_for(self):
        """run-ios.sh writes a retry's bundle under build/gate-runs/retries/, not under apple/."""
        with tempfile.TemporaryDirectory() as home:
            for d in ('apple/build/gate-runs/iPhone/A.xcresult', 'build/gate-runs/retries/iPhone/A.retry.t.xcresult'):
                os.makedirs(os.path.join(home, 'wt-a', d))
            out = os.path.join(home, 'evidence.json')
            r = subprocess.run([PY, os.path.join(HERE, 'evidence.py'), out], check=True, capture_output=True,
                               env=dict(os.environ, GATE_ROOT=home), text=True)
            self.assertIn('2 xcresult bundles', r.stderr)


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
