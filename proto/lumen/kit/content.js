// Shared content: Sam Rivera's library. Every Area reads these facts so numbers and names agree.
// "Today" is Tuesday 9 December, 9:41. Areas are the artboard names (links: /ipad/<Area>.dc.html).
'use strict';

const now = { date: 'Tuesday 9 December', short: 'Tue 9 Dec', time: '9:41', weekday: 'Tuesday' };
const owner = { name: 'Sam Rivera', initials: 'SR', library: 'My library' };

const folders = [
  { id: 'physics', name: 'Physics 201', color: '#E8772E', count: 14, pinned: true, sub: [{ name: 'Lectures', count: 9 }, { name: 'Problem sets', count: 3 }, { name: 'Lab', count: 2 }] },
  { id: 'thesis', name: 'Thesis', color: '#2F6FDB', count: 9, sub: [{ name: 'Chapters', count: 4 }, { name: 'Papers', count: 3 }] },
  { id: 'journal', name: 'Journal', color: '#7E9C7A', count: 31 },
  { id: 'studio', name: 'Studio sketches', color: '#E07A98', count: 7 },
  { id: 'recipes', name: 'Recipes', color: '#E3AE2A', count: 12 },
];
const counts = { all: 48, pinned: 6, recent: 50, voice: 4, studyDue: 23, tasksOpen: 7, tasksToday: 3, trash: 5, tags: 6 };

