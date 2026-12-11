// Lumen design tokens. Light is the approved round-2 look; dark and paper are designed, not inverted.
// Every value here is the single source: css.js turns them into CSS variables under [data-theme=...].
'use strict';

const FONTS_URL = 'https://fonts.googleapis.com/css2?family=Inter:opsz,wght@14..32,400;14..32,500;14..32,600;14..32,700&family=Inter+Tight:wght@500;600;700&family=Caveat:wght@400;500;600;700&family=Source+Serif+4:ital,opsz,wght@0,8..60,400;0,8..60,600;0,8..60,700;1,8..60,400&display=swap';
const FONTS_LINK = `<link rel="stylesheet" href="${FONTS_URL}">`;

const family = {
  ui: "Inter,system-ui,-apple-system,sans-serif",
  num: "'Inter Tight',Inter,sans-serif",          // tabular figures for counts, times, page numbers
  serif: "'Source Serif 4',Georgia,serif",         // PDF and ePub text, document titles in readers
  hand: "Caveat,cursive",                          // handwriting placeholder for running text
};

// Folder colours (round 2). `cover` is the notebook cover, `dark` its spine shade.
const folders = {
  physics: { name: 'Physics 201', dot: '#E8772E', cover: '#E8772E', spine: '#B4531A' },
  thesis: { name: 'Thesis', dot: '#2F6FDB', cover: '#2F6FDB', spine: '#1F4EA6' },
  journal: { name: 'Journal', dot: '#7E9C7A', cover: '#8FA98A', spine: '#5E7A5A' },
  studio: { name: 'Studio sketches', dot: '#E07A98', cover: '#E58FA6', spine: '#B45B76' },
  recipes: { name: 'Recipes', dot: '#E3AE2A', cover: '#F1C24B', spine: '#C7951D' },
};

// Ink colours. `light` is the colour stored in the file; `night` is how it shows on a Night page
// (display only: "Ink colors never change in your files").
const ink = [
  { id: 'a', name: 'Blue-black', light: '#1B2547', night: '#DCE3F7' },
  { id: 'k', name: 'Black', light: '#111114', night: '#F2F2F5' },
  { id: 'g', name: 'Graphite', light: '#6B6F7A', night: '#A9ADB8' },
  { id: 'b', name: 'Royal blue', light: '#2457C5', night: '#7FA4FF' },
  { id: 't', name: 'Teal', light: '#0E7C74', night: '#4CC7BB' },
  { id: 'n', name: 'Green', light: '#2F7A3B', night: '#6FCB7C' },
  { id: 'u', name: 'Burgundy', light: '#9E2A44', night: '#F07F98' },
  { id: 'r', name: 'Red', light: '#C8372D', night: '#FF7A6E' },
  { id: 's', name: 'Sienna', light: '#B0621C', night: '#F0A45E' },
  { id: 'm', name: 'Margin grey', light: '#59607A', night: '#AEB4C8' },  // secondary hand notes
];
const highlighters = [
  { id: 'y', name: 'Yellow', light: '#FFE24D', night: '#B89A12' },
  { id: 'gr', name: 'Green', light: '#68D391', night: '#2F8F57' },
  { id: 'p', name: 'Pink', light: '#FF9CCB', night: '#A8467A' },
  { id: 'bl', name: 'Blue', light: '#8CCBFF', night: '#2F6EA8' },
];

// Paper kinds and colours for notebook pages (Add page / Paper picker).
const paper = {
  kinds: ['Blank', 'Lined', 'Dotted', 'Grid', 'Cornell', 'Music'],
  colors: [
    { id: 'white', name: 'White', page: '#FFFFFF', rule: '#E4E9F1', margin: '#F3C9C4' },
    { id: 'cream', name: 'Cream', page: '#FBF7EE', rule: '#E6DCC6', margin: '#EBC0B4' },
    { id: 'gray', name: 'Gray', page: '#F1F2F4', rule: '#DADDE3', margin: '#E6C3C0' },
    { id: 'night', name: 'Night', page: '#15171D', rule: '#262A34', margin: '#4A2E33' },
  ],
  ruleGap: { ipad: 36, iphone: 30 },
};

