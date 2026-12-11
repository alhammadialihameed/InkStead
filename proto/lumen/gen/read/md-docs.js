// Read role: Markdown note content (Sam Rivera's notes) as blocks, rendered three ways:
// Live (marks hidden except on the active line), Source (raw Markdown), Reading (serif, no marks).
'use strict';
const { K, icon } = require('./lib');

const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

function mermaidV() {
  const names = ['Introduction', 'Theory', 'Setup', 'Results', 'Discussion']; let s = '';
  names.forEach((t, i) => { const y = 8 + i * 52; s += `<rect x="90" y="${y}" width="160" height="38" rx="11" class="mm-box${i === 3 ? ' hot' : ''}"/><text x="170" y="${y + 24}" text-anchor="middle" class="mm-t">${t}</text>`; if (i < 4) s += `<path d="M170 ${y + 40}v10" class="mm-a"/><path d="M165 ${y + 45}l5 5 5-5" class="mm-a"/>`; });
  s += `<path d="M250 ${8 + 3 * 52 + 19}h30V${8 + 52 + 19}h-26" class="mm-a dash"/><path d="M258 ${8 + 52 + 14}l-5 5 5 5" class="mm-a"/><text x="286" y="${8 + 2 * 52 + 24}" class="mm-s" transform="rotate(90 286 ${8 + 2 * 52 + 24})" text-anchor="middle">if the bound fails</text>`;
  return `<svg viewBox="0 0 340 262" width="100%" height="262" aria-label="Diagram: Introduction, Theory, Setup, Results, Discussion">${s}</svg>`;
}
// Inline: **b** *i* ==hl== `code` [[link]] #tag $math$
function inline(src, mode, active) {
  const mk = (m) => (mode === 'live' && active ? `<span class="md-mk">${m}</span>` : '');
  let s = esc(src);
  s = s.replace(/\[\[([^\]]+)\]\]/g, (_, t) => mode === 'source' ? `<span class="sx-l">[[${t}]]</span>` : `${mk('[[')}<a class="md-wl" onClick="{{ wl.${key(t)} }}">${t}</a>${mk(']]')}`);
  s = s.replace(/\*\*([^*]+)\*\*/g, (_, t) => mode === 'source' ? `<span class="sx-m">**</span><b>${t}</b><span class="sx-m">**</span>` : `${mk('**')}<b>${t}</b>${mk('**')}`);
  s = s.replace(/\*([^*]+)\*/g, (_, t) => mode === 'source' ? `<span class="sx-m">*</span><i>${t}</i><span class="sx-m">*</span>` : `${mk('*')}<i>${t}</i>${mk('*')}`);
  s = s.replace(/==([^=]+)==/g, (_, t) => mode === 'source' ? `<span class="sx-m">==</span>${t}<span class="sx-m">==</span>` : `${mk('==')}<mark class="md-hl">${t}</mark>${mk('==')}`);
  s = s.replace(/`([^`]+)`/g, (_, t) => mode === 'source' ? `<span class="sx-c">\`${t}\`</span>` : `<code class="md-code">${t}</code>`);
  s = s.replace(/(^|\s)#([a-z][\w/-]*)/g, (_, a, t) => mode === 'source' ? `${a}<span class="sx-t">#${t}</span>` : `${a}<span class="md-tag">#${t}</span>`);
  return s;
}
const key = (t) => t.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '').slice(0, 24);

