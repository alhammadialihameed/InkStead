// Lumen on Android: tokens. Platform-neutral values (ink, highlighters, folders, paper, glow, pens)
// come from the Apple Lumen kit unchanged; this file adds the Material 3 Expressive layer:
// colour roles, shape scale, type roles, spring tokens, width classes and e-ink rules.
'use strict';
const P = require('./paths');
const LT = require(P.LUMEN_KIT + '/tokens');

// Fonts. Interface: the system font on device (Roboto / Roboto Flex, Google Sans Flex where the
// phone ships it); boards use Roboto Flex. Arabic interface: Noto Sans Arabic (Android system).
// Reading: Source Serif 4 (Latin), Markazi Text (Arabic, optical parity), Noto Naskh Arabic on e-ink.
const FONTS_URL = 'https://fonts.googleapis.com/css2?family=Roboto+Flex:opsz,wdth,wght@8..144,75..125,300..800&family=Noto+Sans+Arabic:wght@400;500;600;700&family=Markazi+Text:wght@400;500;600;700&family=Noto+Naskh+Arabic:wght@400;500;600;700&family=Material+Symbols+Rounded:opsz,wght,FILL,GRAD@20..48,300..600,0..1,0&display=block';
const FONTS_LINK = `<link rel="stylesheet" href="${FONTS_URL}">`;
const family = {
  ui: "'Roboto Flex',Roboto,'Noto Sans Arabic',system-ui,sans-serif",
  uiAr: "'Noto Sans Arabic','Roboto Flex',system-ui,sans-serif",
  read: "'Source Serif 4','Markazi Text',Georgia,serif",
  readAr: "'Markazi Text','Source Serif 4',serif",
  readArEink: "'Noto Naskh Arabic','Source Serif 4',serif",
  hand: LT.family.hand,
  icon: "'Material Symbols Rounded'",
};

