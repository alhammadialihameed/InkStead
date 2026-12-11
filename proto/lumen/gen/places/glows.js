// SPDX-License-Identifier: GPL-3.0-or-later
// The Lumen glow family (owner round 3): one blue light, a different gesture per place.
// The owner asked for creativity instead of pasting the Study card glow everywhere, in the spirit of
// the First run aura. Each motif says something about its screen:
//   lamp   - Today "Continue": a reading lamp falls on the card, and an ember marks where you stopped.
//   pulse  - Sync: light ripples out from the synced check, three devices orbit it.
//   aurora - Inkstead AI: tint and violet drift past each other, small sparks twinkle. Violet is only
//            ever used for AI and the welcome headline, so it reads as "AI" without a label doing it.
// All motifs sit behind content in the card's own stacking context, never behind reading or ink,
// stop moving with Reduce Motion and disappear with Increase Contrast.
'use strict';

const layer = (kind, inner, style = '') => `<div class="gl gl-${kind}"${style ? ` style="${style}"` : ''} aria-hidden="true">${inner}</div>`;

const M = {
  lamp: (v = 32) => layer('lamp', `<i class="b1"></i><i class="b2"></i><i class="trk" style="--v:${v}%"><b></b></i><i class="emb" style="--v:${v}%"></i>`),
  pulse: (cx = '86%', cy = '50%') => layer('pulse', '<i class="o"></i><i class="r r1"></i><i class="r r2"></i><i class="r r3"></i><i class="orb"><b class="d1"></b><b class="d2"></b><b class="d3"></b></i>', `--cx:${cx};--cy:${cy}`),
  aurora: () => layer('aurora', '<i class="a1"></i><i class="a2"></i><i class="rb"></i><i class="sp s1"></i><i class="sp s2"></i><i class="sp s3"></i>'),
};

const tint = (p) => `color-mix(in srgb,var(--tint) ${p}%,transparent)`;
const vio = (p) => `color-mix(in srgb,var(--gl-violet) ${p}%,transparent)`;

