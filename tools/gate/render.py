#!/usr/bin/env python3
"""Renders docs/spec/tools/gate.md from inventory.json (see inventory.py).
Usage: render.py <inventory.json> <out.md> <main-commit> <date> [--previous gate.md] [--keep COL,COL]
                 [--runs runs.json] [--flaky flaky.txt]
--previous: an earlier gate.md. Its green cells stand where this run has only weaker evidence (their
            records were cleaned up since; marked †).
--keep:     columns taken from --previous as they are, for a run that did not measure them (a device
            run has no cargo, JVM or HarmonyOS results): Core, Android JVM, HarmonyOS.
--runs:     also write the run lists ("Runs still needed") as JSON for tools/gate/run-ios.sh and
            run-android.sh.
--flaky:    tests known to be flaky (one `Class.method` per line, # comments), marked ⚠️ in their cells.
--devices:  docs/perf/device-checks.md: its Results table's `good` / `not good` rows go into the cells of the
            gate rules they name, for that device (a 📱 cell becomes ✅ or ❌; a cell with tests gets 📱✅)."""
import json, os, re, sys
from collections import OrderedDict

args = sys.argv[1:]
opts = {}
for flag in ('--previous', '--keep', '--runs', '--flaky', '--devices'):
    if flag in args:
        i = args.index(flag)
        opts[flag] = args[i + 1]
        del args[i:i + 2]
inv = json.load(open(args[0]))
out_path, commit, today = args[1], args[2], args[3]
if len(args) > 4:  # the old fifth argument
    opts.setdefault('--previous', args[4])
KEEP_AS_IS = set(filter(None, opts.get('--keep', '').split(',')))
FLAKY = set()
if opts.get('--flaky') and os.path.exists(opts['--flaky']):
    for line in open(opts['--flaky']):
        line = line.split('  #', 1)[0].strip()
        if line.startswith('#') or not line:
            continue
        # `Class.method`, `Target/Class/method`, `org.pkg.Class.method` or `org.pkg.Class#method`: the last two.
        parts = [p for p in re.split(r'[./#]', line) if p]
        if len(parts) >= 2:
            FLAKY.add(f'{parts[-2]}.{parts[-1]}')
previous = {}
if opts.get('--previous') and os.path.exists(opts['--previous']):
    tool = None
    for line in open(opts['--previous']):
        m = re.match(r'^## (.+?) \(\[', line)
        if m:
            tool = m.group(1)
        elif tool and line.startswith('| ') and not line.startswith(('| Behaviour', '| Tool')):
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            previous[(tool, cells[0])] = cells
DEVICE_COL = {'iPad': 'iPad', 'iPhone': 'iPhone', 'Android tablet': 'Android tablet', 'Android phone': 'Android phone',
              'HarmonyOS': 'HarmonyOS'}
device_results = {}  # (spec, T, column) -> (result, date)
if opts.get('--devices') and os.path.exists(opts['--devices']):
    text = open(opts['--devices']).read()
    if '## Results' in text:
        for line in text.split('## Results', 1)[1].splitlines():
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if not line.startswith('| ') or len(cells) < 5 or cells[0] in ('Step',) or cells[0].startswith('---'):
                continue
            step, device, gate, result, date = cells[:5]
            if result.lower() not in ('good', 'not good') or device not in DEVICE_COL:
                continue
            for rule in filter(None, (g.strip() for g in gate.split(','))):
                spec_t = rule.split()
                if len(spec_t) == 2:
                    key = (spec_t[0], spec_t[1], DEVICE_COL[device])
                    old = device_results.get(key)
                    # The worse result wins when two steps check one rule on one device.
                    if old is None or (old[0] == 'good' and result.lower() == 'not good') or (old[0] == result.lower() and date > old[1]):
                        device_results[key] = (result.lower(), date)
COLS = ['Behaviour', 'Core', 'iPad', 'iPhone', 'Android JVM', 'Android tablet', 'Android phone', 'HarmonyOS']


