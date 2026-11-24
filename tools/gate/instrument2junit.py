#!/usr/bin/env python3
"""Turns the raw output of `adb shell am instrument -r -w ...` into JUnit XML, one file per test class,
named TEST-<Class>-<Device>.xml so tools/gate/evidence.py knows the device.
Usage: instrument2junit.py <raw-output.txt> <out-dir> <Tablet|Phone>
       instrument2junit.py --failed <raw-output.txt>   (prints Class#test of each test that did not pass)
       instrument2junit.py --self-test
Exit code 0 when every test passed or was skipped, 1 when one failed or the run crashed."""
import datetime, os, re, sys
from xml.sax.saxutils import escape, quoteattr

# INSTRUMENTATION_STATUS_CODE values of AndroidJUnitRunner.
START, OK, ERROR, FAILURE, IGNORED, ASSUMPTION = 1, 0, -1, -2, -3, -4


def parse(text):
    """[(class, test, result, message)] in run order; result is Passed, Failed, Skipped or Error. A test
    that started but never ended (the process crashed) is an Error with the crash message."""
    results = []
    status = {}
    last_key = None
    started = None
    crash = None
    announced = 0  # numtests: how many tests the runner said it would run
    for line in text.splitlines():
        m = re.match(r'INSTRUMENTATION_STATUS: (\w+)=(.*)', line)
        if m:
            last_key = m.group(1)
            status[last_key] = m.group(2)
            if last_key == 'numtests' and m.group(2).isdigit():
                announced = max(announced, int(m.group(2)))
            continue
        m = re.match(r'INSTRUMENTATION_STATUS_CODE: (-?\d+)', line)
        if m:
            code = int(m.group(1))
            cls, test = status.get('class', '?'), status.get('test', '?')
            if code == START:
                started = (cls, test)
            else:
                result = {OK: 'Passed', FAILURE: 'Failed', ERROR: 'Error', IGNORED: 'Skipped',
                          ASSUMPTION: 'Skipped'}.get(code, 'Error')
                results.append((cls, test, result, status.get('stack', '').strip()))
                started = None
            status = {}
            last_key = None
            continue
        m = re.match(r'INSTRUMENTATION_RESULT: (\w+)=(.*)', line)
        if m:
            if m.group(1) in ('shortMsg', 'longMsg'):
                crash = m.group(2)
            last_key = None
            continue
        if line.startswith('INSTRUMENTATION_'):
            last_key = None
            continue
        if last_key:  # a value that runs over several lines (a stack trace)
            status[last_key] += '\n' + line
    if started:
        results.append((started[0], started[1], 'Error', crash or 'the run ended inside this test'))
    elif crash:
        # The process died between two tests: the run is not green, however many passed before.
        results.append((results[-1][0] if results else '?', 'run', 'Error', crash))
    elif announced and len(results) < announced:
        results.append((results[-1][0] if results else '?', 'run', 'Error',
                        f'the run stopped after {len(results)} of {announced} tests'))
    return results


def write(results, out_dir, device, stamp=None):
    stamp = stamp or datetime.datetime.now().replace(microsecond=0).isoformat()
    os.makedirs(out_dir, exist_ok=True)
    by_class = {}
    for cls, test, result, msg in results:
        by_class.setdefault(cls, []).append((test, result, msg))
    paths = []
    for cls, tests in by_class.items():
        short = cls.split('.')[-1]
        fails = sum(1 for t in tests if t[1] == 'Failed')
        errors = sum(1 for t in tests if t[1] == 'Error')
        skipped = sum(1 for t in tests if t[1] == 'Skipped')
        lines = ['<?xml version="1.0" encoding="UTF-8"?>',
                 f'<testsuite name={quoteattr(cls)} tests="{len(tests)}" failures="{fails}" errors="{errors}" '
                 f'skipped="{skipped}" timestamp={quoteattr(stamp)} hostname={quoteattr(device)}>']
        for test, result, msg in tests:
            lines.append(f'  <testcase classname={quoteattr(cls)} name={quoteattr(test)}>')
            if result == 'Failed':
                lines.append(f'    <failure message="failed">{escape(msg)}</failure>')
            elif result == 'Error':
                lines.append(f'    <error message="error">{escape(msg)}</error>')
            elif result == 'Skipped':
                lines.append('    <skipped/>')
            lines.append('  </testcase>')
        lines.append('</testsuite>')
        path = os.path.join(out_dir, f'TEST-{short}-{device}.xml')
        with open(path, 'w') as f:
            f.write('\n'.join(lines) + '\n')
        paths.append(path)
    return paths