// ---------- documents ----------
const DOCS = {
  thesis: {
    title: 'Thesis outline', folder: 'Thesis', edited: 'Edited yesterday 18:20', words: '1,284',
    blocks: [
      { k: 'props', rows: [['status', 'Drafting'], ['due', '1 Feb 2027'], ['supervisor', 'Dr. Okafor'], ['tags', '#thesis #outline']] },
      { k: 'h1', t: 'Thesis outline' },
      { k: 'p', t: 'Working title: *Finite-time Carnot engines with a single trapped bead*. Main question: does the **Carnot bound** still hold when the cycle runs in seconds? See [[Lab meeting 3 Dec]] and [[Reading list]].', active: true },
      { k: 'h2', t: 'Chapters' },
      { k: 'table', head: ['Chapter', 'Status', 'Words'], rows: [['1 Introduction', 'Draft', '2,140'], ['2 Theory', 'Outline', '860'], ['3 Setup', 'Notes', '410'], ['4 Results', 'Waiting for data', '-']] },
      { k: 'h2', t: 'This week' },
      { k: 'tasks', items: [['t0', 'Re-run the drift test with the new mount', true], ['t1', 'Book the trap for Thursday and Friday', false], ['t2', 'Plot the efficiency spread for chapter 4', false], ['t3', 'Send this outline to Dr. Okafor', false]] },
      { k: 'callout', type: 'warning', title: 'Drift', t: '40 nm over ten minutes, always the same way. Thermal, not the laser: the mount warms up during the first hour.' },
      { k: 'h2', t: 'Key result' },
      { k: 'math', tex: '\\eta_C = 1 - \\frac{T_c}{T_h}', html: '<i>η</i><sub>C</sub> = 1 − <span class="frac"><span><i>T</i><sub>c</sub></span><span><i>T</i><sub>h</sub></span></span>', note: 'and at maximum power', html2: '<i>η</i><sub>CA</sub> = 1 − <span class="sqrt">√<span class="frac"><span><i>T</i><sub>c</sub></span><span><i>T</i><sub>h</sub></span></span></span>' },
      { k: 'ink', surface: 'blk', title: 'Cycle sketch', h: 220 },
      { k: 'h2', t: 'Order of work' },
      { k: 'mermaid' },
      { k: 'h2', t: 'Related notes' },
      { k: 'dataview' },
    ],
  },
  sour: {
    title: 'Sourdough ratios', folder: 'Recipes', edited: 'Edited Sun 21:04', words: '312',
    blocks: [
      { k: 'props', rows: [['servings', '2 loaves'], ['hydration', '75 %'], ['tags', '#recipes']] },
      { k: 'h1', t: 'Sourdough ratios' },
      { k: 'p', t: 'Baker\'s percentages, everything against the flour. Starter doubled in 5 hours at 24 °C, so it is ready by **9:00** if fed at 4:00.', active: true },
      { k: 'table', head: ['Ingredient', 'Grams', 'Baker\'s %'], rows: [['Bread flour', '900', '90 %'], ['Rye flour', '100', '10 %'], ['Water', '750', '75 %'], ['Starter', '200', '20 %'], ['Salt', '20', '2 %']] },
      { k: 'callout', type: 'tip', title: 'Tip', t: 'Hold back 50 g of the water and add it with the salt after the autolyse.' },
      { k: 'h2', t: 'Bake day' },
      { k: 'tasks', items: [['s0', 'Feed the starter at 4:00', true], ['s1', 'Autolyse 45 min', true], ['s2', 'Four sets of folds, 30 min apart', false], ['s3', 'Shape, then overnight in the fridge', false], ['s4', 'Buy rye flour, 1 kilo', false]] },
      { k: 'ink', surface: 'blk2', title: 'Scoring pattern', h: 190, art: 'loaf' },
    ],
  },
  web: {
    title: 'Carnot heat engine', folder: 'Thesis', edited: 'Saved from the web · Fri 5 Dec', words: '2,906', web: true,
    blocks: [
      { k: 'props', rows: [['source', 'en.wikipedia.org/wiki/Carnot_heat_engine'], ['saved', 'Fri 5 Dec 14:12'], ['tags', '#thesis #web']] },
      { k: 'h1', t: 'Carnot heat engine' },
      { k: 'p', t: 'A **Carnot heat engine** is a theoretical heat engine that operates on the Carnot cycle. The basic model was developed by Nicolas Léonard Sadi Carnot in 1824.' },
      { k: 'p', t: 'Every thermodynamic system exists in a particular state. When a system is taken through a series of different states and finally returned to its initial state, a *thermodynamic cycle* is said to have occurred.' },
      { k: 'quote', t: 'My note: compare with the finite-time bound in [[Thesis outline]].' },
      { k: 'h2', t: 'Efficiency' },
      { k: 'math', html: '<i>η</i> = <span class="frac"><span><i>W</i></span><span><i>Q</i><sub>H</sub></span></span> = 1 − <span class="frac"><span><i>T</i><sub>C</sub></span><span><i>T</i><sub>H</sub></span></span>', tex: '\\eta = \\frac{W}{Q_H} = 1 - \\frac{T_C}{T_H}' },
      { k: 'p', t: 'Real engines run in finite time and lose more. The efficiency at maximum power is lower than the Carnot efficiency.' },
    ],
  },
  // Arabic sample (languages pass): each paragraph takes its own direction; the English line, the math and the
  // wikilink to an English note stay left to right inside the right-to-left note.
  arn: {
    title: 'ملاحظات المحاضرة 14', folder: 'Physics 201', edited: 'Edited Tue 8:05', words: '146',
    blocks: [
      { k: 'h1', t: 'ملاحظات المحاضرة 14: الديناميكا الحرارية' },
      { k: 'p', t: 'الفكرة الأساسية اليوم: لا يمكن لأي محرك يعمل بين خزانين حراريين أن يتجاوز **كفاءة كارنو**. الرسم في [[Lecture 14 — Thermodynamics]] يوضح الدورة كاملة.' },
      { k: 'p', t: 'Carnot efficiency depends only on the two temperatures, not on the working gas.' },
      { k: 'h2', t: 'المعادلة' },
      { k: 'math', html: '<i>η</i> = 1 − <span class="frac"><span><i>T</i><sub>C</sub></span><span><i>T</i><sub>H</sub></span></span>', tex: '\\eta = 1 - \\frac{T_C}{T_H}' },
      { k: 'p', t: 'درجات الحرارة هنا بالكلفن دائمًا. مثال: بين 300 و 400 كلفن تكون الكفاءة القصوى 25%.' },
      { k: 'h2', t: 'للمراجعة' },
      { k: 'tasks', items: [['a0', 'حل الأسئلة 1 إلى 4 من Problem set 6', true], ['a1', 'قراءة الفصل 3.4 قبل الخميس', false]] },
      { k: 'quote', t: 'سؤال للدكتورة أوكافور: هل يبقى حد كارنو صحيحًا في الدورات السريعة؟ #thesis' },
    ],
  },
  pdfnote: {
    title: 'Notes on Ch. 3 — Kinetic theory', folder: 'Physics 201', edited: 'Updated from the PDF · Today 9:12', words: '164', pdf: true,
    blocks: [
      { k: 'h1', t: 'Notes on Ch. 3 — Kinetic theory' },
      { k: 'p', t: 'Annotations from [[Ch. 3 — Kinetic theory.pdf]], grouped by page. This note updates when you annotate the PDF.' },
      { k: 'h2', t: 'Page 12' },
      { k: 'quote', t: '==The pressure a gas exerts on the walls of its container arises from countless molecular collisions.==' },
      { k: 'quote', t: '==temperature is a measure of the average kinetic energy== My note: compare with the equipartition result in Lecture 14.' },
      { k: 'h2', t: 'Page 14' },
      { k: 'quote', t: '==no engine operating between two reservoirs can be more efficient than a Carnot engine==' },
    ],
  },
};

