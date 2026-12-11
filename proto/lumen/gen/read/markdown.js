// Read role: Markdown note editor artboards (iPad + iPhone).
'use strict';
const L = require('./lib');
const { S, K, icon, when, each, ai, catcher, group, sw, toastSlot } = L;
const { DOCS, renderDoc, mermaidSvg } = require('./md-docs');
const X = require('./md-extra');
const { MdLogic } = require('./md-logic');

const meta = (id, o) => Object.assign({ id }, o);
// Wrap a few words of the thesis text in <mark> spans (text nodes only, never inside SVG or tags) so Find can light them.
const FIND_TERMS = ['carnot', 'chapter', 'trap', 'drift', 'cycle', 'efficiency'];
function markFind(html) {
  const cnt = {}; let svg = 0;
  return html.split(/(<[^>]+>)/).map((part) => {
    if (part.startsWith('<')) { if (/^<svg/i.test(part)) svg++; if (/^<\/svg/i.test(part)) svg--; return part; }
    if (svg > 0 || !part.trim()) return part;
    return part.replace(new RegExp('(' + FIND_TERMS.join('|') + ')', 'gi'), (m) => { const t = m.toLowerCase(); const i = cnt[t] = (cnt[t] ?? -1) + 1; return `<mark class="fm t-${t} i${i}">${m}</mark>`; });
  }).join('');
}
const FIND_CSS = `mark.fm{background:none;color:inherit;border-radius:3px;padding:0 1px;margin:0 -1px;transition:background-color 120ms,box-shadow 120ms}\n` +
  FIND_TERMS.map((t) => `.f-${t} mark.t-${t}{background:color-mix(in srgb,#F5C518 42%,transparent)}` + [0, 1, 2, 3].map((i) => `.f-${t}.fc-${i} mark.t-${t}.i${i}{background:#F5A524;color:#111;box-shadow:0 0 0 2px #F5A524}`).join('')).join('\n');
const D = {
  meta: {
    thesis: meta('thesis', { title: 'Thesis outline', sub: 'Thesis · Edited yesterday 18:20', folder: 'Thesis', words: '1,284',
      props: [{ k: 'status', v: 'Drafting' }, { k: 'due', v: '1 Feb 2027' }, { k: 'supervisor', v: 'Dr. Okafor' }], tags: ['#thesis', '#outline'],
      linked: [{ title: 'Lab meeting 3 Dec', sub: '“…put it in the [[Thesis outline]] as chapter 4”', kind: 'Recording' }, { title: 'Thesis plan', sub: 'Whiteboard · frame “Chapters”', kind: 'Whiteboard' }, { title: 'Morning pages', sub: 'Handwriting, page 2 · “thesis outline first”', kind: 'Notebook' }],
      unlinked: [{ title: 'Reading list', sub: '“…before I finish the thesis outline”' }, { title: 'Lecture 13', sub: 'Handwriting · “thesis outline due”' }],
      outline: [{ t: 'Thesis outline', l: 'o1' }, { t: 'Chapters', l: 'o2' }, { t: 'This week', l: 'o2' }, { t: 'Key result', l: 'o2' }, { t: 'Order of work', l: 'o2' }, { t: 'Related notes', l: 'o2' }],
      details: [{ k: 'Words', v: '1,284' }, { k: 'Created', v: '12 Sep 2026' }, { k: 'Modified', v: 'Yesterday 18:20' }, { k: 'Path', v: 'Thesis/Thesis outline.md' }] }),
    sour: meta('sour', { title: 'Sourdough ratios', sub: 'Recipes · Edited Sun 21:04', folder: 'Recipes', words: '312',
      props: [{ k: 'servings', v: '2 loaves' }, { k: 'hydration', v: '75 %' }], tags: ['#recipes'],
      linked: [{ title: 'Weeknight dinners', sub: 'Handwriting · “bread from [[Sourdough ratios]]”', kind: 'Notebook' }], unlinked: [{ title: 'Kitchen', sub: 'Voice note · “sourdough ratios for rye”' }],
      outline: [{ t: 'Sourdough ratios', l: 'o1' }, { t: 'Bake day', l: 'o2' }], details: [{ k: 'Words', v: '312' }, { k: 'Created', v: '2 Mar 2026' }, { k: 'Modified', v: 'Sun 21:04' }, { k: 'Path', v: 'Recipes/Sourdough ratios.md' }] }),
    web: meta('web', { title: 'Carnot heat engine', sub: 'Web note · Saved Fri 5 Dec', folder: 'Thesis', words: '2,906',
      props: [{ k: 'source', v: 'en.wikipedia.org' }, { k: 'saved', v: 'Fri 5 Dec 14:12' }], tags: ['#thesis', '#web'], linked: [{ title: 'Thesis outline', sub: 'Dataview “Related notes”', kind: 'Note' }], unlinked: [],
      outline: [{ t: 'Carnot heat engine', l: 'o1' }, { t: 'Efficiency', l: 'o2' }], details: [{ k: 'Words', v: '2,906' }, { k: 'Created', v: 'Fri 5 Dec' }, { k: 'Modified', v: 'Fri 5 Dec' }, { k: 'Path', v: 'Thesis/Carnot heat engine.md' }] }),
    pdfnote: meta('pdfnote', { title: 'Notes on Ch. 3 — Kinetic theory', sub: 'Physics 201 · From the PDF', folder: 'Physics 201', words: '164', props: [], tags: ['#physics'], linked: [], unlinked: [], outline: [{ t: 'Page 12', l: 'o2' }, { t: 'Page 14', l: 'o2' }], details: [{ k: 'Words', v: '164' }, { k: 'Path', v: 'Physics 201/Ch. 3 — Kinetic theory.pdf.md' }] }),
    arn: meta('arn', { title: 'ملاحظات المحاضرة 14', sub: 'Physics 201 · Edited Tue 8:05', folder: 'Physics 201', words: '146', props: [], tags: ['#physics'], linked: [{ title: 'Lecture 14 — Thermodynamics', sub: 'Notebook · page 3', kind: 'Notebook' }], unlinked: [], outline: [{ t: 'ملاحظات المحاضرة 14: الديناميكا الحرارية', l: 'o1' }, { t: 'المعادلة', l: 'o2' }, { t: 'للمراجعة', l: 'o2' }], details: [{ k: 'Words', v: '146' }, { k: 'Created', v: 'Tue 9 Dec' }, { k: 'Modified', v: 'Tue 8:05' }, { k: 'Path', v: 'Physics 201/ملاحظات المحاضرة 14.md' }] }),
    locked: meta('locked', { title: 'Letters to Lena', sub: 'Journal · Locked', folder: 'Journal', words: '-', props: [], tags: [], linked: [], unlinked: [], outline: [], details: [{ k: 'Path', v: 'Journal/Letters to Lena.md' }, { k: 'Encryption', v: 'On this note' }] }),
    broken: meta('broken', { title: 'Old export.md', sub: 'Journal', folder: 'Journal', words: '-', props: [], tags: [], linked: [], unlinked: [], outline: [], details: [] }),
    ro: meta('ro', { title: 'Field notes, typed', sub: 'Journal · Edited now', folder: 'Journal', words: '88', props: [], tags: ['#journal'], linked: [], unlinked: [], outline: [], details: [{ k: 'Path', v: 'Journal/Field notes, typed.md' }] }),
  },
  slash: [['ink', 'Handwriting block'], ['table', 'Table'], ['callout', 'Callout'], ['math', 'Math block'], ['code', 'Code block'], ['mermaid', 'Diagram (Mermaid)'], ['cols', 'Two columns'], ['cols3', 'Three columns'], ['embed', 'Embed a note or file'], ['tpl', 'Insert template'], ['more', 'More types']],
  links: [['lab', 'Lab meeting 3 Dec'], ['lec', 'Lecture 14 — Thermodynamics'], ['read', 'Reading list'], ['plan', 'Thesis plan'], ['sour', 'Sourdough ratios'], ['ch3', 'Ch. 3 — Kinetic theory.pdf']],
  wl: [['lab_meeting_3_dec', 'lab'], ['reading_list', 'read'], ['thesis_plan', 'plan'], ['carnot_heat_engine', 'doc:web'], ['thesis_outline', 'doc:thesis'], ['ch_3_kinetic_theory_pdf', 'ch3']],
  versions: [
    { when: 'yesterday 18:20', short: 'yesterday', day: 'Yesterday 18:20', reason: 'Edited', rc: 'ed', dev: 'This iPad', words: '+46 words' },
    { when: 'yesterday 11:02', short: '11:02', day: 'Yesterday 11:02', reason: 'Changed outside Inkstead', rc: 'out', dev: 'Sam\'s iPhone', words: '+12 words' },
    { when: 'Mon 8 Dec 16:40', short: 'Mon 8 Dec', day: 'Mon 8 Dec 16:40', reason: 'Before a large change', rc: 'big', dev: 'This iPad', words: '-310 words', name: 'Sent to Dr. Okafor' },
    { when: 'Fri 5 Dec 09:15', short: 'Fri 5 Dec', day: 'Fri 5 Dec 09:15', reason: 'Restored', rc: 'res', dev: 'This iPad', words: '+0 words' },
    { when: '12 Sep', short: '12 Sep', day: '12 Sep 2026', reason: 'First', rc: 'first', dev: 'This iPad', words: '214 words' },
  ],
  graph: [
    { id: 'lab', d: 1 }, { id: 'plan', d: 1 }, { id: 'read', d: 1 }, { id: 'web', d: 1 }, { id: 'morn', d: 1, f: 'hand' }, { id: 'ch4', d: 1, f: 'missing' },
    { id: 'slides', d: 2 }, { id: 'lec14', d: 2, f: 'hand' }, { id: 'ch3', d: 2, f: 'pdf' }, { id: 'day', d: 2, f: 'daily' }, { id: 'over', d: 3 }, { id: 'pset', d: 3, f: 'pdf' },
  ],
  viewNames: [['overview', 'Overview'], ['key', 'Key points'], ['act', 'Action items'], ['cornell', 'Cornell'], ['outline', 'Outline'], ['timeline', 'Timeline'], ['gloss', 'Glossary'], ['qs', 'Questions'], ['mind', 'Mind map'], ['compare', 'Compare'], ['pros', 'Pros and cons'], ['guide', 'Study guide'], ['own', 'Methods only']],
  cardDrafts: [
    { id: 0, k: 'q', q: 'What is the main question of the thesis?', a: 'Whether the Carnot bound holds when the cycle runs in seconds.' },
    { id: 1, k: 'q', q: 'What causes the drift of 40 nm over ten minutes?', a: 'Thermal drift: the mount warms up in the first hour.' },
    { id: 2, k: 'c', q: 'Carnot efficiency: η = 1 − [ … ]', a: 'T_c / T_h' },
    { id: 3, k: 'c', q: 'At maximum power the efficiency is 1 − [ … ]', a: '√(T_c / T_h), the Curzon-Ahlborn efficiency' },
    { id: 4, k: 'q', q: 'Which chapter waits for data?', a: 'Chapter 4, Results.' },
  ],
  folderNames: { physics: 'Physics 201', thesis: 'Thesis', journal: 'Journal', studio: 'Studio sketches', recipes: 'Recipes' },
};

