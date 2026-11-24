#!/usr/bin/env python3
"""Collect test-run evidence on this Mac: Apple xcresult bundles and Android connected-test XMLs
under ~/Documents/Inkstead/*. Writes evidence.json: for each (platform, device, Class, method) the
latest run: result, date, worktree, and whether that worktree had the real core linked."""
import glob, json, os, re, subprocess, sys, datetime, xml.etree.ElementTree as ET

# GATE_ROOT: another folder of worktrees (the tests use one).
ROOT = os.environ.get('GATE_ROOT') or os.path.expanduser('~/Documents/Inkstead')
OUT = sys.argv[1] if len(sys.argv) > 1 else 'evidence.json'
DAYS = 30
now = datetime.datetime.now().timestamp()
latest = {}
# Keep what an earlier run found: a bundle may be cleaned up later, its result still counts.
if os.path.exists(OUT):
    for r in json.load(open(OUT)):
        latest[f"{r['platform']}|{r['device']}|{r['cls']}|{r['method']}"] = r


def note(platform, device, cls, method, result, ts, wt, core):
    key = f'{platform}|{device}|{cls}|{method}'
    old = latest.get(key)
    if old is None or ts > old['ts']:
        latest[key] = dict(platform=platform, device=device, cls=cls, method=method, result=result, ts=ts,
                           date=datetime.datetime.fromtimestamp(ts).strftime('%Y-%m-%d'), worktree=wt, core=core)


def apple_core(wt):
    return bool(glob.glob(os.path.join(ROOT, wt, 'apple/Frameworks/*.xcframework')))


def device_kind(name):
    return 'iPad' if 'iPad' in name else ('iPhone' if 'iPhone' in name else name)


def walk(node, cls=None, out=None):
    out = [] if out is None else out
    t = node.get('nodeType')
    if t == 'Test Suite':
        cls = node.get('name')
    if t == 'Test Case':
        out.append((cls, re.sub(r'\(\)$', '', node.get('name', '')), node.get('result')))
    for c in node.get('children', []) or []:
        walk(c, cls, out)
    return out


bundles = [p for p in glob.glob(os.path.join(ROOT, '*/apple/**/*.xcresult'), recursive=True)
           if now - os.path.getmtime(p) < DAYS * 86400]
print(f'{len(bundles)} xcresult bundles', file=sys.stderr)
for p in bundles:
    wt = os.path.relpath(p, ROOT).split('/')[0]
    try:
        s = json.loads(subprocess.run(['xcrun', 'xcresulttool', 'get', 'test-results', 'summary', '--path', p],
                                      capture_output=True, text=True, timeout=60).stdout)
        t = json.loads(subprocess.run(['xcrun', 'xcresulttool', 'get', 'test-results', 'tests', '--path', p],
                                      capture_output=True, text=True, timeout=120).stdout)
    except Exception as e:  # a bundle still being written, or an old format
        print('skip', p, e, file=sys.stderr)
        continue
    ts = s.get('finishTime') or os.path.getmtime(p)
    devs = [d['device']['deviceName'] for d in s.get('devicesAndConfigurations', [])] or ['?']
    core = apple_core(wt)
    for n in t.get('testNodes', []):
        for cls, method, result in walk(n):
            for d in devs:
                note('apple', device_kind(d), cls, method, result, ts, wt, core)

xmls = [p for pattern in ('*/android/app/build/outputs/androidTest-results/**/TEST-*.xml',
                          '*/android/build/gate-runs/**/TEST-*.xml')  # tools/gate/run-android.sh
        for p in glob.glob(os.path.join(ROOT, pattern), recursive=True) if now - os.path.getmtime(p) < DAYS * 86400]
print(f'{len(xmls)} android connected xmls', file=sys.stderr)
for p in xmls:
    wt = os.path.relpath(p, ROOT).split('/')[0]
    base = os.path.basename(p)
    # run-android.sh writes TEST-<Class>-<Device>.xml: the device is the last part (a class may be called
    # PhoneSomethingTest). Gradle's connected results name the AVD: TEST-Inkstead_Tablet(AVD) - 15-_app-.xml.
    tail = re.search(r'-(Tablet|Phone)\.xml$', base)
    avd = re.search(r'Inkstead_(Tablet|Phone)', base)
    dev = tail.group(1) if tail else (avd.group(1) if avd else base)
    core = bool(glob.glob(os.path.join(ROOT, wt, 'android/app/src/main/jniLibs/*/*.so'))) or \
        bool(glob.glob(os.path.join(ROOT, wt, 'android/app/build/intermediates/merged_native_libs/debug/**/libinkstead_ffi.so'), recursive=True))
    try:
        root = ET.parse(p).getroot()
    except ET.ParseError:
        continue
    ts = os.path.getmtime(p)
    stamp = root.get('timestamp')
    if stamp:
        try:
            ts = datetime.datetime.fromisoformat(stamp).timestamp()
        except ValueError:
            pass
    for tc in root.iter('testcase'):
        cls = tc.get('classname', '').split('.')[-1]
        failed = tc.find('failure') is not None or tc.find('error') is not None
        skipped = tc.find('skipped') is not None
        note('android', dev, cls, tc.get('name'), 'Skipped' if skipped else ('Failed' if failed else 'Passed'), ts, wt, core)

json.dump(sorted(latest.values(), key=lambda r: (r['platform'], r['device'], r['cls'], r['method'])),
          open(OUT, 'w'), indent=1)
print(f'{len(latest)} test results -> {OUT}', file=sys.stderr)