// Semantic colours per theme.
const themes = {
  light: {
    bg: '#FFFFFF',                 // library content, editors
    bg2: '#F2F2F7',                // grouped background (Today, Study, Settings)
    card: '#FFFFFF',               // grouped cell / card
    card2: '#F2F2F7',              // inset well inside a card
    elev: '#FFFFFF',               // menus, alerts when solid
    label: '#0B0B0F',
    label2: '#6E6E73',             // secondary text, 5.0:1 on white
    label3: '#3A3A40',             // icon ink in bars
    label4: '#C7C7CC',             // disabled, chevrons, empty rings
    sep: 'rgba(10,14,30,.10)',
    sepStrong: 'rgba(10,14,30,.16)',
    fill: 'rgba(118,118,128,.10)', // gray buttons, chips
    fill2: 'rgba(118,118,128,.14)',// selected tab, pressed
    fill3: 'rgba(118,118,128,.18)',// track
    tint: '#1F5EFF',               // selection blue
    tintText: '#1F5EFF',           // 5.1:1 on white
    tintFill: '#1F5EFF',           // filled button background (white text 5.1:1)
    tintSoft: 'rgba(31,94,255,.11)',
    tintRing: 'rgba(31,94,255,.35)',
    onTint: '#FFFFFF',
    danger: '#D70015', dangerSoft: 'rgba(215,0,21,.10)',
    warn: '#B25000', success: '#1E7F34', successSoft: 'rgba(30,127,52,.12)',
    record: '#E5281C',
    again: '#D70015', hard: '#B25000', good: '#1E7F34', easy: '#1F5EFF',
    scrim: 'rgba(10,14,30,.28)',
    toast: 'rgba(22,24,30,.92)', onToast: '#FFFFFF',
    ai: '#6A4BD8', aiSoft: 'rgba(106,75,216,.10)',   // AI label only, never a gradient
    page: '#FFFFFF', rule: '#E4E9F1', ruleSoft: '#E8ECF2',
    shelf: '#E9ECF2',
    focus: '#1F5EFF',
    shadowTile: '0 0 0 .5px rgba(10,14,30,.10),0 1px 2px rgba(10,14,30,.05),0 10px 24px -10px rgba(10,14,30,.22)',
    shadowCard: '0 0 0 .5px rgba(10,14,30,.08),0 1px 2px rgba(10,14,30,.04),0 24px 48px -24px rgba(10,14,30,.28)',
    shadowPop: '0 0 0 .5px rgba(10,14,30,.10),0 22px 48px -12px rgba(10,14,30,.30),0 4px 12px -2px rgba(10,14,30,.10)',
    shadowSheet: '0 -1px 0 rgba(10,14,30,.06),0 -20px 60px -20px rgba(10,14,30,.30)',
    glass: {
      bg: 'linear-gradient(180deg,rgba(255,255,255,.66) 0%,rgba(255,255,255,.44) 100%)',
      blur: 'blur(24px) saturate(180%)',
      shadow: '0 0 0 .5px rgba(10,14,30,.10),0 12px 32px -8px rgba(10,14,30,.22),0 2px 6px -1px rgba(10,14,30,.08),inset 0 -1px 1px rgba(255,255,255,.35)',
      rim: 'linear-gradient(140deg,rgba(255,255,255,1) 0%,rgba(255,255,255,.55) 22%,rgba(255,255,255,.08) 48%,rgba(255,255,255,.18) 72%,rgba(255,255,255,.7) 100%)',
      sheen: 'radial-gradient(130% 70% at 22% -10%,rgba(255,255,255,.55),rgba(255,255,255,0) 55%)',
      solid: '#F7F7F9',            // Reduce Transparency
      thick: 'linear-gradient(180deg,rgba(255,255,255,.86) 0%,rgba(250,250,252,.78) 100%)', // menus, sheets
    },
  },
  dark: {
    bg: '#0B0C10',
    bg2: '#08090C',
    card: '#17191F',
    card2: '#22252D',
    elev: '#1E2027',
    label: '#F4F5F8',
    label2: '#9EA1AB',             // 6.6:1 on card
    label3: '#C9CCD4',
    label4: '#4A4D57',
    sep: 'rgba(255,255,255,.09)',
    sepStrong: 'rgba(255,255,255,.14)',
    fill: 'rgba(118,118,128,.22)',
    fill2: 'rgba(118,118,128,.30)',
    fill3: 'rgba(118,118,128,.36)',
    tint: '#5B8CFF',
    tintText: '#7DA3FF',           // 6.9:1 on card
    tintFill: '#2E66FF',           // white text 4.7:1
    tintSoft: 'rgba(91,140,255,.18)',
    tintRing: 'rgba(91,140,255,.45)',
    onTint: '#FFFFFF',
    danger: '#FF6961', dangerSoft: 'rgba(255,105,97,.16)',
    warn: '#FFA94D', success: '#4CD07D', successSoft: 'rgba(76,208,125,.16)',
    record: '#FF453A',
    again: '#FF6961', hard: '#FFA94D', good: '#4CD07D', easy: '#7DA3FF',
    scrim: 'rgba(0,0,0,.50)',
    toast: 'rgba(240,241,245,.94)', onToast: '#0B0C10',
    ai: '#A994FF', aiSoft: 'rgba(169,148,255,.16)',
    page: '#15171D', rule: '#262A34', ruleSoft: '#23262F',
    shelf: '#1A1D24',
    focus: '#7DA3FF',
    shadowTile: '0 0 0 .5px rgba(255,255,255,.08),0 1px 2px rgba(0,0,0,.4),0 12px 28px -12px rgba(0,0,0,.7)',
    shadowCard: '0 0 0 .5px rgba(255,255,255,.07),0 24px 48px -24px rgba(0,0,0,.8)',
    shadowPop: '0 0 0 .5px rgba(255,255,255,.12),0 24px 56px -12px rgba(0,0,0,.75),0 4px 14px -2px rgba(0,0,0,.5)',
    shadowSheet: '0 -1px 0 rgba(255,255,255,.08),0 -24px 60px -20px rgba(0,0,0,.8)',
    glass: {
      bg: 'linear-gradient(180deg,rgba(44,47,56,.62) 0%,rgba(28,30,37,.52) 100%)',
      blur: 'blur(26px) saturate(160%)',
      shadow: '0 0 0 .5px rgba(255,255,255,.10),0 14px 36px -8px rgba(0,0,0,.65),0 2px 6px -1px rgba(0,0,0,.4),inset 0 -1px 1px rgba(255,255,255,.04)',
      rim: 'linear-gradient(140deg,rgba(255,255,255,.42) 0%,rgba(255,255,255,.14) 22%,rgba(255,255,255,.02) 48%,rgba(255,255,255,.05) 72%,rgba(255,255,255,.22) 100%)',
      sheen: 'radial-gradient(130% 70% at 22% -10%,rgba(255,255,255,.10),rgba(255,255,255,0) 55%)',
      solid: '#24262D',
      thick: 'linear-gradient(180deg,rgba(40,43,51,.92) 0%,rgba(32,34,41,.9) 100%)',
    },
  },
};
// Paper theme: the light theme with warm surfaces and cream pages ("Paper" in Settings > Appearance).
themes.paper = Object.assign({}, themes.light, {
  bg: '#FBF8F1', bg2: '#F3EEE3', card: '#FFFDF8', card2: '#F1ECE0', elev: '#FFFDF8',
  label2: '#6B655A', label3: '#3D3A33', label4: '#CFC6B4',
  sep: 'rgba(60,45,20,.12)', sepStrong: 'rgba(60,45,20,.18)',
  fill: 'rgba(120,105,80,.10)', fill2: 'rgba(120,105,80,.15)', fill3: 'rgba(120,105,80,.20)',
  page: '#FBF7EE', rule: '#E6DCC6', ruleSoft: '#ECE3D0', shelf: '#EFE7D8',
  glass: Object.assign({}, themes.light.glass, {
    bg: 'linear-gradient(180deg,rgba(255,252,244,.70) 0%,rgba(255,250,238,.48) 100%)', solid: '#F7F2E7',
    thick: 'linear-gradient(180deg,rgba(255,253,247,.88) 0%,rgba(251,247,238,.8) 100%)',
  }),
});

