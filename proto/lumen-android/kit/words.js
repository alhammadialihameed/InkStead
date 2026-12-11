// Lumen on Android: icon names and the platform word table.
'use strict';

// Lumen icon name (Apple kit, kit/icons.js) -> Material Symbols Rounded name, grouped as on the Apple
// Icons board. Filled (FILL 1) only for the selected navigation item and status marks.
const ICONS = [
  ['Navigation', [['back', 'arrow_back'], ['close', 'close'], ['chevRight', 'chevron_right'], ['chevDown', 'expand_more'], ['menu', 'menu'], ['sidebar', 'menu_open'], ['more', 'more_vert'], ['moreH', 'more_horiz'], ['search', 'search'], ['plus', 'add'], ['new', 'edit'], ['settings', 'settings']]],
  ['Places', [['today', 'today'], ['notes', 'description'], ['study', 'style'], ['tasks', 'checklist'], ['voice', 'graphic_eq'], ['recent', 'history'], ['pinned', 'push_pin'], ['folder', 'folder'], ['tags', 'sell'], ['trash', 'delete'], ['calendar', 'calendar_month'], ['inbox', 'inbox']]],
  ['Kinds', [['notebook', 'stylus_note'], ['note', 'article'], ['pdf', 'picture_as_pdf'], ['epub', 'menu_book'], ['whiteboard', 'draw'], ['scan', 'document_scanner'], ['slides', 'slideshow'], ['recording', 'mic'], ['deck', 'style'], ['markdown', 'markdown'], ['math', 'function'], ['image', 'image']]],
  ['Actions', [['share', 'share'], ['duplicate', 'content_copy'], ['move', 'drive_file_move'], ['rename', 'edit_square'], ['pin', 'keep'], ['export', 'file_export'], ['import', 'download'], ['print', 'print'], ['undo', 'undo'], ['redo', 'redo'], ['bookmark', 'bookmark'], ['addPage', 'note_add']]],
  ['Ink', [['pen', 'ink_pen'], ['highlighter', 'ink_highlighter'], ['eraser', 'ink_eraser'], ['lasso', 'lasso_select'], ['shapes', 'interests'], ['ruler', 'straighten'], ['finger', 'touch_app'], ['palette', 'palette'], ['width', 'line_weight'], ['text', 'title'], ['photo', 'photo_camera'], ['stylus', 'stylus']]],
  ['Media and reading', [['play', 'play_arrow'], ['pause', 'pause'], ['record', 'fiber_manual_record'], ['skipBack', 'replay_10'], ['skipFwd', 'forward_10'], ['speed', 'speed'], ['listen', 'headphones'], ['zoomIn', 'zoom_in'], ['fit', 'fit_screen'], ['pages', 'view_sidebar'], ['textSize', 'format_size'], ['toc', 'toc']]],
  ['Sync, security, AI', [['cloud', 'cloud'], ['cloudOk', 'cloud_done'], ['cloudOff', 'cloud_off'], ['sync', 'sync'], ['devices', 'devices'], ['lock', 'lock'], ['key', 'key'], ['fingerprint', 'fingerprint'], ['shield', 'shield'], ['ai', 'auto_awesome'], ['wifiOff', 'wifi_off'], ['warning', 'error']]],
  ['Appearance', [['sun', 'light_mode'], ['moon', 'dark_mode'], ['auto', 'brightness_auto'], ['contrast', 'contrast'], ['motion', 'animation'], ['eink', 'chrome_reader_mode'], ['accessibility', 'accessibility_new'], ['language', 'language'], ['keyboard', 'keyboard'], ['gesture', 'back_hand'], ['check', 'check'], ['info', 'info']]],
];

// Apple word -> Android word (spec 10, PLT-03). Inkstead text on Android never names Apple products,
// and never assumes Google Play Services or a Google account.
const WORDS = [
  ['VoiceOver', 'TalkBack', 'Accessibility labels, help text'],
  ['App Store', 'Google Play · F-Droid · AppGallery', 'Name the store the build came from, or say "your app store"'],
  ['iCloud Drive', 'Files (Storage Access Framework folder)', 'The library is a folder the person picks'],
  ['Files app', 'Files', 'System file picker and the "Open in Files" action'],
  ['Share sheet', 'Share', 'Android share sheet (Intent.ACTION_SEND)'],
  ['AirDrop', 'Quick Share', 'Only where the device has it; never required'],
  ['⌘ Command', 'Ctrl', 'Shortcuts list: Ctrl + Z, Ctrl + Shift + Z'],
  ['Option ⌥', 'Alt', 'Shortcuts list'],
  ['Face ID / Touch ID', 'Fingerprint or face unlock (screen lock)', 'BiometricPrompt wording'],
  ['Keychain', 'Android Keystore', 'Developer text only; people see "this device"'],
  ['Apple Pencil', 'Stylus (S Pen, USI pen, BOOX pen)', '"Pen" in the UI'],
  ['Pencil double-tap', 'Stylus button', 'Pen and handwriting settings'],
  ['Scribble', 'Stylus handwriting', 'Android 14+ handwriting into text fields'],
  ['Dynamic Type', 'Font size', 'System setting name'],
  ['Reduce Motion', 'Remove animations', 'System setting name'],
  ['Increase Contrast', 'Contrast (Android 14+)', 'System contrast level; app keeps its own switch'],
  ['Dark Mode', 'Dark theme', 'Appearance: Light · Dark · Automatic'],
  ['Swipe back', 'Back gesture (predictive back)', 'Never "swipe from the left edge"'],
  ['Home Screen widget', 'Home screen widget', 'Lower-case home screen'],
  ['Split View · Slide Over', 'Split screen · pop-up view', 'Multi-window'],
  ['Stage Manager', 'Desktop windowing', 'Tablets and ChromeOS'],
  ['iPad · iPhone · Mac', 'Tablet · phone · Chromebook', 'Device names in sync lists use the device model name'],
  ['Settings app', 'Android Settings', 'When pointing to a system setting'],
  ['Photos', 'Photo picker', 'Android photo picker, no storage permission'],
  ['Haptic', 'Vibration', 'Settings label; behaviour uses HapticFeedbackConstants'],
  ['TestFlight', 'Internal testing · F-Droid build', 'Release notes only'],
];

module.exports = { ICONS, WORDS };