const CSS = `
.edge{position:absolute;left:0;right:0;top:0;height:96px;background:linear-gradient(var(--bg) 40%,transparent);pointer-events:none;z-index:15}
.md-scroll{position:absolute;left:0;right:0;bottom:0;overflow-y:auto;overflow-x:hidden;scrollbar-width:none}
.md-col{position:absolute;top:92px;width:var(--md-w,680px);transition:left 460ms cubic-bezier(.2,.8,.2,1);padding-bottom:160px;font-family:var(--md-font);font-size:var(--md-fs);color:var(--label)}
.md-col.ph{position:relative;left:0;top:0;width:auto;padding:0 20px 180px}
.md-h1{position:relative;font:700 calc(var(--md-fs)*2) 'Inter Tight',Inter,sans-serif;letter-spacing:-.8px;margin:18px 0 10px;line-height:1.15}
.md-h2{position:relative;font:700 calc(var(--md-fs)*1.3) 'Inter Tight',Inter,sans-serif;letter-spacing:-.4px;margin:30px 0 10px}
.md-gut{position:absolute;left:-46px;top:50%;transform:translateY(-50%);font:600 11px Inter;color:var(--label4);letter-spacing:.04em}
.md-p{margin:0 0 14px;line-height:1.62}
.md-p.act{background:var(--fill3);margin-left:-12px;margin-right:-12px;padding:6px 12px;border-radius:10px}
.md-mk{color:var(--label4);font-weight:400;font-style:normal}
.md-caret{display:inline-block;width:2px;height:1.2em;vertical-align:-3px;background:var(--tint);margin-left:1px;animation:mdblink 1.1s steps(1) infinite}
@keyframes mdblink{50%{opacity:0}}
.md-wl{color:var(--tint-text);text-decoration:none;border-bottom:1.5px solid var(--tint-soft);cursor:pointer;font-weight:500}
.md-tag{color:var(--tint-text);font-weight:500}
.md-hl{background:var(--hl-y);color:inherit;border-radius:3px;padding:0 2px}
.md-code{font:500 .86em 'SF Mono',ui-monospace,Menlo,monospace;background:var(--fill);padding:2px 6px;border-radius:6px}
.md-props{background:var(--card);border-radius:16px;padding:8px 14px;box-shadow:var(--sh-tile);margin:6px 0 18px;font-size:14px}
.pr-row{display:flex;align-items:center;height:34px;border-bottom:.5px solid var(--sep)}
.pr-k{flex:none;display:flex;align-items:center;gap:8px;width:150px;color:var(--label2);font:500 14px Inter}
.pr-v{font:500 14px Inter;color:var(--label);display:flex;gap:6px;min-width:0;overflow:hidden;white-space:nowrap}
.md-col.ph .pr-k{width:112px}.md-col.ph .banner{flex-wrap:wrap}.md-col.ph .banner .btn{margin-left:32px}
.pr-add{display:flex;align-items:center;gap:6px;height:34px;border:0;background:none;color:var(--tint-text);font:600 14px Inter;padding:0;cursor:pointer}
/* a UI control inside note content reads in the interface direction, at the note's own start edge */
.lm[dir=rtl] .md-props .pr-add[data-tr]{direction:rtl;width:fit-content}
/* the note column is content (left to right); its interface banners follow the interface */
.lm[dir=rtl] .md-col .banner{direction:rtl}
.md-dv{padding-top:26px;background:var(--fill3)}.md-dv table{background:var(--card)}
.md-tbl,.md-dv{margin:6px 0 18px;border-radius:14px;overflow:hidden;box-shadow:inset 0 0 0 .5px var(--sep-strong);position:relative}
.md-tbl table,.md-dv table{width:100%;border-collapse:collapse;font:500 15px Inter}
.md-tbl th,.md-dv th{text-align:left;font:600 13px Inter;color:var(--label2);background:var(--fill3);padding:9px 14px}
.md-tbl td,.md-dv td{padding:10px 14px;border-top:.5px solid var(--sep)}
.md-tbl td.num,.md-dv td.num{color:var(--label2);font-variant-numeric:tabular-nums}
.md-tasks{list-style:none;padding:0;margin:4px 0 16px}
.md-tasks li{display:flex;align-items:center;gap:12px;min-height:38px;line-height:1.4}
.md-cb{width:24px;height:24px;flex:none;border-radius:8px;border:1.8px solid var(--label3);background:none;display:grid;place-items:center;color:transparent;cursor:pointer;transition:all 200ms}
.md-tasks li.done .md-cb{background:var(--tint);border-color:var(--tint);color:#fff;animation:lm-pop 260ms cubic-bezier(.34,1.56,.64,1)}
.md-tasks li span{transition:color 240ms;background:linear-gradient(currentColor,currentColor) no-repeat 0 55%/0 1.5px;transition:background-size 320ms cubic-bezier(.2,.8,.2,1),color 240ms}
.md-tasks li.done span{color:var(--label3);background-size:100% 1.5px}
.md-callout{border-radius:14px;padding:12px 16px 14px;margin:6px 0 18px;background:color-mix(in srgb,var(--warn) 12%,transparent);box-shadow:inset 3px 0 0 var(--warn)}
.md-callout.tip{background:color-mix(in srgb,var(--success) 12%,transparent);box-shadow:inset 3px 0 0 var(--success)}
.md-callout.summary{background:var(--ai-soft);box-shadow:inset 3px 0 0 var(--ai)}
.co-h{display:flex;align-items:center;gap:8px;font:700 15px Inter;margin-bottom:4px}
.md-callout .co-h{color:color-mix(in srgb,var(--warn) 80%,var(--label))}.md-callout.tip .co-h{color:color-mix(in srgb,var(--success) 75%,var(--label))}.md-callout.summary .co-h{color:var(--ai)}
.co-b{line-height:1.55;font-size:.94em}
.md-math{position:relative;text-align:center;padding:18px 0 14px;margin:4px 0 16px;border-radius:14px;background:var(--fill3)}
.mx{font:400 26px 'Source Serif 4',Georgia,serif;letter-spacing:.3px}
.mx-n{font:500 13px Inter;color:var(--label2);margin:6px 0 2px}
.frac{display:inline-flex;flex-direction:column;vertical-align:middle;text-align:center;font-size:.78em;margin:0 3px}
.frac>span:first-child{border-bottom:1.4px solid currentColor;padding:0 4px}
.sqrt{white-space:nowrap}
.md-lang{position:absolute;right:10px;top:8px;font:600 11px Inter;color:var(--label3);letter-spacing:.03em}
.md-ink{margin:6px 0 18px;border-radius:16px;box-shadow:var(--sh-tile);background:var(--card);position:relative}
.md-ink.live{box-shadow:var(--sh-tile),0 0 0 1.5px var(--tint-soft)}
.ink-h{display:flex;align-items:center;gap:8px;height:36px;padding:0 14px;font:600 13px Inter;color:var(--label2)}
.ink-h svg{flex-shrink:0}.ink-h .seg{flex-shrink:0}
.ink-grip{position:absolute;left:50%;bottom:-7px;width:44px;height:6px;margin-left:-22px;border-radius:3px;background:var(--label4)}
.md-mm{position:relative;margin:6px 0 18px;padding:10px 0 4px;border-radius:14px;background:var(--fill3)}
.mm-box{fill:var(--card);stroke:var(--sep-strong);stroke-width:1}.mm-box.hot{stroke:var(--tint);stroke-width:1.6}
.mm-t{font:600 13px Inter;fill:var(--label)}.mm-s{font:500 12px Inter;fill:var(--label3)}
.mm-a{fill:none;stroke:var(--label3);stroke-width:1.4;stroke-linecap:round;stroke-linejoin:round}.mm-a.dash{stroke-dasharray:4 4}
.md-q{margin:6px 0 14px;padding:2px 0 2px 16px;border-left:3px solid var(--sep-strong);color:var(--label2);line-height:1.6}
.md-in{width:100%;border:0;outline:none;background:transparent;font:inherit;color:var(--label);padding:8px 0;caret-color:var(--tint)}
.md-in::placeholder{color:var(--label3)}
.md-add{animation:lm-rise 320ms cubic-bezier(.2,.8,.2,1) both}
.md-src{font:500 14px/24px 'SF Mono',ui-monospace,Menlo,monospace;color:var(--label);padding-top:14px}
.sx-ln{min-height:24px;white-space:pre-wrap}
.sx-m{color:var(--label3)}.sx-h{color:var(--label);font-weight:700}.sx-k{color:var(--tint-text)}.sx-l{color:var(--tint-text)}.sx-c{color:#B35A1F}.sx-t{color:var(--tint-text)}.sx-x{color:var(--success);font-weight:700}
[data-theme=dark] .sx-c{color:#F0A56A}
.md-read{font-family:'Source Serif 4',Georgia,serif;font-size:calc(var(--md-fs) + 2px)}
.md-read .md-h1,.md-read .md-h2{font-family:'Source Serif 4',Georgia,serif;letter-spacing:-.3px}
.md-read .md-p{line-height:1.7}
.md-read .md-props{box-shadow:none;background:transparent;padding:0;border-top:.5px solid var(--sep);border-radius:0}
.slash{position:absolute;width:320px;max-height:360px;overflow:auto;z-index:70}
.sl-i{display:flex;align-items:center;gap:12px;width:100%;height:46px;padding:0 12px;border:0;background:none;border-radius:14px;font:500 15px Inter;color:var(--label);text-align:left;cursor:pointer}
.sl-i:hover{background:var(--fill)}
.sl-i .ic{width:30px;height:30px;border-radius:9px;background:var(--fill);display:grid;place-items:center;flex:none}
.sl-i small{margin-left:auto;color:var(--label3);font:500 12px Inter}
.fbar-wrap{position:absolute;left:0;bottom:20px;display:flex;justify-content:center;z-index:30;pointer-events:none;transition:right 460ms cubic-bezier(.2,.8,.2,1)}
.fbar{pointer-events:auto;max-width:calc(100% - 32px);overflow-x:auto;scrollbar-width:none;display:flex;align-items:center;gap:2px;padding:0 8px;height:56px;z-index:30}
.fbar .gbtn{width:40px;height:40px}
.fbar .gsep{height:24px}
/* the side panel is interface, not note content: no md- prefix, so it translates and mirrors */
.note-panel{position:absolute;right:16px;top:84px;bottom:16px;width:380px;border-radius:28px;background:var(--card);box-shadow:var(--sh-pop);z-index:25;display:flex;flex-direction:column;overflow:hidden;animation:mdpan 420ms cubic-bezier(.2,.8,.2,1) both}
@keyframes mdpan{from{opacity:0;transform:translateX(40px)}to{opacity:1;transform:none}}
.pn-head{display:flex;align-items:center;gap:10px;padding:14px 14px 8px 20px;font:700 18px 'Inter Tight',Inter;letter-spacing:-.3px}
.pn-body{flex:1;overflow-y:auto;padding:0 16px 20px;scrollbar-width:none}
.pn-sec{font:600 13px Inter;color:var(--label2);margin:18px 4px 8px;display:flex;align-items:center;justify-content:space-between}
.mention{padding:10px 12px;border-radius:14px;background:var(--fill3);margin-bottom:8px}
.mention b{display:block;font:600 14.5px Inter;margin-bottom:2px}
.mention span{font:500 13px/18px Inter;color:var(--label2)}
.ol-i{display:block;width:100%;text-align:left;border:0;background:none;padding:7px 10px;border-radius:10px;font:500 14.5px Inter;color:var(--label);cursor:pointer}
.ol-i.o2{padding-left:24px;color:var(--label2)}
.ol-i:hover{background:var(--fill)}
.gnode{transition:opacity 420ms cubic-bezier(.2,.8,.2,1)}
.gn{fill:var(--card);stroke:var(--sep-strong);stroke-width:1}.gn.c{fill:var(--tint);stroke:none}.gn.miss{fill:none;stroke:var(--label3);stroke-dasharray:3 3}
.gt{font:600 11.5px Inter;fill:var(--label)}.gt.s{fill:var(--label2);font-weight:500}
.ge{stroke:var(--sep-strong);stroke-width:1.2}.ge.miss{stroke-dasharray:3 3}
.ver{display:flex;flex-direction:column;gap:2px;width:100%;text-align:left;border:0;background:none;padding:10px 12px;border-radius:14px;cursor:pointer;color:var(--label)}
.ver.on{background:var(--tint-soft)}
.ver b{font:600 14.5px Inter}.ver span{font:500 12.5px Inter;color:var(--label2)}
.rsn{display:inline-flex;align-items:center;height:20px;padding:0 7px;border-radius:6px;font:700 10.5px/20px Inter;letter-spacing:.03em;background:var(--fill);color:var(--label2);width:max-content;margin-top:3px}
.rsn.out{background:color-mix(in srgb,var(--warn) 18%,transparent);color:color-mix(in srgb,var(--warn) 70%,var(--label))}
.rsn.big{background:color-mix(in srgb,var(--danger) 14%,transparent);color:var(--danger)}
.rsn.res{background:var(--tint-soft);color:var(--tint-text)}
.vname{font:600 12px Inter;color:var(--tint-text);display:flex;gap:4px;align-items:center}
.diff{font:400 16px/1.65 'Source Serif 4',Georgia,serif;color:var(--label)}
.diff h4{font:700 20px 'Source Serif 4',Georgia,serif;margin:4px 0 8px}
.dadd{background:color-mix(in srgb,var(--success) 22%,transparent);border-radius:3px;padding:0 2px}
.ddel{background:color-mix(in srgb,var(--danger) 16%,transparent);color:var(--danger);text-decoration:line-through;border-radius:3px;padding:0 2px}
.tplc{display:flex;flex-direction:column;gap:8px;border:0;background:none;padding:0;cursor:pointer;text-align:left;color:var(--label)}
.tplc .pg{height:150px;border-radius:14px;background:var(--card);box-shadow:var(--sh-tile);padding:12px;font:500 9px/13px Inter;color:var(--label2);overflow:hidden}
.tplc .pg b{display:block;font:700 12px Inter;color:var(--label);margin-bottom:6px}
.tplc .pg i{font-style:normal;background:var(--tint-soft);color:var(--tint-text);border-radius:3px;padding:0 2px}
.tplc>span{font:600 14px Inter}.tplc>small{font:500 12px Inter;color:var(--label2);margin-top:-6px}
.fld{background:var(--tint-soft);color:var(--tint-text);border-radius:4px;padding:0 3px;font-weight:600}
.draft{display:flex;gap:12px;align-items:flex-start;padding:12px 14px;border-radius:16px;background:var(--card);margin-bottom:8px;cursor:pointer;border:0;width:100%;text-align:left;color:var(--label);box-shadow:var(--sh-tile)}
.draft .md-cb{margin-top:1px}.draft.on .md-cb{background:var(--tint);border-color:var(--tint);color:#fff}
.draft b{display:block;font:600 15px/20px Inter}.draft span{font:500 13.5px/19px Inter;color:var(--label2)}
.src{display:inline-grid;place-items:center;min-width:16px;height:16px;padding:0 4px;border-radius:5px;background:var(--ai-soft);color:var(--ai);font:700 10px Inter;vertical-align:2px;margin-left:3px}
.sumtxt{font:500 15.5px/1.6 Inter;color:var(--label)}
.sumtxt li{margin-bottom:6px}
.bub{max-width:86%;padding:10px 14px;border-radius:20px;font:500 15px/21px Inter;margin-bottom:10px}
.bub.me{margin-left:auto;background:var(--tint);color:#fff;border-bottom-right-radius:6px}
.bub.it{background:var(--fill);color:var(--label);border-bottom-left-radius:6px}
.dots{display:inline-flex;gap:4px}.dots i{width:7px;height:7px;border-radius:50%;background:var(--label3);animation:lm-pulse 1s infinite}.dots i:nth-child(2){animation-delay:.15s}.dots i:nth-child(3){animation-delay:.3s}
.vw-chip{flex:none}
.lp-p0 .md-p.act,.lp-p1 .md-tbl,.lp-p2 .md-tasks,.lp-p3 .md-callout{box-shadow:0 0 0 6px color-mix(in srgb,var(--ai) 16%,transparent);background:color-mix(in srgb,var(--ai) 10%,var(--bg));border-radius:12px;transition:box-shadow 300ms,background 300ms}
.lp-on{background:color-mix(in srgb,var(--ai) 12%,transparent);border-radius:8px;box-shadow:0 0 0 6px color-mix(in srgb,var(--ai) 12%,transparent);transition:background 300ms}
.banner{display:flex;align-items:center;gap:12px;padding:12px 14px;border-radius:16px;background:var(--card);box-shadow:var(--sh-tile);margin:12px 0 6px;font:500 14px/19px Inter}
.banner.warn{background:color-mix(in srgb,var(--danger) 10%,var(--card));box-shadow:inset 0 0 0 1px color-mix(in srgb,var(--danger) 30%,transparent)}
.banner .bt{flex:1}.banner b{display:block;font:600 14.5px Inter}
.tab-pill{position:absolute;top:28px;left:50%;transform:translateX(-50%);height:52px;display:flex;align-items:center;gap:2px;padding:0 6px;z-index:20}
.tabx{display:flex;align-items:center;gap:7px;height:40px;padding:0 14px;border-radius:999px;border:0;background:none;font:600 14px Inter;color:var(--label2);cursor:pointer;white-space:nowrap}
.tabx.on{background:var(--card);color:var(--label);box-shadow:0 1px 4px rgba(0,0,0,.12)}
.lock-wrap{position:absolute;left:0;right:0;top:200px;display:flex;flex-direction:column;align-items:center;gap:10px;text-align:center}
.lock-ic{width:84px;height:84px;border-radius:26px;background:var(--fill);display:grid;place-items:center;color:var(--label2);margin-bottom:6px}
.prev-card{position:absolute;width:340px;z-index:72}
.diffp{padding:10px 12px;border-radius:12px;margin-bottom:8px;font:500 14.5px/21px Inter}
.diffp.ch{background:color-mix(in srgb,var(--warn) 12%,transparent)}.diffp.ad{background:color-mix(in srgb,var(--success) 12%,transparent)}.diffp.rm{background:color-mix(in srgb,var(--danger) 10%,transparent)}
.diffp small{display:block;font:700 10.5px Inter;letter-spacing:.04em;color:var(--label2);margin-bottom:3px}
.diffp.mine{box-shadow:inset 0 0 0 1.5px var(--tint)}
.cal{display:grid;grid-template-columns:repeat(7,1fr);gap:4px;text-align:center;font:500 14px Inter}
.cal span{height:36px;display:grid;place-items:center;border-radius:50%;position:relative}
.cal span.h::after{content:'';position:absolute;bottom:4px;width:4px;height:4px;border-radius:2px;background:var(--tint)}
.cal span.on{background:var(--tint);color:#fff}.cal span.d{color:var(--label3);font-size:12px}
.chooser{display:grid;grid-template-columns:1fr 1fr;gap:14px}
.choice{border:0;border-radius:22px;background:var(--card);box-shadow:var(--sh-tile);padding:16px;text-align:left;cursor:pointer;color:var(--label);display:flex;flex-direction:column;gap:8px}
.choice .pv{height:150px;border-radius:14px;background:var(--bg2);padding:12px;font:500 11px/16px Inter;color:var(--label2);overflow:hidden}
.choice b{font:700 17px Inter}.choice span{font:500 13.5px/19px Inter;color:var(--label2)}
.choice.on{box-shadow:var(--sh-tile),0 0 0 2px var(--tint)}
.ph-fbar{position:absolute;left:12px;right:12px;bottom:30px;height:54px;display:flex;align-items:center;overflow-x:auto;scrollbar-width:none;padding:0 6px;gap:2px;z-index:30}
.ph-fbar .gbtn{flex:none;width:40px;height:40px}
`;

