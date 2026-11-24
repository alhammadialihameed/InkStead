#!/usr/bin/env python3
"""Renders docs/spec/tools/gate.md from inventory.json (see inventory.py).
Usage: render.py <inventory.json> <out.md> <main-commit> <date>"""
import json, re, sys
from collections import OrderedDict

inv = json.load(open(sys.argv[1]))
out_path, commit, today = sys.argv[2], sys.argv[3], sys.argv[4]
# An earlier gate.md: its green cells stand where this run has only weaker evidence (their records were
# cleaned up since). Marked with †.
previous = {}
if len(sys.argv) > 5:
    tool = None
    for line in open(sys.argv[5]):
        m = re.match(r'^## (.+?) \(\[', line)
        if m:
            tool = m.group(1)
        elif tool and line.startswith('| T'):
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            previous[(tool, cells[0])] = cells
COLS = ['Behaviour', 'Core', 'iPad', 'iPhone', 'Android JVM', 'Android tablet', 'Android phone', 'HarmonyOS']


def keep(tool, beh, col, cell):
    old = previous.get((tool, beh))
    if not old or len(old) != len(COLS):
        return cell
    was = old[COLS.index(col)]
    if was.startswith('✅') and not cell.startswith('✅'):
        # Already carried over in the previous file: it keeps its one mark.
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
        failed = [x for x in runs if x[0] == 'Failed']
        last = max(x[1] for x in runs)
        mark = '❌ failed' if failed else ('✅' if len(runs) == n else f'✅ {len(runs)}/{n}')
        return f'{mark} {fmt_date(last)} · {b}'
    if device == 'iPad' and a['prs']:
        num, date = a['prs'][-1]
        return f'📝 #{num} {fmt_date(date)} · {b}'
    return f'🟡 {n} not run · {b}'


def android_jvm_cell(r):
    d = r['android']
    jvm = d['jvm']
    if not jvm:
        return '—'
    bad = [k for k, v in jvm.items() if v != 'Passed']
    b = '/'.join(sorted({SHORT[f[3]] for f in d['found'] if f[2] == 'jvm'}))
    if bad:
        return f'❌ {len(bad)} not green'
    return f'✅ {len(jvm)} {fmt_date(today)} · {b}'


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
        failed = [x for x in runs if x[0] == 'Failed']
        last = max(x[1] for x in runs)
        mark = '❌ failed' if failed else ('✅' if len(runs) == len(inst) else f'✅ {len(runs)}/{len(inst)}')
        return f'{mark} {fmt_date(last)} · app'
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
    txt = f'✅ {len(c["found"])} {fmt_date(today)}'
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
w('- **📝 #PR date**: no run kept on this Mac; the merged PR says the test ran (its description names it). Treat it as')
w('  weaker evidence than ✅.')
w('- **🟡 n not run**: the tests exist and compile, but there is no evidence of a run on that platform.')
w('- **◽ core**: the behaviour is the core\'s; the apps call the core and draw what it returns, so the core test')
w('  covers it. **🖥 sim** adds a simulator check of how the app shows it.')
w('- **📱 device**: needs a real Pencil, pen, palm or frame timing on hardware (listed under "Before release").')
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
    core = sum(1 for r in rs if core_cell(r).startswith('✅'))
    ipad = sum(1 for r in rs if keep(tool, r['behaviour'], 'iPad', apple_cell(r, 'iPad')).startswith(('✅', '📝')))
    iphone = sum(1 for r in rs if keep(tool, r['behaviour'], 'iPhone', apple_cell(r, 'iPhone')).startswith('✅'))
    jvm = sum(1 for r in rs if android_jvm_cell(r).startswith('✅'))
    tab = sum(1 for r in rs if keep(tool, r['behaviour'], 'Android tablet', android_emu_cell(r, 'Tablet')).startswith(('✅', '📝')))
    gaps = sum(1 for r in rs if '❌' in apple_cell(r, 'iPad') or '❌' in android_emu_cell(r, 'Tablet'))
    w(f'| [{tool}]({spec}) | {n} | {core} | {ipad} | {iphone} | {jvm} | {tab} | {gaps or ""} |')
w('')

for (tool, spec), rs in tools.items():
    w(f'## {tool} ([{spec}]({spec}))')
    w('')
    w('| Behaviour | Core | iPad | iPhone | Android JVM | Android tablet | Android phone | HarmonyOS |')
    w('|---|---|---|---|---|---|---|---|')
    for r in rs:
        k = lambda col, cell: keep(tool, r['behaviour'], col, cell)
        w(f"| {r['behaviour']} | {core_cell(r)} | {k('iPad', apple_cell(r, 'iPad'))} | {k('iPhone', apple_cell(r, 'iPhone'))} | "
          f"{android_jvm_cell(r)} | {k('Android tablet', android_emu_cell(r, 'Tablet'))} | "
          f"{k('Android phone', android_emu_cell(r, 'Phone'))} | {harmony_cell(r)} |")
    w('')

# runs still needed
apple_classes = {'iPad': OrderedDict(), 'iPhone': OrderedDict()}
android_classes = {'Tablet': OrderedDict(), 'Phone': OrderedDict()}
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
w('Re-run after test runs or spec changes (from the repo root; the JSON files are scratch):')
w('')
w('```bash')
w('gh pr list --state merged --limit 400 --json number,title,body,mergedAt > prs.json')
w('python3 tools/gate/evidence.py evidence.json')
w('python3 tools/gate/inventory.py . evidence.json prs.json <cargo-test-log> android/app/build/test-results/testDebugUnitTest '
  'harmony/entry/.test/default/intermediates/test/coverage_data/test_result.txt inventory.json')
w('python3 tools/gate/render.py inventory.json docs/spec/tools/gate.md "$(git rev-parse --short HEAD)" "$(date +%F)" [previous-gate.md]')
w('```')
w('')
w('`evidence.py` reads the xcresult bundles and Android connected-test results kept under `~/Documents/Inkstead/*` on')
w('this Mac (30 days); `inventory.py` reads each spec\'s Tests table, finds every named test in the code, and joins the')
w('runs; `render.py` writes this file. The `KIND` table in `render.py` says which rows wait for a device or a later')
w('phase.')
open(out_path, 'w').write('\n'.join(L) + '\n')
print('wrote', out_path, len(L), 'lines')