// Type ramp: HIG sizes with Inter as the SF Pro stand-in. [size, lineHeight, weight, tracking px]
const type = {
  largeTitle: [34, 41, 700, -0.4],
  title1: [28, 34, 700, -0.5],
  title2: [22, 28, 700, -0.4],
  title3: [20, 25, 700, -0.35],   // section heads ("Recent", "Tasks for today")
  headline: [17, 22, 600, -0.3],
  body: [17, 22, 400, -0.3],
  callout: [16, 21, 400, -0.2],
  subhead: [15, 20, 500, -0.15],  // sidebar rows, list rows
  footnote: [13, 18, 500, -0.05],
  caption1: [12, 16, 500, 0],
  caption2: [11, 13, 500, 0.05],
  overline: [11.5, 14, 600, 1.0], // uppercase labels ("ANSWER", "ORGANIC CHEMISTRY"), .09em
  cardTitle: [30, 36, 700, -0.7], // flashcard front
  serifBody: [14.4, 22, 400, 0],  // PDF page text
  serifTitle: [21, 26, 700, -0.2],
  readBody: [19, 30, 400, 0],     // ePub and Markdown reading view
  handTitle: [52, 57, 600, 0],    // notebook page title (iPad), 34 on iPhone
  hand: [31, 34, 500, 0.1],       // notebook body line (iPad), 21 on iPhone
};

