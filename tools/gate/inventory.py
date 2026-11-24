#!/usr/bin/env python3
"""Phase 2 gate inventory: every test named in docs/spec/tools/*.md, per platform, with whether it
exists in the code, what it runs against, and the latest run this Mac or a merged PR shows.
Usage: inventory.py <repo> <evidence.json> <prs.json> <core-test-log> <android-test-results-dir>
       <harmony-test_result.txt> [out.json]   -> writes inventory.json (or out.json)."""
import glob, json, os, re, sys, xml.etree.ElementTree as ET
from collections import defaultdict

repo, ev_path, prs_path, core_log, android_results, harmony_results = sys.argv[1:7]


TOOLS = [  # (tool, spec file) in the gate's order
    ('Pen', 'pen.md'), ('Pencil', 'pencil.md'), ('Highlighter', 'highlighter.md'), ('Eraser', 'eraser.md'),
    ('Lasso (incl. circle to lasso)', 'lasso.md'), ('Shapes (incl. new shapes)', 'shapes.md'), ('Ruler', 'ruler.md'),
    ('Laser', 'laser.md'), ('Tape', 'tape.md'), ('Text box', 'text.md'), ('Table', 'table.md'),
    ('Formula', 'formula.md'), ('Live math', 'live-math.md'), ('Held finger', 'held-finger.md'),
    ('Note menu', 'note-menu.md'), ('Sticky notes', 'sticky-notes.md'), ('Videos', 'videos.md'),
    ('Watercolor', 'watercolor.md'), ('Rotate pages', 'rotate-pages.md'), ('Fonts', 'fonts.md'),
]


def read(p):
    try:
        return open(p, encoding='utf-8', errors='replace').read()
    except OSError:
        return ''


# ---- source indexes -------------------------------------------------------------------------
core_fns = set()
for p in glob.glob(os.path.join(repo, 'core/crates/**/*.rs'), recursive=True):
    core_fns.update(re.findall(r'\bfn\s+([a-z_][a-z0-9_]*)', read(p)))

PAD_SKIP = re.compile(r'XCTSkipUnless\([^)]*(?:== \.pad|isPad)|idiom == \.pad else \{ throw XCTSkip|XCTSkipIf\([^)]*!= \.pad', re.I)
PHONE_SKIP = re.compile(r'XCTSkipIf\([^)]*(?:!= \.phone|isPad\b)|XCTSkipUnless\([^)]*== \.phone|idiom == \.phone else \{ throw XCTSkip', re.I)


def device_only(src):
    """{test method: 'pad' | 'phone'} for tests that skip on the other device, directly or through a helper
    they call (`editor()` with `XCTSkipUnless(... == .pad)` makes every test that calls it iPad-only)."""
    funcs = [(m.group(1), m.start()) for m in re.finditer(r'func\s+(\w+)\s*\(', src)]
    bodies = {}
    for i, (name, start) in enumerate(funcs):
        end = funcs[i + 1][1] if i + 1 < len(funcs) else len(src)
        bodies[name] = src[start:end]
    only = {}
    for name, body in bodies.items():
        if PAD_SKIP.search(body):
            only[name] = 'pad'
        elif PHONE_SKIP.search(body):
            only[name] = 'phone'
    changed = True
    while changed:  # a helper's skip reaches every function that calls it
        changed = False
        for name, body in bodies.items():
            if name in only:
                continue
            for helper, side in list(only.items()):
                if not helper.startswith('test') and re.search(r'\b' + helper + r'\s*\(', body.split('{', 1)[-1]):
                    only[name] = side
                    changed = True
                    break
    # A skip in setUp holds for every test in the class.
    for name in ('setUp', 'setUpWithError'):
        if name in only:
            for t in bodies:
                if t.startswith('test'):
                    only.setdefault(t, only[name])
    return {k: v for k, v in only.items() if k.startswith('test')}


