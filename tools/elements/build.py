# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the element pages from `design/elements/*.json`, the drawings in `tools/elements/draw/` and the tokens.

    python3 tools/elements/build.py              # write design/elements/pages/
    python3 tools/elements/build.py --check      # exit 1 if a page is missing or out of date
    python3 tools/elements/build.py --stamp SHA  # write pages that show the commit they were made from
    python3 tools/elements/build.py --out DIR    # write somewhere else (for drafts)

The pages follow "What a finished element's page looks like" (#238): name and purpose, anatomy, parts by state and
theme, all six themes, Arabic, large text, motion, screen reader, each platform. Every color on a page comes from
the tokens through the element's own tokens, so a drawing can't show a color the tokens don't have (#239).
"""

from __future__ import annotations

import argparse
import html
import importlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import model as m  # noqa: E402

OUT = m.ELEMENTS_DIR / "pages"
REPO = "https://github.com/alhammadialihameed/InkStead"
esc = html.escape


def hexa(c) -> str:
    return "#%02x%02x%02x" % (c.r, c.g, c.b) if c.a == 255 else "rgba(%d, %d, %d, %.2f)" % (c.r, c.g, c.b, c.a / 255)


def theme_css(tokens, elements) -> str:
    """One class per theme: every semantic token as --c-*, every element token as --e-*."""
    out = []
    for theme in m.THEMES:
        colors = tokens[theme]
        decl = [f"--c-{k}:{hexa(v)}" for k, v in colors.items()]
        for e in elements:
            for name, semantic in e["tokens"].items():
                decl.append(f"--e-{name}:{hexa(colors[semantic])}")
        out.append(f".t-{theme}{{{';'.join(decl)}}}")
    return "\n".join(out)


def drawer(element: dict):
    try:
        return importlib.import_module(f"draw.{element['id'].replace('-', '_')}")
    except ModuleNotFoundError as e:
        raise m.ElementError(f"{element['id']}: no drawing in tools/elements/draw/{element['id'].replace('-', '_')}.py") from e


PAGE_CSS = """
:root{--bg:#f6f8f8;--raised:#fff;--sunken:#e9eeee;--line:#d3dcdc;--fg:#152022;--muted:#4b5b5d;--accent:#00687a;
--pass:#1d5d9e;--fail:#b3261e;--none:#4b5b5d;
--ui:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,"Noto Sans","IBM Plex Sans Arabic",sans-serif;
--word:"Literata",Georgia,"Times New Roman",serif;--mono:ui-monospace,"SF Mono","IBM Plex Mono",Menlo,monospace;
--spring:cubic-bezier(0.25,1.1,0.4,1);color-scheme:light}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#121718;--raised:#1b2223;--sunken:#0b0f10;
--line:#2c3637;--fg:#e5eded;--muted:#a3b2b3;--accent:#5cc8d6;--pass:#8fbaf0;--fail:#ff8f80;--none:#a3b2b3;color-scheme:dark}}
:root[data-theme="dark"]{--bg:#121718;--raised:#1b2223;--sunken:#0b0f10;--line:#2c3637;--fg:#e5eded;--muted:#a3b2b3;
--accent:#5cc8d6;--pass:#8fbaf0;--fail:#ff8f80;--none:#a3b2b3;color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 var(--ui)}
.wrap{max-width:1180px;margin:0 auto;padding:24px max(16px,env(safe-area-inset-right,0px)) 96px max(16px,env(safe-area-inset-left,0px))}
h1{font:600 30px/1.2 var(--word);margin:0;text-wrap:balance}
h2{font-size:19px;margin:0 0 4px}h3{font-size:15px;margin:0 0 6px}
p{margin:0;max-width:72ch}.muted{color:var(--muted)}.small{font-size:13px}
.mono{font-family:var(--mono);font-size:12.5px}a{color:var(--accent)}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
nav.crumbs{font-size:13px;margin-bottom:14px;display:flex;gap:8px;flex-wrap:wrap}
header.top{display:grid;gap:10px;padding-bottom:20px;border-bottom:1px solid var(--line);margin-bottom:8px}
section.block{padding:22px 0;border-top:1px solid var(--line);display:grid;gap:14px}
section.block:first-of-type{border-top:0}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px}
.grid3{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px}
.scroll{overflow-x:auto}
table{border-collapse:collapse;font-size:13px;font-variant-numeric:tabular-nums}
th,td{text-align:start;padding:7px 10px;border-bottom:1px solid var(--line);vertical-align:top}
th{font-weight:600;color:var(--muted);font-size:12px;white-space:nowrap}td.num{white-space:nowrap}
.r{font-weight:600}.r.pass{color:var(--pass)}.r.fail{color:var(--fail)}.r.none{color:var(--none);font-weight:400}
.chip{display:inline-flex;align-items:center;gap:6px;font-size:12px;font-weight:600;padding:3px 9px;border-radius:999px;border:1px solid currentColor;white-space:nowrap}
.chip.pass{color:var(--pass)}.chip.fail{color:var(--fail)}.chip.none{color:var(--none)}
ul.plain{margin:0;padding-inline-start:20px;display:grid;gap:4px}
.stage{border-radius:12px;padding:16px;display:grid;gap:10px;min-width:0;align-content:start;
background:var(--c-surface);color:var(--c-on-surface);box-shadow:0 0 0 1px var(--line)}
.stage.on-surface-raised{background:var(--c-surface-raised)}.stage.on-surface-sunken{background:var(--c-surface-sunken)}
.stage .cap{font-size:11px;letter-spacing:.04em;text-transform:uppercase;color:var(--c-on-surface-muted);font-weight:600}
.stage .show{display:flex;flex-wrap:wrap;gap:12px;align-items:center;min-height:44px}
.stage[data-motion]{cursor:pointer}
.stage.m-reduced *,.stage.m-eink *{transition:none!important}
.stage.m-reduced .fade{animation:ik-fade 120ms ease-out}
@keyframes ik-fade{from{opacity:.35}to{opacity:1}}
@media (prefers-reduced-motion:reduce){.stage *{transition:none!important}}
.legend{display:flex;flex-wrap:wrap;gap:8px 18px;font-size:13px}
.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:12px}
.cardlink{display:grid;gap:6px;padding:14px;border-radius:12px;background:var(--raised);border:1px solid var(--line);color:inherit;text-decoration:none}
.cardlink:hover{border-color:var(--accent)}
footer{margin-top:32px;font-size:12px;color:var(--muted)}
"""

PAGE_JS = """
document.querySelectorAll('[data-motion]').forEach(function(st){
  function flip(){
    st.querySelectorAll('[data-toggle]').forEach(function(el){
      var cls=el.getAttribute('data-toggle');el.classList.toggle(cls);
      if(el.hasAttribute('aria-checked'))el.setAttribute('aria-checked',el.classList.contains(cls));
      if(st.classList.contains('m-reduced')){el.classList.remove('fade');void el.offsetWidth;el.classList.add('fade');}
    });
  }
  st.addEventListener('click',flip);
  st.addEventListener('keydown',function(e){if(e.key===' '||e.key==='Enter'){e.preventDefault();flip();}});
  st.addEventListener('pointerdown',function(){st.querySelectorAll('[data-press]').forEach(function(el){el.classList.add('pressed');});});
  ['pointerup','pointerleave','pointercancel'].forEach(function(t){st.addEventListener(t,function(){
    st.querySelectorAll('[data-press]').forEach(function(el){el.classList.remove('pressed');});});});
});
"""


def head(title: str, description: str, extra_css: str) -> str:
    return (
        "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1, viewport-fit=cover\">"
        f"<title>{esc(title)}</title><meta name=\"description\" content=\"{esc(description)}\">"
        "<link rel=\"preconnect\" href=\"https://fonts.googleapis.com\">"
        "<link rel=\"stylesheet\" href=\"https://fonts.googleapis.com/css2?family=Literata:opsz,wght@7..72,600"
        "&family=IBM+Plex+Sans+Arabic:wght@400;600&display=swap\">"
        f"<style>{PAGE_CSS}\n{extra_css}</style></head><body><div class=\"wrap\">"
    )


def foot(stamp: str | None) -> str:
    made = (f"Made from commit <a href=\"{REPO}/commit/{esc(stamp)}\"><span class=\"mono\">{esc(stamp[:8])}</span></a> "
            "of the repository. ") if stamp else ""
    return (f"<footer>{made}The repository is the truth; this page is a view of "
            "<span class=\"mono\">design/elements</span> and <span class=\"mono\">design/tokens</span>. "
            "Contrast is WCAG 2.2, the formula of <span class=\"mono\">tools/tokens/test_contrast.py</span>.</footer>"
            f"</div><script>{PAGE_JS}</script></body></html>\n")


def stage(element, d, state, theme, cap="", rtl=False, fs=None, platform="apple", motion=None, surface=None) -> str:
    surface = surface or element["surfaces"][0]
    attrs = [f'class="stage t-{theme} on-{surface}{" m-" + motion if motion else ""}"']
    if rtl:
        attrs.append('dir="rtl" lang="ar"')
    if fs:
        attrs.append(f'style="--fs:{fs}px"')
    if motion:
        attrs.append('data-motion tabindex="0" role="group"')
        attrs.append(f'aria-label="{esc(cap)}"')
    body = d.draw(state, platform=platform, rtl=rtl)
    capdiv = f'<div class="cap">{esc(cap)}</div>' if cap else ""
    return f'<div {" ".join(attrs)}>{capdiv}<div class="show">{body}</div></div>'


def section(title: str, body: str, note: str = "") -> str:
    n = f'<p class="muted small">{note}</p>' if note else ""
    return f'<section class="block"><div><h2>{esc(title)}</h2>{n}</div>{body}</section>'


def ratio_cell(rs: list) -> str:
    worst = min(rs, key=lambda r: r.ratio)
    if worst.need is None:
        return f'<span class="r none" title="decoration: no minimum">{worst.ratio:.2f}</span>'
    status = "pass" if all(r.status == "pass" for r in rs) else "fail"
    mark = "✓" if status == "pass" else "✕"
    detail = "; ".join(f"{r.against_semantic} {r.ratio:.2f}" for r in rs)
    return f'<span class="r {status}" title="{esc(detail)}; needs {worst.need}">{worst.ratio:.2f} {mark}</span>'


def summary(element, tokens) -> tuple[str, str]:
    rs = [r for r in m.results(element, tokens) if r.need is not None]
    bad = [r for r in rs if r.status == "fail"]
    if bad:
        return "fail", f'<span class="chip fail">✕ {len(bad)} of {len(rs)} checks under the minimum</span>'
    return "pass", f'<span class="chip pass">✓ All {len(rs)} checks meet the minimum</span>'


def table(element, tokens) -> str:
    rs = m.results(element, tokens)
    states = {s["key"]: s for s in element["states"]}
    rows = []
    last_state = None
    for c in element["checks"]:
        mine = [r for r in rs if r.state == c["state"] and r.part == c["part"] and r.token == c["token"]
                and (c["against"] == "surfaces" or r.against_token == c["against"])]
        sem = element["tokens"].get(c["token"], c["token"])
        against = ("surfaces: " + ", ".join(element["surfaces"])) if c["against"] == "surfaces" else c["against"]
        need = m.MINIMUM[c["kind"]]
        need_txt = "none" if need[0] is None else f"{need[0]} ({need[1]} hc, e-ink)"
        cells = "".join(f'<td class="num">{ratio_cell([r for r in mine if r.theme == t])}</td>' for t in m.THEMES)
        label = f"<strong>{esc(states[c['state']]['label'])}</strong>" if c["state"] != last_state else ""
        last_state = c["state"]
        rows.append(
            f"<tr><td>{label}</td><td>{esc(c['part'])}</td>"
            f"<td><span class=\"mono\">{esc(c['token'])}</span><br><span class=\"muted mono\">→ {esc(sem)}</span></td>"
            f"<td class=\"mono\">{esc(against)}</td><td>{esc(m.KIND_NAMES[c['kind']])}<br>"
            f"<span class=\"muted\">{esc(need_txt)}</span></td>{cells}</tr>"
        )
    head_cells = "".join(f"<th>{esc(m.THEME_NAMES[t])}</th>" for t in m.THEMES)
    return (f'<div class="scroll"><table><thead><tr><th>State</th><th>Part</th><th>Element token</th>'
            f'<th>Against</th><th>Kind and minimum</th>{head_cells}</tr></thead><tbody>{"".join(rows)}</tbody></table></div>')


def element_page(element, tokens, stamp) -> str:
    d = drawer(element)
    states = element["states"]
    rest = next(s["key"] for s in states if s["kind"] == "rest")
    main = element.get("main_state", next((s["key"] for s in states if s["kind"] == "selected"), rest))
    status, chip = summary(element, tokens)
    group = m.GROUPS[element["group"]]
    parts = "".join(f"<li><strong>{esc(k)}</strong>: {esc(v)}</li>" for k, v in element["parts"].items())
    tokens_list = "".join(f"<li><span class=\"mono\">{esc(k)}</span> → <span class=\"mono\">{esc(v)}</span></li>"
                          for k, v in element["tokens"].items())
    variants = "".join(f"<li><strong>{esc(v['name'])}</strong>: {esc(v['use'])}</li>" for v in element["variants"])
    variant_stages = ""
    if hasattr(d, "VARIANT_STATES"):
        variant_stages = '<div class="grid3">' + "".join(
            stage(element, d, key, "light", cap=cap) for key, cap in d.VARIANT_STATES) + "</div>"
    state_stages = '<div class="grid3">' + "".join(
        stage(element, d, s["key"], "light", cap=s["label"]) for s in states) + "</div>"
    themes = '<div class="grid3">' + "".join(
        stage(element, d, main, t, cap=m.THEME_NAMES[t]) for t in m.THEMES) + "</div>"
    arabic = '<div class="grid2">' + stage(element, d, main, "light", cap="Arabic, light", rtl=True) + \
        stage(element, d, main, "dark", cap="Arabic, dark", rtl=True) + "</div>"
    fs = element.get("font_size", 17)
    large = '<div class="grid2">' + stage(element, d, main, "light", cap=f"Default text size ({fs} pt)", fs=fs) + \
        stage(element, d, main, "light", cap=f"Largest accessibility size ({fs * 2} pt, 200 %)", fs=fs * 2) + "</div>"
    mstate = element.get("motion_state", rest)
    motion = '<div class="grid3">' + "".join(
        stage(element, d, mstate, "eink" if mo == "eink" else "light", cap=cap, motion=mo)
        for mo, cap in (("normal", "Normal: tap to try"), ("reduced", "Reduced motion: tap to try"),
                        ("eink", "E-ink: tap to try"))) + "</div>"
    reader = "".join(f"<tr><td>{esc(m.PLATFORM_NAMES[r['platform']])}</td><td>{esc(r['says'])}</td></tr>"
                     for r in element["reader"])
    plat_rows = "".join(
        f"<tr><td>{esc(m.PLATFORM_NAMES[p['platform']])}</td><td>{esc(m.LADDER[p['step']])}</td>"
        f"<td>{esc(p['control'])}</td><td>{esc(p['colors'])}</td><td>{esc(p.get('behaviour', ''))}</td></tr>"
        for p in element["platforms"])
    plat_draw = '<div class="grid3">' + "".join(
        stage(element, d, main, "light", cap=m.PLATFORM_NAMES[p], platform=p) for p in m.PLATFORMS) + "</div>"
    target = element.get("touch_target", "44 pt on iPad and iPhone, 48 dp on Android, 48 vp on HarmonyOS; 56 in e-ink mode.")
    sources = "".join(f"<li>{esc(s)}</li>" for s in element["sources"])
    icons = element.get("icons")
    icon_line = (f"<p class=\"small\">Icons: {esc(', '.join(icons))} (from <span class=\"mono\">design/icons</span>).</p>"
                 if icons else "")
    body = [
        f'<nav class="crumbs"><a href="index.html">Elements</a><span class="muted">›</span>'
        f'<span>{element["group"]} {esc(group)}</span></nav>',
        f'<header class="top"><h1>{esc(element["name"])}</h1><p>{esc(element["purpose"])}</p><div>{chip}</div></header>',
        section("Anatomy", f'<div class="grid2">{stage(element, d, rest, "light", cap="Rest")}'
                f'{stage(element, d, main, "light", cap="Main state")}</div><ul class="plain">{parts}</ul>{icon_line}',
                "Allowed on: " + ", ".join(element["surfaces"]) + ". It may not be placed on any other surface."),
        section("Variants", f'<ul class="plain">{variants}</ul>{variant_stages}') if element["variants"] else "",
        section("States", state_stages, "Rest, hover, pressed, selected or on, disabled and focused. Hover and pressed "
                "use the platform's own feedback; text and icons keep their minimum in every state."),
        section("Parts by state and theme", table(element, tokens),
                "Each cell is the lowest ratio over every surface named in Against; hover it for each one. "
                "✓ meets the minimum, ✕ is under it. Text 4.5:1, parts 3:1; high contrast and e-ink 7:1 and 4.5:1."),
        section("Element tokens", f'<ul class="plain">{tokens_list}</ul>',
                "Each element token points to one shared token in design/tokens. No opacity."),
        section("All six themes", themes),
        section("Arabic", arabic, esc(element["rtl"])),
        section("Large text", large, esc(element["large_text"])),
        section("Motion", f"<p>{esc(element['motion'])}</p>{motion}"),
        section("Screen reader", f'<div class="scroll"><table><thead><tr><th>Platform</th><th>Says</th></tr></thead>'
                f'<tbody>{reader}</tbody></table></div>'),
        section("Each platform", f'{plat_draw}<div class="scroll"><table><thead><tr><th>Platform</th><th>Step</th>'
                f'<th>Control</th><th>Colors</th><th>Behaviour</th></tr></thead><tbody>{plat_rows}</tbody></table></div>'
                f'<p class="muted small">Touch target: {esc(target)}</p>',
                "Each platform keeps its own shape and behaviour; only colors and tokens are shared (#236)."),
        section("Built from", f'<ul class="plain">{sources}</ul>'),
    ]
    return head(f"{element['name']} · Inkstead elements", element["purpose"], getattr(d, "CSS", "")) + \
        "".join(body) + foot(stamp)


def index_page(elements, tokens, stamp) -> str:
    parts = ['<header class="top"><h1>Inkstead elements</h1><p>Every finished element of the design system, '
             'grouped in build order. Each page shows every part in every state and theme, Arabic, large text, motion, '
             'what a screen reader says and the control on each platform.</p></header>']
    rules = (
        "<ul class=\"plain\"><li>Text and icons 4.5:1, parts 3:1; high contrast and e-ink 7:1 and 4.5:1. "
        "Decoration has no minimum.</li><li>Selected always shows a selection mark of 3:1, never a colored fill alone."
        "</li><li>No opacity on tokens: disabled uses <span class=\"mono\">on-surface-disabled</span>, at least 3:1."
        "</li><li>Focus ring at least 2 pt, 3:1 (4.5:1 in high contrast).</li><li>The platform's own control first; "
        "then UIKit on iOS, our own style on the native control, and only last our own control.</li></ul>")
    parts.append(section("Rules", rules,
                         'From the map "Design system complete for 1.0": issues #234, #236, #237, #239, #240.'))
    by_group: dict[int, list] = {}
    for e in elements:
        by_group.setdefault(e["group"], []).append(e)
    for gnum in sorted(by_group):
        cards = []
        for e in sorted(by_group[gnum], key=lambda x: x.get("order", 99)):
            _, chip = summary(e, tokens)
            cards.append(f'<a class="cardlink" href="{e["id"]}.html"><strong>{esc(e["name"])}</strong>'
                         f'<span class="muted small">{esc(e["purpose"].split(". ")[0].rstrip("."))}.</span>{chip}</a>')
        parts.append(section(f"{gnum} {m.GROUPS[gnum]}", f'<div class="cards">{"".join(cards)}</div>'))
    return head("Inkstead elements", "The finished elements of the Inkstead design system.", "") + \
        "".join(parts) + foot(stamp)


def render_all(stamp: str | None) -> dict[str, str]:
    tokens = m.load_tokens()
    elements = m.load_elements()
    pages = {"index.html": index_page(elements, tokens, stamp)}
    for e in elements:
        # Each page carries only its own element tokens, per theme.
        pages[f"{e['id']}.html"] = element_page(e, tokens, stamp).replace("</style>", theme_css(tokens, [e]) + "</style>", 1)
    return pages


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--stamp")
    ap.add_argument("--out", type=Path, default=OUT)
    a = ap.parse_args()
    try:
        pages = render_all(a.stamp)
    except m.ElementError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    if a.check:
        stale = [n for n, text in pages.items()
                 if not (a.out / n).exists() or (a.out / n).read_text(encoding="utf-8") != text]
        extra = [p.name for p in a.out.glob("*.html") if p.name not in pages] if a.out.exists() else []
        for n in stale + extra:
            print(f"out of date: {a.out / n}", file=sys.stderr)
        return 1 if stale or extra else 0
    a.out.mkdir(parents=True, exist_ok=True)
    for p in a.out.glob("*.html"):
        if p.name not in pages:
            p.unlink()
    for n, text in pages.items():
        (a.out / n).write_text(text, encoding="utf-8")
    print(f"wrote {len(pages)} pages to {a.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