const space = { xxs: 2, xs: 4, s: 8, m: 12, l: 16, xl: 20, xxl: 24, x3: 32, x4: 40, x5: 48, marginPhone: 16, marginPad: 20 };
const radius = { xs: 6, s: 8, tile: 8, m: 12, row: 12, l: 16, card: 24, sheet: 34, panel: 28, pill: 999, swatch: 999 };
const size = {
  target: 44, bar: 52, barPhone: 48, sidebar: 264, sidebarInset: 10, tabBar: 64, toolTray: 82, toolTrayPhone: 72,
  swatch: 28, swatchPhone: 21, row: 44, rowTall: 50, statusPad: 24, statusPhone: 54, homeIndicator: 5,
  ipad: [1180, 820], iphone: [402, 874],
};

// Motion vocabulary. Springs are approximated as cubic-bezier for CSS.
const motion = {
  dur: { tap: 120, quick: 180, base: 260, sheet: 420, page: 560, flip: 520, toast: 320, stagger: 40, hold: 4000, breathe: 3800 },
  ease: {
    out: 'cubic-bezier(.2,.8,.2,1)',
    inOut: 'cubic-bezier(.45,0,.2,1)',
    in: 'cubic-bezier(.4,0,1,1)',
    snappy: 'cubic-bezier(.34,1.32,.64,1)',   // spring response .3, damping .78: tools, toggles, popovers
    smooth: 'cubic-bezier(.22,1,.36,1)',      // spring response .45, damping 1: sheets, sidebar, open notebook
    bouncy: 'cubic-bezier(.3,1.6,.5,1)',      // sticky notes and streaks only
  },
  // Motion catalog names as aliases of the durations above (same table as the Android kit, never a third set).
  // breathe is the one loop: the single glow while something is live (recording, syncing, AI working).
  catalog: { quick: ['quick', 'snappy'], standard: ['sheet', 'smooth'], emphasized: ['page', 'smooth'], fade: ['quick', 'out'], breathe: ['breathe', 'inOut'] },
  rules: [
    'Elements grow from their source: popovers and menus scale from .94 at their anchor, sheets rise from the bottom edge.',
    'Glass morphs: the pen tray capsule widens into its panel instead of a second surface appearing.',
    'Nothing on the page animates while the pen is down.',
    'Reduce Motion turns every move into a 160 ms cross-fade.',
  ],
};

const z = { content: 0, ink: 2, chrome: 20, sidebar: 30, status: 50, popover: 60, scrim: 70, sheet: 80, alert: 90, toast: 95, home: 100 };

module.exports = { FONTS_URL, FONTS_LINK, family, folders, ink, highlighters, paper, themes, type, space, radius, size, motion, z };