// Colour roles. Lumen blue is the source colour; the roles follow the M3 role names so Compose
// ColorScheme maps 1:1. Dark primary stays Lumen blue #5B8CFF with a dark label (M3 convention,
// 6:1) instead of the Apple white label (3.2:1 would fail on a 14 sp label).
const roles = {
  light: {
    primary: '#1F5EFF', onPrimary: '#FFFFFF', primaryContainer: '#DCE3FF', onPrimaryContainer: '#0A2A85',
    tintText: '#1F5EFF', inversePrimary: '#B6C6FF',
    secondaryContainer: '#E2E5F5', onSecondaryContainer: '#1A2140',
    tertiary: '#6A4BD8', tertiaryContainer: '#EAE2FF', onTertiaryContainer: '#2A1470',   // AI label only
    surface: '#FBFAFF', surfaceDim: '#DBD9E3', surfaceBright: '#FBFAFF',
    sc0: '#FFFFFF', sc1: '#F4F4FB', sc2: '#EEEEF6', sc3: '#E8E8F1', sc4: '#E2E2EC',              // lowest..highest
    onSurface: '#1A1B22', onSurfaceVariant: '#45464F', outline: '#767680', outlineVariant: '#C6C6D0',
    inverseSurface: '#2F3036', inverseOnSurface: '#F1F0F7',
    error: '#BA1A1A', onError: '#FFFFFF', errorContainer: '#FFDAD6', onErrorContainer: '#410002',
    success: '#1E7F34', successContainer: '#DDF0DF', scrim: 'rgba(0,0,0,.32)',
    canvas: '#F2F2F7', card: '#FFFFFF',   // Lumen grouped background and card (Apple bg2 / card)
  },
  dark: {
    primary: '#5B8CFF', onPrimary: '#00133F', primaryContainer: '#25356A', onPrimaryContainer: '#DCE3FF',
    tintText: '#7DA3FF', inversePrimary: '#1F5EFF',
    secondaryContainer: '#2D3146', onSecondaryContainer: '#DDE1F5',
    tertiary: '#A994FF', tertiaryContainer: '#3B2C7A', onTertiaryContainer: '#E9E2FF',
    surface: '#121318', surfaceDim: '#121318', surfaceBright: '#38393F',
    sc0: '#0D0E13', sc1: '#1A1B21', sc2: '#1E1F26', sc3: '#282A31', sc4: '#33343C',
    onSurface: '#E3E2EA', onSurfaceVariant: '#C6C6D0', outline: '#90909A', outlineVariant: '#45464F',
    inverseSurface: '#E3E2EA', inverseOnSurface: '#2F3036',
    error: '#FFB4AB', onError: '#690005', errorContainer: '#93000A', onErrorContainer: '#FFDAD6',
    success: '#4CD07D', successContainer: '#1F3A25', scrim: 'rgba(0,0,0,.5)',
    canvas: '#08090C', card: '#17191F',
  },
  // Warm paper look (Settings > Appearance): the Lumen paper theme carried into M3 surfaces.
  paper: {
    primary: '#1F5EFF', onPrimary: '#FFFFFF', primaryContainer: '#DDE2FA', onPrimaryContainer: '#0A2A85',
    tintText: '#1A52E0', inversePrimary: '#B6C6FF',
    secondaryContainer: '#ECE4D3', onSecondaryContainer: '#2B2418',
    tertiary: '#6A4BD8', tertiaryContainer: '#EAE2FF', onTertiaryContainer: '#2A1470',
    surface: '#FBF7EE', surfaceDim: '#E3DCCB', surfaceBright: '#FBF7EE',
    sc0: '#FFFDF8', sc1: '#F6F1E4', sc2: '#F1EBDC', sc3: '#ECE5D4', sc4: '#E6DFCD',
    onSurface: '#221E16', onSurfaceVariant: '#4D4638', outline: '#7E7666', outlineVariant: '#D3CAB6',
    inverseSurface: '#37312A', inverseOnSurface: '#F8F0E2',
    error: '#B3261E', onError: '#FFFFFF', errorContainer: '#F9DEDC', onErrorContainer: '#410E0B',
    success: '#2F7A3B', successContainer: '#E2EED6', scrim: 'rgba(30,20,0,.30)',
    canvas: '#F3EEE3', card: '#FFFDF8',
  },
  // Dynamic colour sample (a sage wallpaper). Only roles change; ink, folders, highlighters and pages never do.
  dynLight: {
    primary: '#3D6837', onPrimary: '#FFFFFF', primaryContainer: '#BEF0B1', onPrimaryContainer: '#002203', tintText: '#3D6837', inversePrimary: '#A2D398',
    secondaryContainer: '#D7E8CD', onSecondaryContainer: '#121F0E',
    surface: '#F8FBF1', sc0: '#FFFFFF', sc1: '#F2F5EB', sc2: '#ECEFE5', sc3: '#E6E9E0', sc4: '#E1E4DA',
    onSurface: '#191D17', onSurfaceVariant: '#43483F', outline: '#73796E', outlineVariant: '#C3C8BC', canvas: '#ECEFE5', card: '#FFFFFF',
  },
  dynDark: {
    primary: '#A2D398', onPrimary: '#0C390C', primaryContainer: '#255021', onPrimaryContainer: '#BEF0B1', tintText: '#A2D398', inversePrimary: '#3D6837',
    secondaryContainer: '#3C4B37', onSecondaryContainer: '#D7E8CD',
    surface: '#11140F', sc0: '#0C0F0A', sc1: '#191D17', sc2: '#1D211B', sc3: '#282B25', sc4: '#32362F',
    onSurface: '#E1E4DA', onSurfaceVariant: '#C3C8BC', outline: '#8D9387', outlineVariant: '#43483F', canvas: '#0C0F0A', card: '#1D211B',
  },
  // Higher contrast (Android 14+ contrast setting, and Settings > Accessibility in the app).
  hcLight: { onSurfaceVariant: '#2A2B33', outline: '#45464F', outlineVariant: '#5A5B66', primary: '#0039B8', tintText: '#0039B8', primaryContainer: '#0039B8', onPrimaryContainer: '#FFFFFF' },
  hcDark: { onSurfaceVariant: '#F0EFF7', outline: '#D0D0DA', outlineVariant: '#A9A9B3', primary: '#B6C6FF', tintText: '#C9D6FF', onPrimary: '#000B2B' },
  // E-ink (BOOX and other EPD): greyscale, no tints that turn to mud, strong outlines.
  eink: {
    primary: '#000000', onPrimary: '#FFFFFF', primaryContainer: '#E6E6E6', onPrimaryContainer: '#000000', tintText: '#000000', inversePrimary: '#FFFFFF',
    secondaryContainer: '#E6E6E6', onSecondaryContainer: '#000000', tertiary: '#000000', tertiaryContainer: '#FFFFFF', onTertiaryContainer: '#000000',
    surface: '#FFFFFF', sc0: '#FFFFFF', sc1: '#FFFFFF', sc2: '#F2F2F2', sc3: '#EBEBEB', sc4: '#E0E0E0',
    onSurface: '#000000', onSurfaceVariant: '#1F1F1F', outline: '#000000', outlineVariant: '#7A7A7A',
    inverseSurface: '#000000', inverseOnSurface: '#FFFFFF', error: '#000000', success: '#000000', successContainer: '#E6E6E6', scrim: 'rgba(0,0,0,.20)', canvas: '#FFFFFF', card: '#FFFFFF',
  },
};

