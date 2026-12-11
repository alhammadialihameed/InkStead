// Lumen on Android: Material 3 Expressive stylesheet. Added after the Apple Lumen css() (which still
// provides pages, ink, tiles, glow, theme content colours); every Android class starts with `m-`.
// Root attributes (on .lm.an): data-theme light|dark|paper, data-look lumen|dynamic,
// data-contrast more, data-eink on, data-motion reduced, lang/dir from the language tweak.
'use strict';
const T = require('./tokens');

const MAP = { primary: 'p', onPrimary: 'onp', primaryContainer: 'pc', onPrimaryContainer: 'onpc', tintText: 'tt', inversePrimary: 'invp',
  secondaryContainer: 'sc', onSecondaryContainer: 'onsc', tertiary: 'ter', tertiaryContainer: 'tc', onTertiaryContainer: 'ontc',
  surface: 's', surfaceDim: 'sdim', surfaceBright: 'sbr', sc0: 's0', sc1: 's1', sc2: 's2', sc3: 's3', sc4: 's4',
  onSurface: 'on', onSurfaceVariant: 'onv', outline: 'ol', outlineVariant: 'olv', inverseSurface: 'inv', inverseOnSurface: 'oninv',
  error: 'err', onError: 'onerr', errorContainer: 'errc', onErrorContainer: 'onerrc', success: 'ok', successContainer: 'okc', scrim: 'scrim',
  canvas: 'cv', card: 'cd' };
const vars = (r) => Object.entries(r).map(([k, v]) => `--m-${MAP[k]}:${v}`).join(';');
// Lumen content variables that follow the role colours (glow and selection follow primary).
const bridge = '--tint:var(--m-p);--tint-text:var(--m-tt);--focus:var(--m-p)';
const E = 'cubic-bezier(.2,0,0,1)';          // M3 emphasized (used where CSS cannot spring)
const SP = 'cubic-bezier(.34,1.36,.64,1)';    // stand-in for an expressive spatial spring (slight overshoot)
const F = T.family;