apple = {}  # class -> dict(kind, backing, methods:set, file, only)
for kind, d in [('unit', 'apple/InksteadTests'), ('ui', 'apple/InksteadUITests')]:
    for p in glob.glob(os.path.join(repo, d, '**/*.swift'), recursive=True):
        s = read(p)
        backing = 'app' if kind == 'ui' else (
            'stub' if re.search(r'\bStub[A-Z]\w*', s) else ('core' if 'canImport(InksteadCore)' in s else 'logic'))
        for m in re.finditer(r'class\s+(\w+)\s*:\s*XCTestCase', s):
            apple[m.group(1)] = dict(kind=kind, backing=backing, file=os.path.relpath(p, repo),
                                     methods=set(re.findall(r'func\s+(test\w+)\s*\(', s)),
                                     only=device_only(s) if kind == 'ui' else {})

android = {}
for kind, d in [('jvm', 'android/app/src/test'), ('instrumented', 'android/app/src/androidTest')]:
    for p in glob.glob(os.path.join(repo, d, '**/*.kt'), recursive=True):
        s = read(p)
        # Only @Test functions: helpers and fakes in a test file are not tests.
        methods = set(re.findall(r'@Test\b[^\n]*\n(?:\s*@[^\n]*\n)*\s*(?:internal\s+|public\s+)?fun\s+`?([^`(\s]+(?: [^`(]+)?)`?\s*\(', s))
        pkg = re.search(r'^package\s+([\w.]+)', s, re.M)
        for m in re.finditer(r'\bclass\s+(\w+)', s):
            if m.group(1) in android:
                continue
            backing = 'app' if kind == 'instrumented' else ('stub' if re.search(r'\bStub[A-Z]\w*', s) else 'logic')
            android[m.group(1)] = dict(kind=kind, backing=backing, file=os.path.relpath(p, repo), methods=methods,
                                       fqn=(pkg.group(1) + '.' if pkg else '') + m.group(1))

harmony = {}  # file stem -> set of it() names
for d in ['harmony/entry/src/test', 'harmony/entry/src/ohosTest']:
    for p in glob.glob(os.path.join(repo, d, '**/*.ets'), recursive=True):
        stem = os.path.basename(p).replace('.test.ets', '.test').replace('.ets', '')
        harmony[stem] = set(re.findall(r"\bit\(\s*'([^']+)'", read(p)))

# ---- run evidence ---------------------------------------------------------------------------
core_ran = dict(re.findall(r'^test (?:[\w:]+::)?(\w+) \.\.\. (ok|FAILED|ignored)', read(core_log), re.M))
android_ran = {}
for p in glob.glob(os.path.join(android_results, '*.xml')):
    try:
        for tc in ET.parse(p).getroot().iter('testcase'):
            bad = tc.find('failure') is not None or tc.find('error') is not None
            skipped = tc.find('skipped') is not None
            android_ran[(tc.get('classname').split('.')[-1], tc.get('name'))] = \
                'Failed' if bad else ('Skipped' if skipped else 'Passed')
    except ET.ParseError:
        pass
harmony_ran = {}
cur = None
for line in read(harmony_results).splitlines():
    if line.startswith('test='):
        cur = line[5:].strip()
    elif line.startswith('result=') and cur:
        harmony_ran[cur] = line[7:].strip()
evidence = defaultdict(dict)  # (platform, cls, method) -> device -> record
for r in json.load(open(ev_path)):
    evidence[(r['platform'], r['cls'], r['method'])][r['device']] = r
prs = sorted(json.load(open(prs_path)), key=lambda p: p['mergedAt'])


SKIP_SECTION = re.compile(r'for the|still|not in|to do|needed|open|follow|not done|checks? (?:left|to)', re.I)
SKIP_LINE = re.compile(r'compiled only|only compiled|not run|never ran|to run|still to|should run|must run|'
                       r'run on (?:the|a) |device checks?|not yet|needs? (?:a|an) (?:simulator|emulator|device)', re.I)


RAN = re.compile(r'pass|green|\bran\b|✅|succeed|checked|tested|\bok\b', re.I)


def ran_in(body, token):
    """Whether a PR description says `token` ran: it is named outside a section of things still to do
    ("For the build session", "Still open") and not on a line that says it was only compiled."""
    section = ''
    for line in body.splitlines():
        if line.lstrip().startswith('#'):
            section = line
            continue
        if token in line and not SKIP_SECTION.search(section) and not SKIP_LINE.search(line) \
                and (RAN.search(line) or RAN.search(section)):
            return True
    return False