// kind: notebook | note | pdf | epub | recording | deck | whiteboard | scan | slides | base | todo | sample
// area: the artboard that opens it. tile: which tiles.js drawing to use.
const docs = [
  { id: 'lec14', title: 'Lecture 14 — Thermodynamics', kind: 'notebook', folder: 'physics', edited: 'Edited 9:41', when: 'Today', pages: 12, page: 3, size: '4.2 MB', pinned: true, tags: ['#physics', '#exam'], area: 'Notebook', paper: 'Lined · White', recordings: 1, cards: 6 },
  { id: 'ch3', title: 'Ch. 3 — Kinetic theory.pdf', short: 'Ch. 3 — Kinetic theory', kind: 'pdf', folder: 'physics', edited: 'Page 12 of 38', when: 'Today', pages: 38, page: 12, highlights: 14, size: '6.8 MB', pinned: true, tags: ['#physics'], area: 'PDF' },
  { id: 'overstory', title: 'The Overstory.epub', short: 'The Overstory', kind: 'epub', folder: null, edited: '41% · Part two, Trunk', when: 'Yesterday', progress: 41, left: '6 h 12 min left in book', author: 'Richard Powers', size: '2.1 MB', area: 'ePub' },
  { id: 'morning', title: 'Morning pages', kind: 'notebook', folder: 'journal', edited: 'Journal · 7:12', when: 'Today', pages: 64, size: '9.6 MB', pinned: true, tags: ['#ideas'], area: 'Notebook' },
  { id: 'thesisOutline', title: 'Thesis outline', kind: 'note', folder: 'thesis', edited: 'Thesis · Yesterday', when: 'Yesterday', words: 2140, size: '14 KB', pinned: true, tags: ['#thesis'], area: 'Markdown' },
  { id: 'lec13', title: 'Lecture 13', kind: 'notebook', folder: 'physics', edited: 'Physics 201 · Mon', when: 'Mon', pages: 9, size: '3.1 MB', tags: ['#physics'], area: 'Notebook' },
  { id: 'labmeeting', title: 'Lab meeting 3 Dec', kind: 'recording', folder: 'thesis', edited: 'Recording · 42:18', when: 'Wed 3 Dec', duration: '42:18', transcript: true, size: '38 MB', tags: ['#thesis'], area: 'Voice' },
  { id: 'orgchem', title: 'Organic chemistry', kind: 'deck', folder: null, edited: 'Deck · 128 cards', when: 'Today', cards: 128, due: 23, area: 'Study', pinned: true },
  { id: 'sourdough', title: 'Sourdough ratios', kind: 'note', folder: 'recipes', edited: 'Recipes · Sun', when: 'Sun', words: 310, size: '3 KB', tags: ['#recipes'], area: 'Markdown' },
  { id: 'studio', title: 'Studio sketches', kind: 'notebook', folder: 'studio', edited: '24 pages · Sat', when: 'Sat', pages: 24, size: '18 MB', area: 'Notebook' },
  { id: 'pset6', title: 'Problem set 6.pdf', short: 'Problem set 6', kind: 'pdf', folder: 'physics', edited: 'PDF · Due Fri', when: 'Mon', pages: 4, size: '220 KB', tags: ['#exam'], area: 'PDF' },
  { id: 'dinners', title: 'Weeknight dinners', kind: 'notebook', folder: 'recipes', edited: 'Recipes', when: 'Last week', pages: 18, size: '7.4 MB', area: 'Notebook' },
  { id: 'morningNov', title: 'Morning pages, Nov', kind: 'notebook', folder: 'journal', edited: 'Journal', when: 'November', pages: 30, size: '8.8 MB', area: 'Notebook' },
  { id: 'labbook', title: 'Lab book', kind: 'notebook', folder: 'thesis', edited: 'Thesis', when: 'Fri', pages: 41, size: '12 MB', area: 'Notebook' },
  { id: 'reading', title: 'Reading list', kind: 'note', folder: 'thesis', edited: 'Thesis', when: 'Thu', words: 180, size: '2 KB', area: 'Markdown' },
  { id: 'fieldnotes', title: 'Field notes', kind: 'notebook', folder: 'journal', edited: 'Journal', when: 'October', pages: 22, size: '6.1 MB', area: 'Notebook' },
  { id: 'ch2', title: 'Ch. 2 — Ideal gases.pdf', short: 'Ch. 2 — Ideal gases', kind: 'pdf', folder: 'physics', edited: 'PDF', when: 'Last week', pages: 31, size: '5.2 MB', area: 'PDF' },
  { id: 'thesisPlan', title: 'Thesis plan', kind: 'whiteboard', folder: 'thesis', edited: 'Whiteboard · Fri', when: 'Fri', size: '1.3 MB', area: 'Whiteboard' },
  { id: 'invoice', title: 'Trap mount invoice', kind: 'scan', folder: 'thesis', edited: 'Scan · 2 pages', when: 'Thu', pages: 2, size: '1.8 MB', area: 'Scan' },
  { id: 'slides', title: 'Finite-time Carnot engines', kind: 'slides', folder: 'thesis', edited: 'Slides · 14 slides', when: 'Fri', slides: 14, area: 'Slides' },
  { id: 'readingLog', title: 'Reading log.base', short: 'Reading log', kind: 'base', folder: 'journal', edited: 'Database view · 23 notes', when: 'Sun', area: 'Knowledge' },
  { id: 'todo', title: 'todo.txt', kind: 'todo', folder: null, edited: '7 open', when: 'Today', area: 'Tasks' },
  { id: 'rovelli', title: 'Seven Brief Lessons on Physics.epub', short: 'Seven Brief Lessons on Physics', kind: 'epub', folder: null, edited: 'Finished', when: 'October', progress: 100, author: 'Carlo Rovelli', area: 'ePub' },
  // Mixed-direction samples for the languages pass: one Arabic note and one Arabic ePub (titles are content, never translated).
  { id: 'arNote', title: 'ملاحظات المحاضرة 14', kind: 'note', folder: 'physics', edited: 'Physics 201 · Tue', when: 'Tue', words: 146, size: '2 KB', tags: ['#physics'], area: 'Markdown' },
  { id: 'arBook', title: 'رسائل من البحر.epub', short: 'رسائل من البحر', kind: 'epub', folder: null, edited: '12% · الفصل الأول', when: 'Sun', progress: 12, author: 'ليلى حداد', size: '1.4 MB', area: 'ePub' },
  { id: 'welcome', title: 'Welcome to Inkstead', kind: 'notebook', folder: null, edited: 'Sample · 6 pages', when: 'First run', pages: 6, sample: true, area: 'Notebook' },
];
const recent = ['lec14', 'ch3', 'overstory', 'morning', 'thesisOutline'];
const thisWeek = ['lec13', 'labmeeting', 'orgchem', 'sourdough', 'studio', 'pset6', 'dinners', 'morningNov', 'labbook', 'reading', 'fieldnotes', 'ch2'];

