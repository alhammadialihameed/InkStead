// Lumen stylesheet. css() returns ONE string for <helmet><style>. All three themes live in it under
// [data-theme=light|dark|paper]; the artboard root carries data-theme="{{ themeName }}".
// Optional root attributes: data-pages="light" (keep pages light in dark theme), data-rt="on"
// (Reduce Transparency), data-motion="reduced" (Reduce Motion), data-contrast="more" (Increase Contrast).
'use strict';
const T = require('./tokens');

function vars(name) {
  const t = T.themes[name];
  const night = name === 'dark';
  const v = {
    bg: t.bg, bg2: t.bg2, card: t.card, card2: t.card2, elev: t.elev,
    label: t.label, label2: t.label2, label3: t.label3, label4: t.label4,
    sep: t.sep, 'sep-strong': t.sepStrong, fill: t.fill, fill2: t.fill2, fill3: t.fill3,
    tint: t.tint, 'tint-text': t.tintText, 'tint-fill': t.tintFill, 'tint-soft': t.tintSoft, 'tint-ring': t.tintRing, 'on-tint': t.onTint,
    danger: t.danger, 'danger-soft': t.dangerSoft, warn: t.warn, success: t.success, 'success-soft': t.successSoft, record: t.record,
    again: t.again, hard: t.hard, good: t.good, easy: t.easy,
    scrim: t.scrim, toast: t.toast, 'on-toast': t.onToast, ai: t.ai, 'ai-soft': t.aiSoft,
    page: t.page, rule: t.rule, 'rule-soft': t.ruleSoft, shelf: t.shelf, focus: t.focus,
    'sh-tile': t.shadowTile, 'sh-card': t.shadowCard, 'sh-pop': t.shadowPop, 'sh-sheet': t.shadowSheet,
    'g-bg': t.glass.bg, 'g-blur': t.glass.blur, 'g-shadow': t.glass.shadow, 'g-rim': t.glass.rim, 'g-sheen': t.glass.sheen, 'g-solid': t.glass.solid, 'g-thick': t.glass.thick,
    'switch-on': night ? '#30D158' : '#34C759',
    'knob': '#FFFFFF',
    'cover-label': '#FBF8F1',
    'pdf-page': night ? '#F4F1EA' : '#FFFFFF',
  };
  T.ink.forEach((k) => { v['ink-' + k.id] = night ? k.night : k.light; });
  T.highlighters.forEach((k) => { v['hl-' + k.id] = night ? k.night : k.light; });
  v['hl-blend'] = night ? 'screen' : 'multiply';
  v['hl-op'] = night ? '.62' : '.72';
  return Object.entries(v).map(([k, val]) => `--${k}:${val};`).join('');
}
// Light pages inside the dark theme ("Pages in dark theme: Keep light").
function lightPageVars() {
  const v = { page: '#F7F6F2', rule: '#E2E5EC', 'rule-soft': '#E6E9EF', 'hl-blend': 'multiply', 'hl-op': '.72' };
  T.ink.forEach((k) => { v['ink-' + k.id] = k.light; });
  T.highlighters.forEach((k) => { v['hl-' + k.id] = k.light; });
  return Object.entries(v).map(([k, val]) => `--${k}:${val};`).join('');
}

const M = T.motion;
const E = M.ease, D = M.dur;