// ---------- block renderers ----------
function mermaidSvg(dev) {
  if (dev === 'iphone') return mermaidV();
  const nodes = [['Introduction', 0], ['Theory', 1], ['Setup', 2], ['Results', 3], ['Discussion', 4]];
  const W = 118, G = 22, y = 22;
  let s = '';
  nodes.forEach(([t, i]) => {
    const x = 8 + i * (W + G);
    s += `<rect x="${x}" y="${y}" width="${W}" height="44" rx="12" class="mm-box${i === 3 ? ' hot' : ''}"/><text x="${x + W / 2}" y="${y + 27}" text-anchor="middle" class="mm-t">${t}</text>`;
    if (i < 4) s += `<path d="M${x + W + 3} ${y + 22}H${x + W + G - 5}" class="mm-a"/><path d="M${x + W + G - 9} ${y + 17}l5 5-5 5" class="mm-a"/>`;
  });
  s += `<path d="M${8 + 3 * (W + G) + W / 2} ${y + 46}v20H${8 + 1 * (W + G) + W / 2}v-18" class="mm-a dash"/><path d="M${8 + 1 * (W + G) + W / 2 - 5} ${y + 53}l5-5 5 5" class="mm-a"/>`;
  s += `<text x="${8 + 2 * (W + G) + W / 2}" y="${y + 82}" text-anchor="middle" class="mm-s">if the bound fails</text>`;
  return `<svg viewBox="0 0 690 112" width="100%" height="112" aria-label="Diagram: Introduction, Theory, Setup, Results, Discussion">${s}</svg>`;
}

