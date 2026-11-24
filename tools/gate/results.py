"""Reads the results of one test run: an Apple xcresult bundle or an Android JUnit XML (Gradle's connected
results, or tools/gate/run-android.sh's). Shared by evidence.py and record.py."""
import datetime, json, os, re, subprocess, xml.etree.ElementTree as ET


def device_kind(name):
    return 'iPad' if 'iPad' in name else ('iPhone' if 'iPhone' in name else name)


def _walk(node, cls=None, out=None):
    out = [] if out is None else out
    t = node.get('nodeType')
    if t == 'Test Suite':
        cls = node.get('name')
    if t == 'Test Case':
        out.append((cls, re.sub(r'\(\)$', '', node.get('name', '')), node.get('result')))
    for c in node.get('children', []) or []:
        _walk(c, cls, out)
    return out


def apple_bundle(path):
    """(finish time, [device kind], [(class, method, result)]) of a bundle; raises when it can't be read."""
    s = json.loads(subprocess.run(['xcrun', 'xcresulttool', 'get', 'test-results', 'summary', '--path', path],
                                  capture_output=True, text=True, timeout=60).stdout)
    t = json.loads(subprocess.run(['xcrun', 'xcresulttool', 'get', 'test-results', 'tests', '--path', path],
                                  capture_output=True, text=True, timeout=120).stdout)
    ts = s.get('finishTime') or os.path.getmtime(path)
    devices = [device_kind(d['device']['deviceName']) for d in s.get('devicesAndConfigurations', [])] or ['?']
    results = [r for n in t.get('testNodes', []) for r in _walk(n)]
    return ts, devices, results


def android_xml(path):
    """(device, time, [(class, method, result)]) of a JUnit XML; None when it can't be read."""
    base = os.path.basename(path)
    # run-android.sh writes TEST-<Class>-<Device>.xml: the device is the last part (a class may be called
    # PhoneSomethingTest). Gradle's connected results name the AVD: TEST-Inkstead_Tablet(AVD) - 15-_app-.xml.
    tail = re.search(r'-(Tablet|Phone)\.xml$', base)
    avd = re.search(r'Inkstead_(Tablet|Phone)', base)
    device = tail.group(1) if tail else (avd.group(1) if avd else base)
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError:
        return None
    ts = os.path.getmtime(path)
    stamp = root.get('timestamp')
    if stamp:
        try:
            ts = datetime.datetime.fromisoformat(stamp).timestamp()
        except ValueError:
            pass
    results = []
    for tc in root.iter('testcase'):
        failed = tc.find('failure') is not None or tc.find('error') is not None
        skipped = tc.find('skipped') is not None
        results.append((tc.get('classname', '').split('.')[-1], tc.get('name'),
                        'Skipped' if skipped else ('Failed' if failed else 'Passed')))
    return device, ts, results