function css() {
  return `
body{margin:0}
[data-theme=light]{${vars('light')}color-scheme:light}
[data-theme=dark]{${vars('dark')}color-scheme:dark}
[data-theme=paper]{${vars('paper')}color-scheme:light}
[data-theme=dark][data-pages=light],[data-theme=dark] [data-pages=light]{${lightPageVars()}}
.pc-white{--page:#FFFFFF;--rule:#E4E9F1}.pc-cream{--page:#FBF7EE;--rule:#E6DCC6}.pc-gray{--page:#F1F2F4;--rule:#DADDE3}.pc-night{--page:#15171D;--rule:#262A34}
[data-contrast=more]{--label2:var(--label3);--sep:var(--sep-strong);--label4:var(--label2)}

/* ---------- base ---------- */
.lm{font-family:${T.family.ui};color:var(--label);background:var(--bg);-webkit-font-smoothing:antialiased;font-feature-settings:'cv11' 1,'ss03' 1;transition:background-color ${D.base}ms ${E.inOut},color ${D.base}ms ${E.inOut}}
.lm *{box-sizing:border-box}
.lm :where(button){font:inherit;color:inherit;background:none;border:0;padding:0;margin:0;cursor:pointer;-webkit-tap-highlight-color:transparent}
.lm :where(a){color:inherit;text-decoration:none;cursor:pointer}
.lm :where(input,textarea){font:inherit;color:inherit}
.lm :where(h1,h2,h3,h4,p){margin:0}
.lm :focus-visible{outline:2px solid var(--focus);outline-offset:2px;border-radius:10px}
.lm [hidden]{display:none!important}
.abs{position:absolute}.rel{position:relative}.fill-abs{position:absolute;inset:0}
.row-f{display:flex;align-items:center}.col-f{display:flex;flex-direction:column}.grow{flex:1;min-width:0}
.ellip{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.noshrink{flex-shrink:0}
.sr{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}

/* ---------- type ---------- */
${Object.entries({ large: 'largeTitle', title1: 'title1', title2: 'title2', title3: 'title3', headline: 'headline', body: 'body', callout: 'callout', subhead: 'subhead', footnote: 'footnote', caption: 'caption1', caption2: 'caption2' }).map(([c, k]) => { const [s, l, w, tr] = T.type[k]; return `.t-${c}{font:${w} ${s}px/${l}px ${T.family.ui};letter-spacing:${tr}px}`; }).join('\n')}
.t-over{font:600 11.5px/14px ${T.family.ui};letter-spacing:.09em;text-transform:uppercase;color:var(--label2)}
.t-card{font:700 30px/36px ${T.family.ui};letter-spacing:-.7px}
.t-serif{font-family:${T.family.serif}}
.t-read{font:400 19px/30px ${T.family.serif};letter-spacing:0}
.t-mono{font-family:'SF Mono',Menlo,ui-monospace,monospace}
.num{font-family:${T.family.num};font-feature-settings:'tnum' 1}
.hand{font-family:${T.family.hand};font-weight:500}
.sec,.lm a.sec{color:var(--label2)}.ter,.lm a.ter{color:var(--label3)}.qua{color:var(--label4)}.tint,.lm a.tint,.lm button.tint{color:var(--tint-text)}.danger,.lm button.danger{color:var(--danger)}.ok{color:var(--success)}
.w5{font-weight:500}.w6{font-weight:600}.w7{font-weight:700}

/* ---------- Liquid Glass (controls only, never content) ---------- */
.glass{position:relative;border-radius:999px;background:var(--g-bg);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--g-shadow);color:var(--label)}
.glass::before{content:'';position:absolute;inset:0;border-radius:inherit;padding:1px;pointer-events:none;z-index:2;background:var(--g-rim);-webkit-mask:linear-gradient(#000 0 0) content-box,linear-gradient(#000 0 0);-webkit-mask-composite:xor;mask-composite:exclude}
.glass::after{content:'';position:absolute;inset:0;border-radius:inherit;pointer-events:none;z-index:0;background:var(--g-sheen)}
.glass>*{position:relative;z-index:1}
.glass.thick{background:var(--g-thick)}
.glass.tinted{background:linear-gradient(180deg,rgba(52,112,255,.92),rgba(31,94,255,.88));box-shadow:0 0 0 .5px rgba(10,30,120,.25),0 8px 18px -8px rgba(31,94,255,.45),0 2px 6px rgba(10,14,30,.10);color:#fff}
[data-rt=on] .glass,[data-rt=on] .glass.thick{background:var(--g-solid);backdrop-filter:none;-webkit-backdrop-filter:none}
[data-rt=on] .glass::after{display:none}
@media (prefers-reduced-transparency:reduce){.glass,.glass.thick{background:var(--g-solid);backdrop-filter:none;-webkit-backdrop-filter:none}.glass::after{display:none}}
.gbtn{width:44px;height:44px;display:flex;align-items:center;justify-content:center;border-radius:999px;color:var(--label);transition:background-color ${D.tap}ms,transform ${D.tap}ms ${E.out}}
.gbtn:active,.gbtn.is-pressed{background:var(--fill2);transform:scale(.94)}
.gbtn.on{color:var(--tint-text);background:var(--tint-soft)}
.gbtn[disabled],.gbtn.is-disabled{color:var(--label4);cursor:default}
.gsep{width:.5px;height:26px;background:var(--sep-strong);margin:0 4px;flex-shrink:0}

/* ---------- buttons ---------- */
.btn{display:inline-flex;align-items:center;justify-content:center;gap:7px;height:44px;padding:0 18px;border-radius:999px;font:600 15px/1 ${T.family.ui};letter-spacing:-.2px;white-space:nowrap;transition:transform ${D.tap}ms ${E.out},filter ${D.tap}ms,background-color ${D.quick}ms,opacity ${D.quick}ms}
.btn:active,.btn.is-pressed{transform:scale(.96);filter:brightness(.92)}
.btn-filled{background:var(--tint-fill);color:var(--on-tint)}
.btn-dark{background:var(--label);color:var(--bg)}
.btn-tinted{background:var(--tint-soft);color:var(--tint-text)}
.btn-gray{background:var(--fill);color:var(--label)}
.btn-plain{background:none;color:var(--tint-text);padding:0 8px}
.btn-danger{background:var(--danger-soft);color:var(--danger)}
.btn-danger-filled{background:#D70015;color:#fff}
.btn-s{height:36px;padding:0 13px;font-size:13.5px;gap:6px}
.btn-l{height:52px;padding:0 24px;font-size:17px}
/* Arabic sits low in a 1:1 line box; the font's own line box centres its ink like Latin (DS i18n pass) */
.lm[lang=ar] .btn{padding-bottom:3px}.lm[lang=ar] .btn>svg{margin-top:3px}
.btn-wide{width:100%}
.btn-rect{border-radius:14px}
.btn-icon{width:44px;padding:0}
.btn[disabled],.btn.is-disabled{opacity:.38;cursor:default;transform:none;filter:none}

/* ---------- lists (grouped inset) ---------- */
.list{background:var(--card);border-radius:24px;overflow:hidden}
.list-head{display:flex;align-items:baseline;justify-content:space-between;padding:0 4px 8px;font:700 20px/25px ${T.family.ui};letter-spacing:-.35px}
.list-label{padding:20px 20px 7px;font:600 13px/18px ${T.family.ui};color:var(--label2)}
.list-foot{padding:8px 20px 0;font:500 13px/18px ${T.family.ui};color:var(--label2)}
.row{position:relative;display:flex;align-items:center;gap:13px;min-height:52px;padding:8px 16px;width:100%;text-align:left;color:var(--label);transition:background-color ${D.tap}ms}
.row:active,.row.is-pressed{background:var(--fill)}
.row.on{background:var(--tint-soft)}
.list>.row+.row::before,.list>*+.row::before{content:'';position:absolute;top:0;right:0;left:var(--sep-inset,16px);height:.5px;background:var(--sep)}
.row-icon{width:30px;height:30px;border-radius:8px;display:flex;align-items:center;justify-content:center;flex-shrink:0;color:#fff}
.row-main{flex:1;min-width:0;line-height:1.25}
.row-title{font:500 15.5px/20px ${T.family.ui};letter-spacing:-.2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.row-sub{font:500 12.5px/16px ${T.family.ui};color:var(--label2);margin-top:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;display:flex;align-items:center;gap:6px}
.row-value{font:500 15px ${T.family.ui};color:var(--label2);white-space:nowrap}
.row-chev{color:var(--label4);flex-shrink:0;display:flex}
.row.danger .row-title{color:var(--danger)}
.row.tintrow .row-title{color:var(--tint-text)}
.dot{width:8px;height:8px;border-radius:50%;flex-shrink:0;display:inline-block}
.dot-s{width:7px;height:7px}

/* ---------- toggle, segmented, slider, stepper ---------- */
.switch{appearance:none;-webkit-appearance:none;margin:0;width:51px;height:31px;border-radius:16px;background:var(--fill3);position:relative;flex-shrink:0;cursor:pointer;transition:background-color ${D.base}ms ${E.out}}
.switch::before{content:'';position:absolute;left:2px;top:2px;width:27px;height:27px;border-radius:50%;background:var(--knob);box-shadow:0 3px 8px rgba(0,0,0,.15),0 1px 1px rgba(0,0,0,.16);transition:transform ${D.base}ms ${E.snappy}}
.switch:checked{background:var(--switch-on)}
.switch:checked::before{transform:translateX(20px)}
/* right to left: the knob starts at the leading (right) edge, so on moves it left */
.switch:checked:dir(rtl)::before{transform:translateX(-20px)}
.switch:disabled{opacity:.4}
.seg{display:flex;padding:3px;border-radius:999px;background:var(--fill);gap:2px;height:38px}
.seg>button,.seg>a{flex:1;display:flex;align-items:center;justify-content:center;gap:6px;border-radius:999px;font:600 13.5px ${T.family.ui};letter-spacing:-.1px;color:var(--label);padding:0 12px;white-space:nowrap;transition:background-color ${D.quick}ms,box-shadow ${D.quick}ms}
.seg>.on{background:var(--card);box-shadow:0 0 0 .5px rgba(10,14,30,.06),0 3px 8px rgba(10,14,30,.12)}
[data-theme=dark] .seg>.on{background:#3A3D46;box-shadow:none}
.seg-s{height:32px}.seg-s>button{font-size:12.5px}
.slider{-webkit-appearance:none;appearance:none;width:100%;height:28px;background:transparent;margin:0;--v:50%}
.slider::-webkit-slider-runnable-track{height:4px;border-radius:2px;background:linear-gradient(90deg,var(--tint) var(--v),var(--fill3) var(--v))}
.slider::-webkit-slider-thumb{-webkit-appearance:none;width:28px;height:28px;margin-top:-12px;border-radius:50%;background:#fff;box-shadow:0 0 0 .5px rgba(0,0,0,.06),0 3px 8px rgba(0,0,0,.18),0 1px 1px rgba(0,0,0,.12)}
.slider::-moz-range-track{height:4px;border-radius:2px;background:var(--fill3)}
.slider::-moz-range-progress{height:4px;border-radius:2px;background:var(--tint)}
.slider::-moz-range-thumb{width:28px;height:28px;border:0;border-radius:50%;background:#fff;box-shadow:0 3px 8px rgba(0,0,0,.18)}
.stepper{display:inline-flex;align-items:center;height:34px;border-radius:999px;background:var(--fill);overflow:hidden}
.stepper>button{width:46px;height:34px;display:flex;align-items:center;justify-content:center}
.stepper>i{width:.5px;height:18px;background:var(--sep-strong)}

/* ---------- fields ---------- */
.search{display:flex;align-items:center;gap:8px;height:40px;padding:0 6px 0 12px;border-radius:999px;background:var(--fill);color:var(--label2)}
.search input{flex:1;min-width:0;border:0;background:none;outline:none;font:500 16px ${T.family.ui};letter-spacing:-.2px;color:var(--label)}
.search input::placeholder{color:var(--label2)}
.field{display:flex;flex-direction:column;gap:6px}
.field>label{font:600 13px ${T.family.ui};color:var(--label2);padding-left:4px}
.input{height:46px;border-radius:14px;border:0;outline:none;background:var(--fill);padding:0 14px;font:500 16px ${T.family.ui};letter-spacing:-.2px;color:var(--label);width:100%}
.input::placeholder{color:var(--label2)}
.input:focus{box-shadow:0 0 0 2px var(--tint-ring)}
textarea.input{height:auto;padding:12px 14px;line-height:22px;resize:none}

/* ---------- chips, tokens, badges, progress ---------- */
.chip{display:inline-flex;align-items:center;gap:6px;height:34px;padding:0 13px;border-radius:999px;background:var(--fill);font:600 13.5px ${T.family.ui};letter-spacing:-.1px;color:var(--label);white-space:nowrap;transition:background-color ${D.quick}ms,color ${D.quick}ms}
.chip.on{background:var(--label);color:var(--bg)}
.chip.tinted{background:var(--tint-soft);color:var(--tint-text)}
.chip-s{height:28px;padding:0 10px;font-size:12.5px}
.token{display:inline-flex;align-items:center;height:24px;padding:0 9px;border-radius:999px;background:var(--tint-soft);color:var(--tint-text);font:600 12.5px ${T.family.ui}}
.badge{display:inline-flex;align-items:center;justify-content:center;min-width:24px;height:20px;padding:0 7px;border-radius:10px;background:var(--tint-fill);color:#fff;font:600 12px/20px ${T.family.num};font-feature-settings:'tnum' 1}
.badge-dark{background:var(--label);color:var(--bg)}
.badge-soft{background:var(--fill2);color:var(--label2)}
.badge-red{background:var(--record);color:#fff}
.badge-ai{display:inline-flex;align-items:center;gap:4px;height:20px;padding:0 7px;border-radius:6px;background:var(--ai-soft);color:var(--ai);font:700 11px/20px ${T.family.ui};letter-spacing:.04em}
.progress{height:4px;border-radius:2px;background:var(--fill3);overflow:hidden;--v:0%}
.progress>i{display:block;height:100%;width:var(--v);background:var(--label);border-radius:2px;transition:width ${D.base}ms ${E.out}}
.progress.tint>i{background:var(--tint)}

/* ---------- menus, popovers, sheets, alerts, toasts ---------- */
.menu{position:absolute;min-width:250px;padding:6px;border-radius:24px;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--sh-pop);z-index:${T.z.popover};transform-origin:var(--origin,top right)}
[data-rt=on] .menu{background:var(--g-solid);backdrop-filter:none}
.menu-item{display:flex;align-items:center;gap:12px;width:100%;min-height:44px;padding:0 14px;border-radius:14px;font:500 15.5px ${T.family.ui};letter-spacing:-.2px;text-align:left;color:var(--label)}
.menu-item>.grow{white-space:nowrap}
.menu-item:active,.menu-item.is-pressed,.menu-item.hover{background:var(--fill2)}
.menu-item .mi-ic{margin-left:auto;display:flex;color:var(--label)}
.menu-item .mi-check{width:18px;display:flex;color:var(--label);margin-right:-4px}
.menu-item.danger,.menu-item.danger .mi-ic{color:var(--danger)}
.menu-item[disabled]{color:var(--label4)}
.menu-sep{height:.5px;background:var(--sep-strong);margin:5px 12px}
.menu-gap{height:7px;margin:3px -6px;background:var(--fill)}
.menu-head{padding:8px 14px 4px;font:600 12.5px ${T.family.ui};color:var(--label2)}
.menu-row{display:flex;gap:6px;padding:4px 4px 6px}
.menu-row>button{flex:1;display:flex;flex-direction:column;align-items:center;gap:4px;padding:10px 4px 8px;border-radius:14px;background:var(--fill);font:500 12px ${T.family.ui}}
.popover{position:absolute;border-radius:28px;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--sh-pop);z-index:${T.z.popover};transform-origin:var(--origin,top center);overflow:hidden}
[data-rt=on] .popover{background:var(--g-solid);backdrop-filter:none}
.scrim{position:absolute;inset:0;background:var(--scrim);z-index:${T.z.scrim}}
.sheet{position:absolute;left:0;right:0;bottom:0;border-radius:34px 34px 0 0;background:var(--card);box-shadow:var(--sh-sheet);z-index:${T.z.sheet};display:flex;flex-direction:column;overflow:hidden}
.sheet.inset{left:8px;right:8px;bottom:8px;border-radius:36px}
.sheet.medium{height:52%}.sheet.large{top:62px}.sheet.small{height:34%}
/* Every board's content sits in .lm-screen (same box as the root). iOS rule (owner decision 3): only a full-height
   (large detent) sheet on iPhone scales the screen behind it to .94 with rounded corners on black; medium and small
   detents do not, and iPad form sheets never do. Same numbers as Motion-SheetPresent (.94 from the top edge, 36 pt
   corners). The large sheet is counter-scaled (and moved down 30) so it keeps its full size and place.
   Individual scale/translate properties, so the sheet's own entrance transform still runs. */
.lm-screen{position:absolute;inset:0;background:inherit;transform-origin:50% 0;transition:scale ${D.sheet}ms ${E.smooth},border-radius ${D.sheet}ms ${E.smooth}}
.lm:has(.sheet.large)::before{content:'';position:absolute;inset:0;background:#000}
.lm-screen:has(.sheet.large){scale:.94;border-radius:36px}
.lm-screen:has(.sheet.large) .sheet.large{scale:1.0638;translate:0 30px}
.lm[data-motion=reduced]>.lm-screen{transition:none}
/* iOS 26 / Motion-SheetPresent: a partial-height sheet floats inset from the edges with all corners rounded; the
   large detent meets the edges. The sheet rises from below the bottom edge either way. */
.sheet.medium,.sheet.small{left:8px;right:8px;bottom:8px;border-radius:40px}
@keyframes lm-sheet-in-inset{from{transform:translateY(calc(100% + 12px))}to{transform:none}}
.sheet.medium.anim-sheet,.sheet.small.anim-sheet{animation-name:lm-sheet-in-inset}
.sheet-form{position:absolute;left:50%;top:50%;width:560px;max-height:720px;transform:translate(-50%,-50%);border-radius:34px;background:var(--card);box-shadow:var(--sh-pop);z-index:${T.z.sheet};display:flex;flex-direction:column;overflow:hidden}
.grabber{width:38px;height:5px;border-radius:3px;background:var(--fill3);margin:7px auto 0;flex-shrink:0}
.sheet-form.grouped,.sheet.grouped{background:var(--bg2)}
.sheet-head{display:flex;align-items:center;justify-content:space-between;height:56px;padding:0 8px;flex-shrink:0}
.sheet-head>.sh-title{position:absolute;left:0;right:0;text-align:center;font:600 17px ${T.family.ui};letter-spacing:-.3px;pointer-events:none}
.sheet-body{flex:1;overflow:auto;padding:4px 16px 24px}
.alert{position:absolute;left:50%;top:50%;width:300px;transform:translate(-50%,-50%);border-radius:30px;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--sh-pop);z-index:${T.z.alert};padding:22px 18px 16px;text-align:center}
[data-rt=on] .alert{background:var(--g-solid);backdrop-filter:none}
.alert-title{font:600 17px/22px ${T.family.ui};letter-spacing:-.3px}
.alert-msg{font:400 14px/19px ${T.family.ui};color:var(--label2);margin-top:6px}
.alert-actions{display:flex;gap:8px;margin-top:18px}
.alert-actions>.btn{flex:1}
.toast{position:absolute;left:50%;transform:translateX(-50%);display:flex;align-items:center;gap:12px;height:48px;padding:0 8px 0 18px;border-radius:999px;background:var(--toast);color:var(--on-toast);font:500 14.5px ${T.family.ui};letter-spacing:-.15px;white-space:nowrap;z-index:${T.z.toast};box-shadow:0 12px 28px -10px rgba(10,14,30,.45)}
.toast .btn-plain{color:#8EB0FF;font-size:14.5px}
[data-theme=dark] .toast .btn-plain{color:#1F5EFF}

/* ---------- bars ---------- */
.toolbar{position:absolute;height:52px;display:flex;align-items:center;padding:0 4px;z-index:${T.z.chrome}}
.toolbar-phone{height:48px;padding:0 2px}
.title-pill{display:flex;align-items:center;gap:2px;height:52px;padding:0 18px 0 4px}
.title-pill .tp-text{margin-left:6px;display:flex;flex-direction:column;line-height:1.15;min-width:0}
.title-pill .tp-title{font:600 15px ${T.family.ui};letter-spacing:-.2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.title-pill .tp-sub{font:500 12px ${T.family.ui};color:var(--label2);margin-top:2px;white-space:nowrap}
.nav{position:absolute;left:0;right:0;top:54px;height:52px;z-index:${T.z.chrome};display:flex;align-items:center;justify-content:space-between;padding:0 16px}
.nav-title{position:absolute;left:84px;right:84px;text-align:center;font:600 17px ${T.family.ui};letter-spacing:-.3px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;pointer-events:none}
.nav-large{font:700 34px/41px ${T.family.ui};letter-spacing:-.4px}
.nav-over{font:600 13px ${T.family.ui};color:var(--label2);letter-spacing:.02em;text-transform:uppercase}
.tabbar{position:absolute;left:16px;right:16px;bottom:20px;height:64px;display:flex;align-items:center;padding:0 5px;z-index:${T.z.chrome}}
.tab{flex:1;height:54px;border-radius:27px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;color:var(--label);font:500 10.5px ${T.family.ui};letter-spacing:.05px;transition:background-color ${D.quick}ms,color ${D.quick}ms}
.tab.on{background:var(--fill2);color:var(--tint-text);font-weight:600}
.tabbar-fade{position:absolute;left:0;right:0;bottom:0;height:120px;pointer-events:none;background:linear-gradient(180deg,transparent,color-mix(in srgb,var(--bg2) 70%,transparent));z-index:${T.z.chrome - 1}}

/* ---------- iPad sidebar ---------- */
.sidebar{position:absolute;left:10px;top:10px;width:264px;height:800px;border-radius:28px;padding:0 10px;z-index:${T.z.sidebar}}
.sb-top{height:32px}
.sb-lib{display:flex;align-items:center;justify-content:space-between;padding:0 2px 0 8px;height:48px}
.sb-libbtn{display:flex;align-items:center;gap:10px;height:44px;font:700 17px ${T.family.ui};letter-spacing:-.3px}
.sb-mark{width:30px;height:30px;border-radius:9px;display:flex;align-items:center;justify-content:center;overflow:hidden;flex:none;box-shadow:0 0 0 .5px rgba(0,0,0,.1)}
.sb-mark>svg{display:block;width:100%;height:100%}
.sb-row{display:flex;align-items:center;gap:12px;width:100%;height:40px;padding:0 14px 0 12px;border-radius:12px;color:var(--label);font:500 15px ${T.family.ui};letter-spacing:-.15px;transition:background-color ${D.tap}ms}
.sb-row .sb-ic{width:22px;height:22px;display:flex;align-items:center;justify-content:center;color:var(--label3)}
.sb-row .sb-label{flex:1;text-align:left;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sb-row .sb-count{font:500 14px ${T.family.num};font-feature-settings:'tnum' 1;color:var(--label2)}
.sb-row:active,.sb-row.is-pressed{background:var(--fill)}
.tab:active,.tab.is-pressed{background:var(--fill)}
.chip:active,.chip.is-pressed{filter:brightness(.9)}
.chip[disabled],.chip.is-disabled,.row.is-disabled,.seg.is-disabled,.stepper.is-disabled,.swatch.is-disabled,.wbtn.is-disabled,.input:disabled{opacity:.38;cursor:default}
.input.is-focus{box-shadow:0 0 0 2px var(--tint-ring)}
.sb-row.on{background:var(--tint-soft);color:var(--tint-text);font-weight:600}
.sb-row.on .sb-ic,.sb-row.on .sb-count{color:var(--tint-text)}
.sb-head{font:600 12.5px ${T.family.ui};color:var(--label2);padding:16px 14px 6px;letter-spacing:.01em}
.sb-foot{position:absolute;left:10px;right:10px;bottom:12px;height:52px;display:flex;align-items:center;justify-content:space-between;border-top:.5px solid var(--sep);padding:6px 0 0 10px}
.sb-sync{display:flex;align-items:center;gap:9px;height:44px;text-align:left;line-height:1.2}
.sb-sync b{display:block;font:600 13px ${T.family.ui}}
.sb-sync span{display:block;font:500 12px ${T.family.ui};color:var(--label2)}
.sb-echo{position:absolute;left:0;top:0;width:340px;height:100%;overflow:hidden;pointer-events:none;-webkit-mask-image:linear-gradient(90deg,#000 0,#000 270px,transparent 330px);mask-image:linear-gradient(90deg,#000 0,#000 270px,transparent 330px)}
.sb-echo>div{position:absolute;inset:-60px;filter:blur(40px);opacity:.5}
[data-theme=dark] .sb-echo>div{opacity:.35}

/* ---------- pen tray ---------- */
.tray{position:absolute;overflow:hidden;z-index:${T.z.chrome};transition:width ${D.sheet}ms ${E.smooth},height ${D.sheet}ms ${E.smooth},left ${D.sheet}ms ${E.smooth},top ${D.sheet}ms ${E.smooth},border-radius ${D.sheet}ms ${E.smooth}}
.tray-tools{display:flex}
.tray-tool{position:relative;display:flex;justify-content:center;align-items:flex-start;transition:padding-top ${D.base}ms ${E.snappy}}
.tray-tool svg{display:block;overflow:visible;filter:drop-shadow(0 2px 3px rgba(10,14,30,.12))}
.tray-tool .tt-dot{position:absolute;left:50%;bottom:6px;width:4px;height:4px;margin-left:-2px;border-radius:50%;background:var(--tint);opacity:0}
.tray-tool.on .tt-dot{opacity:1}
.swatch{width:36px;height:36px;border-radius:50%;display:flex;align-items:center;justify-content:center;flex-shrink:0;transition:transform ${D.tap}ms ${E.snappy}}
.swatch>i{width:28px;height:28px;border-radius:50%;box-shadow:inset 0 0 0 .5px rgba(0,0,0,.15),inset 0 1px 1px rgba(255,255,255,.25);transition:transform ${D.base}ms ${E.snappy}}
.swatch.on{box-shadow:0 0 0 2.5px var(--sw,currentColor)}
.swatch.on>i{transform:scale(.96);box-shadow:0 0 0 2.5px var(--card)}
.swatch:active>i{transform:scale(.86)}
.swatch-s{width:32px;height:44px}.swatch-s>i{width:21px;height:21px}
.swatch-s.on{box-shadow:none}.swatch-s.on>i{box-shadow:0 0 0 2px var(--card),0 0 0 4px var(--sw,currentColor);transform:scale(.9)}
.swatch-wheel>i{background:conic-gradient(from 0deg,#ff3b30,#ffcc00,#34c759,#00c7be,#007aff,#af52de,#ff2d55,#ff3b30);-webkit-mask:radial-gradient(circle,transparent 7px,#000 7.5px);mask:radial-gradient(circle,transparent 7px,#000 7.5px);box-shadow:none}
.wbtn{width:72px;height:40px;border-radius:12px;display:flex;align-items:center;justify-content:center;background:var(--fill);transition:background-color ${D.quick}ms,box-shadow ${D.quick}ms}
.wbtn.on{background:var(--tint-soft);box-shadow:inset 0 0 0 1.5px var(--tint)}
.pen-panel-head{display:flex;align-items:center;justify-content:space-between;height:28px}
.ink-surface{touch-action:none;cursor:crosshair;-webkit-user-select:none;user-select:none}
.ink-surface.erasing{cursor:cell}
.lasso-path{fill:rgba(31,94,255,.06);stroke:var(--tint);stroke-width:1.5;stroke-dasharray:5 5;animation:lm-ants .6s linear infinite}
.sel-box{position:absolute;border:1.5px solid var(--tint);border-radius:8px;background:rgba(31,94,255,.04);pointer-events:none}
.sel-box i{position:absolute;width:10px;height:10px;border-radius:50%;background:#fff;box-shadow:0 0 0 1.5px var(--tint)}
.sel-bar{position:absolute;transform:translateX(-50%);display:flex;align-items:center;gap:2px;height:48px;padding:0 4px;border-radius:999px;background:var(--toast);color:var(--on-toast);box-shadow:var(--sh-pop);z-index:${T.z.popover};animation:lm-fade-in ${D.quick}ms ${E.out} both}
.sel-bar button{height:40px;padding:0 12px;border-radius:999px;font:600 14px/1 ${T.family.ui};color:inherit;display:flex;align-items:center;gap:6px}
.sel-bar button:active{background:rgba(255,255,255,.14)}
.sel-bar .sb-sep{width:1px;height:22px;background:rgba(255,255,255,.18)}

/* ink colour classes: fill for SVG ink, color for handwriting text */
${T.ink.map((k) => `.ik-${k.id}{fill:var(--ink-${k.id})}.ic-${k.id}{color:var(--ink-${k.id})}`).join('')}
${T.highlighters.map((k) => `.hl-${k.id}{fill:var(--hl-${k.id})}`).join('')}
.rl{stroke:var(--rule);stroke-width:1}
.hlr{mix-blend-mode:var(--hl-blend);opacity:var(--hl-op)}
.page{background:var(--page);transition:background-color ${D.base}ms ${E.inOut}}
.paper-lined{background-image:repeating-linear-gradient(180deg,transparent 0,transparent calc(var(--gap,36px) - 1px),var(--rule) calc(var(--gap,36px) - 1px),var(--rule) var(--gap,36px));background-position:0 var(--top,0)}
.paper-dotted{background-image:radial-gradient(circle,var(--rule) 1.3px,transparent 1.6px);background-size:var(--gap,28px) var(--gap,28px);background-position:calc(var(--gap,28px)/2) var(--top,0)}
.paper-grid{background-image:linear-gradient(var(--rule) 1px,transparent 1px),linear-gradient(90deg,var(--rule) 1px,transparent 1px);background-size:var(--gap,28px) var(--gap,28px);background-position:0 var(--top,0)}

/* ---------- tiles ---------- */
.tile{position:relative;border-radius:8px;overflow:hidden;background:var(--card);box-shadow:var(--sh-tile);transition:transform ${D.base}ms ${E.snappy},box-shadow ${D.base}ms}
.tile-cell{display:flex;flex-direction:column;align-items:flex-start;color:var(--label)}
.tile-cell:active .tile{transform:scale(.97)}
.tile-box{width:100%;display:flex;align-items:flex-end}
.tile-label{margin-top:10px;width:100%}
.tile-title{font:600 13.5px/17px ${T.family.ui};letter-spacing:-.15px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tile-meta{font:500 12px/16px ${T.family.ui};color:var(--label2);margin-top:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tile-cell.sel .tile{box-shadow:0 0 0 3px var(--tint),var(--sh-tile)}
.tile-check{position:absolute;right:6px;bottom:6px;width:24px;height:24px;border-radius:50%;background:var(--tint);color:#fff;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px #fff;z-index:3}
.tile-badge{position:absolute;left:6px;top:6px;height:20px;padding:0 7px;border-radius:6px;background:rgba(11,11,15,.72);color:#fff;font:600 10.5px/20px ${T.family.ui};letter-spacing:.02em;z-index:3;display:flex;align-items:center;gap:4px}
.tile-drop .tile{box-shadow:0 0 0 3px var(--tint),0 18px 32px -12px rgba(31,94,255,.45);transform:scale(1.04)}
.card{background:var(--card);border-radius:24px;overflow:hidden}
.card-shadow{box-shadow:var(--sh-card)}
.well{background:var(--card2);border-radius:14px}

/* ---------- empty, skeleton, loader ---------- */
.empty{display:flex;flex-direction:column;align-items:center;text-align:center;padding:48px 32px}
.empty-art{margin-bottom:20px}
.empty-title{font:700 22px/28px ${T.family.ui};letter-spacing:-.4px}
.empty-body{font:400 15px/21px ${T.family.ui};color:var(--label2);margin-top:8px;max-width:340px;text-wrap:pretty}
.empty-actions{display:flex;gap:10px;margin-top:22px;flex-wrap:wrap;justify-content:center}
.skel{background:linear-gradient(90deg,var(--fill) 0%,var(--fill2) 40%,var(--fill) 80%);background-size:300% 100%;animation:lm-shimmer 1.4s linear infinite;border-radius:8px}

/* ---------- motion ---------- */
@keyframes lm-fade-in{from{opacity:0}to{opacity:1}}
@keyframes lm-fade-out{from{opacity:1}to{opacity:0}}
@keyframes lm-sheet-in{from{transform:translateY(102%)}to{transform:none}}
@keyframes lm-sheet-form-in{from{opacity:0;transform:translate(-50%,-46%) scale(.96)}to{opacity:1;transform:translate(-50%,-50%)}}
@keyframes lm-pop-in{from{opacity:0;transform:scale(.94)}to{opacity:1;transform:none}}
@keyframes lm-alert-in{from{opacity:0;transform:translate(-50%,-50%) scale(1.1)}to{opacity:1;transform:translate(-50%,-50%)}}
@keyframes lm-rise{from{opacity:0;transform:translateY(14px)}to{opacity:1;transform:none}}
@keyframes lm-toast-in{from{opacity:0;transform:translate(-50%,18px) scale(.96)}to{opacity:1;transform:translate(-50%,0)}}
@keyframes lm-page-turn{0%{transform:perspective(1800px) rotateY(0);transform-origin:0 50%}100%{transform:perspective(1800px) rotateY(-100deg);transform-origin:0 50%;opacity:.2}}
@keyframes lm-page-slide{from{opacity:0;transform:translateX(48px)}to{opacity:1;transform:none}}
@keyframes lm-flip-in{0%{transform:perspective(1400px) rotateY(-90deg)}100%{transform:perspective(1400px) rotateY(0)}}
@keyframes lm-flip-out{0%{transform:perspective(1400px) rotateY(0)}100%{transform:perspective(1400px) rotateY(90deg)}}
@keyframes lm-card-away{0%{transform:none;opacity:1}100%{transform:translate(var(--dx,-120%),-20px) rotate(var(--rot,-8deg));opacity:0}}
@keyframes lm-card-up{from{transform:translateY(22px) scale(.95);opacity:.6}to{transform:none;opacity:1}}
@keyframes lm-pulse{0%,100%{transform:scale(1);opacity:1}50%{transform:scale(1.18);opacity:.55}}
@keyframes lm-ring{0%{transform:scale(.8);opacity:.6}100%{transform:scale(1.9);opacity:0}}
@keyframes lm-spin{to{transform:rotate(360deg)}}
@keyframes lm-wave{0%,100%{transform:scaleY(.35)}50%{transform:scaleY(1)}}
@keyframes lm-shimmer{from{background-position:100% 0}to{background-position:-200% 0}}
@keyframes lm-check{0%{stroke-dashoffset:24}100%{stroke-dashoffset:0}}
@keyframes lm-draw{from{stroke-dashoffset:var(--len,600)}to{stroke-dashoffset:0}}
@keyframes lm-ants{to{stroke-dashoffset:-10}}
@keyframes lm-cover-open{0%{transform:perspective(2000px) rotateY(0)}100%{transform:perspective(2000px) rotateY(-112deg)}}
@keyframes lm-grow{from{transform:scale(var(--from,.2));opacity:.4}to{transform:none;opacity:1}}
@keyframes lm-strike{from{transform:scaleX(0)}to{transform:scaleX(1)}}
@keyframes lm-count{from{transform:translateY(60%);opacity:0}to{transform:none;opacity:1}}
/* Entrance animations fill backwards only: a finished fade must not keep an opacity/transform effect on the
   element, because that makes it a backdrop root and every glass control inside it loses its blur. */
.anim-fade{animation:lm-fade-in ${D.base}ms ${E.out} backwards}
.anim-sheet{animation:lm-sheet-in ${D.sheet}ms ${E.smooth} both}
.anim-sheet-form{animation:lm-sheet-form-in ${D.sheet}ms ${E.smooth} both}
.anim-pop{animation:lm-pop-in ${D.base}ms ${E.snappy} backwards}
.anim-alert{animation:lm-alert-in ${D.base}ms ${E.smooth} both}
.anim-rise{animation:lm-rise ${D.base + 60}ms ${E.out} backwards}
.anim-toast{animation:lm-toast-in ${D.toast}ms ${E.snappy} both}
.anim-scrim{animation:lm-fade-in ${D.base}ms ${E.out} backwards}
.anim-page{animation:lm-page-slide ${D.page}ms ${E.smooth} backwards}
.anim-flip{animation:lm-flip-in ${D.flip / 2}ms ${E.out} both}
.anim-pulse{animation:lm-pulse 1.4s ${E.inOut} infinite}
.anim-ring{animation:lm-ring 1.6s ${E.out} infinite}
.anim-spin{animation:lm-spin 1s linear infinite}
.anim-wave{transform-origin:50% 50%;animation:lm-wave 1s ${E.inOut} infinite}
.anim-stagger>*{animation:lm-rise ${D.base + 60}ms ${E.out} backwards}
${[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11].map((i) => `.anim-stagger>*:nth-child(${i + 1}){animation-delay:${i * D.stagger}ms}`).join('')}
.anim-card-away{animation:lm-card-away ${D.base + 80}ms ${E.in} both}
.anim-card-up{animation:lm-card-up ${D.base + 60}ms ${E.smooth} backwards}
.anim-count{animation:lm-count ${D.base}ms ${E.snappy} backwards}
.d1{animation-delay:60ms}.d2{animation-delay:120ms}.d3{animation-delay:180ms}.d4{animation-delay:240ms}.d5{animation-delay:300ms}
@media (prefers-reduced-motion:reduce){.lm [class*=anim-]{animation-name:lm-fade-in!important;animation-duration:160ms!important;animation-iteration-count:1!important;animation-delay:0ms!important}.lm *{transition-duration:160ms!important;transition-property:opacity,background-color,color!important}}
[data-motion=reduced] [class*=anim-]{animation-name:lm-fade-in!important;animation-duration:160ms!important;animation-iteration-count:1!important;animation-delay:0ms!important}
[data-motion=reduced] *{transition-property:opacity,background-color,color!important;transition-duration:160ms!important}
/* Lumen glow: a soft blue light behind a hero surface (owner request, round 2). Use sparingly: one per screen, on a hero card, a page header or an empty state, never behind reading or writing content. */
.glow{position:relative;isolation:isolate;overflow:hidden}
.glow::before,.glow::after{content:"";position:absolute;pointer-events:none;z-index:-1;border-radius:50%}
.glow::before{left:-18%;top:-10%;width:92%;height:230%;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 36%,transparent),color-mix(in srgb,var(--tint) 15%,transparent) 55%,transparent)}
.glow::after{right:-12%;top:-70%;width:52%;height:170%;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 18%,transparent),transparent)}
[data-theme=dark] .glow::before{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 40%,transparent),color-mix(in srgb,var(--tint) 16%,transparent) 55%,transparent)}
[data-theme=dark] .glow::after{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 20%,transparent),transparent)}
.glow.glow-soft::before{opacity:.6}.glow.glow-soft::after{opacity:.6}
.glow-bg{position:absolute;pointer-events:none;border-radius:50%;width:720px;height:520px;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 16%,transparent),transparent);z-index:0}
[data-theme=dark] .glow-bg{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 22%,transparent),transparent)}
[data-contrast=more] .glow::before,[data-contrast=more] .glow::after,[data-contrast=more] .glow-bg{display:none}
/* ---- languages and right to left (kit/i18n.js). Written with logical properties. ---- */
/* Arabic type (design/tokens/type.json): interface = system font (SF Arabic; Noto Sans Arabic stands in off Apple).
   Reading text (Markdown, ePub, note text) = Markazi Text at the same optical size as the Latin reading text:
   Source Serif 17 px pairs with Markazi 21 px (size-adjust 123.5%); headings 26 px with 30 px (x 0.934 below).
   The +15% interface line height is a web-prototype stand-in; the apps use the system font's own line metrics.
   Noto Naskh Arabic is a downloadable reading font (ePub font menu, Settings > Fonts).
   Each Arabic face repeats the exact weights Google serves for its Latin family: a wider range (100 900) wins
   weight matching for weights the Latin family lacks, and Latin text then falls back to another face. */
${[400,500,600,700].map((w) => `@font-face{font-family:Inter;src:local('SF Arabic'),local('.SF Arabic'),url(https://fonts.gstatic.com/s/notosansarabic/v33/nwpCtLGrOAZMl5nJ_wfgRg3DrWFZWsnVBJ_sS6tlqHHFlj4wv4r4xA.woff2) format('woff2');font-weight:${w};font-display:swap;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}`).join('')}
${[500,600,700].map((w) => `@font-face{font-family:'Inter Tight';src:local('SF Arabic'),local('.SF Arabic'),url(https://fonts.gstatic.com/s/notosansarabic/v33/nwpCtLGrOAZMl5nJ_wfgRg3DrWFZWsnVBJ_sS6tlqHHFlj4wv4r4xA.woff2) format('woff2');font-weight:${w};font-display:swap;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}`).join('')}
${[400,600,700].map((w) => `@font-face{font-family:'Source Serif 4';src:local('Markazi Text'),url(https://fonts.gstatic.com/s/markazitext/v28/syk0-ydym6AtQaiEtX7yhqbVpHWVF1E.woff2) format('woff2');font-weight:${w};font-display:swap;size-adjust:123.5%;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}`).join('')}
@font-face{font-family:'Inkstead Arabic Read';src:local('Markazi Text'),url(https://fonts.gstatic.com/s/markazitext/v28/syk0-ydym6AtQaiEtX7yhqbVpHWVF1E.woff2) format('woff2');font-weight:400 700;font-display:swap;size-adjust:123.5%;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}
@font-face{font-family:'Inkstead Naskh';src:local('Noto Naskh Arabic'),url(https://fonts.gstatic.com/s/notonaskharabic/v44/RrQKbpV-9Dd1b1OAGA6M9PkyDuVBeN2DHV20Lg.woff2) format('woff2');font-weight:400 700;font-display:swap;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}
${[400,500,600,700].map((w) => `@font-face{font-family:Caveat;src:url(https://fonts.gstatic.com/s/notonaskharabic/v44/RrQKbpV-9Dd1b1OAGA6M9PkyDuVBeN2DHV20Lg.woff2) format('woff2');font-weight:${w};font-display:swap;unicode-range:U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF}`).join('')}
/* reading surfaces take the Arabic reading face first; the ePub font menu swaps it for Naskh through --ar-read */
.lm .md-col{font-family:var(--ar-read,'Inkstead Arabic Read'),var(--md-font)}
/* reading headings pair 26 px Latin with 30 px Markazi (1.154), not the body ratio (1.235) */
.lm .ar-book .ech{font-size:calc(1.6em * .934)}
.lm .md-read .md-h1:dir(rtl){font-size:calc(var(--md-fs) * 2 * .934)}.lm .md-read .md-h2:dir(rtl){font-size:calc(var(--md-fs) * 1.3 * .934)}
.lm .epage{font-family:var(--ar-read,'Inkstead Arabic Read'),var(--er-font)}
/* Arabic interface type only: content (pages, ink, PDF, code) keeps its English letter spacing, caps and wrapping */
.lm[lang=ar] :not(:is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col),:is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col) *){letter-spacing:0!important;text-transform:none!important}
/* amounts, prices and numbers with a unit stay on one line in every language: digits and currency never break */
.amt{white-space:nowrap;unicode-bidi:isolate}
/* never mirror: handwriting and page content, PDF, media controls, clocks, code and math */
.lm[dir=rtl] :is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col){direction:ltr}
/* an Arabic book reads right to left in every interface language: first page on the right */
.lm .espread.ar-book.ar-book,.lm .ar-book .epage.epage{direction:rtl}
/* icons with a direction turn round; play, clocks, checkmarks, pens and logos do not */
.lm[dir=rtl] .ic-dir{scale:-1 1}
/* Holes keep their own direction inside RTL lines: English content stays readable, Arabic UI stays RTL (the table adds an RLM where Arabic starts with a Latin word). */
.lm[dir=rtl] .sc-interp{unicode-bidi:plaintext}
/* a right-to-left book or note keeps its own direction in any interface language */
.lm .ar-book,.lm .ar-book .epage{direction:rtl}
/* inserted names (wikilinks, tags, file names, code) are isolated so punctuation does not jump (UI-08) */
.lm :is(.md-wl,.md-tag,.md-code,bdi,.iso){unicode-bidi:isolate}
/* Arabic reading text: 1.25 x the Latin line height (UI-08); interface text is +15% (kit/i18n.js arCss) */
.lm [lang=ar].t-read,.lm .ar-read{line-height:37.5px}
.lm .ar-book .epage{line-height:calc(var(--er-lh) * 1.25)}
.lm .md-col .md-p:dir(rtl){line-height:2.03}.lm .md-read .md-p:dir(rtl){line-height:2.13}
.lm .md-col :is(.md-li,.md-task,.md-q):dir(rtl){line-height:2}
/* long text (owner, i18n fix): the English layout is the baseline. Rows, sidebar rows, tab labels, buttons, chips and
   menu items keep their English height and line count in every language; translations are chosen to fit, and a
   trailing value is the only thing that truncates (it gives way to the title). Never mid-word on a button or tab. */
.row-value{flex-shrink:1;min-width:0;max-width:40%;overflow:hidden;text-overflow:ellipsis}
.tab>span{white-space:nowrap;max-width:100%;overflow:hidden;text-align:center}
.btn,.btn-s,.btn-l,.chip,.seg>button,.seg>a,.tab>span{overflow-wrap:normal;hyphens:manual}
/* overlines and menu headers are one-line labels; Arabic has no letter case, so the tracking only breaks joins */
.t-over,.menu-head{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.badge-ai{white-space:nowrap;flex-shrink:0}
[lang=ar] .t-over,.t-over:dir(rtl){letter-spacing:0}
/* segmented controls that no longer fit become a pull-down (checked after each render, kit/i18n.js) */
.seg-fit{position:relative;min-width:0}
.seg-fit>.seg{width:100%}
.seg-fit.seg-fold>.seg{position:absolute;visibility:hidden;width:max-content;pointer-events:none;top:0;inset-inline-start:0}
.seg-pull{display:none}
.seg-fit.seg-fold>.seg-pull{display:flex;align-items:center;gap:8px;width:100%;height:38px;padding:0 12px 0 16px;border-radius:999px;background:var(--fill);font:600 13.5px Inter;letter-spacing:-.1px;color:var(--label);text-align:start}
.seg-fit.seg-fold>.seg-pull>.grow{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.seg-s+.seg-pull,.seg-fit.seg-fold>.seg-s+.seg-pull{height:32px;font-size:12.5px}
.seg-fit .seg-menu{position:absolute;top:calc(100% + 6px);inset-inline-start:0;z-index:60}
/* ---- right to left, visual pass (10 Dec) ---- */
/* sliders and the sidebar echo fill from the right; media scrubbers keep tape direction (HIG) */
.lm[dir=rtl] .slider::-webkit-slider-runnable-track{background:linear-gradient(270deg,var(--tint) var(--v),var(--fill3) var(--v))}
.lm[dir=rtl] .sb-echo{-webkit-mask-image:linear-gradient(270deg,#000 0,#000 270px,transparent 330px);mask-image:linear-gradient(270deg,#000 0,#000 270px,transparent 330px)}
/* a truncating line or snippet that is a Latin name keeps its own order and is cut at its end, on the right edge (kit/i18n.js _bidiCheck) */
.lm[dir=rtl] [data-bidi=ltr]{direction:ltr;text-align:right}
/* keyboard shortcuts read ⌘K in every language */
.lm[dir=rtl] :is(.pl-kbd,.us-key,kbd){direction:ltr;unicode-bidi:isolate}
/* drawings with a label in two versions (folder tiles): the Arabic one shows in Arabic only */
.lm .ar-only{display:none}.lm[lang=ar] .ar-only{display:inline}.lm[lang=ar] .lat-only{display:none}
/* Arabic wraps without single-word last lines; short blocks balance */
.lm[lang=ar] :not(:is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col),:is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col) *){text-wrap-style:pretty}
/* wrap style is inherited: content roots take the default back, at zero specificity so a board's own rule still wins */
:where(.lm[lang=ar]) :where(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col){text-wrap-style:auto}
.lm[lang=ar] :is(h1,h2,h3,.t-subhead,.t-footnote,.t-caption,.sh-title,.row-sub,.sec):not(:is(.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code,.md-col) *){text-wrap-style:balance}
/* dots below the line (ي ج ب) are not cut by one-line boxes: they clip sideways only (kit/i18n.js _bidiCheck) */
.lm[lang=ar] [data-tx]{overflow-x:clip!important;overflow-y:visible!important}
`;
}

module.exports = { css, vars };
