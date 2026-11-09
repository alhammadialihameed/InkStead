"""Element inventory of the apps (design/inventory): element-like views per platform, their color parts and contrast.

Usage: python3 -I inventory.py <repo root> <out.json>
Approximate by design: it reads source text, not running screens.
"""
import json, re, sys
from pathlib import Path

ROOT = Path(sys.argv[1])
OUT = Path(sys.argv[2])

def hexrgb(v):
    v = v.lstrip('#')
    return tuple(int(v[i:i+2], 16) for i in (0, 2, 4))

def load_theme(name):
    data = json.loads((ROOT / f"design/tokens/color.{name}.json").read_text())["color"]
    out = {}
    for k, v in data.items():
        val = v["$value"]
        if val.startswith('#') and len(val) in (7, 9):
            out[k] = hexrgb(val[:7])
    return out

THEMES = {t: load_theme(t) for t in ("light", "dark")}

def camel(k):
    p = k.split('-'); return p[0] + ''.join(x.title() for x in p[1:])

TOKEN = {t: {camel(k): v for k, v in c.items()} for t, c in THEMES.items()}

def lum(c):
    def ch(v):
        s = v / 255
        return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4
    r, g, b = c
    return .2126 * ch(r) + .7152 * ch(g) + .0722 * ch(b)

def cr(a, b):
    x, y = sorted((lum(a), lum(b)), reverse=True)
    return (x + .05) / (y + .05)

def mix(fg, a, bg):
    return tuple(round(f * a + b * (1 - a)) for f, b in zip(fg, bg))

ELEMENT_SUFFIX = re.compile(r'(Button|Chip|Badge|Bar|Row|Tile|Card|Pill|Toggle|Switch|Slider|Picker|Panel|Banner|Toast|Popover|Menu|Field|Tab|Tabs|Swatch|Tray|Segment|Segments|Header|Label|Dot|Ring|Indicator|Strip|Thumbnail|Cell|Item|Control|Handle|Knob|Stepper|Checkbox|Tag|Sheet|Dialog|Bubble|Cover|Empty|EmptyState|Status|Key|Ruler|Grip|Well|Chooser|Selector|Slider)$')

DS = [  # name pattern -> design system component it most likely matches
    (r'ToolButton|PenBoxButton|PresetButton', 'ToolButton'),
    (r'ToolTray', 'ToolTray'), (r'Toolbar|ToolOptionsBar|HintBar', 'Toolbar'),
    (r'Swatch', 'Swatch'), (r'Width.*Slider', 'WidthSlider'), (r'Width.*Picker', 'WidthPicker'),
    (r'Popover', 'Popover'), (r'Menu$', 'Menu'), (r'Thumbnail|PageCell', 'PageThumbnail'),
    (r'NotebookTile|EntryTile', 'NotebookTile'), (r'Row$', 'ListRow'),
    (r'Chip$|Pill$|Tag$|Badge$', 'Tag'), (r'Empty', 'EmptyState'),
    (r'Tab|Tabs', 'Tabs'), (r'Segment', 'SegmentedControl'), (r'Search.*Field', 'SearchField'),
    (r'SyncStatus', 'SyncStatus'), (r'Banner$', 'Banner'), (r'Toast', 'Toast'),
    (r'Toggle$|Switch$', 'Switch'), (r'Checkbox', 'Checkbox'), (r'Field$', 'TextField'),
    (r'Button$', 'Button'), (r'Sheet$|Dialog$', 'Sheet'),
]

def ds_match(name):
    for pat, comp in DS:
        if re.search(pat, name):
            return comp
    return None

PLATFORMS = {
    'ios': dict(
        glob='apple/Inkstead/**/*.swift',
        define=re.compile(r'^\s*(?:private |fileprivate )?struct (\w+)\s*:\s*View\b', re.M),
        token=r'colors\.(\w+)(?:\.opacity\(([\d.]+)\))?',
        roles={'fill': r'\.(?:fill|background|tint)\(', 'fg': r'\.(?:foregroundStyle|foregroundColor)\(',
               'edge': r'\.(?:stroke|strokeBorder|border)\('},
        exclude='Design/Tokens.swift'),
    'android': dict(
        glob='android/app/src/main/java/**/*.kt',
        define=re.compile(r'@Composable\s*(?:\n\s*)?(?:internal |private )?fun (\w+)\(', re.M),
        token=r'ink\.(\w+)(?:\.copy\(alpha\s*=\s*([\d.]+)f?\))?',
        roles={'fill': r'(?:\.background\(|containerColor\s*=|color\s*=\s*(?=ink\.\w+[^\n]*\)\s*\{)|Surface\([^)]*color\s*=)',
               'fg': r'(?:\bcolor\s*=|tint\s*=|contentColor\s*=)', 'edge': r'(?:\.border\(|BorderStroke\(|outline\s*=)'},
        exclude='design/Tokens'),
    'harmony': dict(
        glob='harmony/entry/src/main/ets/**/*.ets',
        define=re.compile(r'^\s*(?:@Component\s*(?:\n\s*)?(?:export )?struct (\w+)|@Builder\s+(\w+)\()', re.M),
        token=r'this\.c\(\)\.(\w+)',
        roles={'fill': r'\.backgroundColor\(', 'fg': r'\.(?:fontColor|fillColor)\(', 'edge': r'\.(?:borderColor|stroke)\(|border\(\{'},
        exclude='design/Tokens'),
}

