// SPDX-License-Identifier: GPL-3.0-or-later
// Builds every Places artboard for both devices and writes coverage/places.json.
const fs = require('fs'), path = require('path');
const L = require('./lib.js');
const AREAS = ['library', 'today', 'search', 'tasks', 'settings', 'sync', 'share', 'import', 'ai', 'extras', 'firstrun'];
let rows = [];
for (const a of AREAS) {
  const m = require('./' + a + '.js');
  m.build('ipad'); m.build('iphone');
  rows = rows.concat(m.coverage);
}

// Capabilities added late to Settings, Share, Sync, FirstRun and Extras.
rows = rows.concat(L.cov([
  ['Restyle handwriting (tidy) with live preview and restore original', 'ink.tidy', 'Settings › Pen › Tidy and aids: slider redraws the sample stroke'],
  ['Snap aids and mirror drawing', 'ink.aids', 'Settings › Pen › Tidy and aids: toggles and Off / Vertical / Horizontal segmented'],
  ['Four-finger tap to fit everything', 'touch.arbiter', 'Settings › Pen › Taps menu'],
  ['Moment date format, default template per folder, code languages, Dataview', 'markdown', 'Settings › Markdown rows with menus and toggles'],
  ['Speaker model, transcription threads, WebVTT/SRT export', 'audio.transcribe', 'Settings › Audio › speech models group'],
  ['Newer speech model available and recommended three', 'audio.models', 'Settings › Audio footnote and download rows'],
  ['Audio storage use, repair recordings, clear audio timestamps', 'audio.store', 'Settings › Audio › Recordings group with confirm alert'],
  ['Engine per AI feature, views for new notes, web sources, change notes, local model size', 'ai.config', 'Settings › AI › Per feature group (labelled AI, switchable off)'],
  ['Keep the text of AI requests in the log', 'ai.log', 'Settings › AI log toggle; AI › Log shows exact text'],
  ['Spread a review backlog and Focus restore', 'study.fsrs', 'Settings › Study › Backlog and focus group'],
  ['Shortcuts actions and Handoff', 'platform', 'Settings › Privacy rows'],
  ['Display name per shared library', 'share.members', 'Share › Lab notes › You in Lab group'],
  ['Join a shared library with a pasted link, waiting room with 6-digit check code', 'share.join', 'Share › Join with a link sheet → Waiting to be let in → joined toast'],
  ['Save to Inkstead from other apps (share extension)', 'import.web', 'Share › Save to Inkstead from other apps sheet: web page / note / add to a note, offline fallback'],
  ['Sync off state with first-device and other-device paths', 'sync.state', 'Sync › Sync off card (prototype chip) → route choice or pair with a code'],
  ['Turn off sync on this device', 'sync.devices', 'Sync › Turn off sync… alert → Sync off card'],
  ['Device key fingerprint', 'sync.keys', 'Sync › device detail › Fingerprint row'],
  ['Show a new pairing code', 'sync.pair', 'Sync › Add a device › Show a code › Show a new code'],
  ['Unlock an encrypted notebook, wrong password, forgot password with recovery code', 'crypto.notebook', 'Extras › Open an encrypted notebook sheet; password is "ink"'],
  ['First run promises, language picker, Suggested hand, Skip, From another device, Not now toast, Got it', 'onboarding', 'FirstRun welcome, where, hand, sync and ready pages'],
], 'Settings').map((r, i) => {
  const area = i <= 10 ? 'Settings' : i === 11 || i <= 13 ? 'Share' : i <= 17 ? 'Sync' : i === 18 ? 'Extras' : 'FirstRun';
  return Object.assign(r, { artboard: `ipad|iphone/${area}` });
}));