const CSS = `
:root,[data-theme=light]{--gl-violet:#5B3FD6}
[data-theme=dark]{--gl-violet:#8C6CFF}
.gl-host{position:relative;isolation:isolate;overflow:hidden}
.gl{position:absolute;inset:0;pointer-events:none;z-index:-1;overflow:hidden;border-radius:inherit}
.gl>i{position:absolute;display:block}

/* lamp: a warm cone from the top left, plus an ember on a hairline track at the card's foot */
.gl-lamp .b1{left:-22%;top:-70%;width:78%;height:230%;border-radius:50%;background:radial-gradient(closest-side,${tint(34)},${tint(13)} 55%,transparent);transform-origin:30% 10%;animation:gl-sway 9s ease-in-out infinite alternate}
.gl-lamp .b2{inset:0;background:conic-gradient(from 112deg at -4% -30%,transparent 0deg,${tint(20)} 16deg,${tint(8)} 30deg,transparent 46deg);-webkit-mask-image:radial-gradient(farthest-corner at 0 0,#000 15%,transparent 80%);mask-image:radial-gradient(farthest-corner at 0 0,#000 15%,transparent 80%);animation:gl-sway 9s ease-in-out infinite alternate}
.gl-lamp .trk{left:0;right:0;bottom:0;height:3px;background:${tint(12)}}
.gl-lamp .trk>b{display:block;height:100%;width:var(--v);background:linear-gradient(90deg,${tint(10)},var(--tint))}
.gl-lamp .emb{left:var(--v);bottom:-60px;width:200px;height:120px;margin-left:-100px;border-radius:50%;background:radial-gradient(closest-side,${tint(55)},${tint(18)} 50%,transparent);animation:gl-ember 3.6s ease-in-out infinite}
[data-theme=dark] .gl-lamp .b1{background:radial-gradient(closest-side,${tint(40)},${tint(15)} 55%,transparent)}

/* pulse: centred on --cx/--cy (set on the host) */
.gl-pulse{--cx:86%;--cy:50%}
.gl-pulse .o{left:var(--cx);top:var(--cy);width:460px;height:460px;margin:-230px 0 0 -230px;border-radius:50%;background:radial-gradient(closest-side,${tint(32)},${tint(12)} 50%,transparent)}
.gl-pulse .r{left:var(--cx);top:var(--cy);width:300px;height:300px;margin:-150px 0 0 -150px;border-radius:50%;border:1.5px solid ${tint(34)};animation:gl-ripple 4.5s cubic-bezier(.2,.6,.3,1) infinite;opacity:0}
.gl-pulse .r2{animation-delay:-1.5s}.gl-pulse .r3{animation-delay:-3s}
.gl-pulse .orb{left:var(--cx);top:var(--cy);width:170px;height:170px;margin:-85px 0 0 -85px;border-radius:50%;border:1px dashed ${tint(26)};animation:gl-spin 48s linear infinite}
.gl-pulse .orb>b{position:absolute;width:8px;height:8px;margin:-4px 0 0 -4px;border-radius:50%;background:var(--tint);box-shadow:0 0 10px 3px ${tint(45)}}
.gl-pulse .d1{left:50%;top:0}.gl-pulse .d2{left:93.3%;top:75%}.gl-pulse .d3{left:6.7%;top:75%}
[data-theme=dark] .gl-pulse .o{background:radial-gradient(closest-side,${tint(38)},${tint(14)} 50%,transparent)}

/* aurora: two lights in tint and violet that trade places, a soft ribbon and three sparks */
.gl-aurora .a1{left:-14%;top:-90%;width:72%;height:240%;border-radius:50%;background:radial-gradient(closest-side,${tint(34)},${tint(10)} 60%,transparent);animation:gl-float1 13s ease-in-out infinite alternate}
.gl-aurora .a2{right:-16%;top:-60%;width:62%;height:210%;border-radius:50%;background:radial-gradient(closest-side,${vio(30)},${vio(9)} 60%,transparent);animation:gl-float2 15s ease-in-out infinite alternate}
.gl-aurora .rb{left:-30%;right:-30%;top:38%;height:46%;background:linear-gradient(100deg,transparent 18%,${tint(16)} 38%,${vio(16)} 58%,transparent 80%);filter:blur(16px);transform:skewY(-9deg);animation:gl-ribbon 11s ease-in-out infinite alternate}
.gl-aurora .sp{width:16px;height:16px;background:var(--gl-violet);clip-path:polygon(50% 0,61% 39%,100% 50%,61% 61%,50% 100%,39% 61%,0 50%,39% 39%);animation:gl-twinkle 3.4s ease-in-out infinite}
.gl-aurora .s1{right:14%;top:52%}.gl-aurora .s2{right:27%;top:30%;width:10px;height:10px;background:var(--tint);animation-delay:-1.1s}.gl-aurora .s3{right:6%;top:76%;width:9px;height:9px;animation-delay:-2.2s}
[data-theme=dark] .gl-aurora .a1{background:radial-gradient(closest-side,${tint(50)},${tint(16)} 60%,transparent)}
[data-theme=dark] .gl-aurora .a2{background:radial-gradient(closest-side,${vio(46)},${vio(14)} 60%,transparent)}
[data-theme=dark] .gl-aurora .rb{background:linear-gradient(100deg,transparent 18%,${tint(24)} 38%,${vio(24)} 58%,transparent 80%)}

@keyframes gl-sway{from{transform:rotate(-3deg)}to{transform:rotate(4deg) translateX(14px)}}
@keyframes gl-ember{0%,100%{opacity:.7;transform:scale(.92)}50%{opacity:1;transform:scale(1.06)}}
@keyframes gl-ripple{0%{transform:scale(.28);opacity:0}18%{opacity:1}100%{transform:scale(1.2);opacity:0}}
@keyframes gl-spin{to{transform:rotate(360deg)}}
@keyframes gl-float1{from{transform:translate(0,0)}to{transform:translate(18%,10%)}}
@keyframes gl-float2{from{transform:translate(0,0)}to{transform:translate(-22%,-6%)}}
@keyframes gl-ribbon{from{transform:skewY(-9deg) translateX(-6%)}to{transform:skewY(-5deg) translateX(8%)}}
@keyframes gl-twinkle{0%,100%{opacity:.2;transform:scale(.6) rotate(0)}50%{opacity:1;transform:scale(1) rotate(45deg)}}
[data-motion=reduced] .gl *{animation:none!important}
@media (prefers-reduced-motion:reduce){.gl *{animation:none!important}}
[data-motion=reduced] .gl-pulse .r1{opacity:.5;transform:scale(.7)}
[data-contrast=more] .gl{display:none}
`;

module.exports = { M, CSS };
