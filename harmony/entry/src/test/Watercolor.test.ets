// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Affine, InkPoint, StrokeStyle, StrokeView, WatercolorPaint } from 'libinkstead_ohos.so';
import { CommitOptions, StrokeViewM4 } from '../main/ets/canvas/CanvasApi';
import { watercolorTile, watercolorWetnessSteps } from '../main/ets/canvas/CanvasBridge';
import { CanvasInput, InkHost } from '../main/ets/canvas/CanvasInput';
import { CanvasSession } from '../main/ets/canvas/CanvasSession';
import { keepOnePerStroke, referenceBlur, watercolorDensity, watercolorKey } from '../main/ets/canvas/CanvasRenderer';
import { ALL_PENS, ToolSettings } from '../main/ets/canvas/ToolSettings';
import {
  applyTexture,
  MAX_STAMPS,
  paintColor,
  paintOf,
  stamps,
  textureFactor,
  TILE_CELL_PT,
  TILE_SIZE,
  tileAt,
  tileLocal,
  WATERCOLOR_WET_OPACITY,
  wetnessStep
} from '../main/ets/canvas/Watercolor';
import {
  ART_PENS,
  DEFAULT_PEN_WIDTHS,
  penIndex,
  PEN_TOOLS,
  WATERCOLOR_FACTOR,
  widthFactor,
  widthStep
} from '../main/ets/editor/PenState';
import { StubLibrary } from '../main/ets/core/StubCore';

// The watercolor brush (PEN-34) on HarmonyOS: the app's port of the core's paint and paper tile,
// pinned to the core's reference values, the texture and blur math of the renderer, and the brush
// in the pens with its wetness and texture on the stroke. The render itself is compared with the
// core's reference image on a device (the local tests have no canvas).

const MM_PT = 72 / 25.4;

function pt(x: number, y: number, t: number): InkPoint {
  return { x: x, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: t };
}

/** A filled outline like a brush stroke along y from x 20 to 140, `w` wide. */
function band(y: number, w: number): number[] {
  const out: number[] = [];
  for (let x = 20; x <= 140; x += 4) {
    out.push(x, y - w / 2);
  }
  for (let x = 140; x >= 20; x -= 4) {
    out.push(x, y + w / 2);
  }
  return out;
}

function inside(x: number, y: number, poly: number[]): boolean {
  let hit = false;
  const n = poly.length / 2;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const yi = poly[i * 2 + 1];
    const yj = poly[j * 2 + 1];
    if ((yi > y) !== (yj > y) &&
      x < (poly[j * 2] - poly[i * 2]) * (y - yi) / (yj - yi) + poly[i * 2]) {
      hit = !hit;
    }
  }
  return hit;
}

/** Only the M4 session: every stroke goes through the stub page's commit. */
class SessionHost implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession;

  constructor(canvas: CanvasSession) {
    this.canvas = canvas;
  }

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined {
    return undefined;
  }

  erase(path: InkPoint[], radius: number, partial: boolean): void {
  }

  selectLasso(polygon: number[]): string[] {
    return [];
  }

  transform(ids: string[], m: Affine): string[] {
    return [];
  }

  deleteStrokes(ids: string[]): void {
  }
}