function css() {
  const R = T.roles;
  return `
.an{${vars(R.light)};${bridge};--tgt:48px;--m-cardsh:0 1px 2px rgba(10,14,30,.05),0 8px 22px -12px rgba(10,14,30,.18);font-family:${F.ui};color:var(--m-on);background:var(--m-s);font-variation-settings:'wdth' 100}
.an[data-theme=dark]{${vars(R.dark)};--m-cardsh:none}
.an[data-theme=paper]{${vars(R.paper)}}
.an[data-look=dynamic]{${vars(R.dynLight)}}
.an[data-look=dynamic][data-theme=dark]{${vars(R.dynDark)}}
.an[data-contrast=more]{${vars(R.hcLight)}}
.an[data-contrast=more][data-theme=dark]{${vars(R.hcDark)}}
.an[data-eink=on]{${vars(R.eink)};--m-cardsh:none;--tgt:56px;--page:#FFFFFF;--rule:#BDBDBD}
.an[lang=ar]{font-family:${F.uiAr}}
.an .m-read{font-family:${F.read}}
.an[lang=ar] .m-read,.an .m-read-ar{font-family:${F.readAr};font-size:1.12em}
.an[lang=ar][data-eink=on] .m-read,.an[data-eink=on] .m-read-ar{font-family:${F.readArEink};font-size:1em}
/* icons: Material Symbols Rounded, never Apple drawings */
/* Touch screens show no scroll bars; desktop browsers viewing the boards would draw classic ones in every chip row. */
.lm.an *{scrollbar-width:none}.lm.an *::-webkit-scrollbar{display:none}
/* .m-ms is one glyph wide even when the icon font is blocked, so a ligature name never pushes labels into each other. */
.m-ms{font-family:${F.icon};font-weight:400;font-style:normal;line-height:1;letter-spacing:normal;text-transform:none;display:inline-block;white-space:nowrap;direction:ltr;width:1em;overflow:hidden;font-feature-settings:'liga';font-variation-settings:'FILL' 0,'wght' 400,'GRAD' 0,'opsz' 24;flex:none;user-select:none}
.m-ms.f{font-variation-settings:'FILL' 1,'wght' 400,'GRAD' 0,'opsz' 24}
.an[dir=rtl] .m-ms.flip{transform:scaleX(-1)}
.an[data-contrast=more] .m-ms{font-variation-settings:'FILL' 0,'wght' 500,'GRAD' 100,'opsz' 24}
/* type roles */
${T.type.map(([id, s, lh, w]) => `.m-${id}{font:${w} ${s}px/${lh}px ${F.ui}}`).join('\n')}
.an[lang=ar] [class*="m-display"],.an[lang=ar] [class*="m-headline"],.an[lang=ar] [class*="m-title"],.an[lang=ar] [class*="m-body"],.an[lang=ar] [class*="m-label"]{font-family:${F.uiAr};letter-spacing:0}
.m-v{color:var(--m-onv)}.m-pt{color:var(--m-tt)}.m-err{color:var(--m-err)}
.m-over{font:600 12px/16px ${F.ui};letter-spacing:.8px;text-transform:uppercase;color:var(--m-onv)}
.an[lang=ar] .m-over{letter-spacing:0;text-transform:none;font-size:13px}
/* icon buttons: 48 target, 40 visual */
.an .m-ib{width:var(--tgt);height:var(--tgt);border-radius:999px;display:inline-flex;align-items:center;justify-content:center;color:var(--m-onv);flex:none;position:relative;transition:background-color 120ms ${E},border-radius 200ms ${SP}}
.an .m-ib::before{content:"";position:absolute;inset:4px;border-radius:inherit;background:currentColor;opacity:0;transition:opacity 120ms}
.an .m-ib:hover::before{opacity:.08}.an .m-ib:active::before{opacity:.12}
.an .m-ib.on{background:var(--m-pc);color:var(--m-onpc)}
.an .m-ib.filled{background:var(--m-p);color:var(--m-onp);width:40px;height:40px;margin:4px}
.an .m-ib.tonal{background:var(--m-sc);color:var(--m-onsc);width:40px;height:40px;margin:4px}
.an .m-ib.outlined{box-shadow:inset 0 0 0 1px var(--m-olv);width:40px;height:40px;margin:4px}
.an .m-ib.sq{border-radius:12px}
.an .m-ib[disabled]{color:color-mix(in srgb,var(--m-on) 38%,transparent);pointer-events:none}
/* buttons (M3 Expressive: round, press morphs toward square) */
.an .m-btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:40px;padding:8px 24px;border-radius:999px;font:600 14px/20px ${F.ui};letter-spacing:.1px;text-align:center;flex:none;transition:border-radius 220ms ${SP},background-color 120ms ${E};box-sizing:border-box}
.an .m-btn:active{border-radius:12px}
.an .m-btn.filled{background:var(--m-p);color:var(--m-onp)}
.an .m-btn.tonal{background:var(--m-sc);color:var(--m-onsc)}
.an .m-btn.outlined{box-shadow:inset 0 0 0 1px var(--m-olv);color:var(--m-onv)}
.an .m-btn.text{color:var(--m-tt);padding:8px 12px}
.an .m-btn.elevated{background:var(--m-s1);color:var(--m-tt);box-shadow:0 1px 2px rgba(0,0,0,.18),0 1px 3px 1px rgba(0,0,0,.08)}
.an .m-btn.danger{background:var(--m-err);color:var(--m-onerr)}
.an .m-btn.xs{min-height:32px;padding:6px 12px;font-size:13px}
.an .m-btn.m{min-height:56px;padding:16px 24px;font-size:16px;gap:8px}
.an .m-btn.m:active{border-radius:16px}
.an .m-btn.sq{border-radius:12px}.an .m-btn.m.sq{border-radius:16px}
.an .m-btn[disabled]{background:color-mix(in srgb,var(--m-on) 10%,transparent);color:color-mix(in srgb,var(--m-on) 38%,transparent);box-shadow:none;pointer-events:none}
.m-bg{display:inline-flex;gap:8px;align-items:center;flex-wrap:wrap}
.m-cbg{display:inline-flex;gap:2px;align-items:stretch}
.an .m-cbg>.m-btn{border-radius:8px;padding-left:16px;padding-right:16px}
.an .m-cbg>.m-btn:first-child{border-start-start-radius:999px;border-end-start-radius:999px}
.an .m-cbg>.m-btn:last-child{border-start-end-radius:999px;border-end-end-radius:999px}
.an .m-cbg>.m-btn.on{border-radius:999px;background:var(--m-p);color:var(--m-onp)}
.an .m-cbg>.m-btn:not(.on){background:var(--m-sc);color:var(--m-onsc)}
/* FAB */
.an .m-fab{display:inline-flex;align-items:center;justify-content:center;gap:12px;width:56px;height:56px;border-radius:16px;background:var(--m-pc);color:var(--m-onpc);box-shadow:0 1px 3px rgba(0,0,0,.18),0 6px 14px -4px rgba(10,14,30,.28);flex:none;transition:border-radius 220ms ${SP}}
.an .m-fab.l{width:96px;height:96px;border-radius:28px}
.an .m-fab.ext{width:auto;padding:0 20px 0 16px;font:600 16px/24px ${F.ui}}
.an .m-fab.primary{background:var(--m-p);color:var(--m-onp)}
.an .m-fab.close{border-radius:999px;background:var(--m-p);color:var(--m-onp)}
.m-fabmenu{display:flex;flex-direction:column;align-items:flex-end;gap:4px}
.an .m-fabitem{display:inline-flex;align-items:center;gap:12px;height:56px;padding:0 24px 0 18px;border-radius:999px;background:var(--m-pc);color:var(--m-onpc);font:600 16px/24px ${F.ui};box-shadow:0 1px 3px rgba(0,0,0,.14),0 4px 10px -4px rgba(10,14,30,.22)}
/* top app bars */
.m-tab{display:flex;align-items:center;gap:0;height:64px;padding:0 4px;box-sizing:border-box;background:var(--m-bar,var(--m-s))}
.m-tab .tt{flex:1;min-width:0;padding:0 8px}
.m-tab .tt b{display:block;font:500 20px/26px ${F.ui};white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.m-tab .tt span{display:block;font:400 13px/17px ${F.ui};color:var(--m-onv);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.m-tab.scrolled{background:var(--m-s2)}
.m-tabL{background:var(--m-bar,var(--m-s));padding:0 4px 16px}
.m-tabL .row{display:flex;align-items:center;height:64px}
.m-tabL h1{font:700 32px/40px ${F.ui};padding:0 16px;margin:0}
.m-tabL .sub{font:400 14px/20px ${F.ui};color:var(--m-onv);padding:0 16px}
/* search bar */
.an .m-search{display:flex;align-items:center;gap:8px;height:56px;padding:0 4px 0 16px;border-radius:999px;background:var(--m-s3);color:var(--m-onv);font:400 16px/24px ${F.ui};box-sizing:border-box}
.m-search .ph{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.m-search .q{flex:1;color:var(--m-on)}
.m-sview{background:var(--m-s3);border-radius:28px;overflow:hidden}
.m-sview .m-search{background:transparent;border-radius:0;border-bottom:1px solid var(--m-olv)}
/* navigation: bar (compact), rail (medium), drawer (expanded) */
.m-nb{display:flex;justify-content:space-around;align-items:flex-start;height:80px;padding-top:12px;box-sizing:border-box;background:var(--m-s2)}
.m-nbi{display:flex;flex-direction:column;align-items:center;gap:4px;min-width:64px;font:600 12px/16px ${F.ui};color:var(--m-onv);position:relative;text-align:center}
.m-nbi i,.m-ri i{width:56px;height:32px;border-radius:16px;display:flex;align-items:center;justify-content:center;font-style:normal;transition:background-color 200ms ${E}}
.m-nbi.on,.m-ri.on{color:var(--m-on)}.m-nbi.on i,.m-ri.on i{background:var(--m-sc);color:var(--m-onsc)}
.m-badge{min-width:16px;height:16px;padding:0 4px;border-radius:8px;background:var(--m-err);color:var(--m-onerr);font:600 11px/16px ${F.ui};text-align:center;box-sizing:border-box;display:inline-block}
.m-badge.s{min-width:6px;width:6px;height:6px;padding:0}
.m-nbi .m-badge,.m-ri .m-badge{position:absolute;inset-inline-start:calc(50% + 6px);top:-2px}
.m-rail{display:flex;flex-direction:column;align-items:center;width:96px;padding-top:8px;background:var(--m-s);box-sizing:border-box}
.m-rail .m-fab{margin:4px 0 28px}
.m-ri{display:flex;flex-direction:column;align-items:center;gap:4px;width:80px;margin-bottom:12px;font:600 12px/16px ${F.ui};color:var(--m-onv);position:relative;text-align:center}
.m-drw{width:296px;padding:4px 12px 12px;background:var(--m-s1);box-sizing:border-box;display:flex;flex-direction:column}
.m-drw.modal{border-start-end-radius:16px;border-end-end-radius:16px;box-shadow:0 8px 24px -8px rgba(0,0,0,.35)}
.m-drw .brand{display:flex;align-items:center;gap:12px;height:64px;padding:0 4px 0 12px;font:700 18px/24px ${F.ui}}
.an .m-di{display:flex;align-items:center;gap:12px;min-height:48px;padding:4px 16px;border-radius:999px;font:500 15px/20px ${F.ui};color:var(--m-onv);width:100%;text-align:start;box-sizing:border-box}
.m-di .lab{flex:1;min-width:0;color:var(--m-on);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.m-di .n{flex:none;font:500 13px/20px ${F.ui};color:var(--m-onv)}
.an .m-di.on{background:var(--m-sc)}.m-di.on .lab,.m-di.on .m-ms,.m-di.on .n{color:var(--m-onsc);font-weight:700}
.m-dh{min-height:40px;display:flex;align-items:flex-end;padding:0 16px 8px;font:600 13px/18px ${F.ui};color:var(--m-onv)}
.m-dsync{display:flex;align-items:center;gap:12px;margin-top:auto;padding:12px 4px 0 16px;border-top:1px solid var(--m-olv)}
.m-dsync b{display:block;font:600 14px/20px ${F.ui}}.m-dsync span.s{display:block;font:400 13px/18px ${F.ui};color:var(--m-onv)}
/* lists: grouped (Lumen) and segmented (Expressive) */
.m-li{display:flex;align-items:center;gap:16px;min-height:56px;padding:8px 16px;box-sizing:border-box;font:400 16px/24px ${F.ui};color:var(--m-on);background:var(--m-cd);text-align:start;width:100%}
.m-li .t{flex:1;min-width:0}.m-li .t small{display:block;font:400 14px/20px ${F.ui};color:var(--m-onv)}
.m-li .v{font:400 14px/20px ${F.ui};color:var(--m-onv);text-align:end}
.m-li .lead{width:40px;height:40px;border-radius:20px;display:flex;align-items:center;justify-content:center;flex:none}
.m-sgl{display:flex;flex-direction:column;gap:2px}
.m-sgl>.m-li{border-radius:4px}
.m-sgl>.m-li:first-child{border-start-start-radius:20px;border-start-end-radius:20px}
.m-sgl>.m-li:last-child{border-end-start-radius:20px;border-end-end-radius:20px}
.m-sgl>.m-li.on{background:var(--m-sc);color:var(--m-onsc)}
.m-glabel{font:600 14px/20px ${F.ui};color:var(--m-tt);padding:16px 16px 8px}
/* AI label (tertiary role, AI features only) and grouped list */
.m-ai{display:inline-flex;align-items:center;height:20px;padding:0 8px;border-radius:10px;background:var(--m-tc);color:var(--m-ontc);font:700 11px/20px ${F.ui};letter-spacing:.3px;margin-inline-start:8px;vertical-align:2px}
.m-grp{background:var(--m-cd);border-radius:16px;overflow:hidden}
.m-grp>.m-li+.m-li{border-top:1px solid color-mix(in srgb,var(--m-olv) 60%,transparent)}
/* chips */
.an .m-chip{display:inline-flex;align-items:center;gap:8px;height:32px;padding:0 16px;border-radius:8px;box-shadow:inset 0 0 0 1px var(--m-olv);font:600 14px/20px ${F.ui};color:var(--m-onv);box-sizing:border-box;flex:none;white-space:nowrap}
.an .m-chip.lead{padding-inline-start:8px}
.an .m-chip.on{background:var(--m-sc);box-shadow:none;color:var(--m-onsc);padding-inline-start:8px}
.an .m-chip.m-in{padding-inline-end:8px}
.m-chip .chk{display:none}.m-chip.on .chk{display:inline-block}.m-chip.on .ico-off{display:none}
.m-chips{display:flex;gap:8px;flex-wrap:wrap}
/* switch */
.an .m-sw{width:52px;height:32px;border-radius:16px;box-shadow:inset 0 0 0 2px var(--m-ol);position:relative;background:var(--m-s4);flex:none;display:inline-block;transition:background-color 200ms ${E}}
.m-sw i{position:absolute;inset-inline-start:8px;top:8px;width:16px;height:16px;border-radius:50%;background:var(--m-ol);display:flex;align-items:center;justify-content:center;transition:all 260ms ${SP}}
.an .m-sw.on{background:var(--m-p);box-shadow:none}
.m-sw.on i{inset-inline-start:22px;top:4px;width:24px;height:24px;background:var(--m-onp);color:var(--m-p)}
.m-sw:active i{width:28px;height:28px;top:2px}
.m-sw .m-ms{font-size:16px;opacity:0}.m-sw.on .m-ms{opacity:1}
/* slider (Expressive: thick track, bar handle with gaps, stop dot) */
.m-sl{position:relative;height:44px;display:flex;align-items:center;gap:6px;flex:1}
.m-sl .a{height:16px;border-radius:8px 2px 2px 8px;background:var(--m-p)}
.m-sl .h{width:4px;height:44px;border-radius:2px;background:var(--m-p);flex:none}
.m-sl .b{flex:1;height:16px;border-radius:2px 8px 8px 2px;background:var(--m-sc);position:relative}
.m-sl .b::after{content:"";position:absolute;inset-inline-end:6px;top:6px;width:4px;height:4px;border-radius:2px;background:var(--m-p)}
.an[dir=rtl] .m-sl .a{border-radius:2px 8px 8px 2px}.an[dir=rtl] .m-sl .b{border-radius:8px 2px 2px 8px}
/* sheets, dialogs, menus, snackbar, tooltips */
.m-scrim{position:absolute;inset:0;background:var(--m-scrim)}
.m-bs{position:absolute;inset-inline:0;bottom:0;background:var(--m-s1);border-radius:28px 28px 0 0;box-shadow:0 -2px 16px -6px rgba(0,0,0,.25);padding:0 0 24px}
.m-bs .handle{width:32px;height:4px;border-radius:2px;background:var(--m-onv);opacity:.45;margin:16px auto 12px}
.m-bs .hd{display:flex;align-items:center;gap:8px;padding:0 16px 8px 24px}.m-bs .hd b{flex:1;font:600 22px/28px ${F.ui}}
.m-ss{position:absolute;top:0;bottom:0;inset-inline-end:0;width:360px;background:var(--m-s1);border-start-start-radius:16px;border-end-start-radius:16px;box-shadow:0 8px 24px -6px rgba(0,0,0,.3);padding:12px 0}
.m-ss .hd{display:flex;align-items:center;gap:4px;height:64px;padding:0 12px 0 24px}.m-ss .hd b{flex:1;font:600 22px/28px ${F.ui}}
.m-dlg{background:var(--m-s3);border-radius:28px;padding:24px;box-shadow:0 8px 28px -8px rgba(0,0,0,.35);min-width:280px;max-width:560px;box-sizing:border-box}
.m-dlg .ic{display:flex;justify-content:center;color:var(--m-tt);margin-bottom:16px}
.m-dlg h2{font:400 24px/32px ${F.ui};margin:0 0 16px}
.m-dlg.center h2{text-align:center}
.m-dlg p{font:400 14px/20px ${F.ui};color:var(--m-onv);margin:0}
.m-dlg .acts{display:flex;justify-content:flex-end;gap:8px;margin-top:24px;flex-wrap:wrap}
.m-menu{min-width:200px;max-width:300px;background:var(--m-s2);border-radius:16px;padding:4px;box-shadow:0 3px 8px rgba(0,0,0,.15),0 12px 32px -10px rgba(10,14,30,.35);display:flex;flex-direction:column;gap:2px;box-sizing:border-box}
.an .m-mi{display:flex;align-items:center;gap:12px;min-height:44px;padding:8px 12px;border-radius:12px;font:500 14px/20px ${F.ui};color:var(--m-on);text-align:start;width:100%;box-sizing:border-box}
.m-mi .k{margin-inline-start:auto;color:var(--m-onv);font-weight:400}
.an .m-mi.on{background:var(--m-sc);color:var(--m-onsc)}
.m-mi.danger{color:var(--m-err)}
.m-msep{height:8px}
.m-mgap{height:6px;margin:0 -4px;background:var(--m-s)}
.m-snack{display:flex;align-items:center;gap:8px;min-height:48px;padding:6px 8px 6px 16px;border-radius:4px;background:var(--m-inv);color:var(--m-oninv);font:400 14px/20px ${F.ui};box-shadow:0 3px 10px -2px rgba(0,0,0,.3);box-sizing:border-box;max-width:560px}
.m-snack .t{flex:1}.an .m-snack .m-btn.text{color:var(--m-invp)}
.m-tip{display:inline-block;padding:4px 8px;border-radius:4px;background:var(--m-inv);color:var(--m-oninv);font:400 12px/16px ${F.ui}}
.m-rtip{width:312px;padding:12px 16px 8px;border-radius:12px;background:var(--m-s2);box-shadow:0 2px 6px rgba(0,0,0,.15),0 16px 36px -12px rgba(10,14,30,.4);box-sizing:border-box}
.m-rtip b{display:block;font:600 14px/20px ${F.ui};color:var(--m-onv)}.m-rtip p{margin:4px 0 4px;font:400 14px/20px ${F.ui};color:var(--m-onv)}
.m-rtip .acts{display:flex;justify-content:flex-start;margin-inline-start:-12px}
/* tabs */
.m-tabs{display:flex;border-bottom:1px solid var(--m-olv);background:var(--m-bar,var(--m-s))}
.m-tabs>*{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:flex-end;height:48px;font:600 14px/20px ${F.ui};color:var(--m-onv);position:relative;padding:0 16px;box-sizing:border-box}
.m-tabs>* span{padding-bottom:14px}
.m-tabs>.on{color:var(--m-tt)}
.m-tabs>.on span::after{content:"";position:absolute;bottom:0;left:50%;width:var(--iw,48px);margin-left:calc(var(--iw,48px) / -2);height:3px;border-radius:3px 3px 0 0;background:var(--m-p)}
/* progress */
.m-lp{display:flex;align-items:center;gap:4px;height:4px}
.m-lp .a{height:4px;border-radius:2px;background:var(--m-p)}
.m-lp .b{flex:1;height:4px;border-radius:2px;background:var(--m-sc);position:relative}
.m-lp .b::after{content:"";position:absolute;inset-inline-end:0;top:0;width:4px;height:4px;border-radius:2px;background:var(--m-p)}
.m-wave{display:block;overflow:visible}
.m-wave .w{animation:m-wave 1.2s linear infinite}
@keyframes m-wave{from{transform:translateX(0)}to{transform:translateX(-24px)}}
.m-flat{display:none}
.an[dir=rtl] .m-wave{transform:scaleX(-1)}
.an[data-motion=reduced] .m-wave-wrap .m-wave,.an[data-eink=on] .m-wave-wrap .m-wave{display:none}
.an[data-motion=reduced] .m-wave-wrap .m-flat,.an[data-eink=on] .m-wave-wrap .m-flat{display:flex}
.m-spin{animation:m-spin 1.4s linear infinite;transform-origin:50% 50%}
@keyframes m-spin{to{transform:rotate(360deg)}}
.m-morph{animation:m-morph 2.4s ${E} infinite}
@keyframes m-morph{0%{transform:rotate(0) scale(1)}50%{transform:rotate(140deg) scale(.88)}100%{transform:rotate(360deg) scale(1)}}
/* date and time pickers */
.m-dp{width:360px;background:var(--m-s3);border-radius:28px;padding:16px 12px 8px;box-sizing:border-box}
.m-dp .grid{display:grid;grid-template-columns:repeat(7,48px);justify-content:center;row-gap:2px}
.m-dp .grid>*{width:48px;height:48px;display:flex;align-items:center;justify-content:center;font:400 14px/20px ${F.ui};color:var(--m-on);position:relative}
.m-dp .grid>.wd{font-weight:500;color:var(--m-on);height:40px}
.m-dp .grid>.on::before{content:"";position:absolute;inset:4px;border-radius:50%;background:var(--m-p)}
.m-dp .grid>.on span{position:relative;color:var(--m-onp);font-weight:600}
.m-dp .grid>.today::before{content:"";position:absolute;inset:4px;border-radius:50%;box-shadow:inset 0 0 0 1px var(--m-p)}
.m-dp .grid>.today span{position:relative;color:var(--m-tt)}
.m-tp{width:328px;background:var(--m-s3);border-radius:28px;padding:24px;box-sizing:border-box}
.m-tp .hm{display:flex;align-items:center;gap:6px;justify-content:center}
.m-tp .hm span.box{width:96px;height:80px;border-radius:8px;display:flex;align-items:center;justify-content:center;font:400 52px/64px ${F.ui};background:var(--m-s4)}
.m-tp .hm span.box.on{background:var(--m-pc);color:var(--m-onpc)}
.m-tp .ampm{display:flex;flex-direction:column;border-radius:8px;box-shadow:inset 0 0 0 1px var(--m-ol);overflow:hidden;margin-inline-start:8px}
.m-tp .ampm>*{width:52px;height:40px;display:flex;align-items:center;justify-content:center;font:600 14px ${F.ui};color:var(--m-onv)}
.m-tp .ampm>.on{background:var(--m-tc);color:var(--m-ontc)}
/* cards */
/* Lumen cards: white on the grouped grey canvas with a soft shadow (Compose: Card(containerColor = card, elevation 1 dp)) */
.m-card{background:var(--m-cd);border-radius:20px;position:relative;overflow:hidden;box-shadow:var(--m-cardsh)}
.m-card.out{background:var(--m-s);box-shadow:inset 0 0 0 1px var(--m-olv)}
.m-card.hero{border-radius:28px}
.m-banner{display:flex;align-items:center;gap:14px;min-height:52px;padding:0 18px;border-radius:12px;background:var(--m-pc);color:var(--m-onpc);font:400 15px/20px ${F.ui};position:relative;overflow:hidden}
/* frames */
.m-frame{position:absolute;overflow:hidden;background:var(--m-s);color:var(--m-on);border-radius:20px;box-shadow:0 0 0 1px rgba(0,0,0,.10),0 24px 50px -28px rgba(10,14,30,.45)}
.m-sbar{display:flex;align-items:center;justify-content:space-between;height:32px;padding:0 20px;font:500 14px/20px ${F.ui};color:var(--m-on)}
.m-sbar .ic{display:flex;gap:4px;align-items:center}
.m-gh{position:absolute;left:50%;bottom:8px;width:108px;margin-left:-54px;height:4px;border-radius:2px;background:var(--m-on);opacity:.5}
/* pen tray inside an M3 floating toolbar (same behaviour as Apple) */
.m-tray{display:flex;align-items:stretch;height:68px;padding:0 8px 0 4px;border-radius:34px;background:var(--m-s3);box-shadow:0 1px 3px rgba(0,0,0,.16),0 12px 30px -10px rgba(10,14,30,.35);overflow:hidden;box-sizing:border-box;transition:all 260ms ${SP}}
.m-tray .grip{width:20px;display:flex;align-items:center;justify-content:center;flex:none}.m-tray .grip i{width:4px;height:24px;border-radius:2px;background:var(--m-ol);opacity:.6}
.an .m-tray .fig{width:44px;display:flex;justify-content:center;align-items:flex-start;flex:none;filter:drop-shadow(0 2px 3px rgba(10,14,30,.16))}
.m-tray .fig>span{display:block;transform:translateY(14px);transition:transform 220ms ${SP}}.m-tray .fig.on>span{transform:translateY(3px)}
.m-tray .sep{width:1px;align-self:center;height:28px;background:var(--m-olv);margin:0 6px;flex:none}
.an .m-tray .tb{width:44px;display:flex;align-items:center;justify-content:center;color:var(--m-onv);flex:none}
.an .m-tray .tb.on{color:var(--m-onsc)}.m-tray .tb.on .m-ms{background:var(--m-sc);border-radius:12px;padding:6px;box-sizing:content-box}
.an .m-tray .sw{width:34px;display:flex;align-items:center;justify-content:center;flex:none}.m-tray .sw i{width:24px;height:24px;border-radius:50%;display:block;box-shadow:inset 0 0 0 1px rgba(0,0,0,.14)}
.m-tray .sw.on i{box-shadow:0 0 0 2px var(--m-s3),0 0 0 4px var(--m-on)}
.m-tray .wheel i{background:conic-gradient(#FF4D4D,#FFC23D,#3BD16F,#3DB7FF,#7B5CFF,#FF4DC4,#FF4D4D)}
.m-tray.v{flex-direction:column;width:68px;height:auto;padding:4px 0 8px}
.m-tray.v .grip{height:20px;width:auto}.m-tray.v .grip i{width:24px;height:4px}
.m-tray.v .fig{width:68px;height:44px;align-items:center;justify-content:flex-start;overflow:hidden}
.m-tray.v .fig>span{transform:rotate(90deg) translateY(-2px)}.m-tray.v .fig.on>span{transform:rotate(90deg) translateY(-12px)}
.m-tray.v.end .fig{justify-content:flex-end}
.m-tray.v.end .fig>span{transform:rotate(-90deg) translateY(-2px)}.m-tray.v.end .fig.on>span{transform:rotate(-90deg) translateY(-12px)}
.m-tray.v .sep{width:28px;height:1px;margin:6px auto}
.m-tray.v .tb,.m-tray.v .sw{width:68px;height:40px}
.m-tray.top .fig{align-items:flex-end}.m-tray.top .fig>span{transform:rotate(180deg) translateY(14px)}.m-tray.top .fig.on>span{transform:rotate(180deg) translateY(3px)}
.an .m-mini{width:64px;height:64px;border-radius:20px;background:var(--m-s3);box-shadow:0 1px 3px rgba(0,0,0,.16),0 10px 24px -10px rgba(10,14,30,.35);display:flex;align-items:center;justify-content:center;position:relative;overflow:hidden}
.m-mini .dot{position:absolute;inset-inline-end:10px;bottom:10px;width:14px;height:14px;border-radius:50%;box-shadow:0 0 0 2px var(--m-s3)}
/* draggable pen tray: the wrapper sits on the tray centre and snaps between dock anchors (quick token, spatialFast stand-in) */
.m-trayd{position:absolute;z-index:30;transform:translate(-50%,-50%);transition:left 180ms ${SP},top 180ms ${SP}}
.m-trayd.drag{transition:none;z-index:32}
/* Phone: the full tray fits a 412 dp width with 12 dp to spare on each side. */
.an .m-tray.ph:not(.v) .fig{width:38px}.an .m-tray.ph:not(.v) .sw{width:30px}.an .m-tray.ph:not(.v) .tb{width:40px}.m-trayd .m-tray.ph:not(.v) .grip{width:24px}
.m-trayd.drag .m-tray{box-shadow:0 2px 6px rgba(0,0,0,.18),0 22px 44px -12px rgba(10,14,30,.45)}
.m-trayd .grip{cursor:grab;touch-action:none}.m-trayd.drag .grip{cursor:grabbing}
.m-trayd .m-tray.v .grip{height:28px}.m-trayd .m-tray:not(.v) .grip{width:28px}
.m-trayd.turned .m-tray{animation:m-turn 420ms ${SP} backwards}
.m-trayd.turned .m-tray.v{animation-name:m-turnv}
@keyframes m-turn{from{transform:rotate(90deg) scale(.82);opacity:.35}}
@keyframes m-turnv{from{transform:rotate(-90deg) scale(.82);opacity:.35}}
.m-trayg{position:absolute;inset:0;z-index:29;pointer-events:none}
.m-trayg i{position:absolute;border-radius:3px;background:var(--m-p);opacity:.16;transition:opacity 120ms}
.m-trayg .g-bottom{left:28%;right:28%;bottom:calc(var(--gb,20px) - 10px);height:6px}.m-trayg .g-top{left:28%;right:28%;top:calc(var(--gt,104px) - 12px);height:6px}
.m-trayg .g-left{top:32%;bottom:28%;left:3px;width:6px}.m-trayg .g-right{top:32%;bottom:28%;right:3px;width:6px}
.m-trayg.near-bottom .g-bottom,.m-trayg.near-top .g-top,.m-trayg.near-left .g-left,.m-trayg.near-right .g-right{opacity:.7}
.an[data-eink=on] .m-trayg i{background:#000}
/* motion on mount */
.m-a-rise{animation:m-rise 420ms ${E} backwards}.m-a-pop{animation:m-pop 300ms ${SP} backwards}.m-a-fade{animation:m-fade 200ms linear backwards}
@keyframes m-rise{from{transform:translateY(40px);opacity:0}}@keyframes m-pop{from{transform:scale(.85);opacity:0}}@keyframes m-fade{from{opacity:0}}
.an[data-motion=reduced] [class*=m-a-]{animation:m-fade 150ms linear backwards!important}
.an[data-motion=reduced] *{transition-property:opacity,background-color,color!important;transition-duration:150ms!important}
.an[data-motion=reduced] .m-wave .w,.an[data-motion=reduced] .m-spin,.an[data-motion=reduced] .m-morph{animation:none}
/* e-ink: greyscale, no glow, no shadow, no motion, 56 dp targets */
.an[data-eink=on] *,.an[data-eink=on] *::before,.an[data-eink=on] *::after{animation:none!important;transition:none!important}
.an[data-eink=on] .glow::before,.an[data-eink=on] .glow::after{display:none}
.lm.an[data-eink=on],.an.m-frame[data-eink=on]{filter:grayscale(1)}
.an[data-eink=on] .m-chip.on{background:#000;color:#fff}
.an[data-eink=on] .m-tray,.an[data-eink=on] .m-menu,.an[data-eink=on] .m-dlg,.an[data-eink=on] .m-bs,.an[data-eink=on] .m-fab,.an[data-eink=on] .m-rtip,.an[data-eink=on] .m-snack{box-shadow:0 0 0 1.5px #000!important}
.an[data-eink=on] .m-nbi.on i,.an[data-eink=on] .m-ri.on i,.an[data-eink=on] .m-di.on{background:#000;color:#fff}
.an[data-eink=on] .m-di.on .lab,.an[data-eink=on] .m-di.on .m-ms,.an[data-eink=on] .m-di.on .n{color:#fff}
.an[data-eink=on] .m-li{box-shadow:inset 0 0 0 1px #7A7A7A}
.an[data-contrast=more] .glow::before,.an[data-contrast=more] .glow::after{display:none}
/* design-system board chrome */
.ds{position:absolute;inset:0;background:var(--m-s2);overflow:hidden}
.ds-h{margin-bottom:8px}
.ds-h .kick{font:600 13px/18px ${F.ui};letter-spacing:.6px;text-transform:uppercase;color:var(--m-tt)}
.an[lang=ar] .ds-h .kick{letter-spacing:0;text-transform:none}
.ds-h h1{font:700 40px/48px ${F.ui};margin:6px 0 0;letter-spacing:-.3px}
.ds-h p{font:400 17px/26px ${F.ui};color:var(--m-onv);margin:8px 0 0;max-width:1020px}
.ds-sec{font:700 22px/28px ${F.ui};margin:0 0 4px}
.ds-cap{font:400 14px/20px ${F.ui};color:var(--m-onv);margin:0 0 16px}
.ds-card{background:var(--m-s);border-radius:28px;padding:28px 32px;box-sizing:border-box;box-shadow:0 0 0 1px color-mix(in srgb,var(--m-olv) 70%,transparent)}
.ds-lab{font:600 12px/16px ${F.ui};color:var(--m-onv);margin-top:8px;text-align:center}
.ds-note{font:400 14px/21px ${F.ui};color:var(--m-onv)}.ds-note b{color:var(--m-on);font-weight:600}
.ds-tw{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
.ds-ul{margin:8px 0 0;padding-inline-start:20px;font:400 15px/23px ${F.ui};color:var(--m-onv)}.ds-ul li{margin:0 0 6px}.ds-ul b{color:var(--m-on);font-weight:600}
.ds-tbl{width:100%;border-collapse:collapse;font:400 14px/20px ${F.ui}}
.ds-tbl th{font:600 12px/16px ${F.ui};color:var(--m-onv);text-align:start;padding:8px 12px;border-bottom:1px solid var(--m-olv)}
.ds-tbl td{padding:10px 12px;border-bottom:1px solid color-mix(in srgb,var(--m-olv) 55%,transparent);vertical-align:top}
/* Ellipsis on a Latin title inside an Arabic layout: [data-lt] (page.js) marks an element that holds only that title. */
.lm[dir=rtl] :is(.sc-ell,.m-tab .tt b,.m-tab .tt span,.sc-sbar .tt>*,.sy-rt b,.rd-pk-row b,.rd-pk-name b,.rd-sh-prev b,.sd-cap span,.kn-tools .m-chip span,.m-search .ph)[data-lt]{direction:ltr;text-align:right}
/* plaintext only in LTR: in Arabic every text hole is already an isolate, so a plaintext paragraph would find no
   strong character and fall back to left to right (bold lead terms then jump to the wrong end). */
.lm:not([dir=rtl]) :is(.ds-note,.ds-cap,.ds-ul li,.ds-tbl td,.ds-tbl th,.ds-h p,.ds-lab){unicode-bidi:plaintext}
.ds-mono{font:500 12.5px/18px ui-monospace,'Roboto Mono',monospace;color:var(--m-onv)}
.ds-sw{border-radius:16px;height:84px;padding:10px 12px;box-sizing:border-box;display:flex;flex-direction:column;justify-content:space-between;font:600 12px/16px ${F.ui};box-shadow:inset 0 0 0 1px color-mix(in srgb,var(--m-olv) 60%,transparent)}
.ds-sw span{font:500 11px/14px ui-monospace,monospace;opacity:.85}
`;
}

module.exports = { css, MAP };