SURFACES = ('surface', 'surfaceRaised')

def parts_of(body, spec):
    found = []
    tok = re.compile(spec['token'])
    for line in body.splitlines():
        for role, rx in spec['roles'].items():
            if re.search(rx, line):
                for m in tok.finditer(line):
                    name = m.group(1)
                    alpha = float(m.group(2)) if m.lastindex and m.lastindex >= 2 and m.group(2) else 1.0
                    if name in TOKEN['light']:
                        r = 'fill' if (role == 'fg' and name.startswith('surface')) else role
                        found.append((r, name, alpha))
                break
    return found

def evaluate(parts):
    """Worst contrast per role per theme, against the surfaces (fills, edges) or the element's own fill (fg)."""
    res = {}
    for theme in ('light', 'dark'):
        T = TOKEN[theme]
        fills = [(n, a) for r, n, a in parts if r == 'fill' and a == 1.0 and not n.startswith('surface')]
        for role, name, a in parts:
            if role in ('fill', 'edge'):
                if name.startswith('surface'):
                    continue
                vals = [cr(mix(T[name], a, T[s]), T[s]) for s in SURFACES]
            else:
                bgs = [T[n] for n, _ in fills] if len(fills) == 1 else [T[s] for s in SURFACES]
                vals = [cr(mix(T[name], a, bg), bg) for bg in bgs]
            v = min(vals)
            key = (role, f"{name}" + (f"@{a:g}" if a != 1 else ""))
            cur = res.setdefault(key, {})
            cur[theme] = round(v, 2)
    return res

out = {}
for plat, spec in PLATFORMS.items():
    elements = []
    for path in sorted(ROOT.glob(spec['glob'])):
        rel = str(path.relative_to(ROOT))
        if spec['exclude'] in rel:
            continue
        text = path.read_text(errors='ignore')
        defs = list(spec['define'].finditer(text))
        for i, m in enumerate(defs):
            name = m.group(1) or (m.group(2) if m.lastindex and m.lastindex >= 2 else None)
            if not name or not ELEMENT_SUFFIX.search(name):
                continue
            end = defs[i + 1].start() if i + 1 < len(defs) else len(text)
            body = text[m.start():end]
            parts = parts_of(body, spec)
            ev = evaluate(parts)
            fills = [(n, a) for r, n, a in parts if r == 'fill' and not n.startswith('surface') and n != 'page']
            edges = [(n, a) for r, n, a in parts if r == 'edge']
            strong_edge = any(n in ('outlineStrong', 'accent', 'focusRing', 'onSurface') for n, a in edges)
            fails = []
            interactive = bool(re.search(r'Button\(|\.onTapGesture|Toggle\(|onClick|\.clickable|\.toggleable|\.selectable|\.onClick\(', body))
            if not interactive:
                fails = []
            if interactive and any(n == 'outline' for n, a in edges) and not strong_edge:
                fails.append('outline-edge')
            if interactive and any(n == 'accentContainer' for n, a in fills) and not strong_edge:
                fails.append('selected-fill-only')
            for (role, tok), th in ev.items():
                lo = min(th.values())
                if '@' in tok:
                    need = 4.5 if role == 'fg' else 3.0
                    if lo < need:
                        fails.append(f"translucent {role} {tok} {th['light']}/{th['dark']}")
            line = text[:m.start()].count('\n') + 1
            elements.append(dict(interactive=interactive, name=name, file=rel, line=line, ds=ds_match(name),
                                 parts=sorted({f"{r}:{n}" + (f"@{a:g}" if a != 1 else '') for r, n, a in parts}),
                                 below=fails))
    # use counts
    allsrc = '\n'.join(p.read_text(errors='ignore') for p in ROOT.glob(spec['glob']))
    for e in elements:
        e['uses'] = max(0, len(re.findall(rf'\b{e["name"]}\(', allsrc)) - 1)
    out[plat] = elements

OUT.write_text(json.dumps(out, indent=1))
for plat, els in out.items():
    n = len(els); ds = sum(1 for e in els if e['ds']); low = sum(1 for e in els if e['below'])
    print(f"{plat}: {n} elements, {ds} match a design system component by name, {low} have a part below its minimum")