def on_device(r, col, cell):
    """The device check's result for this rule and device (docs/perf/device-checks.md), if there is one."""
    res = device_results.get((r['spec'], tnum(r['behaviour']), col))
    if not res:
        return cell
    result, date = res
    when = fmt_date(date) if re.match(r'\d{4}-\d{2}-\d{2}$', date) else date
    if cell.startswith('📱'):
        return f'✅ {when} · device check' if result == 'good' else f'❌ {when} · device check'
    return f"{cell} · 📱{'✅' if result == 'good' else '❌'} {when}"


def keep(tool, beh, col, cell):
    old = previous.get((tool, beh))
    if not old or len(old) != len(COLS):
        return cell
    was = old[COLS.index(col)]
    if col in KEEP_AS_IS:
        return was
    # A green cell from before stands only where this run has weaker evidence: never over a failure.
    if was.startswith('✅') and not cell.startswith(('✅', '❌')):
        if '†' in was:
            return was
        return was.replace(' · ', '† · ', 1) if ' · ' in was else was + '†'
    return cell

# Rows whose app columns hold no test, by what they need. Everything else without an app test and
# with core tests is "core": the apps call the core for it and draw what it returns.
KIND = {
    ('pen.md', 'T1'): 'device', ('pen.md', 'T2'): 'device', ('highlighter.md', 'T7'): 'device',
    ('lasso.md', 'T7'): 'device', ('table.md', 'T9'): 'device', ('laser.md', 'T4'): 'device',
    ('watercolor.md', 'T3'): 'device', ('watercolor.md', 'T6'): 'device', ('held-finger.md', 'T8'): 'device',
    ('held-finger.md', 'T6'): 'device', ('laser.md', 'T6'): 'later', ('text.md', 'T7'): 'later',
    ('table.md', 'T1'): 'later', ('table.md', 'T5'): 'later', ('watercolor.md', 'T7'): 'gap',
    ('formula.md', 'T7'): 'core+sim', ('held-finger.md', 'T5'): 'core',
}
KIND_TEXT = {
    'core': '◽ core', 'device': '📱 device', 'later': '⏳ later', 'gap': '❌ gap', 'core+sim': '◽ core, 🖥 sim',
}
SHORT = {'stub': 'stub', 'core': 'core', 'app': 'app', 'logic': 'logic', 'jvm': 'JVM', 'instrumented': 'app'}


def tnum(beh):
    m = re.match(r'(T\d+)', beh)
    return m.group(1) if m else beh


def fmt_date(d):
    months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
    y, m, dd = d.split('-')
    return f'{int(dd)} {months[int(m) - 1]}'


def backing(found):
    kinds = sorted({SHORT[f[3]] for f in found})
    return '/'.join(kinds)


def runs_on(r, device):
    """The row's Apple tests that run on `device`: a UI test that skips on it does not count."""
    other = 'phone' if device == 'iPad' else 'pad'
    return [f for f in r['apple']['found'] if r['apple'].get('only', {}).get(f'{f[0]}.{f[1]}') != other]


def verdict(runs, n, suffix):
    """The cell for `n` tests of which `runs` (result, date) have a latest run: ❌ when one failed, ✅ only for
    tests that passed (a skipped test is not green), else 🟡 with the skips."""
    failed = [x for x in runs if x[0] in ('Failed', 'Error')]
    passed = [x for x in runs if x[0] == 'Passed']
    skipped = len(runs) - len(failed) - len(passed)
    last = fmt_date(max(x[1] for x in runs))
    if failed:
        return f'❌ failed {last} · {suffix}'
    note = f' ({skipped} skipped)' if skipped else ''
    if passed:
        mark = '✅' if len(passed) == n else f'✅ {len(passed)}/{n}'
        return f'{mark} {last}{note} · {suffix}'
    return f'🟡 {skipped} skipped {last} · {suffix}'


