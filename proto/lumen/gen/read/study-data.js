// Study content: the 23-card Organic chemistry session, quizzes, statistics. Shared by iPad and iPhone.
'use strict';
const { C } = require('./lib');

const base = C.cards.map((c) => Object.assign({ type: 'basic', source: 'From Lecture 9 — Alkenes, page 2' }, c));
// Card 3 becomes a cloze card, card 4 keeps its benzene drawing.
base[2] = Object.assign({}, base[2], { type: 'cloze', pre: 'A carbocation is more stable when more ', gap: 'alkyl groups', post: ' sit on the positive carbon: 3° > 2° > 1°.', front: 'Fill in the blank', back: 'alkyl groups' });
const more = [
  { front: 'Type the answer: name CH3–CH2–OH.', back: 'Ethanol', type: 'type', answer: 'ethanol', note: 'Two carbons (eth-), single bonds (-an-), an alcohol (-ol).', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'Why do alkenes undergo addition reactions?', back: 'The π bond is weaker than the σ bond, so it breaks and two new σ bonds form.', iv: ['1m', '6m', '1d', '6d'] },
  { front: 'What turns an alkene into an epoxide?', back: 'A peroxyacid such as mCPBA.', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'Bromine adds to ethene. Name the hidden label.', back: 'Bromonium ion', type: 'occl', note: 'Hide all, guess one: the other labels stay covered.', iv: ['1m', '6m', '10m', '5d'] },
  { front: 'Zaitsev’s rule predicts…', back: 'The more substituted alkene is the main elimination product.', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'Tertiary bromide in water: SN1 or SN2?', back: 'SN1: the tertiary carbocation is stable and water is a weak nucleophile.', iv: ['1m', '5m', '10m', '3d'] },
  { front: 'Draw the product of Br2 adding to ethene.', back: '1,2-Dibromoethane', type: 'hand', note: 'Handwriting card: your drawing is the answer.', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'What does a Grignard reagent add to?', back: 'The carbon of a carbonyl group (C=O).', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'Electron-pair donor', back: 'Nucleophile', type: 'rev', note: 'Both ways: this is the reverse side of “Nucleophile”.', iv: ['1m', '6m', '10m', '5d'] },
  { front: 'Why is benzene less reactive than an alkene?', back: 'Its π electrons are delocalised; addition would break aromaticity.', iv: ['1m', '6m', '1d', '6d'] },
  { front: 'Hydroboration–oxidation of propene gives…', back: '1-Propanol: anti-Markovnikov, OH on the end carbon.', iv: ['1m', '6m', '10m', '4d'] },
  { front: 'Which geometry does E2 need?', back: 'Anti-periplanar: H and the leaving group on opposite sides.', iv: ['1m', '6m', '10m', '3d'] },
  { front: 'Name the functional group –COOH.', back: 'Carboxylic acid', iv: ['1m', '6m', '10m', '8d'] },
  { front: 'Catalytic hydrogenation of an alkene gives…', back: 'An alkane (H2 with Pd, Pt or Ni).', iv: ['1m', '6m', '10m', '7d'] },
  { front: 'Which is more acidic: ethanol or phenol?', back: 'Phenol: its anion is stabilised by the ring.', iv: ['1m', '6m', '10m', '4d'] },
];
const SUB = [['CH3', 'CH₃'], ['CH2', 'CH₂'], ['FeBr3', 'FeBr₃'], ['Br2', 'Br₂'], ['H2O', 'H₂O'], ['H2 ', 'H₂ '], ['H+', 'H⁺']];
const chem = (t) => (t ? SUB.reduce((a, [x, y]) => a.split(x).join(y), t) : t);
const cards0 = base.concat(more.map((c) => Object.assign({ type: 'basic', source: 'From Lecture 10 — Reactions, page ' + (2 + (c.front.length % 5)) }, c))).map((c, i) => Object.assign(c, { n: i + 1 }));
const cards = cards0.map((c) => Object.assign({}, c, { front: chem(c.front), back: chem(c.back), note: chem(c.note), pre: chem(c.pre), post: chem(c.post) }));

const states = ['New', 'Learning', 'Young', 'Mature', 'Mature', 'Young', 'Learning', 'Mature', 'New', 'Young', 'Mature', 'Suspended', 'Young', 'Mature', 'Learning', 'Young', 'Mature', 'Mature', 'New', 'Young', 'Mature', 'New', 'Young'];
const dueTxt = ['Today', 'Today', 'Today', 'Today', 'Today', 'Today', 'Today', 'Tomorrow', 'Thu', 'Fri', 'Sat', 'Suspended', 'Mon', '17 Dec', '19 Dec', '22 Dec', '3 Jan', '9 Jan', 'Today', 'Thu', '14 Jan', 'Today', 'Fri'];
const list = cards.map((c, i) => ({ n: c.n, front: c.front, back: c.back, state: states[i], due: dueTxt[i] }));