const tags = [
  { name: '#physics', count: 18 }, { name: '#thesis', count: 11 }, { name: '#ideas', count: 9 },
  { name: '#exam', count: 6 }, { name: '#recipes', count: 12 }, { name: '#flashcards', count: 3 },
];

const decks = [
  { id: 'orgchem', name: 'Organic chemistry', cards: 128, due: 23, fresh: 5, learning: 4, review: 14, retention: 91, minutes: 9, source: 'Lecture 9 — Alkenes' },
  { id: 'thermo', name: 'Thermodynamics', cards: 64, due: 0, fresh: 0, learning: 0, review: 0, retention: 88, next: 'Tomorrow', source: 'Lecture 14 — Thermodynamics' },
  { id: 'german', name: 'German B1 verbs', cards: 210, due: 0, fresh: 0, learning: 0, review: 0, retention: 93, next: 'Thu' },
];
const study = { due: 23, minutes: 9, streak: 12, best: 31, goal: 40, doneToday: 6, retention: 91, decks: 3 };
// Last 12 weeks of reviews, Monday-first columns, values 0..4 (intensity).
const heat = Array.from({ length: 84 }, (_, i) => { const v = Math.abs(Math.sin(i * 1.7) * 3 + Math.cos(i * 0.37) * 1.6); return i > 82 ? 0 : Math.min(4, Math.round(v)) * (i % 7 === 6 && i % 3 ? 0 : 1); });
// The review session (Organic chemistry). Card 7 is the round-2 card. iv = next intervals for Again/Hard/Good/Easy.
const cards = [
  { n: 1, front: 'Which carbon does H+ add to in an alkene?', back: 'The carbon that already has more hydrogens.', iv: ['1m', '6m', '10m', '3d'] },
  { n: 2, front: 'Name CH3–CH=CH2.', back: 'Propene', iv: ['1m', '6m', '10m', '4d'] },
  { n: 3, front: 'What makes a carbocation more stable?', back: 'More alkyl groups on the positive carbon: 3° > 2° > 1°.', iv: ['1m', '5m', '10m', '3d'] },
  { n: 4, front: 'Toluene + Br2 with FeBr3: where does Br go?', back: 'Ortho and para to the methyl group.', drawing: 'benzene', iv: ['1m', '6m', '1d', '5d'] },
  { n: 5, front: 'Anti-Markovnikov addition of HBr needs…', back: 'Peroxides (ROOR) and light: a radical mechanism.', iv: ['1m', '6m', '10m', '4d'] },
  { n: 6, front: 'Hydration of an alkene gives…', back: 'An alcohol (acid catalyst, H2O).', iv: ['1m', '6m', '10m', '4d'] },
  { n: 7, front: 'Propene reacts with HBr. Which product forms?', back: '2-Bromopropane', note: 'Markovnikov: H bonds to the carbon that already has more H, so Br ends up on the middle carbon.', drawing: 'markovnikov', source: 'From Lecture 9 — Alkenes, page 4', iv: ['1m', '6m', '10m', '4d'] },
  { n: 8, front: 'Ozonolysis of an alkene breaks…', back: 'The C=C bond, giving two carbonyl compounds.', iv: ['1m', '6m', '10m', '4d'] },
];