// ---------- shared pieces ----------
const fb = (ic, label, onClick, on) => `<button class="gbtn${on ? ` {{ ${on} }}` : ''}" aria-label="${label}" onClick="{{ ${onClick} }}">${icon(ic, 20, { sw: 1.8 })}</button>`;
const gsep = '<span class="gsep"></span>';
const SIMPLE = [fb('textFormat', 'Text style', 'open.font'), fb('bold', 'Bold', 'fmtFlip.b', 'fmtC.b'), fb('listBullet', 'List', 'ins.task'), fb('checklist', 'Checklist', 'ins.task'), fb('link', 'Link', 'startLink'), fb('wikiLink', 'Link to a note', 'startLink'), fb('image', 'Photo', 'ins.img'), fb('handwriting', 'Handwriting', 'ins.ink'), fb('more', 'More blocks', 'startSlash')].join('');
const ADV = [fb('heading', 'Heading', 'ins.h'), fb('bold', 'Bold', 'fmtFlip.b', 'fmtC.b'), fb('italic', 'Italic', 'fmtFlip.i', 'fmtC.i'), fb('strike', 'Strikethrough', 'fmtFlip.s', 'fmtC.s'), fb('highlight', 'Highlight', 'fmtFlip.hl', 'fmtC.hl'), fb('code', 'Code', 'fmtFlip.c', 'fmtC.c'), gsep,
  fb('link', 'Link', 'startLink'), fb('wikiLink', 'Link to a note', 'startLink'), fb('listBullet', 'Bulleted list', 'ins.task'), fb('listNumber', 'Numbered list', 'ins.task'), fb('checkSquare', 'Task', 'ins.task'), fb('quote', 'Quote', 'ins.quote'), fb('callout', 'Callout', 'ins.callout'), gsep,
  fb('code', 'Code block', 'ins.code'), fb('sigma', 'Math', 'ins.math'), fb('table', 'Table', 'ins.table'), fb('handwriting', 'Handwriting block', 'ins.ink'), fb('image', 'Image', 'ins.img'), fb('reminder', 'Date and reminder', 'ins.date')].join('');

const SLASH_IC = { ink: 'handwriting', table: 'table', callout: 'callout', math: 'sigma', code: 'code', mermaid: 'diagram', cols: 'columns', cols3: 'columns', embed: 'embed', tpl: 'template', more: 'more' };
const SLASH_SUB = { ink: 'Draw with Pencil', table: '3 × 3', callout: '13 types', math: 'KaTeX', code: '40 languages', mermaid: 'Flowchart, sequence', cols: '', cols3: '', embed: '![[ ]]', tpl: 'From Templates', more: 'Dataview, Base, Div' };
function slashMenu(style) {
  return `<div class="menu slash anim-pop" style="${style}" role="listbox" aria-label="Blocks"><div class="menu-head">Blocks</div>${D.slash.map(([k, label]) => when(`sl.${k}`, `<button class="sl-i" onClick="{{ ins.${k} }}"><span class="ic">${icon(SLASH_IC[k], 17)}</span>${label}<small>${SLASH_SUB[k]}</small></button>`)).join('')}
${when('slNone', '<div style="padding:12px 14px;font:500 14px Inter;color:var(--label2)">No block called “{{ typed }}”</div>')}</div>`;
}
function linkMenu(style) {
  const ic = { lab: 'recording', lec: 'notebook', read: 'note', plan: 'whiteboard', sour: 'note', ch3: 'pdf' };
  return `<div class="menu slash anim-pop" style="${style}" role="listbox" aria-label="Link to a note"><div class="menu-head">Link to a note</div>${D.links.map(([k, label]) => when(`lk.${k}`, `<button class="sl-i" onClick="{{ lp.${k} }}"><span class="ic">${icon(ic[k], 17)}</span>${label}</button>`)).join('')}
${when('linkQ', `<button class="sl-i" onClick="{{ lp.make }}"><span class="ic">${icon('plus', 17)}</span>Create “{{ newLink }}”<small>New note</small></button>`)}</div>`;
}

// Blocks added by typing, the slash menu or the formatting bar.
function addedBlocks(dev) {
  const w = dev === 'ipad' ? 690 : 360;
  return each('added', 'a', `<div class="md-add">
${when('a.isP', '<p class="md-p">{{ a.text }}<sc-if value="{{ a.hasLink }}" hint-placeholder-val="{{ false }}"> <a class="md-wl">{{ a.link }}</a></sc-if></p>')}
${when('a.isH', '<h2 class="md-h2">New section</h2>')}
${when('a.isQuote', '<blockquote class="md-q">Quote</blockquote>')}
${when('a.isTask', `<ul class="md-tasks"><li><span class="md-cb" aria-hidden="true">${icon('check', 13, { sw: 2.8 })}</span><span>New task</span></li></ul>`)}
${when('a.isTable', '<div class="md-tbl"><table><thead><tr><th>Column 1</th><th>Column 2</th><th>Column 3</th></tr></thead><tbody><tr><td>&#8203;</td><td></td><td></td></tr><tr><td>&#8203;</td><td></td><td></td></tr></tbody></table></div>')}
${when('a.isCallout', `<div class="md-callout tip"><div class="co-h">${icon('info', 17, { sw: 2 })}Note</div><div class="co-b ter">Type the callout text</div></div>`)}
${when('a.isMath', '<div class="md-math"><div class="mx"><i>W</i> = <i>nRT</i> ln(<i>V</i><sub>2</sub>/<i>V</i><sub>1</sub>)</div></div>')}
${when('a.isCode', '<div class="md-math" style="text-align:left;padding:14px 16px;font:500 14px/22px \'SF Mono\',ui-monospace,monospace"><span class="md-lang">Python</span><span style="color:#B35A1F">def</span> efficiency(tc, th):<br>&nbsp;&nbsp;&nbsp;&nbsp;<span style="color:#B35A1F">return</span> 1 - tc / th</div>')}
${when('a.isMm', `<div class="md-mm"><span class="md-lang">Mermaid</span>${mermaidSvg(dev)}</div>`)}
${when('a.isCols', '<div style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin:6px 0 16px"><div class="md-math" style="margin:0;padding:22px;color:var(--label3);font:500 14px Inter">Column 1</div><div class="md-math" style="margin:0;padding:22px;color:var(--label3);font:500 14px Inter">Column 2</div></div>')}
${when('a.isCols3', '<div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:10px;margin:6px 0 16px"><div class="md-math" style="margin:0;padding:22px;color:var(--label3);font:500 14px Inter">1</div><div class="md-math" style="margin:0;padding:22px;color:var(--label3);font:500 14px Inter">2</div><div class="md-math" style="margin:0;padding:22px;color:var(--label3);font:500 14px Inter">3</div></div>')}
${when('a.isEmbed', `<div class="banner">${icon('embed', 20)}<span class="bt"><b>Embedded: Reading list</b>12 papers · 3 read this month</span></div>`)}
${when('a.isTpl', `<div class="md-callout summary" style="background:var(--fill3);box-shadow:inset 3px 0 0 var(--tint)"><div class="co-h" style="color:var(--tint-text)">${icon('template', 17)}{{ a.text }}</div><div class="co-b"><b>Topic</b> · <b>Key ideas</b> · <b>Questions</b> · <b>Summary</b></div></div>`)}
${when('a.isDate', `<p class="md-p"><span class="token">${icon('reminder', 12)} Thu 11 Dec, 9:00</span> Reminder set</p>`)}
${when('a.isImg', `<div class="md-mm" style="height:150px;display:grid;place-items:center;color:var(--label3);font:500 14px Inter">${icon('image', 28)}<span>Choose a photo</span></div>`)}
${when('a.isInk', `<div class="md-ink live"><div class="ink-h">${icon('handwriting', 15)}<span>Handwriting</span>${S.segmented([['blank', 'Blank'], ['lined', 'Lined'], ['dotted', 'Dotted'], ['grid', 'Grid']].map(([k, l]) => ({ label: l, on: 'ib.' + k, onClick: 'ibSet.' + k })), { small: true, style: 'margin-left:auto' })}</div><div class="page {{ ibCls }}" style="position:relative;height:160px;--gap:${dev === 'ipad' ? 30 : 24}px;border-radius:0 0 16px 16px"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('nb')}>${K.INK_SVG(w, 160, 'nb')}</div></div><div class="ink-grip"></div></div>`)}
</div>`, 0);
}