def pr_mentions(token):
    hits = [p for p in prs if ran_in(p.get('body') or '', token)]
    return [(p['number'], p['mergedAt'][:10]) for p in hits]


# ---- spec tables ----------------------------------------------------------------------------
def rows(spec):
    s = read(os.path.join(repo, 'docs/spec/tools', spec))
    m = re.search(r'^## Tests\s*\n(.*?)(?=^## |\Z)', s, re.S | re.M)
    if not m:
        return [], s
    lines = [l for l in m.group(1).splitlines() if l.startswith('|')]
    header = [c.strip() for c in lines[0].strip('|').split('|')]
    out = []
    for l in lines[2:]:
        cells = [c.strip() for c in l.strip().strip('|').split('|')]
        out.append(dict(zip(header, cells)))
    return out, s


def harmony_line(text):
    """The "HarmonyOS (local ArkTS tests ...): T3 `Suite.test` `name`, ...; T4 ..." line under a Tests table,
    as {T-number: cell text}."""
    out = {}
    for line in text.splitlines():
        if not line.startswith('HarmonyOS ('):
            continue
        body = line.split('):', 1)[-1]
        for part in re.split(r';\s*', body):
            m = re.match(r'\s*(T\d+)\b(.*)', part, re.S)
            if m:
                out[m.group(1)] = out.get(m.group(1), '') + ' ' + m.group(2)
    return out


def tokens(cell):
    return re.findall(r'`([^`]+)`', cell or '')


def resolve_apple(cell):
    found, missing = [], []
    cls = None
    for t in tokens(cell):
        t = t.strip()
        if '.' in t:
            c, m = t.split('.', 1)
            m = re.sub(r'\(.*', '', m)
            if c in apple:
                cls = c
                (found if m in apple[c]['methods'] else missing).append((c, m))
            else:
                missing.append((c, m))
        elif t in apple:
            cls = t
            found.extend((t, m) for m in sorted(apple[t]['methods']))
        elif t.startswith('test'):
            owner = cls if cls and t in apple[cls]['methods'] else next((c for c, v in apple.items() if t in v['methods']), None)
            (found if owner else missing).append((owner or '?', t))
    return found, missing


def resolve_android(cell):
    found, missing = [], []
    cls = None
    for t in tokens(cell):
        t = t.strip()
        if re.match(r'^[A-Z]\w*\.\w', t):
            c, m = t.split('.', 1)
            m = re.sub(r'\(.*', '', m)
            if c in android:
                cls = c
                (found if m in android[c]['methods'] else missing).append((c, m))
            else:
                missing.append((c, m))
        elif re.match(r'^[A-Z]\w*Test\w*$', t) and t in android:
            cls = t
            found.extend((t, m) for m in sorted(android[t]['methods']) if not m.startswith(('setUp', 'tearDown')))
        elif re.match(r'^[a-z]\w+$', t):
            owner = cls if cls and t in android[cls]['methods'] else next((c for c, v in android.items() if t in v['methods']), None)
            (found if owner else missing).append((owner or '?', t))
    return found, missing


def resolve_core(cell):
    found, missing = [], []
    for t in tokens(cell):
        for part in re.split(r'[\s,]+|::', t):
            if re.fullmatch(r'[a-z][a-z0-9_]{6,}', part) and '_' in part:
                ok = part in core_fns or any(f.startswith(part) for f in core_fns) or \
                    os.path.exists(os.path.join(repo, 'core/crates/inkstead-core/tests', part + '.rs'))
                (found if ok else missing).append(part)
    return found, missing


def resolve_harmony(cell):
    found, missing = [], []
    suite = None
    for t in tokens(cell):
        t = t.strip()
        if t.endswith('.test') or t.endswith('.test.ets') or t[:1].isupper() and t.replace('.test', '') + '.test' in harmony:
            suite = t.replace('.ets', '')
            if not suite.endswith('.test'):
                suite += '.test'
            continue
        names = harmony.get(suite, set()) if suite else set()
        if t in names:
            found.append((suite, t))
        elif any(t in v for v in harmony.values()):
            found.append((next(k for k, v in harmony.items() if t in v), t))
        elif re.match(r'^[a-z][A-Za-z0-9]+$', t):  # snake_case names here are the core's tests
            missing.append((suite or '?', t))
    return found, missing