const tasks = [
  { id: 't1', title: 'Problem set 6, questions 1–4', folder: 'physics', source: 'Problem set 6.pdf', due: 'Today', time: '14:00', flag: true, priority: 'A', group: 'Today' },
  { id: 't2', title: 'Email Dr. Okafor about the lab slot', folder: 'thesis', source: 'Lab meeting 3 Dec', due: 'Today', group: 'Today' },
  { id: 't3', title: 'Feed the sourdough starter', folder: 'recipes', source: 'Sourdough ratios', due: 'Today', time: '19:00', repeat: 'Every day', group: 'Today' },
  { id: 't4', title: 'Read Ch. 3.4 before Thursday', folder: 'physics', source: 'Lecture 14 — Thermodynamics', due: 'Tomorrow', handwritten: true, group: 'Tomorrow' },
  { id: 't5', title: 'Book the optical trap for Thu and Fri', folder: 'thesis', source: 'Lab meeting 3 Dec', due: 'Thu 11 Dec', group: 'This week' },
  { id: 't6', title: 'Draft figures for chapter 4', folder: 'thesis', source: 'Thesis plan', due: 'Fri 12 Dec', priority: 'B', group: 'This week' },
  { id: 't7', title: 'Call Mum', folder: 'journal', source: 'Morning pages', due: 'Sun 14 Dec', handwritten: true, group: 'Later' },
];
const tasksDone = [
  { id: 'd1', title: 'Hand in problem set 5', folder: 'physics', done: 'Mon' },
  { id: 'd2', title: 'Order rye flour', folder: 'recipes', done: 'Sat' },
];
const agenda = [
  { time: '9:00', end: '10:30', title: 'Lecture 14 · Thermodynamics', place: 'Room B12', folder: 'physics' },
  { time: '13:00', end: '15:00', title: 'Lab slot · optical trap', place: 'Lab 2.14', folder: 'thesis' },
  { time: '16:30', end: '17:00', title: 'Office hours, Dr. Okafor', place: 'Room 3.08', folder: 'thesis' },
];

const recordings = [
  { id: 'labmeeting', title: 'Lab meeting 3 Dec', duration: '42:18', when: 'Wed 3 Dec', in: 'Thesis', transcript: true, speakers: ['Dr. Okafor', 'Sam', 'Lena'] },
  { id: 'lec14rec', title: 'Lecture 14 audio', duration: '1:12:40', when: 'Today 9:00', in: 'Lecture 14 — Thermodynamics', transcript: true },
];
// Voice notes: conversations with chat-style messages (transcribed on device).
const conversations = [
  { id: 'inbox', name: 'Inbox', count: 6, last: 'Ask Lena for the calibration file', when: '8:52' },
  { id: 'physics', name: 'Physics 201', count: 11, last: 'Q3 sign of W: clockwise loop means net work by the gas', when: 'Yesterday' },
  { id: 'thesis', name: 'Thesis', count: 23, last: 'Chapter 4 needs the efficiency spread plot first', when: 'Mon' },
  { id: 'kitchen', name: 'Kitchen', count: 4, last: 'Starter doubled in 5 hours at 24 °C', when: 'Sun' },
];
const voiceMessages = [
  { id: 'v1', time: '8:41', duration: '0:24', text: 'Ask Lena for the calibration file before the lab slot at one.' },
  { id: 'v2', time: '8:47', duration: '0:38', text: 'Idea for the intro: start with a single bead as the smallest heat engine you can build, then ask whether Carnot still holds.' },
  { id: 'v3', time: '8:52', duration: '0:12', text: 'Buy rye flour, 1 kilo.' },
];
const transcript = [
  { t: '00:00', who: 'Dr. Okafor', text: 'Let us start with the drift. Sam, you saw it again on Friday?' },
  { t: '00:09', who: 'Sam', text: 'Yes, about 40 nanometres over ten minutes, always in the same direction.' },
  { t: '00:18', who: 'Dr. Okafor', text: 'That sounds thermal, not the laser. The mount warms up during the first hour.' },
  { t: '00:31', who: 'Lena', text: 'We could re-run with the new mount and log the room temperature next to it.' },
  { t: '00:44', who: 'Sam', text: 'Then I book the trap for Thursday and Friday and take the full 10^5 cycles.' },
];

