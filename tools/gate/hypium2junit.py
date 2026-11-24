#!/usr/bin/env python3
"""Turns the raw output of `hdc shell aa test ... -s unittest OpenHarmonyTestRunner` (hypium) into JUnit XML,
one file per test class (the describe() name), named TEST-<Class>-Harmony<Device>.xml so tools/gate/record.py
files it under HarmonyOS. Hypium reports like Android's instrumentation runner, with OHOS_REPORT_ for
INSTRUMENTATION_ and the same status codes (1 start, 0 passed, -1 error, -2 failure, -3 ignored), so the
parsing is instrument2junit's.
Usage: hypium2junit.py <raw-output.txt> <out-dir> <Tablet|Phone>
       hypium2junit.py --failed <raw-output.txt>   (prints Class#test of each test that did not pass)
       hypium2junit.py --self-test
Exit code 0 when every test passed or was skipped, 1 when one failed or the run crashed."""
import os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import instrument2junit  # noqa: E402

# hypium's ignored code is -3, which the Android parser already reads as Skipped.
_PREFIX = re.compile(r'^OHOS_REPORT_(STATUS_CODE|STATUS|RESULT|CODE|SUM|QUICK_STATUS)\b')


def translate(text):
    """The hypium output in the Android runner's words. OHOS_REPORT_SUM and QUICK_STATUS have no twin and
    become INSTRUMENTATION_ lines the parser passes over."""
    return '\n'.join(_PREFIX.sub(lambda m: 'INSTRUMENTATION_' + m.group(1), line) for line in text.splitlines())


def parse(text):
    return instrument2junit.parse(translate(text))


def write(results, out_dir, device, stamp=None):
    return instrument2junit.write(results, out_dir, 'Harmony' + device, stamp)


SAMPLE = """OHOS_REPORT_SUM: 3
OHOS_REPORT_STATUS: class=PenWriting
OHOS_REPORT_STATUS: current=1
OHOS_REPORT_STATUS: id=JS
OHOS_REPORT_STATUS: numtests=3
OHOS_REPORT_STATUS: stream=
OHOS_REPORT_STATUS: test=aStrokeLandsAndUndoTakesItBack
OHOS_REPORT_STATUS_CODE: 1
OHOS_REPORT_STATUS: class=PenWriting
OHOS_REPORT_STATUS: current=1
OHOS_REPORT_STATUS: id=JS
OHOS_REPORT_STATUS: numtests=3
OHOS_REPORT_STATUS: stream=
OHOS_REPORT_STATUS: test=aStrokeLandsAndUndoTakesItBack
OHOS_REPORT_STATUS_CODE: 0
OHOS_REPORT_STATUS: consuming=2311
OHOS_REPORT_STATUS: class=Pinch
OHOS_REPORT_STATUS: test=aPinchZoomsAndNeverWrites
OHOS_REPORT_STATUS_CODE: 1
OHOS_REPORT_STATUS: class=Pinch
OHOS_REPORT_STATUS: stack=Error: expect false equals true
    at Pinch.test.ets:30
OHOS_REPORT_STATUS: stream=
OHOS_REPORT_STATUS: test=aPinchZoomsAndNeverWrites
OHOS_REPORT_STATUS_CODE: -2
OHOS_REPORT_STATUS: class=Tape
OHOS_REPORT_STATUS: test=theTapePillTakesTheTapeOutAndBack
OHOS_REPORT_STATUS_CODE: 1
OHOS_REPORT_RESULT: shortMsg=App died.
OHOS_REPORT_CODE: -1
"""


def self_test():
    import tempfile
    r = parse(SAMPLE)
    assert [x[:3] for x in r] == [
        ('PenWriting', 'aStrokeLandsAndUndoTakesItBack', 'Passed'),
        ('Pinch', 'aPinchZoomsAndNeverWrites', 'Failed'),
        ('Tape', 'theTapePillTakesTheTapeOutAndBack', 'Error'),
    ], r
    assert 'Pinch.test.ets:30' in r[1][3], r[1][3]
    with tempfile.TemporaryDirectory() as d:
        names = sorted(os.path.basename(p) for p in write(r, d, 'Tablet', '2026-11-24T03:00:00'))
        assert names == ['TEST-PenWriting-HarmonyTablet.xml', 'TEST-Pinch-HarmonyTablet.xml',
                         'TEST-Tape-HarmonyTablet.xml'], names
    print('hypium2junit self-test: ok')


if __name__ == '__main__':
    if sys.argv[1:] == ['--self-test']:
        self_test()
        sys.exit(0)
    if sys.argv[1] == '--failed':
        for cls, test, result, _ in parse(open(sys.argv[2], errors='replace').read()):
            if result in ('Failed', 'Error') and cls != '?' and test != 'run':
                print(f'{cls}#{test}')
        sys.exit(0)
    raw, out_dir, device = sys.argv[1:4]
    results = parse(open(raw, errors='replace').read())
    for p in write(results, out_dir, device):
        print(p)
    sys.exit(0 if results and all(r[2] in ('Passed', 'Skipped') for r in results) else 1)