def apple_cell(r, device):
    a = r['apple']
    kind = KIND.get((r['spec'], tnum(r['behaviour'])))
    if not a['found']:
        if kind:
            return KIND_TEXT[kind]
        return '◽ core' if r['core']['found'] else '❌ gap'
    mine = runs_on(r, device)
    if not mine:
        return '— iPad only' if device == 'iPhone' else '— iPhone only'
    names = {f'{f[0]}.{f[1]}' for f in mine}
    runs = [v[device] for k, v in a['per_test'].items() if k in names and device in v]
    n = len(mine)
    b = backing(mine)
    if runs:
        return verdict(runs, n, b) + flaky_mark(r, "apple", device)
    if device == 'iPad' and a['prs']:
        num, date = a['prs'][-1]
        return f'📝 #{num} {fmt_date(date)} · {b}'
    return f'🟡 {n} not run · {b}'


def flaky_mark(r, platform, device=None):
    names = set()
    if platform == 'apple':
        names = {f'{f[0]}.{f[1]}' for f in (runs_on(r, device) if device else r['apple']['found'])}
    else:
        names = {f'{f[0]}.{f[1]}' for f in r['android']['found'] if f[2] == 'instrumented'}
    hit = names & FLAKY
    return f' ⚠️ {len(hit)} flaky' if hit else ''


def android_jvm_cell(r):
    d = r['android']
    jvm = d['jvm']
    if not jvm:
        return '—'
    b = '/'.join(sorted({SHORT[f[3]] for f in d['found'] if f[2] == 'jvm'}))
    bad = [k for k, v in jvm.items() if v in ('Failed', 'Error')]
    passed = [k for k, v in jvm.items() if v == 'Passed']
    if bad:
        return f'❌ {len(bad)} not green'
    if not passed:
        return f'🟡 {len(jvm)} not run · {b}'
    rest = len(jvm) - len(passed)
    mark = '✅' if not rest else f'✅ {len(passed)}/{len(jvm)}'
    return f'{mark} {fmt_date(today)} · {b}'


def android_emu_cell(r, device):
    d = r['android']
    kind = KIND.get((r['spec'], tnum(r['behaviour'])))
    if not d['found']:
        if kind:
            return KIND_TEXT[kind]
        return '◽ core' if r['core']['found'] else '❌ gap'
    inst = d['instrumented']
    if not inst:
        return '— (JVM only)'
    runs = [v[device] for v in inst.values() if device in v]
    if runs:
        return verdict(runs, len(inst), 'app') + flaky_mark(r, "android")
    if device == 'Tablet' and d['prs']:
        num, date = d['prs'][-1]
        return f'📝 #{num} {fmt_date(date)} · app'
    return f'🟡 {len(inst)} not run · app'


def core_cell(r):
    c = r['core']
    if not c['found']:
        return '—'
    ok = [f for f, v in c['ran'].items() if v == 'ok']
    ign = [f for f, v in c['ran'].items() if v == 'ignored']
    bad = [f for f, v in c['ran'].items() if v == 'FAILED']
    if bad:
        return f'❌ {len(bad)} failed'
    # ✅ only for tests the cargo log shows ran; a release-only (ignored) test counts as run.
    ran = len(ok) + len(ign)
    n = len(c['found'])
    if not ran:
        return f'🟡 {n} not run'
    txt = f'✅ {n} {fmt_date(today)}' if ran == n else f'✅ {ran}/{n} {fmt_date(today)}'
    if ign:
        txt += f' ({len(ign)} release-only)'
    return txt


def harmony_cell(r):
    h = r['harmony']
    if not h['found']:
        return '—'
    bad = [k for k, v in h['ran'].items() if v not in ('Success', 'not run')]
    run = [k for k, v in h['ran'].items() if v == 'Success']
    if bad:
        return f'❌ {len(bad)} failed'
    if run:
        return f'✅ {len(run)} {fmt_date(today)} · local'
    return f'🟡 {len(h["found"])} not run'


tools = OrderedDict()
for r in inv:
    tools.setdefault((r['tool'], r['spec']), []).append(r)