function docBody(dev) {
  const live = (id) => id === 'thesis' ? markFind(renderDoc(id, 'live', dev)) : renderDoc(id, 'live', dev), src = (id) => renderDoc(id, 'source', dev), rd = (id) => renderDoc(id, 'read', dev);
  const perDoc = (id) => `${when('v.live', live(id))}${when('v.source', `<div class="md-src">${src(id)}</div>`)}${when('v.read', `<div class="md-read">${rd(id)}</div>`)}`;
  const listenWrap = (id) => perDoc(id);
  const ro = `<h1 class="md-h1">Field notes, typed</h1><p class="md-p">Heron at the weir again, 7:10. Water high after two days of rain. The path past the mill is closed, walked the long way round.</p><p class="md-p">Typed up from the notebook page of 6 December.</p>`;
  return `
${when('sumIns', `<div class="md-callout summary md-add" style="margin-top:14px"><div class="co-h">${icon('sparkle', 16, { sw: 2 })}Summary ${ai()}<button class="btn btn-plain btn-s" style="margin-left:auto;height:26px" onClick="{{ sumRemove }}">Remove</button></div><div class="co-b">The thesis asks whether the Carnot bound holds for cycles that run in seconds.<span class="src">1</span> Chapter 4 waits for the new drift data<span class="src">2</span>, and the trap needs booking for Thursday and Friday.<span class="src">3</span></div></div>`)}
${when('d.web', `<div class="banner">${icon('globe', 20)}<span class="bt"><b>Saved from en.wikipedia.org</b>Fri 5 Dec 14:12 · pictures downloaded</span><button class="btn btn-tinted btn-s" onClick="{{ webRefresh }}">${icon('sync', 15)}Refresh from the web</button></div>`)}
${when('d.pdfnote', `<div class="banner">${icon('pdf', 20)}<span class="bt"><b>Notes on a PDF</b>Ch. 3 — Kinetic theory.pdf · 3 highlights, 1 note</span><a class="btn btn-tinted btn-s" href="${S.href(dev, 'PDF')}">Open the PDF</a></div>`)}
${when('saveFail', `<div class="banner warn anim-rise">${icon('warning', 20, { color: 'var(--danger)' })}<span class="bt"><b>Could not save the note. Your text is still here.</b>The folder is read-only on this device. Inkstead keeps trying.</span><button class="btn btn-gray btn-s" onClick="{{ retry }}">Try again</button></div>`)}
${when('d.thesis', listenWrap('thesis'))}${when('d.sour', perDoc('sour'))}${when('d.web', perDoc('web'))}${when('d.pdfnote', perDoc('pdfnote'))}${when('d.arn', perDoc('arn'))}${when('d.ro', ro)}
${when('d.locked', when('showDoc', `<h1 class="md-h1">Letters to Lena</h1><p class="md-p">Draft for the 14th. Thank you for the calibration file and for staying late on Friday.</p><button class="btn btn-gray btn-s" onClick="{{ lockAgain }}">${icon('lock', 15)}Lock now</button>`))}
${when('canType', `${addedBlocks(dev)}<div style="position:relative"><input class="md-in" aria-label="Write" placeholder="Start writing, or type / for blocks." value="{{ typed }}" onInput="{{ onType }}" onKeyDown="{{ onKey }}">
${when('slOn', slashMenu('left:0;bottom:48px;--origin:bottom left'))}${when('linkOn', linkMenu('left:0;bottom:48px;--origin:bottom left'))}</div>`)}`;
}

// Link previews for [[links]].
function previews(dev) {
  const card = (k, ic, title, sub, body, area, label) => when(`pv.${k}`, `${catcher('pvClose', 71)}<div class="popover prev-card anim-pop" style="${dev === 'ipad' ? 'left:50%;top:230px;margin-left:-170px' : 'left:31px;top:250px'}"><div style="padding:16px 18px 6px;display:flex;gap:10px;align-items:center">${icon(ic, 20)}<div><div style="font:600 16px Inter">${title}</div><div style="font:500 12.5px Inter;color:var(--label2)">${sub}</div></div></div><div style="padding:4px 18px 12px;font:500 14px/20px Inter;color:var(--label2)">${body}</div><div style="display:flex;gap:8px;padding:0 14px 14px"><a class="btn btn-filled" style="flex:1" href="${S.href(dev, area)}">${label}</a><button class="btn btn-gray" onClick="{{ pvClose }}">Close</button></div></div>`);
  return card('lab', 'recording', 'Lab meeting 3 Dec', 'Recording · 42:18 · transcript', '“Then I book the trap for Thursday and Friday and take the full 10<sup>5</sup> cycles.” Sam, 0:44', 'Voice', 'Open the recording') +
    card('read', 'note', 'Reading list', 'Note · Thesis · Thu', '12 papers. Reading now: Schmiedl and Seifert, Efficiency at maximum power. Next: Blickle and Bechinger, Realization of a micrometre-sized stochastic heat engine.', 'Knowledge', 'Open in Reading log') +
    card('plan', 'whiteboard', 'Thesis plan', 'Whiteboard · Thesis · Fri', 'Five frames: Question, Chapters, Setup, Risks, Timeline. Last change from Sam\'s iPhone.', 'Whiteboard', 'Open the whiteboard') +
    card('ch3', 'pdf', 'Ch. 3 — Kinetic theory.pdf', 'PDF · page 12 of 38', '3 highlights and 1 note. Last read today 9:12.', 'PDF', 'Open the PDF');
}

// ---------- panels (iPad side panel, iPhone sheet) ----------
function graphSvg(w, h) {
  const cx = w / 2, cy = h / 2;
  const N = {
    lab: [-0.30, -0.30, 'Lab meeting 3 Dec'], plan: [0.27, -0.33, 'Thesis plan'], read: [0.36, 0.05, 'Reading list'], web: [-0.38, 0.06, 'Carnot heat engine'], morn: [-0.10, 0.36, 'Morning pages'], ch4: [0.22, 0.33, 'Chapter 4 — Results'],
    slides: [0.40, -0.42, 'Finite-time Carnot…'], lec14: [-0.44, 0.40, 'Lecture 14'], ch3: [-0.46, -0.10, 'Ch. 3 — Kinetic…'], day: [0.06, 0.46, '2026-12-08'], over: [0.46, 0.30, 'The Overstory'], pset: [-0.12, -0.46, 'Problem set 6'],
  };
  const P = (k) => [cx + N[k][0] * w * 0.78, cy + N[k][1] * h * 0.84];
  const parent = { slides: 'plan', lec14: 'morn', ch3: 'web', day: 'morn', over: 'read', pset: 'lab' };
  let edges = '', nodes = '';
  D.graph.forEach((n) => {
    const [x, y] = P(n.id); const [px, py] = parent[n.id] ? P(parent[n.id]) : [cx, cy];
    const miss = n.id === 'ch4';
    edges += `<g class="gnode" style="{{ g.${n.id} }}"><line x1="${px.toFixed(1)}" y1="${py.toFixed(1)}" x2="${x.toFixed(1)}" y2="${y.toFixed(1)}" class="ge${miss ? ' miss' : ''}"/></g>`;
    nodes += `<g class="gnode" style="{{ g.${n.id} }}"><circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${n.d === 1 ? 7 : 5}" class="gn${miss ? ' miss' : ''}"/><text x="${x.toFixed(1)}" y="${(y + 20).toFixed(1)}" text-anchor="middle" class="gt${n.d > 1 ? ' s' : ''}">${N[n.id][2]}</text></g>`;
  });
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" style="display:block" aria-label="Local graph">${edges}${nodes}<circle cx="${cx}" cy="${cy}" r="11" class="gn c anim-pulse"/><text x="${cx}" y="${cy + 28}" text-anchor="middle" class="gt" style="font-weight:700">{{ doc.title }}</text></svg>`;
}

function infoPanel(dev) {
  const w = dev === 'ipad' ? 348 : 370;
  return `<div style="padding:4px 0 8px">${S.segmented([{ label: 'Info', onClick: 'ptab.info', on: 'ptc.info' }, { label: 'Graph', onClick: 'ptab.graph', on: 'ptc.graph' }])}</div>
${when('pt.info', `<div class="anim-fade">
<div class="pn-sec">Properties<button class="btn btn-plain btn-s" style="height:24px" onClick="{{ open.yaml }}">Edit as YAML</button></div>
<div class="list">${each('props', 'p', `<div class="row" style="min-height:44px"><span class="row-main"><span class="row-title" style="color:var(--label2);font-size:14px">{{ p.k }}</span></span><span style="font:500 15px Inter">{{ p.v }}</span></div>`)}<button class="row" style="min-height:44px;width:100%;border:0;background:none;color:var(--tint-text);font:600 15px Inter;cursor:pointer" onClick="{{ propAdd }}">${icon('plus', 16, { sw: 2 })}<span style="margin-left:8px">Add property</span></button></div>
<div class="pn-sec">Tags</div><div style="display:flex;gap:6px;flex-wrap:wrap">${each('tags', 't', '<span class="chip" style="height:30px">{{ t }}</span>', 2)}<button class="chip" style="height:30px;color:var(--tint-text)" onClick="{{ open.tags }}">${icon('plus', 14, { sw: 2 })}Add tag</button></div>
<div class="pn-sec"><span>Linked mentions ({{ linkedN }})</span></div>${each('linked', 'm', '<div class="mention"><b>{{ m.title }}</b><span>{{ m.sub }}</span></div>', 2)}
<div class="pn-sec"><span>Unlinked mentions ({{ unlinkedN }})</span></div>${each('unlinked', 'm', `<div class="mention" style="display:flex;gap:10px;align-items:center"><div style="flex:1"><b>{{ m.title }}</b><span>{{ m.sub }}</span></div><sc-if value="{{ m.notDone }}" hint-placeholder-val="{{ true }}"><button class="btn btn-tinted btn-s" onClick="{{ m.link }}">Link</button></sc-if><sc-if value="{{ m.done }}" hint-placeholder-val="{{ false }}"><span class="ok" style="font:600 13px Inter;display:flex;gap:4px;align-items:center">${icon('check', 14, { sw: 2.4 })}Linked</span></sc-if></div>`, 1)}
<div class="pn-sec">Details</div><div class="list">${each('details', 'x', '<div class="row" style="min-height:40px"><span class="row-main"><span class="row-title" style="font-size:14px;color:var(--label2)">{{ x.k }}</span></span><span style="font:500 14px Inter;max-width:200px;text-align:right">{{ x.v }}</span></div>', 3)}</div>
<div class="pn-sec">Outline</div>${each('outline', 'o', '<button class="ol-i {{ o.l }}" onClick="{{ outlineGo }}">{{ o.t }}</button>', 3)}
</div>`)}
${when('pt.graph', `<div class="anim-fade"><div style="border-radius:18px;background:var(--bg2);margin-top:6px;overflow:hidden">${graphSvg(w, dev === 'ipad' ? 300 : 290)}</div>
<div style="display:flex;align-items:center;justify-content:space-between;margin:12px 2px"><span style="font:600 14px Inter">Depth</span>${S.segmented([{ label: '1', onClick: 'setDepth.1', on: 'depthC.1' }, { label: '2', onClick: 'setDepth.2', on: 'depthC.2' }, { label: '3', onClick: 'setDepth.3', on: 'depthC.3' }], { small: true, style: 'width:150px' })}</div>
<div class="list">${sw('Missing notes', 'gf.missing', 'gfFlip.missing')}${sw('Daily notes', 'gf.daily', 'gfFlip.daily')}${sw('Notebooks and handwriting pages', 'gf.hand', 'gfFlip.hand')}${sw('PDFs and files', 'gf.pdf', 'gfFlip.pdf')}</div>
<div class="list-foot sec">{{ gCount }} of at most 300 notes. Tags and folders filter in the full graph.</div>
<a class="btn btn-gray btn-wide" style="margin-top:10px" href="${S.href(dev, 'Knowledge')}">${icon('fullscreen', 17)}Full screen</a></div>`)}`;
}