export default function watercolorTest() {
  describe('Watercolor', () => {
    it('thePaperTileHasTheCoresReferenceValuesAndRepeats', 0, () => {
      const t = tileLocal();
      expect(t.length).assertEqual(TILE_SIZE * TILE_SIZE);
      // watercolor::tests REFERENCE_TILE: t[0], t[1], t[64], t[4095], t[2080].
      expect([t[0], t[1], t[64], t[4095], t[2080]].join(',')).assertEqual('123,117,78,81,46');
      let sum = 0;
      t.forEach((v: number) => {
        sum += v;
      });
      expect(sum / t.length > 100 && sum / t.length < 156).assertTrue();
      const span = TILE_SIZE * TILE_CELL_PT;
      expect(tileAt(t, 10, 20, TILE_CELL_PT)).assertEqual(tileAt(t, 10 + span, 20 - span, TILE_CELL_PT));
      // Without the core the bridge hands out the same tile.
      expect(watercolorTile().join(',')).assertEqual(t.join(','));
      expect(watercolorWetnessSteps().join(',')).assertEqual('0,0.5,1');
    });

    it('wetterPaintIsPalerRunsFurtherAndHasADarkerRim', 0, () => {
      const o = band(50, 24);
      const dry: WatercolorPaint = paintOf('#286EC8FF', 24, 0, true, 1, 's-a', o, false, false);
      const wet: WatercolorPaint = paintOf('#286EC8FF', 24, 1, true, 1, 's-a', o, false, false);
      expect(wet.bodyAlpha < dry.bodyAlpha).assertTrue();
      expect(wet.bleedPt > dry.bleedPt).assertTrue();
      expect(wet.edgeAlpha > dry.edgeAlpha).assertTrue();
      expect(dry.bodyAlpha).assertClose(0.42, 1e-9);
      expect(dry.edgeWidthPt).assertClose(2.4, 1e-9);
      expect(dry.textureStrength).assertEqual(0.35);
      expect(paintOf('#286EC8FF', 24, 0.5, false, 1, 's-a', o, false, false).textureStrength).assertEqual(0);
    });

    it('eInkIsAFlatTintAndADarkPageLightensThePaint', 0, () => {
      const o = band(50, 24);
      const e = paintOf('#286EC8FF', 24, 0.8, true, 1, 's-a', o, false, true);
      expect(e.edgeAlpha + e.bleedPt + e.textureStrength + e.stamps.length).assertEqual(0);
      expect(e.bodyAlpha).assertClose(0.45, 1e-9);
      // watercolor::tests e_ink_and_dark_pages.
      expect(paintOf('#286EC8FF', 24, 0.8, true, 1, 's-a', o, true, false).color).assertEqual('#89AFE1FF');
      expect(paintColor('#000000', true)).assertEqual('#737373FF');
      expect(paintColor('#286EC8FF', false)).assertEqual('#286EC8FF');
    });

    it('theSameStrokeHasTheSamePoolsInsideIt', 0, () => {
      const o = band(50, 24);
      const a = stamps('s-a', o, 24, 0.5, 1);
      const b = stamps('s-a', o, 24, 0.5, 1);
      expect(a.join(',')).assertEqual(b.join(','));
      expect(a.length % 4).assertEqual(0);
      expect(a.length / 4 >= 1 && a.length / 4 <= MAX_STAMPS).assertTrue();
      for (let i = 0; i + 3 < a.length; i += 4) {
        expect(inside(a[i], a[i + 1], o)).assertTrue();
        expect(a[i + 2] >= 24 * 0.15 - 1e-3 && a[i + 2] <= 24 * 0.4 + 1e-3).assertTrue();
        expect(a[i + 3] > 0 && a[i + 3] < 0.1).assertTrue();
      }
      expect(stamps('s-b', o, 24, 0.5, 1).join(',') === a.join(',')).assertFalse();
      expect(stamps('s-a', [0, 0, 1, 1], 24, 0.5, 1).length).assertEqual(0);
    });

    it('theTextureScalesEachPixelsAlphaByThePaperUnderIt', 0, () => {
      const tile = tileLocal();
      // Two pixels per pt, a 4 by 2 image from page point (0, 0).
      const rgba = new Uint8ClampedArray(4 * 2 * 4);
      for (let i = 0; i < 8; i++) {
        rgba[i * 4] = 40;
        rgba[i * 4 + 3] = i === 5 ? 0 : 100;
      }
      applyTexture(rgba, 4, 2, 0, 0, 2, 0.35, tile, TILE_CELL_PT);
      // Pixel (1, 0) has its center at page point (0.75, 0.25): tile cell (1, 0).
      expect(rgba[1 * 4 + 3]).assertEqual(Math.round(100 * textureFactor(0.35, tile[1] / 255)));
      expect(rgba[0 * 4 + 3]).assertEqual(Math.round(100 * textureFactor(0.35, tile[0] / 255)));
      expect(rgba[5 * 4 + 3]).assertEqual(0);
      expect(rgba[0]).assertEqual(40);
      const plain = new Uint8ClampedArray([1, 2, 3, 77]);
      applyTexture(plain, 1, 1, 0, 0, 1, 0, tile, TILE_CELL_PT);
      expect(plain[3]).assertEqual(77);
      expect(textureFactor(0.35, 0)).assertClose(0.65, 1e-9);
      expect(textureFactor(0.35, 1)).assertClose(1.35, 1e-9);
    });

    it('theRenderersBlurAndSizeFollowTheReference', 0, () => {
      // Three box blurs of radius round(sigma * √3): a spread of √(r (r + 1)).
      expect(referenceBlur(0.3)).assertEqual(0);
      expect(referenceBlur(2)).assertClose(Math.sqrt(12), 1e-9);
      expect(watercolorDensity(1, 3)).assertEqual(4);
      expect(watercolorDensity(0.5, 2)).assertEqual(1);
      expect(watercolorDensity(10, 3)).assertEqual(8);
      const s: StrokeViewM4 = {
        id: 's-1', style: { tool: 'ballpoint', color: '#286EC8FF', width: 20 },
        bbox: { x: 10, y: 10, width: 50, height: 20 }, outline: band(20, 20), opacity: 0.36, layer: 'main', z: 'a0',
        shape: null, fillOutline: [], fillColor: null, pattern: null, mirrorOf: null, group: null
      };
      const moved: StrokeViewM4 = {
        id: 's-1', style: s.style, bbox: { x: 40, y: 10, width: 50, height: 20 }, outline: s.outline,
        opacity: 0.36, layer: 'main', z: 'a0', shape: null, fillOutline: [], fillColor: null, pattern: null,
        mirrorOf: null, group: null
      };
      expect(watercolorKey(s, 2, 'light') === watercolorKey(moved, 2, 'light')).assertFalse();
      expect(watercolorKey(s, 2, 'light') === watercolorKey(s, 2, 'dark')).assertFalse();
      expect(watercolorKey(s, 2, 'light').startsWith('s-1|')).assertTrue();
    });

    it('watercolorIsABrushOfFourteenMillimetres', 0, () => {
      expect(PEN_TOOLS.indexOf('watercolor') >= 0 && ART_PENS.indexOf('watercolor') >= 0 &&
        ALL_PENS.indexOf('watercolor') >= 0).assertTrue();
      const w = DEFAULT_PEN_WIDTHS[penIndex('watercolor')];
      expect(Math.round(w / MM_PT)).assertEqual(14);
      expect(widthFactor('watercolor')).assertEqual(WATERCOLOR_FACTOR);
      expect(widthStep('watercolor', w)).assertEqual(3);
      expect(widthStep('ballpoint', 2.2)).assertEqual(1);
      expect(wetnessStep(0.5, [0, 0.5, 1])).assertEqual(1);
      expect(wetnessStep(0.9, [0, 0.5, 1])).assertEqual(2);
    });

    it('aStrokeCarriesItsWetnessAndTextureToThePaint', 0, () => {
      const library = new StubLibrary();
      const book = library.openNotebook(library.createNotebook('Paint').id);
      const summary = book.pages()[0];
      const page = book.openPage(summary.id);
      const session = new CanvasSession();
      session.attachBook(book);
      session.attachPage(page, summary);
      const host: CanvasInput = new CanvasInput(new SessionHost(session), new ToolSettings());
      host.settings.watercolorWetness = 1;
      host.settings.watercolorTexture = false;
      host.tool = 'watercolor';
      host.width = 40;
      host.color = '#286EC8FF';
      host.down(pt(50, 50, 0), 1000);
      for (let i = 1; i <= 10; i++) {
        host.move(pt(50 + i * 10, 52, i * 10), 1000 + i * 10);
      }
      expect(host.style.wetness).assertEqual(1);
      expect(host.style.texture).assertFalse();
      host.up(1200);
      const strokes: StrokeView[] = page.strokes();
      expect(strokes.length).assertEqual(1);
      expect(strokes[0].opacity).assertClose(WATERCOLOR_WET_OPACITY, 1e-9);
      const paint = session.watercolorPaint(strokes[0].id, false, false);
      expect(paint === undefined).assertFalse();
      expect(paint?.textureStrength).assertEqual(0);
      expect(paint?.bodyAlpha ?? 0).assertClose(0.30, 1e-9);
      // A ballpoint stroke has no watercolor paint.
      const opts: CommitOptions = { scribble: false, mirror: null, ruler: null };
      const r = session.commit({ tool: 'ballpoint', color: '#000000FF', width: 2, lineStyle: 'solid', opacity: 1,
        nibAngle: 30, ratio: 6, fill: null, heads: 'none', pattern: '' }, [pt(10, 10, 0), pt(40, 20, 10)], opts);
      expect(session.watercolorPaint(r?.change.added[0].id ?? '', false, false)).assertUndefined();
    });

    // A moved or scaled stroke gets a new image: the old one leaves the cache, so it doesn't grow.
    it('keepsOneImagePerStroke', 0, () => {
      const cache = new Map<string, number>();
      keepOnePerStroke(cache, 's-1|#286EC8FF|0,0,100,40|2|page', 1);
      keepOnePerStroke(cache, 's-2|#286EC8FF|0,0,100,40|2|page', 2);
      keepOnePerStroke(cache, 's-1|#286EC8FF|50,0,100,40|2|page', 3);
      keepOnePerStroke(cache, 's-1|#286EC8FF|50,0,200,80|2|page', 4);
      expect(cache.size).assertEqual(2);
      expect(cache.get('s-1|#286EC8FF|50,0,200,80|2|page')).assertEqual(4);
      expect(cache.get('s-2|#286EC8FF|0,0,100,40|2|page')).assertEqual(2);
    });
  });
}