inventory = []
for tool, spec in TOOLS:
    rs, text = rows(spec)
    hline = harmony_line(text)
    for r in rs:
        tn = re.match(r'(T\d+)', r.get('Behaviour', ''))
        if tn and tn.group(1) in hline:
            r['HarmonyOS'] = (r.get('HarmonyOS', '') + ' ' + hline[tn.group(1)]).strip()
        beh = r.get('Behaviour', '')
        core_f, core_m = resolve_core(r.get('Core', ''))
        def split(cell):  # a HarmonyOS test named in another column
            parts = re.split(r'HarmonyOS', cell or '', maxsplit=1)
            return parts[0], (parts[1] if len(parts) > 1 else '')
        ap_cell, ap_h = split(r.get('Apple', ''))
        an_cell, an_h = split(r.get('Android', ''))
        ap_f, ap_m = resolve_apple(ap_cell)
        an_f, an_m = resolve_android(an_cell)
        hm_f, hm_m = resolve_harmony(' '.join([r.get('HarmonyOS', ''), ap_h, an_h]))
        todo = r.get('To write in Phase 2', '')
        apple_runs = {}
        for c, m in ap_f:
            for dev, rec in evidence.get(('apple', c, m), {}).items():
                prev = apple_runs.get(dev)
                if prev is None or rec['ts'] > prev['ts']:
                    apple_runs[dev] = rec
        android_inst = {}
        for c, m in an_f:
            if android[c]['kind'] == 'instrumented':
                for dev, rec in evidence.get(('android', c, m), {}).items():
                    android_inst[dev] = rec
        inventory.append(dict(
            tool=tool, spec=spec, behaviour=beh,
            core=dict(found=core_f, missing=core_m, ran={f: core_ran.get(f, 'not run') for f in core_f},
                      cell=r.get('Core', '')),
            apple=dict(found=[(c, m, apple[c]['kind'], apple[c]['backing']) for c, m in ap_f], missing=ap_m,
                       only={f'{c}.{m}': apple[c]['only'][m] for c, m in ap_f if m in apple[c]['only']},
                       runs={d: dict(result=v['result'], date=v['date'], cls=v['cls'], method=v['method'])
                             for d, v in apple_runs.items()},
                       per_test={f'{c}.{m}': {d: (v['result'], v['date']) for d, v in evidence.get(('apple', c, m), {}).items()}
                                 for c, m in ap_f},
                       prs=sorted({p for c, m in ap_f for p in pr_mentions(m)}, key=lambda x: (x[1], x[0]))[-3:],
                       cell=r.get('Apple', '')),
            android=dict(found=[(c, m, android[c]['kind'], android[c]['backing']) for c, m in an_f], missing=an_m,
                         fqn={c: android[c]['fqn'] for c, m in an_f},
                         jvm={f'{c}.{m}': android_ran.get((c, m), 'not run') for c, m in an_f if android[c]['kind'] == 'jvm'},
                         instrumented={f'{c}.{m}': {d: (v['result'], v['date']) for d, v in evidence.get(('android', c, m), {}).items()}
                                       for c, m in an_f if android[c]['kind'] == 'instrumented'},
                         prs=sorted({p for c, m in an_f for p in pr_mentions(m)}, key=lambda x: (x[1], x[0]))[-3:],
                         cell=r.get('Android', '')),
            harmony=dict(found=hm_f, missing=hm_m, ran={f'{s}:{t}': harmony_ran.get(t, 'not run') for s, t in hm_f},
                         cell=r.get('HarmonyOS', '')),
            todo=todo,
        ))

json.dump(inventory, open(sys.argv[7] if len(sys.argv) > 7 else 'inventory.json', 'w'), indent=1, default=list)
print(len(inventory), 'rows')
miss = sum(1 for i in inventory for k in ('core', 'apple', 'android', 'harmony') if i[k]['missing'])
print('rows with a named test that is not in the code:', miss)