const quizzes = {
  deck: {
    title: 'Organic chemistry', ai: false,
    qs: [
      { kind: 'choice', label: 'Choice', q: 'Propene reacts with HBr. Which product forms?', opts: ['1-Bromopropane', '2-Bromopropane', 'Propane', '1,2-Dibromopropane'], right: 1 },
      { kind: 'tf', label: 'True or false', q: 'A tertiary carbocation is more stable than a primary one.', right: 0 },
      { kind: 'type', label: 'Type the answer', q: 'Name CH3–CH=CH2.', answer: 'propene', show: 'Propene' },
      { kind: 'match', label: 'Match', q: 'Match each reagent with what it does.', left: ['Grignard reagent', 'mCPBA', 'Peroxides + HBr', 'FeBr3'], right: ['Adds to C=O', 'Makes epoxides', 'Anti-Markovnikov', 'Lewis acid catalyst'] },
    ],
  },
  note: {
    title: 'Lecture 14 — Thermodynamics', ai: true,
    qs: [
      { kind: 'choice', label: 'Choice', q: 'A Carnot engine runs between 500 K and 300 K. What is its efficiency?', opts: ['25 %', '40 %', '60 %', '67 %'], right: 1 },
      { kind: 'tf', label: 'True or false', q: 'In an isothermal expansion of an ideal gas, ΔU = 0.', right: 0 },
      { kind: 'type', label: 'Type the answer', q: 'First law: ΔU = Q − ?', answer: 'w', show: 'W' },
      { kind: 'match', label: 'Match', q: 'Match each process with what stays fixed.', left: ['Isothermal', 'Adiabatic', 'Isobaric', 'Isochoric'], right: ['ΔU = 0', 'Q = 0', 'W = pΔV', 'W = 0'] },
    ],
  },
};

// Statistics (deterministic, consistent with content.study: streak 12, best 31, retention 91 %).
const wave = (n, f, a, b, s) => Array.from({ length: n }, (_, i) => Math.max(0, Math.round(a + b * Math.abs(Math.sin(i * f + s)) + ((i * 7) % 5))));
const stats = {
  ranges: {
    m1: { label: 'Last 30 days', reviews: '1,284', perDay: 43, right: wave(30, 0.7, 18, 34, 0.4), again: wave(30, 1.3, 1, 6, 1.1), days: '27 of 30' },
    m3: { label: 'Last 3 months', reviews: '3,516', perDay: 39, right: wave(30, 0.45, 14, 30, 0.9), again: wave(30, 0.9, 1, 7, 0.3), days: '74 of 90' },
    y: { label: 'Last 12 months', reviews: '11,902', perDay: 33, right: wave(30, 0.25, 10, 30, 0.2), again: wave(30, 0.5, 1, 8, 0.7), days: '281 of 365' },
  },
  forecast: [23, 31, 18, 26, 12, 9, 20, 28, 14, 17, 22, 11, 8, 19, 25, 13, 10, 16, 21, 9, 7, 15, 18, 12, 6, 11, 14, 9, 5, 10],
  stateCounts: [['New', 18, 'var(--easy)'], ['Learning', 9, 'var(--hard)'], ['Young', 41, 'var(--good)'], ['Mature', 54, 'var(--label3)'], ['Suspended', 6, 'var(--label4)']],
  stability: [['<1d', 9], ['1–3d', 14], ['3–7d', 19], ['1–2w', 24], ['2–4w', 21], ['1–3m', 18], ['3–6m', 12], ['>6m', 5]],
  difficulty: [['1', 4], ['2', 9], ['3', 17], ['4', 22], ['5', 26], ['6', 19], ['7', 14], ['8', 9], ['9', 5], ['10', 3]],
  subjects: [['Organic chemistry', 62, '#E8772E'], ['German B1 verbs', 24, '#7E9C7A'], ['Thermodynamics', 14, '#2F6FDB']],
};

const drafts = [
  { q: 'What does the first law say?', a: 'ΔU = Q − W: energy is conserved.' },
  { q: 'Carnot efficiency between Th and Tc?', a: 'η = 1 − Tc / Th' },
  { q: 'Sign of W for a clockwise loop in a p-V diagram?', a: 'Positive: net work is done by the gas.' },
  { q: 'Which quantity is a state function: Q, W or U?', a: 'U, the internal energy.' },
  { q: 'Isobaric work on a p-V diagram is…', a: 'The area under the line: W = p ΔV.' },
];

const otherDecks = {
  thermo: { name: 'Thermodynamics', sub: '64 cards · from Lecture 14 — Thermodynamics · nothing due until tomorrow', list: [
    { n: 1, front: 'First law of thermodynamics', back: 'ΔU = Q − W', state: 'Mature', due: 'Tomorrow' },
    { n: 2, front: 'Carnot efficiency', back: 'η = 1 − Tc / Th', state: 'Young', due: 'Tomorrow' },
    { n: 3, front: 'Isothermal ideal gas: ΔU?', back: 'Zero', state: 'Mature', due: 'Fri' },
    { n: 4, front: 'Work in an isobaric process', back: 'W = p ΔV', state: 'Young', due: 'Sat' },
    { n: 5, front: 'Entropy change of a reversible cycle', back: 'Zero', state: 'Mature', due: '18 Dec' } ] },
  german: { name: 'German B1 verbs', sub: '210 cards · tag #german · nothing due until Thu', list: [
    { n: 1, front: 'sich erinnern an', back: 'to remember', state: 'Mature', due: 'Thu' },
    { n: 2, front: 'abfahren (fuhr ab, ist abgefahren)', back: 'to depart', state: 'Young', due: 'Thu' },
    { n: 3, front: 'sich bewerben um', back: 'to apply for', state: 'Mature', due: 'Fri' },
    { n: 4, front: 'verschieben', back: 'to postpone', state: 'Learning', due: 'Thu' },
    { n: 5, front: 'zunehmen', back: 'to increase; to gain weight', state: 'Mature', due: '20 Dec' } ] },
};

module.exports = { otherDecks, cards, list, quizzes, stats, drafts, heat: C.heat, decks: C.decks, study: C.study };