function loafArt() {
  const st = (pts, w, seed, c = 'a') => K.P(K.stroke(K.catmull(pts, 8), { w, seed, raw: true, nib: -0.6 }), c);
  return st([[60, 120], [70, 70], [130, 40], [210, 40], [270, 70], [282, 120], [240, 150], [100, 150], [60, 120]], 2.2, 5) +
    st([[110, 70], [150, 112], [190, 72]], 2, 6, 'r') + st([[150, 60], [150, 130]], 1.8, 7, 'r') +
    `<text x="300" y="70" class="hand ic-a" style="font:500 24px Caveat">one long ear cut,</text><text x="300" y="100" class="hand ic-a" style="font:500 24px Caveat">30° and 1 cm deep</text>`;
}

function cycleArt() {
  return K.pvDiagram(40, 190, 220, 150, 0.8, { id: 'mdblk' }) +
    `<text x="320" y="80" style="font:500 25px Caveat" class="ic-a" fill="currentColor">bead in the trap:</text><text x="320" y="112" style="font:500 25px Caveat" class="ic-a" fill="currentColor">T<tspan dy="6" font-size="17">h</tspan><tspan dy="-6"> by laser heating,</tspan></text><text x="320" y="144" style="font:500 25px Caveat" class="ic-r" fill="currentColor">W from the trap stiffness</text>`;
}

