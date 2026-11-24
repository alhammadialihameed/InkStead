#!/usr/bin/env python3
"""Records one device run in the repo, so its evidence is committed and never depends on a build folder.

    record.py <run folder> [--out DIR] [--commit SHA]

<run folder> (or one .xcresult bundle) is where tools/gate/run-ios.sh, run-android.sh or run-harmony.sh wrote the
run: apple/build/gate-runs/<device>/ (one .xcresult per class), android/build/gate-runs/<device>/
(TEST-<Class>-<Device>.xml) or harmony/build/gate-runs/<device>/ (TEST-<Class>-Harmony<Device>.xml). Retries live
elsewhere and are not read: a pass on a retry is flaky, not green.

Writes docs/spec/tools/evidence/<date>-<device>-<commit>.json (<date>-Harmony<device>-... for HarmonyOS): the platform, device, commit and whether the
real core was in the app, then one line per test: class, method, result and when it ran. Recording the same
run again (a class rerun) keeps each test's newest result. Each result gets the commit and core of the runner
start it belongs to (sessions.jsonl in the run folder, one line per start), so a --retry-failed in an older
folder keeps the old results under their own commit. A result from before any known start gets --commit or
the worktree's commit at that time (its reflog), and an unknown core (null)."""
import argparse, datetime, glob, json, os, re, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import results  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_OUT = os.path.join(HERE, '..', '..', 'docs', 'spec', 'tools', 'evidence')


def head(folder, at=None):
    """The worktree's commit at time `at` (from its reflog: a run recorded later, after the worktree moved on,
    still gets the commit it ran on), or now."""
    try:
        if at is not None:
            log = subprocess.run(['git', '-C', folder, 'reflog', '--date=unix', '--format=%h %gd'],
                                 capture_output=True, text=True, check=True).stdout.split('\n')
            for line in log:  # newest first: "<sha> HEAD@{<unix>}"
                parts = line.split(' ')
                if len(parts) == 2 and parts[1].startswith('HEAD@{'):
                    if int(parts[1][6:-1]) <= at:
                        return subprocess.run(['git', '-C', folder, 'rev-parse', '--short=8', parts[0]],
                                              capture_output=True, text=True, check=True).stdout.strip()
        return subprocess.run(['git', '-C', folder, 'rev-parse', '--short=8', 'HEAD'], capture_output=True,
                              text=True, check=True).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError, ValueError):
        return 'unknown'


def collect(folder):
    """{(platform, device): [(class, method, result, ts)]} of the run in `folder`."""
    out = {}
    bundles = [folder] if folder.endswith('.xcresult') else sorted(glob.glob(os.path.join(folder, '*.xcresult')))
    for p in bundles:
        try:
            ts, devices, found = results.apple_bundle(p)
        except Exception as e:  # a bundle still being written, or an old format
            print('skip', p, e, file=sys.stderr)
            continue
        for d in devices:
            out.setdefault(('apple', d), []).extend((c, m, r, ts) for c, m, r in found)
    for p in sorted(glob.glob(os.path.join(folder, 'TEST-*.xml'))):
        parsed = results.android_xml(p)
        if parsed is None:
            continue
        device, ts, found = parsed
        # run-harmony.sh names its files TEST-<Class>-Harmony<Device>.xml (hypium2junit.py).
        harmony = re.search(r'-Harmony(Tablet|Phone)\.xml$', os.path.basename(p))
        platform, device = ('harmony', harmony.group(1)) if harmony else ('android', device)
        out.setdefault((platform, device), []).extend((c, m, r, ts) for c, m, r in found)
    return out


def write(path, meta, tests):
    """The record as JSON with one test per line, sorted, so a rerun's diff shows only what changed."""
    lines = [json.dumps([c, m, r, int(ts)]) for (c, m), (r, ts) in sorted(tests.items())]
    with open(path, 'w') as f:
        f.write('{\n')
        for k in ('platform', 'device', 'commit', 'core'):
            f.write(f' {json.dumps(k)}: {json.dumps(meta[k])},\n')
        f.write(' "tests": [\n  ' + ',\n  '.join(lines) + '\n ]\n}\n')


def sessions(folder):
    """The runner's starts in this folder, oldest first: (started, commit, core). sessions.jsonl has one line
    per start; run.json (written once by earlier runners) counts as a start before everything."""
    out = []
    path = os.path.join(folder, 'sessions.jsonl')
    if os.path.exists(path):
        for line in open(path):
            if line.strip():
                s = json.loads(line)
                out.append((s.get('started', 0), s['commit'], s.get('core')))
    legacy = os.path.join(folder, 'run.json')
    if os.path.exists(legacy):
        r = json.load(open(legacy))
        out.append((0, r['commit'], r.get('core')))
    return sorted(out)


def main():
    a = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    a.add_argument('folder')
    a.add_argument('--out', default=DEFAULT_OUT)
    a.add_argument('--commit', help='the commit of results from before the first session the folder knows')
    args = a.parse_args()
    folder = os.path.abspath(args.folder)
    known = sessions(folder)
    os.makedirs(args.out, exist_ok=True)

    def made_with(ts):
        """(commit, core) of the session a result at `ts` belongs to: the last one started before it. A folder
        reused by --retry-failed keeps the old results under the commit they ran on."""
        before = [s for s in known if s[0] <= ts]
        if before:
            return before[-1][1], before[-1][2]
        return args.commit or head(folder, at=ts), None

    groups = {}
    for (platform, device), found in collect(folder).items():
        for c, m, r, ts in found:
            commit, core = made_with(ts)
            groups.setdefault((platform, device, commit, core), []).append((c, m, r, ts))
    for (platform, device, commit, core), found in groups.items():
        day = datetime.datetime.fromtimestamp(min(f[3] for f in found)).strftime('%Y-%m-%d')
        # HarmonyOS runs on the same day and commit as an Android one keep a file of their own.
        name = ('Harmony' if platform == 'harmony' else '') + device
        path = os.path.join(args.out, f'{day}-{name}-{commit}.json')
        tests = {}
        if os.path.exists(path):
            for c, m, r, ts in json.load(open(path))['tests']:
                tests[(c, m)] = (r, ts)
        for c, m, r, ts in found:
            if (c, m) not in tests or ts >= tests[(c, m)][1]:
                tests[(c, m)] = (r, ts)
        write(path, dict(platform=platform, device=device, commit=commit, core=core), tests)
        print(f'{len(tests)} tests -> {os.path.relpath(path)}', file=sys.stderr)
    if not groups:
        print(f'no results in {folder}', file=sys.stderr)


if __name__ == '__main__':
    main()