function viewsPanel() {
  return `<div style="display:flex;gap:6px;overflow-x:auto;scrollbar-width:none;padding:2px 0 10px">${D.viewNames.map(([k, n]) => `<button class="chip vw-chip {{ vwC.${k} }}" onClick="{{ vwSet.${k} }}">${n}</button>`).join('')}</div>
${when('vStale', `<div class="banner anim-rise" style="margin-top:0">${icon('history', 18)}<span class="bt"><b>Section “This week” changed</b>Since this view was made yesterday</span><button class="btn btn-tinted btn-s" onClick="{{ vUpdate }}">Update</button></div>`)}
${when('vw.overview', `<div class="sumtxt anim-fade"><p>A thesis on finite-time Carnot engines built from one trapped bead.<span class="src">1</span> Four chapters; chapter 4 waits for data.<span class="src">2</span></p><p>Open problem: thermal drift of the mount, 40 nm over ten minutes.<span class="src">3</span> The plan is to re-run with the new mount.<span class="src">4</span></p></div>`)}
${when('vw.key', '<ul class="sumtxt anim-fade" style="padding-left:18px"><li>Main question: does the Carnot bound hold in seconds?<span class="src">1</span></li><li>Drift is thermal, not the laser.<span class="src">3</span></li><li>Curzon-Ahlborn gives the efficiency at maximum power.<span class="src">5</span></li></ul>')}
${when('vw.act', '<ul class="sumtxt anim-fade" style="padding-left:18px"><li>Book the trap for Thursday and Friday.<span class="src">4</span></li><li>Plot the efficiency spread for chapter 4.<span class="src">4</span></li><li>Send the outline to Dr. Okafor.<span class="src">4</span></li></ul><button class="btn btn-tinted btn-s" onClick="{{ vTasks }}">Make tasks from action items</button>')}
${when('vw.cornell', '<div class="sumtxt anim-fade" style="display:grid;grid-template-columns:110px 1fr;gap:8px 12px"><b>Question</b><span>Carnot bound in finite time?<span class="src">1</span></span><b>Problem</b><span>Thermal drift of the mount.<span class="src">3</span></span><b>Summary</b><span>Four chapters, one blocked on data.<span class="src">2</span></span></div>')}
${D.viewNames.filter(([k]) => !['overview', 'key', 'act', 'cornell'].includes(k)).map(([k, n]) => when(`vw.${k}`, `<div class="sumtxt anim-fade"><p>${{ outline: '1 Introduction · 2 Theory · 3 Setup · 4 Results · 5 Discussion', timeline: '12 Sep first outline · 3 Dec drift found · 11-12 Dec trap booked · 1 Feb due', gloss: '<b>Carnot bound</b>: the highest efficiency between two reservoirs. <b>Drift</b>: slow movement of the trapped bead.', qs: 'Why is the drift thermal? What efficiency do we expect at maximum power?', mind: 'Thesis → Theory, Setup (trap, mount, drift), Results (efficiency spread)', compare: 'Carnot efficiency against Curzon-Ahlborn at the same temperatures.', pros: 'New mount: less drift; costs two days of trap time.', guide: 'Learn the Carnot and Curzon-Ahlborn efficiencies, then the drift problem.', own: 'Methods: optical trap, laser heating, 10<sup>5</sup> cycles per run.' }[k]}<span class="src">1</span></p></div>`)).join('')}
<div style="display:flex;gap:8px;flex-wrap:wrap;margin:14px 0 4px"><button class="btn btn-gray btn-s" onClick="{{ vCopy }}">${icon('callout', 15)}Copy to note as callout</button><button class="btn btn-gray btn-s" onClick="{{ vWeb }}">${icon('globe', 15)}Add a web page as a source</button><button class="btn btn-gray btn-s" onClick="{{ open.newView }}">${icon('plus', 15)}New view</button></div>
<div class="pn-sec">Sources</div><div style="font:500 13px/20px Inter;color:var(--label2)"><span class="src">1</span> Working title paragraph · <span class="src">2</span> Chapters table · <span class="src">3</span> Drift callout · <span class="src">4</span> This week · <span class="src">5</span> Key result</div>
<div class="list" style="margin-top:14px">${sw('Keep views up to date', 'keepUp', 'keepUpFlip', 'Views update when the note changes')}${sw('Default views for new notes', 'defViews', 'defViewsFlip', 'Overview and Key points')}</div>
<div class="list-foot sec">Saved next to the note as Thesis outline.views/. Turn AI off in Settings, AI.</div>`;
}

function askPanel() {
  return `<div style="display:flex;align-items:center;gap:8px;margin:2px 0 12px"><span style="font:500 13px Inter;color:var(--label2)">Passages per question</span>${S.segmented([{ label: '4', onClick: 'pass.a', on: 'passC.4' }, { label: '8', onClick: 'pass.b', on: 'passC.8' }, { label: '16', onClick: 'pass.c', on: 'passC.16' }], { small: true, style: 'width:140px;margin-left:auto' })}</div>
${when('askEmpty', `<div style="text-align:center;padding:30px 10px 10px;color:var(--label2);font:500 14px/20px Inter">${icon('ask', 30, { color: 'var(--ai)' })}<div style="font:600 16px Inter;color:var(--label);margin:8px 0 4px">Ask about this note</div>Answers come from this note and cite it. If the answer is not there, it says so.</div>
<div style="display:flex;flex-direction:column;gap:8px;margin-top:10px"><button class="chip" style="justify-content:flex-start" onClick="{{ askChip.a }}">What is still blocking chapter 4?</button><button class="chip" style="justify-content:flex-start" onClick="{{ askChip.b }}">Who is the second reader?</button></div>`, true)}
${each('askT', 't', `<div class="bub me anim-rise">{{ t.q }}</div><sc-if value="{{ t.busy }}" hint-placeholder-val="{{ false }}"><div class="bub it"><span class="dots"><i></i><i></i><i></i></span></div></sc-if>
<sc-if value="{{ t.ready }}" hint-placeholder-val="{{ true }}"><sc-if value="{{ t.a1 }}" hint-placeholder-val="{{ true }}"><div class="bub it anim-rise">Chapter 4 needs the new drift data first.<span class="src">1</span> That means booking the trap for Thursday and Friday<span class="src">2</span> and then plotting the efficiency spread.<span class="src">2</span></div></sc-if>
<sc-if value="{{ t.a2 }}" hint-placeholder-val="{{ false }}"><div class="bub it anim-rise">That is not in your notes. The outline names Dr. Okafor as supervisor, but no second reader.<span class="src">3</span></div></sc-if>
<sc-if value="{{ t.a3 }}" hint-placeholder-val="{{ false }}"><div class="bub it anim-rise">I could not find that in this note.</div></sc-if></sc-if>`, 0)}
<div style="display:flex;gap:8px;margin-top:10px"><button class="btn btn-gray btn-s" onClick="{{ askNew }}">New chat</button><button class="btn btn-gray btn-s" onClick="{{ askSave }}">Save chat</button></div>
<div class="pn-sec">Sources</div><div style="font:500 13px/20px Inter;color:var(--label2)"><span class="src">1</span> Chapters table · <span class="src">2</span> This week · <span class="src">3</span> Properties</div>`;
}
const askInput = `<div style="display:flex;gap:8px;padding:10px 14px 14px;border-top:.5px solid var(--sep)"><input class="input" style="height:42px;border-radius:21px" aria-label="Ask" placeholder="Ask about this note" value="{{ askQ }}" onInput="{{ askType }}" onKeyDown="{{ askKey }}"><button class="btn btn-filled btn-icon" style="width:42px;height:42px;border-radius:21px;flex:none" aria-label="Send" onClick="{{ askSend }}">${icon('arrow', 18, { sw: 2.2, style: 'transform:rotate(-90deg)' })}</button></div>`;