// The note is content: each block takes the direction of its own text (dir=auto), not the interface language,
// so an English note stays left to right in Arabic and the Arabic sample note reads right to left everywhere.
function block(b, mode, doc, dev) {
  const live = mode === 'live';
  if (mode === 'source') return sourceBlock(b);
  switch (b.k) {
    case 'props':
      return `<div class="md-props">${b.rows.map(([k, v]) => `<div class="pr-row"><span class="pr-k">${icon(k === 'tags' ? 'tag' : k === 'due' || k === 'saved' ? 'calendar' : k === 'source' ? 'globe' : k === 'supervisor' ? 'person' : 'list', 15)}${k}</span><span class="pr-v">${k === 'tags' ? v.split(' ').map((t) => `<span class="token">${t}</span>`).join(' ') : v}</span></div>`).join('')}${live ? '<button class="pr-add" data-tr onClick="{{ openProps }}">' + icon('plus', 14, { sw: 2 }) + 'Add property</button>' : ''}</div>`;
    case 'h1': return `<h1 class="md-h1" dir="auto">${live ? '<span class="md-gut">H1</span>' : ''}${b.t}</h1>`;
    case 'h2': return `<h2 class="md-h2" dir="auto" id="o-${key(b.t)}">${live ? '<span class="md-gut">H2</span>' : ''}${b.t}</h2>`;
    case 'p': return `<p dir="auto" class="md-p${b.active && live ? ' act' : ''}">${inline(b.t, mode, b.active)}${b.active && live ? '<span class="md-caret"></span>' : ''}</p>`;
    case 'quote': return `<blockquote class="md-q" dir="auto">${inline(b.t, mode)}</blockquote>`;
    case 'table':
      return `<div class="md-tbl"><table><thead><tr>${b.head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody>${b.rows.map((r) => `<tr>${r.map((c, i) => `<td${i ? ' class="num"' : ''}>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
    case 'tasks':
      return `<ul class="md-tasks">${b.items.map(([id, t]) => `<li dir="auto" class="{{ tk.${id} }}"><button class="md-cb" role="checkbox" aria-label="${t}" onClick="{{ tkFlip.${id} }}">${icon('check', 13, { sw: 2.8 })}</button><span>${t}</span></li>`).join('')}</ul>`;
    case 'callout':
      return `<div class="md-callout ${b.type}"><div class="co-h">${icon(b.type === 'tip' ? 'lightbulb' : b.type === 'summary' ? 'summarize' : 'warning', 17, { sw: 2 })}${b.title}</div><div class="co-b">${inline(b.t, mode)}</div></div>`;
    case 'math':
      return `<div class="md-math">${live ? '<span class="md-lang">Math</span>' : ''}<div class="mx">${b.html}</div>${b.html2 ? `<div class="mx-n">${b.note}</div><div class="mx">${b.html2}</div>` : ''}</div>`;
    case 'ink': {
      const art = b.art === 'loaf' ? loafArt() : cycleArt();
      const W = dev === 'iphone' ? 362 : 690, H = Math.round(b.h * W / 690);
      return `<div class="md-ink${live ? ' live' : ''}"><div class="ink-h">${icon('handwriting', 15)}<span>${b.title}</span><span class="ter" style="margin-left:auto">${live ? (dev === 'iphone' ? 'Draw here' : 'Handwriting block · draw here') : 'Handwriting'}</span></div>
<div class="page paper-dotted" style="position:relative;height:${H}px;--gap:${dev === 'iphone' ? 16 : 24}px;border-radius:0 0 16px 16px;overflow:hidden"><svg width="${W}" height="${H}" viewBox="0 0 690 ${b.h}" style="position:absolute;left:0;top:0;overflow:visible" aria-hidden="true">${art}</svg>${live ? `<div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS(b.surface)}>${K.INK_SVG(W, H, b.surface)}</div>` : ''}</div>${live ? '<div class="ink-grip" aria-hidden="true"></div>' : ''}</div>`;
    }
    case 'mermaid': return `<div class="md-mm">${live ? '<span class="md-lang">Mermaid</span>' : ''}${mermaidSvg(dev)}</div>`;
    case 'dataview':
      return `<div class="md-dv">${live ? '<span class="md-lang">Dataview</span>' : ''}<table><thead><tr><th>Note</th><th>Status</th><th>Modified</th></tr></thead><tbody>
<tr><td><a class="md-wl" onClick="{{ wl.lab_meeting_3_dec }}">Lab meeting 3 Dec</a></td><td>Transcribed</td><td class="num">Wed 3 Dec</td></tr>
<tr><td><a class="md-wl" onClick="{{ wl.reading_list }}">Reading list</a></td><td>Reading</td><td class="num">Thu</td></tr>
<tr><td><a class="md-wl" onClick="{{ wl.thesis_plan }}">Thesis plan</a></td><td>Whiteboard</td><td class="num">Fri</td></tr>
<tr><td><a class="md-wl" onClick="{{ wl.carnot_heat_engine }}">Carnot heat engine</a></td><td>Web note</td><td class="num">Fri 5 Dec</td></tr></tbody></table></div>`;
  }
  return '';
}

function sourceBlock(b) {
  const m = (t) => `<span class="sx-m">${t}</span>`;
  const line = (h) => `<div class="sx-ln">${h}</div>`;
  switch (b.k) {
    case 'props': return line(m('---')) + b.rows.map(([k, v]) => line(`<span class="sx-k">${k}:</span> ${k === 'tags' ? '[' + v.split(' ').map((t) => t.slice(1)).join(', ') + ']' : esc(v)}`)).join('') + line(m('---'));
    case 'h1': return line(`${m('#')} <b class="sx-h">${b.t}</b>`);
    case 'h2': return line('') + line(`${m('##')} <b class="sx-h">${b.t}</b>`);
    case 'p': return line(inline(b.t, 'source'));
    case 'quote': return line(`${m('&gt;')} ${inline(b.t, 'source')}`);
    case 'table': return [b.head, b.head.map(() => '---'), ...b.rows].map((r) => line(m('| ') + r.map(esc).join(m(' | ')) + m(' |'))).join('');
    case 'tasks': return b.items.map(([id, t]) => line(`${m('- [')}<span class="sx-x">{{ tkx.${id} }}</span>${m(']')} ${t}`)).join('');
    case 'callout': return line(`${m('&gt; [!' + b.type + ']')} <b>${b.title}</b>`) + line(`${m('&gt;')} ${inline(b.t, 'source')}`);
    case 'math': return line(m('$$')) + line(`<span class="sx-c">${esc(b.tex)}</span>`) + line(m('$$'));
    case 'ink': return line(`${m('![[')}<span class="sx-l">${b.title}.inkj</span>${m(']]')}`);
    case 'mermaid': return line(m('```mermaid')) + ['flowchart LR', '  A[Introduction] --> B[Theory] --> C[Setup]', '  C --> D[Results] --> E[Discussion]', '  D -. if the bound fails .-> B'].map((t) => line(`<span class="sx-c">${esc(t)}</span>`)).join('') + line(m('```'));
    case 'dataview': return line(m('```dataview')) + ['TABLE status, file.mtime AS "Modified"', 'FROM #thesis AND -"Thesis outline"', 'SORT file.mtime DESC'].map((t) => line(`<span class="sx-c">${esc(t)}</span>`)).join('') + line(m('```'));
  }
  return '';
}

function renderDoc(id, mode, dev) {
  const d = DOCS[id];
  return d.blocks.map((b) => block(b, mode, d, dev)).join('');
}

module.exports = { DOCS, renderDoc, inline, key, mermaidSvg };