SAMPLE = """INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: current=1
INSTRUMENTATION_STATUS: id=AndroidJUnitRunner
INSTRUMENTATION_STATUS: numtests=4
INSTRUMENTATION_STATUS: stream=
org.inkstead.app.editor.EraserToolTest:
INSTRUMENTATION_STATUS: test=tappingTheActiveEraserTogglesTheMode
INSTRUMENTATION_STATUS_CODE: 1
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: current=1
INSTRUMENTATION_STATUS: id=AndroidJUnitRunner
INSTRUMENTATION_STATUS: numtests=4
INSTRUMENTATION_STATUS: stream=.
INSTRUMENTATION_STATUS: test=tappingTheActiveEraserTogglesTheMode
INSTRUMENTATION_STATUS_CODE: 0
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: test=oneMotionAcrossThreeStrokesIsOneUndo
INSTRUMENTATION_STATUS_CODE: 1
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: stack=java.lang.AssertionError: one undo did not bring the page back
\tat org.junit.Assert.fail(Assert.java:89)
\tat org.inkstead.app.editor.EraserToolTest.oneMotionAcrossThreeStrokesIsOneUndo(EraserToolTest.kt:61)
INSTRUMENTATION_STATUS: stream=
INSTRUMENTATION_STATUS: test=oneMotionAcrossThreeStrokesIsOneUndo
INSTRUMENTATION_STATUS_CODE: -2
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: test=aHoverShowsTheCircle
INSTRUMENTATION_STATUS_CODE: 1
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: test=aHoverShowsTheCircle
INSTRUMENTATION_STATUS_CODE: -4
INSTRUMENTATION_STATUS: class=org.inkstead.app.editor.EraserToolTest
INSTRUMENTATION_STATUS: test=clearPageAsksFirstAndIsOneUndo
INSTRUMENTATION_STATUS_CODE: 1
INSTRUMENTATION_RESULT: shortMsg=Process crashed.
INSTRUMENTATION_CODE: 0
"""


def self_test():
    import tempfile, xml.etree.ElementTree as ET
    r = parse(SAMPLE)
    assert [x[1:3] for x in r] == [
        ('tappingTheActiveEraserTogglesTheMode', 'Passed'),
        ('oneMotionAcrossThreeStrokesIsOneUndo', 'Failed'),
        ('aHoverShowsTheCircle', 'Skipped'),
        ('clearPageAsksFirstAndIsOneUndo', 'Error'),
    ], r
    assert 'EraserToolTest.kt:61' in r[1][3], r[1][3]
    assert r[3][3] == 'Process crashed.', r[3]
    with tempfile.TemporaryDirectory() as d:
        [path] = write(r, d, 'Tablet', '2026-11-24T03:00:00')
        assert os.path.basename(path) == 'TEST-EraserToolTest-Tablet.xml'
        root = ET.parse(path).getroot()
        assert (root.get('tests'), root.get('failures'), root.get('errors'), root.get('skipped')) == ('4', '1', '1', '1')
        assert root.get('timestamp') == '2026-11-24T03:00:00'
        assert [tc.get('name') for tc in root.iter('testcase')][0] == 'tappingTheActiveEraserTogglesTheMode'
    print('instrument2junit self-test: ok')


if __name__ == '__main__':
    if sys.argv[1:] == ['--self-test']:
        self_test()
        sys.exit(0)
    if sys.argv[1] == '--failed':
        for cls, test, result, _ in parse(open(sys.argv[2], errors='replace').read()):
            if result in ('Failed', 'Error') and cls != '?' and test != 'run':  # 'run': the process, not a test
                print(f'{cls}#{test}')
        sys.exit(0)
    raw, out_dir, device = sys.argv[1:4]
    results = parse(open(raw, errors='replace').read())
    for p in write(results, out_dir, device):
        print(p)
    sys.exit(0 if results and all(r[2] in ('Passed', 'Skipped') for r in results) else 1)