// M3 Expressive shape scale (dp). Lumen keeps its own page/tile radii (8) for content.
const shape = { none: 0, xs: 4, s: 8, m: 12, l: 16, li: 20, xl: 28, xli: 32, xxl: 48, full: 999 };
const shapeUse = [
  ['Chips, tooltips, page tiles', 's', 8], ['Cards, menus, snackbars, list groups', 'l', 16], ['FAB, extended FAB', 'l', 16],
  ['Segmented list outer corners', 'li', 20], ['Hero card, dialogs, sheets, date picker', 'xl', 28], ['Large FAB, FAB menu items', 'xl', 28],
  ['Buttons, search bar, switches, nav indicator', 'full', 999], ['Segmented list inner corners', 'xs', 4],
];

// Type roles (M3 baseline + emphasized). sp sizes; Arabic gets +15% line height in the kit CSS.
const type = [
  ['displayL', 57, 64, 400, 'Display large', 'Not used in app UI (first run only)'],
  ['displayS', 36, 44, 400, 'Display small', 'Today number, study count'],
  ['headlineL', 32, 40, 700, 'Headline large · emphasized', 'Large top app bar title: Today, Notes'],
  ['headlineM', 28, 36, 700, 'Headline medium · emphasized', 'Expanded-width screen titles'],
  ['headlineS', 24, 32, 600, 'Headline small', 'Hero card title, dialog title'],
  ['titleL', 22, 28, 700, 'Title large · emphasized', 'Section heads (Recent, Folders)'],
  ['titleM', 16, 24, 600, 'Title medium', 'Top app bar title in editors, card titles'],
  ['titleS', 14, 20, 600, 'Title small', 'Group labels, tab labels'],
  ['bodyL', 16, 24, 400, 'Body large', 'List rows, search field'],
  ['bodyM', 14, 20, 400, 'Body medium', 'Supporting text, metadata'],
  ['bodyS', 12, 16, 400, 'Body small', 'Captions'],
  ['labelL', 14, 20, 600, 'Label large', 'Buttons, chips'],
  ['labelM', 12, 16, 600, 'Label medium', 'Navigation bar and rail labels, badges'],
  ['labelS', 11, 16, 600, 'Label small', 'Over-lines'],
];