L = []
w = L.append
w('# Phase 2 gate: every tool, every platform')
w('')
w('The ROADMAP gate for Phase 2: *green on iPad, iPhone and Android, the tool feedback closed with evidence*. This file')
w('lists, per tool behaviour of [the tool specs](README.md), which test proves it on each platform, what that test runs')
w('against, and the latest green run there is evidence of. HarmonyOS is listed but is not part of this gate (see')
w('[README.md](README.md): its screens need a device); its column shows the local ArkTS tests.')
w('')
w(f'Audited on {fmt_date(today)} 2026 against main `{commit}`. The tables come from `tools/gate/` (see the end of this')
w('file): it reads the test tables of the specs, finds each named test in the code, and looks up its runs.')
w('')
w('## How to read a cell')
w('')
w('- **✅ date**: the latest run of every test in the cell was green on that date. `✅ 2/3` means some of the')
w('  tests in the cell have a green run and the rest none.')
w('- **✅† date**: green in this audit\'s first read on 24 Nov; the run\'s record was cleaned up from this Mac since')
w('  (old simulator results, 01:22 that night), so it is kept from that read.')
w('- **📝 #PR date**: no run kept on this Mac; the merged PR\'s description says the test ran: it names the test')
w('  on a line or under a heading that says it passed, outside a "still to run" list. Weaker evidence than ✅.')
w('- **🟡 n not run**: the tests exist and compile, but there is no evidence of a run on that platform.')
w('- **◽ core**: the behaviour is the core\'s; the apps call the core and draw what it returns, so the core test')
w('  covers it. **🖥 sim** adds a simulator check of how the app shows it.')
w('- **📱 device**: needs a real Pencil, pen, palm or frame timing on hardware: the steps of')
w('  [device-checks.md](../../perf/device-checks.md). Its results show here as **✅ date · device check** (or ❌), and')
w('  as **📱✅ date** after a cell whose tests already ran.')
w('- **⏳ later**: waits for another phase (new controls after the design system #308–#341, Phase 3 screenshot')
w('  comparison, Phase 4 collaboration).')
w('- **❌ gap**: no test where there should be one.')
w('')
w('What a test runs against: **core**: the Rust core, `cargo test`; **app**: the running app (XCUITest, or an')
w('Android instrumented test), with the core linked; **stub**: an app unit test on the in-memory stub core;')
w('**core** in an Apple column: an app unit test that calls the linked core; **logic**: app code alone; **JVM**:')
w('an Android unit test on the stub. iPad and iPhone run the same Apple suites; a run on one is no run on the other.')
w('A UI test that skips itself on one device (most editor UI tests are iPad-only, `XCTSkipUnless(... == .pad)`) does not')
w('count there: **— iPad only** means the row has only such tests, so on the iPhone it rests on the unit tests of other')
w('rows and on the phone\'s own UI tests.')
w('')

# summary
w('## Summary')
w('')
w('| Tool | Behaviours | Core ✅ | iPad ✅ or 📝 | iPhone ✅ | Android JVM ✅ | Android tablet ✅ or 📝 | Gaps |')
w('|---|---|---|---|---|---|---|---|')
for (tool, spec), rs in tools.items():
    n = len(rs)
    def green(cell, also=()):
        return cell.startswith(('✅',) + tuple(also)) and '📱❌' not in cell
    core = sum(1 for r in rs if green(keep(tool, r['behaviour'], 'Core', core_cell(r))))
    ipad = sum(1 for r in rs if green(on_device(r, 'iPad', keep(tool, r['behaviour'], 'iPad', apple_cell(r, 'iPad'))), ('📝',)))
    iphone = sum(1 for r in rs if green(on_device(r, 'iPhone', keep(tool, r['behaviour'], 'iPhone', apple_cell(r, 'iPhone')))))
    jvm = sum(1 for r in rs if green(keep(tool, r['behaviour'], 'Android JVM', android_jvm_cell(r))))
    tab = sum(1 for r in rs if green(on_device(r, 'Android tablet', keep(tool, r['behaviour'], 'Android tablet', android_emu_cell(r, 'Tablet'))), ('📝',)))
    gaps = sum(1 for r in rs if '❌' in apple_cell(r, 'iPad') or '❌' in android_emu_cell(r, 'Tablet'))
    w(f'| [{tool}]({spec}) | {n} | {core} | {ipad} | {iphone} | {jvm} | {tab} | {gaps or ""} |')