const devices = [
  { id: 'ipad', name: "Sam's iPad Air", kind: 'ipad', platform: 'iPadOS 26', seen: 'This device', added: '2 Sep', thisDevice: true },
  { id: 'iphone', name: "Sam's iPhone", kind: 'iphone', platform: 'iOS 26', seen: '2 min ago', added: '2 Sep' },
  { id: 'fold', name: 'Pixel 9 Pro Fold', kind: 'androidPhone', platform: 'Android 16', seen: 'Yesterday 22:10', added: '14 Oct' },
  { id: 'boox', name: 'BOOX Tab Ultra', kind: 'eink', platform: 'Android 12 · e-ink', seen: 'Sun', added: '30 Oct' },
];
const sync = {
  ok: { title: 'Synced', line: 'Up to date · 3 devices', long: 'Synced · up to date' },
  offline: { title: 'Offline', line: '3 changes waiting', long: 'Offline · 3 changes waiting' },
  syncing: { title: 'Syncing', line: 'Sending 3 changes', long: 'Syncing · 3 changes' },
  methods: [
    { id: 'wifi', name: 'Same Wi-Fi', line: 'Devices on this network sync directly', on: true },
    { id: 'cloud', name: 'A folder in iCloud Drive', line: 'iCloud Drive › Inkstead · encrypted pieces', on: true },
    { id: 'server', name: 'Your own server', line: 'WebDAV or Nextcloud', on: false },
    { id: 'plus', name: 'Sync Plus', line: 'Inkstead Sync with history and sharing', on: false },
  ],
  lastSync: '9:40', waiting: ['Lecture 14 — Thermodynamics', 'Morning pages', 'Thesis outline'],
  recoveryWords: ['harbor', 'velvet', 'quartz', 'meadow', 'lantern', 'ember'],
};

const search = {
  query: 'carnot',
  recent: ['entropy', 'sign of W', 'Okafor', 'levain'],
  saved: [{ name: 'Exam topics', count: 6 }, { name: 'Unread PDFs', count: 4 }],
  results: [
    { doc: 'lec14', where: 'Page 3 · handwriting', snippet: 'Carnot: η = 1 − Tc / Th', hand: true, reading: 'Matched a likely reading' },
    { doc: 'ch3', where: 'Page 14 · highlight', snippet: 'no engine operating between two reservoirs can be more efficient than a Carnot engine' },
    { doc: 'thesisOutline', where: 'Background', snippet: 'Carnot bound, finite time' },
    { doc: 'labmeeting', where: '12:04 · spoken', snippet: '…so the Carnot limit only holds on average for one bead…' },
    { doc: 'slides', where: 'Slide 3', snippet: 'Finite-time Carnot engines' },
  ],
};

const settings = {
  theme: 'Light', pagesInDark: 'Dark', textSize: 'Default', einkMode: false, eyeComfort: 'Off',
  hand: 'Right', pressure: 'Default', drawWithFinger: 'Automatic', doubleTap: 'Switch to eraser', squeeze: 'Show color palette',
  ai: true, aiEngine: 'On this device', aiExternal: false, liveTranscript: true, speechModel: 'Whisper small (on this device)',
  appLock: true, lockAfter: '5 minutes', faceId: true, newCardsPerDay: 20, retention: 90, reminder: '8:00',
  backup: 'Every day', backupWhere: 'iCloud Drive › Backups', libraryLocation: 'On this iPad', version: '1.0 (1025)',
};

const highlightsCh3 = [
  { page: 12, color: 'y', text: 'The pressure a gas exerts on the walls of its container arises from countless molecular collisions.' },
  { page: 12, color: 'gr', text: 'temperature is a measure of the average kinetic energy' },
  { page: 14, color: 'y', text: 'no engine operating between two reservoirs can be more efficient than a Carnot engine' },
];

module.exports = { now, owner, folders, counts, docs, recent, thisWeek, tags, decks, study, heat, cards, tasks, tasksDone, agenda, recordings, conversations, voiceMessages, transcript, devices, sync, search, settings, highlightsCh3, doc: (id) => docs.find((d) => d.id === id), folder: (id) => folders.find((f) => f.id === id) };