// Round 3: PDF import choice, workspace tabs, notebook password, and the glow family.
const r3 = (area, list, device = 'both') => L.cov(list, null).map((r) => Object.assign(r, { device, artboard: device === 'both' ? `ipad|iphone/${area}` : `${device}/${area}` }));
rows = rows.concat(
  r3('Library', [
    ['Open a new PDF as a PDF to read, or as a notebook to write on (File.pdf.ink/ companion)', 'pdf (companion notebook)', 'Library › New › PDF from Files… → Open this PDF as sheet → Add'],
    ['Use this choice for all PDFs', 'pdf (companion notebook)', 'Open this PDF as sheet › Use this for all PDFs; the next PDF opens without asking'],
    ['Switch an existing PDF between reading and writing', 'pdf (companion notebook)', 'Library › More for a PDF › Open as… › Read as PDF / Write on it like a notebook'],
    ['Open tabs on this device only, never synced, up to 24, active tab; a locked notebook shows "Locked notebook"', 'workspace', 'Library toolbar tabs button (iPhone: More › Open tabs) → Open tabs sheet'],
    ['Lock a notebook (Face ID, Touch ID or passcode opens it); first lock sets up the library password once', 'crypto (vault, NotebookAccess)', 'Library › More for a notebook › Lock notebook… → Lock → Set up encryption → recovery code'],
    ['Encrypt a note; remove a lock', 'crypto (vault)', 'Library › More for a note › Encrypt… / Remove lock…'],
    ['Quick note to Inbox', 'capture (quick_capture)', 'Library › New › Quick note to Inbox'],
  ]),
  r3('Library', [
    ['Drop a PDF from another app and choose how it opens', 'pdf (companion notebook)', 'Library header chip Prototype · drop a PDF → drop overlay → choice sheet'],
    ['Split view with a ratio, swap sides, picture in picture, extra windows up to 16', 'workspace', 'Open tabs sheet › tab options and Split view group'],
  ], 'ipad'),
  r3('Import', [['Choose how imported PDFs open', 'pdf (companion notebook)', 'Import › PDFs › pick files → Open these PDFs as cards and Use this for all PDFs']]),
  r3('Settings', [['Default for opening a new PDF: ask, read or write', 'pdf (companion notebook)', 'Settings › PDF and ePub › Opening a new PDF']]),
  r3('Today', [['Continue where you stopped on another device, with reading progress (glow: reading lamp)', 'sync (handoff)', 'Today hero card › Continue reading; ember marks 32 percent']]),
  r3('Sync', [['Synced status at a glance (glow: pulse)', 'sync.state', 'Sync hero card in the Synced state › Sync now / Add a device']]),
  r3('AI', [['AI engine and entry at a glance (glow: aurora)', 'ai', 'AI hero card › Ask / Summarize a note']]),
);

// Capabilities with no Places artboard and why.
const gap = (capability, core, reason) => ({ capability, core, device: 'both', artboard: null, how: reason });
rows = rows.concat([
  Object.assign({ capability: 'Sticker packs and object types', core: 'ink.objects', how: 'Notebook › Insert › Sticker… (search, hide pack, export zip, import, from PNG, from lasso)' }, { device: 'both', artboard: 'ipad|iphone/Notebook' }),
  Object.assign({ capability: 'Page versions per page', core: 'history', how: 'Notebook › More › Version history of this page → preview, restore, name, copy as new notebook' }, { device: 'both', artboard: 'ipad|iphone/Notebook' }),
  Object.assign({ capability: 'PDF extras: your outline (add, edit, remove), page labels, form fill', core: 'pdf (own_outline, page_label, form_fields)', how: 'PDF › Contents › Add a heading on this page / Edit; More › Page labels…; Problem set 6 form fields' }, { device: 'both', artboard: 'ipad|iphone/PDF' }),
  Object.assign({ capability: 'Encrypt a folder (and notes made in it later)', core: 'encryption', how: 'Library › a folder › More › Encrypt this folder…' }, { device: 'both', artboard: 'ipad|iphone/Library' }),
  Object.assign({ capability: 'Search the web engine for the selection menu (Default, DuckDuckGo, own address with %s)', core: 'selection', how: 'Settings › General › Selection menu' }, { device: 'both', artboard: 'ipad|iphone/Settings' }),
  gap('Graph view filters', 'knowledge.graph', 'Owned by Read Knowledge'),
  gap('FSRS review histograms and quiz history', 'study.stats', 'Owned by Read Study; Settings shows the workload readout only'),
  gap('Write-along and mark labels in recordings', 'audio.marks', 'Owned by Voice and Ink'),
  gap('Quiz from a note with AI', 'ai.quiz', 'Owned by Read Study (quiz from a note with AI: prepare_quiz, save_quiz_draft)'),
  gap('Per-language voice settings for Listen', 'tts.voices', 'Owned by Read Markdown (Listen sheet: voice and speed per language)'),
]);

const out = path.join(__dirname, '../../coverage/places.json');
fs.writeFileSync(out, JSON.stringify(rows, null, 1));
console.log('coverage rows', rows.length, 'placed', rows.filter((r) => r.artboard).length, 'gaps', rows.filter((r) => !r.artboard).length);