w('')

for (tool, spec), rs in tools.items():
    w(f'## {tool} ([{spec}]({spec}))')
    w('')
    w('| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |')
    w('|---|---|---|---|---|---|---|---|')
    for r in rs:
        k = lambda col, cell: on_device(r, col, keep(tool, r['behaviour'], col, cell))
        w(f"| {r['behaviour']} | {k('Core', core_cell(r))} | {k('iPad', apple_cell(r, 'iPad'))} | "
          f"{k('iPhone', apple_cell(r, 'iPhone'))} | {k('Android JVM', android_jvm_cell(r))} | "
          f"{k('Android tablet', android_emu_cell(r, 'Tablet'))} | {k('Android phone', android_emu_cell(r, 'Phone'))} | "
          f"{k('HarmonyOS', harmony_cell(r))} |")
    w('')

# runs still needed
apple_classes = {'iPad': OrderedDict(), 'iPhone': OrderedDict()}
android_classes = {'Tablet': OrderedDict(), 'Phone': OrderedDict()}
android_fqn = {}
for r in inv:
    for (c, m, kind, b) in r['apple']['found']:
        for dev in ('iPad', 'iPhone'):
            if r['apple'].get('only', {}).get(f'{c}.{m}') == ('phone' if dev == 'iPad' else 'pad'):
                continue  # skips on this device
            ran = r['apple']['per_test'].get(f'{c}.{m}', {}).get(dev)
            if not ran or ran[0] != 'Passed':
                apple_classes[dev].setdefault((c, kind), set()).add(m)
    for (c, m, kind, b) in r['android']['found']:
        if kind != 'instrumented':
            continue
        for dev in ('Tablet', 'Phone'):
            ran = r['android']['instrumented'].get(f'{c}.{m}', {}).get(dev)
            if not ran or ran[0] != 'Passed':
                android_classes[dev].setdefault(c, set()).add(m)
                android_fqn[c] = r['android'].get('fqn', {}).get(c, c)
w('## Runs still needed')
w('')
w('Simulator and emulator runs that would turn the 🟡 and 📝 cells green. Run whole classes; the counts are the tests')
w('the specs name.')
w('')
for dev, label in (('iPad', 'iPad simulator (iPad Air 11-inch)'), ('iPhone', 'iPhone simulator')):
    unit = [(c, len(ms)) for (c, k), ms in apple_classes[dev].items() if k == 'unit']
    ui = [(c, len(ms)) for (c, k), ms in apple_classes[dev].items() if k == 'ui']
    w(f'**{label}**, `xcodebuild test -scheme Inkstead` with the core linked:')
    w('')
    w('- `InksteadTests`: ' + ', '.join(f'`{c}` ({n})' for c, n in sorted(unit)))
    if ui:
        w('- `InksteadUITests`: ' + ', '.join(f'`{c}` ({n})' for c, n in sorted(ui)))
    w('')
for dev, label in (('Tablet', 'Android tablet emulator (`Inkstead_Tablet`)'), ('Phone', 'Android phone emulator (`Inkstead_Phone`)')):
    w(f'**{label}**, `connectedDebugAndroidTest` with the native core:')
    w('')
    w('- ' + ', '.join(f'`{c}` ({len(ms)})' for c, ms in sorted(android_classes[dev].items())))
    w('')
w('`tools/gate/run-ios.sh ipad|iphone` and `tools/gate/run-android.sh tablet|phone` run exactly these lists on the one')
w('booted simulator or emulator, resumably, and remake this file (see "How this file is made").')
w('')
if opts.get('--runs'):
    runs = {dev: {'InksteadTests': sorted(c for (c, k) in apple_classes[dev] if k == 'unit'),
                  'InksteadUITests': sorted(c for (c, k) in apple_classes[dev] if k == 'ui')}
            for dev in ('iPad', 'iPhone')}
    runs.update({dev: sorted(android_fqn[c] for c in android_classes[dev]) for dev in ('Tablet', 'Phone')})
    with open(opts['--runs'], 'w') as f:
        json.dump(runs, f, indent=1)
        f.write('\n')
