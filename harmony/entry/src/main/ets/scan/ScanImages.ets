// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { adaptiveThreshold, cropSize, fitSize, homography, isWhole, mapPoint, ScanPage, ScanPoint } from './ScanModel';

/** Saved pages: about 200 dpi on a letter page. */
export const SAVE_MAX = 2200;
/** The page in the review. */
export const PREVIEW_MAX = 1200;

/** The picture's pixel size, read from its header. */
export async function pictureSize(uri: string): Promise<number[]> {
  const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    const source = image.createImageSource(file.fd);
    const info = await source.getImageInfo();
    source.release();
    return [info.size.width, info.size.height];
  } finally {
    fs.closeSync(file);
  }
}

/** The picture as RGBA, at most [maxSide] long. */
async function decode(uri: string, maxSide: number): Promise<image.PixelMap> {
  const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    const source = image.createImageSource(file.fd);
    const info = await source.getImageInfo();
    const size = fitSize(info.size.width, info.size.height, maxSide);
    const options: image.DecodingOptions = {
      desiredSize: { width: size[0], height: size[1] },
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
      editable: true
    };
    const pixels = await source.createPixelMap(options);
    source.release();
    return pixels;
  } finally {
    fs.closeSync(file);
  }
}

/**
 * The page as it will be saved: straightened from its crop (perspective correction), turned and
 * filtered, at most [maxSide] long.
 */
export async function renderPage(page: ScanPage, maxSide: number): Promise<image.PixelMap> {
  const photo = await decode(page.uri, Math.round(maxSide * 1.5));
  const info = photo.getImageInfoSync();
  const pw = info.size.width;
  const ph = info.size.height;
  let out: image.PixelMap = photo;
  if (!isWhole(page.quad) || Math.max(pw, ph) > maxSide) {
    const full = cropSize(page.quad, pw, ph, 0);
    const size = fitSize(full[0], full[1], maxSide);
    const w = size[0];
    const h = size[1];
    const src = new Uint8Array(pw * ph * 4);
    photo.readPixelsToBufferSync(src.buffer);
    const dst = new Uint8Array(w * h * 4);
    const hm = homography(w, h, page.quad.map((q: ScanPoint): number[] => [q.x * pw, q.y * ph]));
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const p = mapPoint(hm, x + 0.5, y + 0.5);
        const sx = Math.min(pw - 1, Math.max(0, Math.floor(p[0])));
        const sy = Math.min(ph - 1, Math.max(0, Math.floor(p[1])));
        const si = (sy * pw + sx) * 4;
        const di = (y * w + x) * 4;
        dst[di] = src[si];
        dst[di + 1] = src[si + 1];
        dst[di + 2] = src[si + 2];
        dst[di + 3] = 255;
      }
    }
    photo.release();
    out = await image.createPixelMap(dst.buffer, {
      size: { width: w, height: h },
      srcPixelFormat: image.PixelMapFormat.RGBA_8888,
      pixelFormat: image.PixelMapFormat.RGBA_8888,
      editable: true
    });
  }
  if (page.rotation % 360 !== 0) {
    await out.rotate(page.rotation);
  }
  if (page.filter !== 'original') {
    const oi = out.getImageInfoSync();
    const w = oi.size.width;
    const h = oi.size.height;
    const px = new Uint8Array(w * h * 4);
    out.readPixelsToBufferSync(px.buffer);
    const gray = grayOf(px, w * h);
    const values = page.filter === 'bw' ? adaptiveThreshold(gray, w, h) : gray;
    for (let i = 0; i < w * h; i++) {
      px[i * 4] = values[i];
      px[i * 4 + 1] = values[i];
      px[i * 4 + 2] = values[i];
    }
    out.writeBufferToPixelsSync(px.buffer);
  }
  return out;
}

function grayOf(rgba: Uint8Array, n: number): Uint8Array {
  const g = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    g[i] = Math.round((rgba[i * 4] * 299 + rgba[i * 4 + 1] * 587 + rgba[i * 4 + 2] * 114) / 1000);
  }
  return g;
}

/** The picture as 8-bit grey, row by row, for text recognition. */
export function grayPixels(pixels: image.PixelMap): Uint8Array {
  const info = pixels.getImageInfoSync();
  const n = info.size.width * info.size.height;
  const px = new Uint8Array(n * 4);
  pixels.readPixelsToBufferSync(px.buffer);
  return grayOf(px, n);
}

export async function jpegOf(pixels: image.PixelMap): Promise<Uint8Array> {
  const packer = image.createImagePacker();
  try {
    const packed = await packer.packing(pixels, { format: 'image/jpeg', quality: 85 });
    return new Uint8Array(packed);
  } finally {
    packer.release();
  }
}