// ---------- sheets, menus and alerts ----------
function overlays(dev) {
  const ip = dev === 'ipad';
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const R = ip ? 'right:24px;top:88px' : 'right:16px;top:104px';
  const moreMenu = S.menu({ style: R + ';z-index:90;width:290px' + (ip ? '' : ';max-height:740px;overflow:auto'), items: [
    { label: 'Find in note', icon: 'find', onClick: 'openFind', value: ip ? '⌘F' : '' }, { sep: true }, { label: 'Editor: {{ modeLabel }}', icon: 'textFormat', onClick: 'open.chooser' }, { label: 'Move to…', icon: 'move', onClick: 'open.move' }, { label: 'Insert template', icon: 'template', onClick: 'open.tpl' }, { label: 'Present', icon: 'present', href: S.href(dev, 'Slides') },
    { label: 'Version history', icon: 'history', onClick: 'open.history' }, { label: 'Graph', icon: 'graph', onClick: 'ptab.graph' }, { label: 'Font', icon: 'font', onClick: 'open.font' }, { label: 'Callouts and math', icon: 'callout', onClick: 'openMdSet' }, { label: 'Rename', icon: 'rename', onClick: 'open.rename' },
    { sep: true, if: 'aiShow' }, { head: 'AI · turn off in Settings', if: 'aiShow' }, { label: 'Listen', icon: 'headphones', onClick: 'listenOpen', if: 'listenShow' }, { label: 'Make cards from this note', icon: 'flashcard', onClick: 'open.cards', if: 'aiShow' }, { label: 'QUIZSLOT', aria: 'QUIZSLOT', onClick: 'openQuizNote', if: 'aiShow' }, { label: 'Summarize', icon: 'summarize', onClick: 'open.sum', if: 'aiShow' }, { label: 'Note views', icon: 'layers', onClick: 'panel.views', if: 'aiShow' }, { label: 'Ask about this note', icon: 'ask', onClick: 'panel.ask', if: 'aiShow' },
    { sep: true }, { label: 'Delete', icon: 'trash', danger: true, onClick: 'open.del' }] });
  const moreMenuX = moreMenu.replace(/<button class="menu-item"[^>]*aria-label="QUIZSLOT">.*?<\/button>/, when('aiQuiz', X.quizMenuItem()));
  const viewMenu = S.menu({ style: (ip ? 'right:176px;top:88px' : R) + ';z-index:90', items: [
    { label: 'Live', icon: 'edit', check: 'v.live', onClick: 'setView.live' }, { label: 'Source', icon: 'code', check: 'v.source', onClick: 'setView.source' }, { label: 'Reading', icon: 'readMode', check: 'v.read', onClick: 'setView.read' }] });
  const shareMenu = S.menu({ style: (ip ? 'right:120px;top:88px' : R) + ';z-index:90', items: [
    { label: 'Send as Markdown file', icon: 'note', onClick: 'shareDo.md' }, { label: 'Export as PDF', icon: 'pdf', onClick: 'shareDo.pdf' }, { label: 'Export as HTML', icon: 'web', onClick: 'shareDo.html' }, { sep: true }, { label: 'Copy note link', icon: 'link', onClick: 'shareDo.link' }, { label: 'Present', icon: 'present', href: S.href(dev, 'Slides') }, { label: 'Share library…', icon: 'people', href: S.href(dev, 'Share') }] });
  const newMenu = S.menu({ style: (ip ? 'right:24px;top:88px' : R) + ';z-index:90', items: [
    { label: 'New note', icon: 'note', onClick: 'newNote' }, { label: 'From template…', icon: 'template', onClick: 'open.tpl' }, { label: 'Daily note…', icon: 'calendar', onClick: 'open.daily' }, { label: 'Save a web page…', icon: 'globe', onClick: 'open.webAdd' }, { label: 'New database view', icon: 'base', href: S.href(dev, 'Knowledge') }] });
  const switchMenu = S.menu({ style: (ip ? 'left:50%;margin-left:-150px;top:88px' : 'left:16px;top:104px') + ';z-index:90;width:300px', items: [
    { head: 'Open notes' }, { label: 'Thesis outline', icon: 'note', check: 'd.thesis', onClick: 'pick.thesis' }, { label: 'Sourdough ratios', icon: 'note', check: 'd.sour', onClick: 'pick.sour' }, { label: 'Carnot heat engine', icon: 'globe', check: 'd.web', onClick: 'pick.web', aria: 'Open Carnot heat engine' },
    { label: 'Notes on Ch. 3 — Kinetic theory', icon: 'pdf', check: 'd.pdfnote', onClick: 'pick.pdfnote' }, { label: 'ملاحظات المحاضرة 14', icon: 'note', check: 'd.arn', onClick: 'pick.arn' }, { label: 'Letters to Lena', icon: 'lock', check: 'd.locked', onClick: 'pick.locked' }, { label: 'Field notes, typed', icon: 'note', check: 'd.ro', onClick: 'pick.ro' }, { label: 'Old export.md', icon: 'warning', check: 'd.broken', onClick: 'pick.broken' }] });
  const blocksMenu = S.menu({ style: (ip ? 'left:50%;margin-left:-160px;bottom:96px' : 'left:16px;bottom:100px') + ';z-index:90;width:320px', items: [
    { head: 'More types' }, { label: 'Dataview query', icon: 'table', onClick: 'ins.table' }, { label: 'Database view (Base)', icon: 'base', href: S.href(dev, 'Knowledge') }, { label: 'Div with a class', icon: 'square', onClick: 'ins.callout' }, { label: 'Date and reminder', icon: 'reminder', onClick: 'ins.date' }, { label: 'Quote', icon: 'quote', onClick: 'ins.quote' }, { sep: true }, { label: 'Callout types and macros…', icon: 'callout', onClick: 'openMdSet' }] });

  const history = sh({ title: 'Version history', width: ip ? 880 : undefined, height: ip ? 640 : undefined, trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `
<div style="display:${ip ? 'grid;grid-template-columns:280px 1fr;gap:18px' : 'block'};padding:${ip ? '0 22px 22px' : '0 16px 24px'}">
<div><div class="list-label">Thesis outline.md</div><div class="list" style="padding:4px">${each('vers', 'x', `<button class="ver {{ x.cls }}" onClick="{{ x.pick }}"><b>{{ x.day }}</b><span>{{ x.dev }} · {{ x.words }}</span><span class="rsn {{ x.rc }}">{{ x.reason }}</span><sc-if value="{{ x.hasName }}" hint-placeholder-val="{{ false }}"><span class="vname">${icon('tag', 12)}{{ x.name }}</span></sc-if></button>`, 5)}</div>
<div class="list-foot sec">A version is kept when you close the note, before a large change and when another device changes it.</div></div>
<div><div class="list-label">Changes against now · {{ ver.day }}</div><div class="card" style="padding:18px 20px;border-radius:22px;${ip ? 'height:400px;overflow:auto' : ''}"><div class="diff">
${when('vsel.0', '<h4>Thesis outline</h4><p>Working title: <i>Finite-time Carnot engines with a single trapped bead</i>. Main question: does the Carnot bound still hold when the cycle runs in seconds?</p><p><span class="dadd">Related notes: a Dataview block lists the notes tagged #thesis.</span></p>')}
${when('vsel.1', '<h4>This week</h4><p>Re-run the drift test with the new mount. <span class="dadd">Book the trap for Thursday and Friday.</span> Plot the efficiency spread<span class="ddel"> for chapters 3 and</span><span class="dadd"> for chapter</span> 4.</p>')}
${when('vsel.2', '<h4>Chapters</h4><p><span class="ddel">5 Outlook. Pressure-volume loops in optical traps, open questions and a short history of the Carnot cycle, from Sadi Carnot to stochastic thermodynamics.</span></p><p>4 Results, <span class="ddel">draft</span> <span class="dadd">waiting for data</span>.</p>')}
${when('vsel.3', '<h4>Key result</h4><p>η<sub>C</sub> = 1 − T<sub>c</sub>/T<sub>h</sub>. <span class="dadd">At maximum power: 1 − √(T<sub>c</sub>/T<sub>h</sub>).</span></p>')}
${when('vsel.4', '<h4>Thesis outline</h4><p><span class="ddel">Working title: Heat engines with colloids.</span> <span class="dadd">Working title: Finite-time Carnot engines with a single trapped bead.</span></p>')}
</div></div>
<div style="display:flex;gap:8px;margin-top:14px;flex-wrap:wrap"><button class="btn btn-filled" onClick="{{ restoreAsk }}">${icon('restore', 17)}Restore</button><button class="btn btn-gray" onClick="{{ nameVer }}">${icon('tag', 17)}Name this version</button><button class="btn btn-gray" onClick="{{ copyVer }}">${icon('duplicate', 17)}Copy as a new note</button></div></div></div>` });

  const move = sh({ title: 'Move to', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Move', bold: true, onClick: 'moveDo' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">${S.list(Object.entries(D.folderNames).map(([k, n]) => S.listRow({ dot: L.T.folders[k] ? L.T.folders[k].dot : '#999', title: n, onClick: `mv.${k}`, right: `<span class="tint" style="opacity:0" aria-hidden="true"></span>` + when(`mvC.${k}`, icon('check', 18, { sw: 2.4, color: 'var(--tint)' })) })))}<div class="list-foot sec">Links to this note keep working after the move.</div></div>` });

  const tpl = sh({ title: 'Templates', width: ip ? 760 : undefined, leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
${when('tplGrid', `<div style="margin-bottom:14px">${S.segmented([{ label: 'All', onClick: 'tplTab.all', on: 'tplC.all' }, { label: 'My templates', onClick: 'tplTab.mine', on: 'tplC.mine' }, { label: 'Blank', onClick: 'tplTab.blank', on: 'tplC.blank' }])}</div>
${when('tplBlank', `<div class="empty anim-rise" style="padding:40px 0"><div class="empty-title">A blank note</div><div class="empty-body">No template, just a title.</div><div class="empty-actions"><button class="btn btn-filled" onClick="{{ newNote }}">Create blank note</button></div></div>`)}
<sc-if value="{{ tplAll }}" hint-placeholder-val="{{ true }}"><div class="anim-stagger" style="display:grid;grid-template-columns:repeat(${ip ? 3 : 2},1fr);gap:16px">
${[['lec', 'Lecture notes', 'Course, date, topic', '<b>{{course}} · Lecture</b>Date: <i>{{date}}</i><br>Topic: <i>{{topic}}</i><br><br>Key ideas<br>Questions<br>Summary'], ['meet', 'Meeting', 'People, decisions, tasks', '<b>Meeting</b>With: <i>{{people}}</i><br><br>Decisions<br>Tasks<br>- [ ] '], ['paper', 'Paper summary', 'Authors, claim, method', '<b>{{title}}</b>Authors: <i>{{authors}}</i><br>Claim<br>Method<br>What I doubt'], ['week', 'Weekly review', 'Done, next, stuck', '<b>Week {{week}}</b>Done<br>Next<br>Stuck on'], ['recipe', 'Recipe', 'Ingredients and steps', '<b>{{dish}}</b>Serves <i>{{n}}</i><br>Ingredients<br>Steps'], ['daily', 'Daily note', 'Date format YYYY-MM-DD', '<b>{{date}}</b>Today<br>- [ ] <br>Notes']].map(([k, n, s, pg]) => `<button class="tplc" onClick="{{ tplPick.${k} }}"><div class="pg">${pg.replace(/\{\{/g, '&#123;&#123;').replace(/\}\}/g, '&#125;&#125;')}</div><span>${n}</span><small>${s}</small></button>`).join('')}</div></sc-if>
<sc-if value="{{ tplMine }}" hint-placeholder-val="{{ false }}"><div style="display:grid;grid-template-columns:repeat(${ip ? 3 : 2},1fr);gap:16px"><button class="tplc" onClick="{{ tplPick.lec }}"><div class="pg"><b>Physics lecture</b>Lecture <i>&#123;&#123;n&#125;&#125;</i><br>Equations<br>Problems</div><span>Physics lecture</span><small>Default for Physics 201</small></button><button class="tplc" onClick="{{ tplPick.meet }}"><div class="pg"><b>Lab meeting</b>Drift<br>Trap time<br>Next steps</div><span>Lab meeting</span><small>Templates/Lab meeting.md</small></button></div></sc-if>`)}
${when('tplPicked', `<div class="anim-page"><button class="btn btn-plain" style="padding-left:0" onClick="{{ tplBack }}">${icon('back', 18, { sw: 2 })}All templates</button>
<div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif;margin:6px 0 4px">{{ tplName }}</div><div class="sec" style="font:500 14px Inter;margin-bottom:12px">Fill in the fields, they are highlighted in the note.</div>
<div class="list-label">Course</div>${S.segmented([{ label: 'Physics 201', onClick: 'tplSetC.a', on: 'tplCourseC.a' }, { label: 'Thesis', onClick: 'tplSetC.b', on: 'tplCourseC.b' }, { label: 'Journal', onClick: 'tplSetC.c', on: 'tplCourseC.c' }])}
<div class="list-label" style="margin-top:14px">Topic</div><input class="input" aria-label="Topic" placeholder="For example: entropy" value="{{ tplTopic }}" onInput="{{ tplTopicType }}">
<div class="card" style="margin-top:14px;padding:14px 16px;border-radius:18px;font:500 14px/22px Inter"><b><span class="fld">{{ tplCourse }}</span> · {{ tplName }}</b><br>Date: <span class="fld">Tue 9 Dec</span><br>Topic: <span class="fld">{{ tplTopic }}</span><br>Key ideas · Questions · Summary</div>
<div class="list" style="margin-top:14px">${sw('Use as the default for this folder', 'tplDef', 'tplDefFlip', 'New notes in this folder start from it')}</div>
<button class="btn btn-filled btn-wide btn-l" style="margin-top:16px" onClick="{{ tplUse }}">Insert template</button></div>`)}</div>` });

  const font = ip ? `<div class="popover anim-pop" style="right:24px;top:88px;width:320px;--origin:top right;z-index:90"><div style="padding:16px 18px">
<div style="font:600 16px Inter;margin-bottom:10px">Font</div>${S.segmented([{ label: 'Sans', onClick: 'setFont.inter', on: 'fontC.inter' }, { label: 'Serif', onClick: 'setFont.serif', on: 'fontC.serif' }, { label: 'Mono', onClick: 'setFont.mono', on: 'fontC.mono' }])}
<div style="display:flex;align-items:center;gap:12px;margin:16px 0 6px"><button class="btn btn-gray btn-icon btn-s" aria-label="Smaller" onClick="{{ fsMinus }}">${icon('textSize', 14)}</button><div class="progress" style="flex:1;{{ fsizeStyle }}"><i></i></div><button class="btn btn-gray btn-icon btn-s" aria-label="Larger" onClick="{{ fsPlus }}">${icon('textSize', 20)}</button></div>
<div class="sec" style="font:500 12.5px Inter;text-align:center">{{ fsize }} pt</div>
<div style="font:600 14px Inter;margin:14px 0 8px">Line width</div>${S.segmented([{ label: 'Readable', onClick: 'setWide.n', on: 'wideC.n' }, { label: 'Wide', onClick: 'setWide.w', on: 'wideC.w' }])}</div></div>`
    : sh({ title: 'Font', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="padding:0 16px 24px">${S.segmented([{ label: 'Sans', onClick: 'setFont.inter', on: 'fontC.inter' }, { label: 'Serif', onClick: 'setFont.serif', on: 'fontC.serif' }, { label: 'Mono', onClick: 'setFont.mono', on: 'fontC.mono' }])}<div style="display:flex;align-items:center;gap:12px;margin:18px 0 6px"><button class="btn btn-gray btn-icon btn-s" aria-label="Smaller" onClick="{{ fsMinus }}">${icon('textSize', 14)}</button><div class="progress" style="flex:1;{{ fsizeStyle }}"><i></i></div><button class="btn btn-gray btn-icon btn-s" aria-label="Larger" onClick="{{ fsPlus }}">${icon('textSize', 20)}</button></div><div class="sec" style="font:500 12.5px Inter;text-align:center">{{ fsize }} pt</div></div>` });

  const cards = sh({ title: 'Make cards', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
<div style="display:flex;align-items:center;gap:8px;margin-bottom:12px">${ai('AI drafts')}<span class="sec" style="font:500 13px Inter">From “Thesis outline”. Tick the ones to keep.</span></div>
${S.segmented([{ label: 'Questions', onClick: 'cardsKind.q', on: 'cardsC.q' }, { label: 'Cloze', onClick: 'cardsKind.c', on: 'cardsC.c' }, { label: 'Both', onClick: 'cardsKind.b', on: 'cardsC.b' }])}
<div class="anim-stagger" style="margin-top:14px">${each('drafts', 'x', `<button class="draft {{ x.cls }}" onClick="{{ x.flip }}"><span class="md-cb">${icon('check', 13, { sw: 2.8 })}</span><span><b>{{ x.q }}</b><span>{{ x.a }}</span></span></button>`, 3)}</div>
${when('lockWarn', `<div class="banner warn">${icon('lock', 18)}<span class="bt">These cards would leave a locked note. Their text is stored in the deck without encryption.</span></div>`)}
${S.list([S.listRow({ icon: 'deck', iconBg: '#2F6FDB', title: 'Deck', value: 'Thesis', chevron: true })], { style: 'margin-top:14px' })}
<button class="btn btn-filled btn-wide btn-l" style="margin-top:16px" onClick="{{ cardsAdd }}">{{ cardsBtn }}</button><a class="btn btn-plain btn-wide" style="margin-top:6px" href="${S.href(dev, 'Study')}">Open Study</a></div>` });

  const sum = sh({ title: 'Summarize', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
<div style="display:flex;align-items:center;gap:8px;margin-bottom:12px">${ai()}<span class="sec" style="font:500 13px Inter">Local model on this iPad · nothing leaves it</span></div>
${S.segmented([{ label: 'Short', onClick: 'sumSet.short', on: 'sumC.short' }, { label: 'Key points', onClick: 'sumSet.key', on: 'sumC.key' }, { label: 'Detailed', onClick: 'sumSet.detail', on: 'sumC.detail' }, { label: 'Action items', onClick: 'sumSet.act', on: 'sumC.act' }])}
<div class="card" style="margin-top:14px;padding:16px 18px;border-radius:20px;min-height:170px">
${when('sumBusy', `<div style="display:flex;align-items:center;gap:10px;color:var(--label2);font:500 14px Inter"><span class="anim-spin" style="display:inline-flex">${icon('sync', 18)}</span>Summarizing 1,284 words…<button class="btn btn-gray btn-s" style="margin-left:auto" onClick="{{ sumStop }}">${icon('stopFill', 13)}Stop</button></div><div class="skel" style="height:14px;margin-top:16px;width:90%"></div><div class="skel" style="height:14px;margin-top:10px;width:76%"></div><div class="skel" style="height:14px;margin-top:10px;width:82%"></div>`)}
${when('sumDone', `<div class="sumtxt anim-fade">${when('sumF.short', '<p>A thesis on finite-time Carnot engines with one trapped bead.<span class="src">1</span> Chapter 4 waits for new drift data.<span class="src">2</span></p>')}${when('sumF.key', '<ul style="padding-left:18px;margin:0"><li>Question: does the Carnot bound hold in seconds?<span class="src">1</span></li><li>Drift of 40 nm is thermal, from the mount.<span class="src">3</span></li><li>Efficiency at maximum power is 1 − √(T<sub>c</sub>/T<sub>h</sub>).<span class="src">5</span></li></ul>')}${when('sumF.detail', '<p>The outline plans four chapters.<span class="src">2</span> The introduction is drafted (2,140 words), theory is outlined, setup has notes and results wait for data.<span class="src">2</span> The main risk is thermal drift; a new mount should fix it.<span class="src">3</span></p>')}${when('sumF.act', '<ul style="padding-left:18px;margin:0"><li>Book the trap for Thursday and Friday<span class="src">4</span></li><li>Plot the efficiency spread<span class="src">4</span></li><li>Send the outline to Dr. Okafor<span class="src">4</span></li></ul>')}
${when('sumPartial', '<div class="sec" style="font:500 12.5px Inter;margin-top:8px">Stopped. This is a partial result.</div>')}</div>`)}</div>
<div class="list" style="margin-top:14px"><div class="row"><span class="row-main"><span class="row-title">Language</span></span>${S.segmented([{ label: 'Source', onClick: 'sumLang.src', on: 'sumLangC.src' }, { label: 'EN', onClick: 'sumLang.en', on: 'sumLangC.en' }, { label: 'NL', onClick: 'sumLang.nl', on: 'sumLangC.nl' }, { label: 'AR', onClick: 'sumLang.ar', on: 'sumLangC.ar' }], { small: true, style: 'width:230px' })}</div></div>
<div style="display:flex;gap:8px;margin-top:16px"><button class="btn btn-filled" style="flex:1" onClick="{{ sumTop }}">Insert at top</button><button class="btn btn-gray" style="flex:1" onClick="{{ sumNew }}">Insert as new note</button></div></div>` });

  const webAdd = sh({ title: 'Save a web page', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: '{{ webBtn }}', bold: true, onClick: 'webSave' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
<input class="input" aria-label="Web address" placeholder="https://" value="{{ webUrl }}" onInput="{{ webType }}">
<div class="list" style="margin-top:14px">${sw('Also save as Markdown', 'webMd', 'webMdFlip', 'Reader view text you can edit, next to the PDF')}${sw('Download pictures', 'webPics', 'webPicsFlip', 'Pictures sync with the note')}${sw('Pretend to be offline', 'webOff', 'webOffFlip', 'Shows the queue for links saved later')}</div>
${when('webOff', `<div class="banner anim-rise">${icon('wifiOff', 20)}<span class="bt"><b>You are offline</b>The link goes into the queue and is saved when you are back online.</span></div>`)}
${when('webHasQ', `<div class="list-label" style="margin-top:14px">Waiting to be saved ({{ webQueueN }})</div>${S.list([S.listRow({ icon: 'clock', iconBg: '#8E8E93', title: 'arxiv.org/abs/2406.01234', sub: 'Queued Tue 9:30' }), S.listRow({ icon: 'clock', iconBg: '#8E8E93', title: 'en.wikipedia.org/wiki/Optical_tweezers', sub: 'Queued now' })])}`)}</div>` });

  const diff = sh({ title: 'The page changed', width: ip ? 700 : undefined, leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
<div class="sec" style="font:500 14px/20px Inter;margin-bottom:14px">en.wikipedia.org changed 3 paragraphs since Fri 5 Dec. Your 2 edits are kept when you update.</div>
<div class="diffp ch"><small>CHANGED</small>The basic model was developed by Nicolas Léonard Sadi Carnot in 1824. <span class="dadd">The Carnot engine model was graphically expanded by Benoît Paul Émile Clapeyron in 1834.</span></div>
<div class="diffp ad"><small>ADDED</small>Experiments with a single colloidal particle in an optical trap have realized microscopic heat engines.</div>
<div class="diffp rm"><small>REMOVED</small><span class="ddel">See also: list of thermodynamic cycles.</span></div>
<div class="diffp mine"><small>YOUR EDIT, KEPT</small>My note: compare with the finite-time bound in Thesis outline.</div>
<div style="display:flex;gap:8px;margin-top:16px"><button class="btn btn-gray" style="flex:1" onClick="{{ webKeep }}">Keep mine</button><button class="btn btn-filled" style="flex:1" onClick="{{ webUpdate }}">Update the note</button></div></div>` });

  const days = Array.from({ length: 31 }, (_, i) => i + 1);
  const daily = sh({ title: 'Daily note', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px">
${S.segmented([{ label: 'Today', onClick: 'dailySet.today', on: 'dailyC.today' }, { label: 'Tomorrow', onClick: 'dailySet.tom', on: 'dailyC.tom' }, { label: 'Yesterday', onClick: 'dailySet.yest', on: 'dailyC.yest' }, { label: 'Choose a day', onClick: 'dailySet.pick', on: 'dailyC.pick' }])}
${when('dailyPickOn', `<div class="card anim-rise" style="margin-top:14px;padding:14px;border-radius:20px"><div style="display:flex;justify-content:space-between;font:700 16px Inter;margin-bottom:8px"><span>December 2026</span><span class="sec" style="display:flex;gap:10px">${icon('chevLeft', 18)}${icon('chevRight', 18)}</span></div><div class="cal">${['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((x) => `<span class="d">${x}</span>`).join('')}${days.map((n) => `<span class="${n === 12 ? 'on' : [1, 2, 4, 5, 8, 9].includes(n) ? 'h' : ''}">${n}</span>`).join('')}</div><div class="sec" style="font:500 12px Inter;margin-top:6px">Dots mark days that have a daily note.</div></div>`)}
<div class="list" style="margin-top:14px">${S.listRow({ icon: 'calendar', iconBg: '#7E9C7A', title: '{{ dailyLabel }}', sub: 'Journal · format YYYY-MM-DD · template Daily note' })}</div>
<button class="btn btn-filled btn-wide btn-l" style="margin-top:16px" onClick="{{ dailyGo }}">Create daily note</button></div>` });

  const chooser = sh({ title: 'How do you want to write?', width: ip ? 640 : undefined, detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px"><div class="chooser"${ip ? '' : ' style="grid-template-columns:1fr"'}>
<button class="choice {{ modeC.simple }}" onClick="{{ chooserPick.simple }}"><div class="pv"><b style="font:700 13px Inter;color:var(--label)">Groceries</b><br>Rye flour<br>Eggs<br><br>Aa  B  •  ☐  link  photo</div><b>Simple</b><span>Like a plain notes app.</span></button>
<button class="choice {{ modeC.adv }}" onClick="{{ chooserPick.adv }}"><div class="pv" style="font-family:'SF Mono',monospace"><span style="color:var(--label3)">## </span><b style="color:var(--label)">Chapters</b><br><span style="color:var(--label3)">- [ ]</span> Plot spread<br><span style="color:var(--tint-text)">[[Reading list]]</span><br><span style="color:var(--label3)">$$</span> η = 1 − Tc/Th</div><b>Advanced</b><span>Markdown marks, Live, Source and Reading views, properties, templates and bases.</span></button></div>
<div class="sec" style="font:500 13px Inter;margin-top:12px;text-align:center">Both write the same Markdown file. You can switch in More.</div></div>` });

  const rename = S.alert({ title: 'Rename note', message: `<input class="input" style="margin-top:10px" aria-label="Name" value="{{ rnName }}" onInput="{{ rnType }}">`, actions: [{ label: 'Cancel', onClick: 'close' }, { label: 'Rename', kind: 'filled', onClick: 'rnNext' }] });
  const renameLinks = S.alert({ title: 'Update links?', message: '3 notes link to “{{ doc.title }}”. Update them to the new name?', actions: [{ label: 'Update links', kind: 'filled', onClick: 'rnUpdate' }, { label: 'Don\'t update', onClick: 'rnKeep' }] });
  const del = S.alert({ title: 'Delete “{{ doc.title }}”?', message: 'It goes to Trash for 30 days. 3 notes link to it.', actions: [{ label: 'Cancel', onClick: 'close' }, { label: 'Delete', kind: 'danger', onClick: 'delDo' }] });
  const restoreQ = S.alert({ title: 'Restore this version?', message: 'The note goes back to {{ ver.day }}. The current text stays in the history, and the restore syncs to your other devices.', actions: [{ label: 'Cancel', onClick: 'histBack' }, { label: 'Restore', kind: 'filled', onClick: 'restore' }] });
  const nameQ = S.alert({ title: 'Name this version', message: `<input class="input" style="margin-top:10px" aria-label="Version name" placeholder="Sent to Dr. Okafor" value="{{ vnameIn }}" onInput="{{ vnameType }}">`, actions: [{ label: 'Cancel', onClick: 'nameCancel' }, { label: 'Save', kind: 'filled', onClick: 'nameSave' }] });
  const yaml = sh({ title: 'Edit as YAML', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'yamlSave' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px"><div class="card md-src" style="padding:14px 16px;border-radius:18px"><div class="sx-ln"><span class="sx-m">---</span></div><div class="sx-ln"><span class="sx-k">status:</span> drafting</div><div class="sx-ln"><span class="sx-k">due:</span> 2027-02-01</div><div class="sx-ln"><span class="sx-k">supervisor:</span> Dr. Okafor</div><div class="sx-ln"><span class="sx-k">tags:</span> [thesis, outline]</div><div class="sx-ln"><span class="sx-m">---</span><span class="md-caret"></span></div></div><div class="list-foot sec">Dates use YYYY-MM-DD. Lists use brackets.</div></div>` });
  const tags = sh({ title: 'Add tag', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px"><div class="search">${icon('search', 18)}<span>chap</span></div>${S.list([S.listRow({ title: '#chapter4', sub: 'New tag', onClick: 'tagAdd' }), S.listRow({ title: '#thesis/chapters', sub: '4 notes', onClick: 'tagAdd' }), S.listRow({ title: '#exam', sub: '6 notes', onClick: 'tagAdd' })], { style: 'margin-top:12px' })}</div>` });
  const newView = sh({ title: 'New view', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'vMake' }, body: `<div style="padding:0 ${ip ? 22 : 16}px 22px"><div class="list-label">Name</div><input class="input" aria-label="View name" placeholder="Methods only" value="{{ vName }}" onInput="{{ vNameType }}"><div class="list-label" style="margin-top:14px">Instruction</div><textarea class="input" rows="4" aria-label="Instruction">List only the methods and equipment, one line each, with the page or section.</textarea><div class="list-foot sec">${ai()} Saved next to the note. It updates with the other views.</div></div>` });

  return [
    when('ov.more', catcher('close', 55) + moreMenuX), when('ov.view', catcher('close', 55) + viewMenu), when('ov.share', catcher('close', 55) + shareMenu), when('ov.new', catcher('close', 55) + newMenu),
    when('ov.switch', catcher('close', 55) + switchMenu), when('ov.blocks', catcher('close', 55) + blocksMenu), when('ov.font', (ip ? catcher('close', 55) : '') + font),
    when('ov.history', history), when('restoreQ', restoreQ), when('nameQ', nameQ), when('ov.move', move), when('ov.tpl', tpl), when('ov.cards', cards), when('ov.sum', sum), when('ov.webAdd', webAdd), when('ov.diff', diff),
    X.overlays(dev),
    when('ov.daily', daily), when('ov.chooser', chooser), when('ov.rename', rename), when('ov.renameLinks', renameLinks), when('ov.del', del), when('ov.yaml', yaml), when('ov.tags', tags), when('ov.newView', newView),
  ].join('\n');
}

// The Listen bar (AI) replaces the formatting bar.
function listenBar(dev) {
  const ip = dev === 'ipad';
  return when('listen', `<div class="glass thick anim-rise" style="position:absolute;${ip ? 'left:50%;width:640px;margin-left:-320px;bottom:20px' : 'left:12px;right:12px;bottom:28px'};border-radius:28px;padding:12px 14px;z-index:32">
<div style="display:flex;align-items:center;gap:10px"><button class="btn btn-filled btn-icon" style="width:48px;height:48px;border-radius:24px;flex:none" aria-label="Play or pause" onClick="{{ listenToggle }}">${when('lpause', icon('playFill', 20, { color: '#fff' }), true)}${when('lplay', icon('pauseFill', 20, { color: '#fff' }))}</button>
<div style="flex:1;min-width:0"><div style="display:flex;align-items:center;gap:6px;font:600 14px Inter">Listen ${ai()}<span class="sec" style="margin-left:auto;font:500 12.5px Inter" class="num">{{ ltime }}</span></div><div class="progress" style="margin-top:8px;{{ lprog }}"><i></i></div><button class="btn btn-plain" style="height:24px;padding:0;margin-top:4px;font:500 12px Inter;color:var(--tint-text)" onClick="{{ openListenSet }}" aria-label="Listen voices and speed">{{ lvoice }}</button></div>
<button class="gbtn" aria-label="Voices" onClick="{{ openListenSet }}">${icon('speaker', 19)}</button><button class="gbtn" aria-label="Close Listen" onClick="{{ listenClose }}">${icon('close', 18)}</button></div>
<div style="display:flex;align-items:center;gap:8px;margin-top:10px;flex-wrap:${ip ? 'nowrap' : 'wrap'}"><label class="chip" style="gap:8px">As a conversation <input type="checkbox" class="switch" style="transform:scale(.8)" checked="{{ lconv }}" onChange="{{ lconvFlip }}" aria-label="As a conversation"></label>
${S.segmented([{ label: '1×', onClick: 'lsp.a', on: 'lspC.a' }, { label: '1.25×', onClick: 'lsp.b', on: 'lspC.b' }, { label: '1.5×', onClick: 'lsp.c', on: 'lspC.c' }], { small: true, style: 'width:180px' })}<button class="btn btn-gray btn-s" style="margin-left:auto" onClick="{{ lsave }}">${icon('recording', 15)}Save as recording</button></div></div>`);
}

function lockedView() {
  return `${when('locked', `<div class="lock-wrap anim-rise"><div class="lock-ic">${icon('lock', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">Letters to Lena is locked</div><div class="sec" style="font:500 15px/21px Inter;max-width:320px">The note is encrypted on this device and in sync.</div><button class="btn btn-filled btn-l" style="margin-top:8px" onClick="{{ unlock }}">${icon('faceId', 20)}Unlock with Face ID</button><button class="btn btn-plain btn-s" onClick="{{ unlock }}">Use password</button></div>`)}
${when('isBroken', `<div class="lock-wrap anim-rise"><div class="lock-ic" style="color:var(--danger)">${icon('warning', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">This note can't be opened</div><div class="sec" style="font:500 15px/21px Inter;max-width:360px">“Old export.md” is not valid text. It may be a file from another app with a .md name.</div><div style="display:flex;gap:8px;margin-top:8px"><button class="btn btn-gray" onClick="{{ pick.thesis }}">Close</button><button class="btn btn-tinted" onClick="{{ open.del }}">Move to Trash</button></div></div>`)}`;
}

// Find bar: replaces the formatting bar while it is open (one contextual bar at a time).
const findBar = (dev) => `<div style="display:flex;align-items:center;gap:6px;padding:0 4px 0 12px;width:${dev === 'ipad' ? 520 : 354}px">${icon('find', 18, { color: 'var(--label2)' })}
<input class="input" style="flex:1;height:40px;background:var(--fill);min-width:0" aria-label="Find in this note" placeholder="${dev === 'ipad' ? 'Find in this note' : 'Find'}" value="{{ fq }}" onInput="{{ fqIn }}">
<span class="num sec" style="font:600 13px Inter;min-width:${dev === 'ipad' ? 74 : 56}px;text-align:center;white-space:nowrap">{{ findTxt }}</span>
<button class="gbtn" onClick="{{ fPrev }}" aria-label="Previous match">${icon('chevUp', 20)}</button><button class="gbtn" onClick="{{ fNext }}" aria-label="Next match">${icon('chevDown', 20)}</button>
<button class="btn btn-plain btn-s" style="font-weight:700" onClick="{{ findClose }}">Done</button></div>`;

// ---------- iPad ----------
function ipadBody() {
  const tbar = S.ipadToolbar([
    [{ icon: 'undo', label: 'Undo', onClick: 'undoT' }, { icon: 'redo', label: 'Redo', onClick: 'redoT' }],
    [{ icon: 'readMode', label: 'View: Live, Source or Reading', onClick: 'open.view' }, { icon: 'info', label: 'Note info', onClick: 'panel.info', on: 'pnc.info' }, { icon: 'share', label: 'Share', onClick: 'open.share' }, { icon: 'more', label: 'More', onClick: 'open.more' }],
    S.glassBtn({ icon: 'plus', label: 'New', tint: true, onClick: 'open.nw' }),
  ], { right: 24 });
  const tabs = `<div class="glass tab-pill"><button class="tabx {{ dc.thesis }}" onClick="{{ pick.thesis }}">${icon('note', 15)}Thesis outline</button><button class="tabx {{ dc.sour }}" onClick="{{ pick.sour }}">${icon('note', 15)}Sourdough ratios</button><button class="tabx {{ dc.more }}" aria-label="All open notes" onClick="{{ open.sw }}">${icon('tabs', 16)}<span>${when('dc.more', 'More', true)}</span></button></div>`;
  const pill = S.titlePill({ title: '{{ doc.title }}', sub: '{{ doc.sub }} · {{ viewLabel }}', backHref: S.href('ipad', 'Library'), backLabel: 'Library', maxWidth: 300 });
  return `${S.statusBar('ipad')}
<div class="md-scroll" style="top:0;{{ rootDoc }}"><div class="md-col {{ lpCls }} {{ findCls }}" style="{{ colStyle }}">${docBody('ipad')}</div></div>
${lockedView()}
<div class="edge"></div>${pill}${tabs}${tbar}
${when('fmtOn', `<div class="fbar-wrap" style="{{ fbarStyle }}"><div class="glass thick fbar anim-rise">${when('adv', ADV)}${when('simple', SIMPLE)}</div></div>`)}
${when('findOn', `<div class="fbar-wrap" style="{{ fbarStyle }}"><div class="glass thick fbar anim-rise" role="search">${findBar('ipad')}</div></div>`)}
${listenBar('ipad')}
${when('panelOn', `<div class="note-panel">
${when('pn.info', `<div class="pn-head">Note info<span style="flex:1"></span><button class="gbtn" aria-label="Close" onClick="{{ panel.close }}">${icon('close', 18)}</button></div><div class="pn-body">${infoPanel('ipad')}</div>`)}
${when('pn.views', `<div class="pn-head">Note views ${ai()}<span style="flex:1"></span><button class="gbtn" aria-label="Close" onClick="{{ panel.close }}">${icon('close', 18)}</button></div><div class="pn-body">${viewsPanel()}</div>`)}
${when('pn.ask', `<div class="pn-head">Ask ${ai()}<span style="flex:1"></span><button class="gbtn" aria-label="Close" onClick="{{ panel.close }}">${icon('close', 18)}</button></div><div class="pn-body">${askPanel()}</div>${askInput}`)}
</div>`)}
${previews('ipad')}${overlays('ipad')}${toastSlot(96)}`;
}

// ---------- iPhone ----------
function iphoneBody() {
  const nav = S.iphoneNavBar({ title: '', leading: [{ icon: 'back', label: 'Notes', href: S.href('iphone', 'Library') }], trailing: [{ icon: 'readMode', label: 'View', onClick: 'open.view' }, { icon: 'info', label: 'Note info', onClick: 'panel.info' }, { icon: 'more', label: 'More', onClick: 'open.more' }] });
  const titleBtn = `<button style="position:absolute;left:72px;right:150px;top:56px;height:44px;border:0;background:none;display:flex;flex-direction:column;align-items:center;justify-content:center;color:var(--label);cursor:pointer;z-index:21" aria-label="Switch note" onClick="{{ open.sw }}"><span style="font:600 15px Inter;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%">{{ doc.title }}</span><span style="font:500 11.5px Inter;color:var(--label2);display:flex;align-items:center;gap:3px">{{ viewLabel }}${icon('chevDown', 11, { sw: 2.4 })}</span></button>`;
  const sheetP = (on, title, inner, extra = '') => when(on, S.sheet({ device: 'iphone', title, detent: 'large', onDismiss: 'panel.close', trailing: { label: 'Done', bold: true, onClick: 'panel.close' }, body: `<div style="padding:0 16px 24px">${inner}</div>${extra}` }));
  return `${S.statusBar('iphone')}
<div class="md-scroll" style="top:0;{{ rootDoc }}"><div style="height:108px"></div><div class="md-col ph {{ lpCls }} {{ findCls }}">${docBody('iphone')}</div></div>
${lockedView()}
<div class="edge" style="height:112px"></div>${nav}${titleBtn}
${when('fmtOn', `<div class="glass thick ph-fbar anim-rise">${when('adv', ADV)}${when('simple', SIMPLE)}</div>`)}
${when('findOn', `<div class="glass thick ph-fbar anim-rise" role="search" style="padding:0 2px">${findBar('iphone')}</div>`)}
${listenBar('iphone')}
${sheetP('pn.info', 'Note info', infoPanel('iphone'))}${sheetP('pn.views', 'Note views', viewsPanel())}${sheetP('pn.ask', 'Ask', askPanel(), askInput)}
${previews('iphone')}${overlays('iphone')}${toastSlot(100)}${S.homeIndicator()}`;
}

function build(device) {
  const st = { doc: 'thesis', view: 'live', mode: 'adv', tasks: { t0: true, t1: false, t2: false, t3: false, a0: true, a1: false, s0: true, s1: true, s2: false, s3: false, s4: false }, panel: null, ptab: 'info', depth: 1, gf: { missing: true, daily: false, hand: true, pdf: true },
    ov: null, pv: null, typed: '', added: [], ver: 0, vnames: {}, unlocked: false, saved: false, listen: false, lplay: false, lpos: 0, lconv: false, lspeed: 'a',
    sum: { fmt: 'key', phase: 0, lang: 'src' }, sumIns: false, cards: { kind: 'b', keep: { 0: true, 1: true, 2: true, 3: false, 4: true } }, tpl: { tab: 'all', pick: null, def: false, course: 'Physics 201', topic: '' },
    web: { md: true, pics: true, offline: false, queued: 0, url: 'https://en.wikipedia.org/wiki/Carnot_heat_engine' }, webMerged: false, vsel: 'overview', vStale: true, keepUp: true, defViews: false, pass: 8, askT: [], askQ: '',
    font: 'inter', fsize: 17, wide: false, moveTo: 'thesis', daily: 'today', linkedU: {} };
  const logic = L.logicFrom(MdLogic, D).replace(/\n {2}vals\(b\) \{/, '\n  vals(b) {');
  const logicX = logic + X.logic();
  const html = L.page.artboard({ aiTweak: true, title: `Lumen · ${device === 'ipad' ? 'iPad' : 'iPhone'} · Markdown`, w: device === 'ipad' ? 1180 : 402, h: device === 'ipad' ? 820 : 874, ink: true, state: st, body: device === 'ipad' ? ipadBody() : iphoneBody(), logic: logicX, extraCss: CSS + FIND_CSS + X.XCSS });
  return L.out(device, 'Markdown', html);
}
build('ipad');
build('iphone');