w('**On a device** (the 📱 cells, with what each needs):')
w('')
for r in inv:
    kind = KIND.get((r['spec'], tnum(r['behaviour'])))
    if kind == 'device' and r['todo']:
        w(f"- {r['tool']} {r['behaviour']}: {r['todo']}")
    elif kind == 'device':
        w(f"- {r['tool']} {r['behaviour']}")
w('')
w('**Still a gap after this audit** (the ❌ cells):')
w('')
gaps = 0
for r in inv:
    cells = {'iPad': apple_cell(r, 'iPad'), 'Android': android_emu_cell(r, 'Tablet')}
    bad = [k for k, v in cells.items() if '❌' in v]
    if bad:
        gaps += 1
        w(f"- {r['tool']} {r['behaviour']}: {', '.join(bad)}")
if not gaps:
    w('None: every behaviour has a test on iPad and Android, or is the core\'s, a device check or a later phase.')
w('')
w('## How this file is made')
w('')
w('**After a device run** the runner scripts do it themselves. In a device window, with only that simulator or emulator')
w('running (the scripts refuse otherwise):')
w('')
w('```bash')
w('tools/gate/run-ios.sh ipad        # or iphone; --plan shows the list, --no-build reuses the last build')
w('tools/gate/run-android.sh tablet  # or phone')
w('```')
w('')
w('Each runs one test class at a time from `tools/gate/runs.json` (the lists above), keeps each finished class, so a')
w('run that stops halfway goes on where it stopped (`--fresh` starts over), retries a failed test once and lists those')
w('that pass then in `flaky-found.txt` (confirmed ones go in `tools/gate/flaky.txt`, marked ⚠️ here), prints the time')
w('per class and list, writes the run\'s results to `docs/spec/tools/evidence/` (`tools/gate/record.py`) and ends with')
w('`tools/gate/regen.sh`. That remakes this file from all the committed runs and any newer local ones, and keeps the')
w('Core, Android JVM and HarmonyOS columns as they were. Commit `docs/spec/tools/evidence/`, `docs/spec/tools/gate.md`')
w('and `tools/gate/runs.json`.')
w('')
w('**After test or spec changes**, the whole file (from the repo root; the JSON files are scratch):')
w('')
w('```bash')
w('gh pr list --state merged --limit 400 --json number,title,body,mergedAt > prs.json')
w('python3 tools/gate/evidence.py evidence.json')
w('python3 tools/gate/inventory.py . evidence.json prs.json <cargo-test-log> android/app/build/test-results/testDebugUnitTest '
  'harmony/entry/.test/default/intermediates/test/coverage_data/test_result.txt inventory.json')
w('python3 tools/gate/render.py inventory.json docs/spec/tools/gate.md "$(git rev-parse --short HEAD)" "$(date +%F)" '
  '--previous <the committed gate.md> --runs tools/gate/runs.json --flaky tools/gate/flaky.txt --devices docs/perf/device-checks.md')
w('```')
w('')
w('`evidence.py` reads the committed runs in `docs/spec/tools/evidence/` (one file per run and device: commit, then')
w('each test\'s result and time), then the xcresult bundles and Android test results of the last 30 days in the')
w('worktrees under `~/Documents/Inkstead/*` and in `GATE_ROOTS`, the newest result per test winning; a retry never')
w('counts. A run made elsewhere is added with `tools/gate/record.py <its gate-runs/device folder>`. `inventory.py`')
w('reads each spec\'s Tests table, finds every')
w('named test in the code, and joins the runs; `render.py` writes this file. The `KIND` table in `render.py` says which')
w('rows wait for a device or a later phase.')
open(out_path, 'w').write('\n'.join(L) + '\n')
print('wrote', out_path, len(L), 'lines')
