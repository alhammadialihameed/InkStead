#!/usr/bin/env python3
"""Collect test-run evidence on this Mac: Apple xcresult bundles and Android connected-test XMLs
in the worktrees under ~/Documents/Inkstead/* and wherever else runs were made. Writes evidence.json:
for each (platform, device, Class, method) the latest run: result, date, worktree, and whether that
worktree had the real core linked.

    evidence.py [OUT] [--root DIR]...

Places to look, each a folder of worktrees or one worktree: ~/Documents/Inkstead (GATE_ROOT replaces it;
the tests use that), every folder in GATE_ROOTS (separated by ':') and every --root. A worktree outside
the first place is named by its path (~ for the home folder), so two worktrees called wt-main never mix."""
import argparse, glob, json, os, re, subprocess, sys, datetime, xml.etree.ElementTree as ET

ROOT = os.environ.get('GATE_ROOT') or os.path.expanduser('~/Documents/Inkstead')
args = argparse.ArgumentParser(description=__doc__.split('\n')[0])
args.add_argument('out', nargs='?', default='evidence.json')
args.add_argument('--root', action='append', default=[], help='a folder of worktrees, or one worktree')
args = args.parse_args()
OUT = args.out
# Where run-ios.sh and run-android.sh write, inside a worktree; and Gradle's own connected results.
APPLE_BUNDLES = ('apple/**/*.xcresult', 'build/gate-runs/**/*.xcresult')
ANDROID_XMLS = ('android/app/build/outputs/androidTest-results/**/TEST-*.xml',
                'android/build/gate-runs/**/TEST-*.xml')


def is_worktree(d):
    return os.path.isdir(os.path.join(d, 'apple')) or os.path.isdir(os.path.join(d, 'android')) or \
        os.path.isdir(os.path.join(d, 'build', 'gate-runs'))


def worktrees():
    """(path, name) of every worktree to look in, each once."""
    roots = [ROOT] + [r for r in os.environ.get('GATE_ROOTS', '').split(os.pathsep) if r] + args.root
    seen, out = set(), []
    for root in roots:
        root = os.path.abspath(os.path.expanduser(root))
        found = [root] if is_worktree(root) else \
            [d for d in sorted(glob.glob(os.path.join(root, '*'))) if os.path.isdir(d) and is_worktree(d)]
        for d in found:
            real = os.path.realpath(d)
            if real in seen:
                continue
            seen.add(real)
            if os.path.dirname(real) == os.path.realpath(ROOT):
                name = os.path.basename(real)
            else:
                home = os.path.realpath(os.path.expanduser('~'))
                name = '~' + real[len(home):] if real.startswith(home + os.sep) else real
            out.append((d, name))
    return out


WORKTREES = worktrees()
print(f'{len(WORKTREES)} worktree{"" if len(WORKTREES) == 1 else "s"}', file=sys.stderr)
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


def apple_core(path):
    return bool(glob.glob(os.path.join(path, 'apple/Frameworks/*.xcframework')))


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


def found(patterns):
    """(file, worktree path, worktree name) for each file the patterns match, made in the last DAYS."""
    out = {}
    for path, name in WORKTREES:
        for pattern in patterns:
            for p in glob.glob(os.path.join(path, pattern), recursive=True):
                # A bundle's own folders can match too; keep the outermost.
                if '.xcresult/' in p or now - os.path.getmtime(p) >= DAYS * 86400:
                    continue
                out.setdefault(os.path.realpath(p), (p, path, name))
    return sorted(out.values())


bundles = found(APPLE_BUNDLES)
print(f'{len(bundles)} xcresult bundles', file=sys.stderr)
for p, path, wt in bundles:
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
    core = apple_core(path)
    for n in t.get('testNodes', []):
        for cls, method, result in walk(n):
            for d in devs:
                note('apple', device_kind(d), cls, method, result, ts, wt, core)

xmls = found(ANDROID_XMLS)
print(f'{len(xmls)} android connected xmls', file=sys.stderr)
for p, path, wt in xmls:
    base = os.path.basename(p)
    # run-android.sh writes TEST-<Class>-<Device>.xml: the device is the last part (a class may be called
    # PhoneSomethingTest). Gradle's connected results name the AVD: TEST-Inkstead_Tablet(AVD) - 15-_app-.xml.
    tail = re.search(r'-(Tablet|Phone)\.xml$', base)
    avd = re.search(r'Inkstead_(Tablet|Phone)', base)
    dev = tail.group(1) if tail else (avd.group(1) if avd else base)
    core = bool(glob.glob(os.path.join(path, 'android/app/src/main/jniLibs/*/*.so'))) or \
        bool(glob.glob(os.path.join(path, 'android/app/build/intermediates/merged_native_libs/debug/**/libinkstead_ffi.so'), recursive=True))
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