// Motion. M3 Expressive spring tokens (Compose MotionScheme.expressive / standard) next to the Lumen
// duration curves they replace. Verify against compose-material3 in the BOM used by android/ before coding.
const springs = {
  expressive: { spatialFast: [0.6, 800], spatialDefault: [0.8, 380], spatialSlow: [0.8, 200], effectsFast: [1, 3800], effectsDefault: [1, 1600], effectsSlow: [1, 800] },
  standard: { spatialFast: [0.9, 1400], spatialDefault: [0.9, 700], spatialSlow: [0.9, 300], effectsFast: [1, 3800], effectsDefault: [1, 1600], effectsSlow: [1, 800] },
};
const motionMap = [
  ['Tap press, chip select', 'tap 120 ms', 'effectsFast', 'Colour and opacity; button shape morph uses spatialFast'],
  ['Menu, tooltip, FAB menu open', 'quick 180 ms', 'spatialFast', 'Items stagger 20 ms; reduced motion: fade 150 ms'],
  ['Pen tray dock, toolbar collapse', 'base 260 ms', 'spatialDefault', 'Bounce allowed (expressive); e-ink: jump'],
  ['Bottom sheet, side sheet', 'sheet 420 ms', 'spatialDefault', 'Follows the finger; predictive back scales to 90%'],
  ['Open notebook, container transform', 'page 560 ms', 'spatialSlow', 'Shared element from tile to editor'],
  ['Card flip (Study)', 'flip 520 ms', 'spatialDefault', 'Same as Apple'],
  ['Theme switch, sync state', 'base 260 ms', 'effectsDefault', 'Cross-fade only'],
  ['Wavy progress, loading indicator', 'continuous', 'effectsSlow', 'Wave stops (flat line) under reduced motion and e-ink'],
  ['Live glow (recording, syncing, AI working)', 'breathe 3.8 s loop', 'breathe (infiniteRepeatable 3800 ms)', 'One glow at a time; held still under reduced motion, gone in e-ink'],
];
// Motion catalog names (Material 3 Expressive and Apple research) as aliases of the tokens above, never a third set.
// [catalog, Android token, spring dampingRatio, stiffness or loop ms, Apple token]. kit/motion.js TOKENS draws them in CSS.
const motionCatalog = [
  ['quick', 'spatialFast', 0.9, 1400, 'quick 180 ms snappy'],
  ['standard', 'spatialDefault', 0.9, 700, 'sheet 420 ms smooth'],
  ['emphasized', 'spatialSlow', 0.9, 300, 'page 560 ms smooth'],
  ['fade', 'effectsDefault', 1, 1600, 'quick 180 ms ease out'],
  ['breathe', 'breathe', null, 3800, 'breathe 3.8 s loop'],
];

// Window size classes (dp) and the navigation each one gets (spec 09, direction A).
const widths = [
  { id: 'compact', label: 'Compact', range: '< 600 dp', devices: 'Phones, foldable cover screens', nav: 'Navigation bar with five places and a FAB', w: 412, h: 915 },
  { id: 'landscape', label: 'Compact height', range: 'height < 480 dp', devices: 'Phones in landscape', nav: 'Navigation rail and a small top app bar', w: 915, h: 412 },
  { id: 'medium', label: 'Medium', range: '600-839 dp', devices: 'Tablets in portrait, unfolded foldables, BOOX Note', nav: 'Navigation rail; its menu button opens the modal drawer', w: 800, h: 1000 },
  { id: 'expanded', label: 'Expanded', range: '840-1199 dp', devices: 'Tablets in landscape, ChromeOS windows', nav: 'Permanent drawer of 296 dp, collapsible to the rail', w: 1180, h: 760 },
  { id: 'large', label: 'Large and up', range: '>= 1200 dp', devices: 'Large tablets, ChromeOS full screen', nav: 'Permanent drawer and list-detail panes', w: 1280, h: 800 },
];

// Phone navigation bar order follows the iPhone tab bar: Today first.
const places = [
  { id: 'today', label: 'Today', icon: 'today' },
  { id: 'notes', label: 'Notes', icon: 'description' },
  { id: 'study', label: 'Study', icon: 'style', badge: 23 },
  { id: 'tasks', label: 'Tasks', icon: 'checklist' },
  { id: 'voice', label: 'Voice', icon: 'graphic_eq' },
];

const target = { min: 48, eink: 56 };

module.exports = { LT, FONTS_URL, FONTS_LINK, family, roles, shape, shapeUse, type, springs, motionMap, motionCatalog, widths, places, target,
  folders: LT.folders, ink: LT.ink, highlighters: LT.highlighters, paper: LT.paper };
