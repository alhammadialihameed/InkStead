// SPDX-License-Identifier: GPL-3.0-or-later

import { unifiedDataChannel, uniformTypeDescriptor } from '@kit.ArkData';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { jArr, Json, jStr, parseJson } from '../canvas/CanvasObjects';

// M9 drag and drop between the two sides of a split view (and other apps): a lasso selection
// travels as its .inkj fragment, with its text and a picture for targets that cannot read the
// fragment. Text and images come in from the note editor, the other pane or another app.

/** The clip type of a lasso selection: the .inkj fragment JSON. */
export const INKJ_TYPE = 'application/x-inkstead-inkj';
/** The same as an application-defined record, for a system that refuses the type above. */
const INKJ_APP_TYPE = 'ApplicationDefined.inkstead-inkj';
/** Image types a drop takes (besides records that are images themselves). */
const IMAGE_TYPES: string[] = ['general.image', 'general.png', 'general.jpeg', 'general.gif', 'general.bmp',
  'general.webp', 'general.heic', 'general.heif', 'general.svg-image'];

/** What a drop brought: a fragment, plain text and image file URIs, any of them empty. */
export class DropContent {
  inkj: string = '';
  text: string = '';
  images: string[] = [];

  isEmpty(): boolean {
    return this.inkj.length === 0 && this.text.length === 0 && this.images.length === 0;
  }
}

/** The page a lasso drag started on, so dropping it back on the same page does nothing. */
export class PaneDrag {
  static sourceId: string = '';
}

/** The text of the text boxes in a fragment, one paragraph each (the plain text of a selection). */
export function fragmentText(fragment: string): string {
  const parts: string[] = [];
  for (const o of jArr(parseJson(fragment), 'objects')) {
    if (o === null || typeof o !== 'object' || Array.isArray(o)) {
      continue;
    }
    const obj = o as Json;
    const md = jStr(obj, 'md', '').trim();
    if (jStr(obj, 'type', '') === 'text' && md.length > 0) {
      parts.push(md);
    }
  }
  return parts.join('\n\n');
}

function isImageType(type: string): boolean {
  return IMAGE_TYPES.indexOf(type) >= 0 || type.startsWith('general.image') ||
    type.startsWith('image/');
}

function inkjRecord(fragment: string): unifiedDataChannel.UnifiedRecord {
  try {
    return new unifiedDataChannel.UnifiedRecord(INKJ_TYPE, fragment);
  } catch (e) {
    const r = new unifiedDataChannel.ApplicationDefinedRecord();
    r.applicationDefinedType = INKJ_APP_TYPE;
    r.rawData = new util.TextEncoder().encodeInto(fragment);
    return r;
  }
}

/**
 * The drag data of a lasso selection: the fragment, its text when it has any, and its SVG
 * picture written to `cacheDir` (an image record) when there is one.
 */
export function selectionDragData(fragment: string, svg: string, cacheDir: string): unifiedDataChannel.UnifiedData {
  const data = new unifiedDataChannel.UnifiedData(inkjRecord(fragment));
  const text = fragmentText(fragment);
  if (text.length > 0) {
    const t = new unifiedDataChannel.PlainText();
    t.textContent = text;
    data.addRecord(t);
  }
  if (svg.length > 0 && cacheDir.length > 0) {
    try {
      const path = `${cacheDir}/selection-${Date.now()}.svg`;
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, svg);
      fs.closeSync(file);
      const img = new unifiedDataChannel.Image();
      img.imageUri = fileUri.getUriFromPath(path);
      data.addRecord(img);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'drag picture failed');
    }
  }
  return data;
}

/**
 * The drag data of an image embedded in a note (M9): a copy of the file in `cacheDir`, as an image
 * record other apps can read, and a page or note on the other side takes as any dropped image.
 */
export function imageDragData(path: string, cacheDir: string): unifiedDataChannel.UnifiedData | undefined {
  try {
    const dir = `${cacheDir}/drag`;
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir);
    }
    const name = path.substring(path.lastIndexOf('/') + 1);
    const copy = `${dir}/${name}`;
    fs.copyFileSync(path, copy);
    const img = new unifiedDataChannel.Image();
    img.imageUri = fileUri.getUriFromPath(copy);
    return new unifiedDataChannel.UnifiedData(img);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'image drag failed');
    return undefined;
  }
}

function recordText(r: unifiedDataChannel.UnifiedRecord): string {
  if (r instanceof unifiedDataChannel.PlainText) {
    const t = (r as unifiedDataChannel.PlainText).textContent;
    if (typeof t === 'string' && t.length > 0) {
      return t;
    }
  }
  try {
    const v = r.getValue();
    return typeof v === 'string' ? v as string : '';
  } catch (e) {
    return '';
  }
}

function recordUri(r: unifiedDataChannel.UnifiedRecord): string {
  if (r instanceof unifiedDataChannel.Image) {
    return (r as unifiedDataChannel.Image).imageUri ?? '';
  }
  if (r instanceof unifiedDataChannel.File) {
    return (r as unifiedDataChannel.File).uri ?? '';
  }
  return '';
}

/** Reads what was dropped. Anything that cannot be read is left out. */
export function readDrop(event: DragEvent): DropContent {
  const out = new DropContent();
  let records: unifiedDataChannel.UnifiedRecord[] = [];
  try {
    records = event.getData().getRecords();
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'drop: no data');
    return out;
  }
  for (const r of records) {
    const type = r.getType();
    if (type === INKJ_TYPE) {
      out.inkj = recordText(r);
    } else if (type === INKJ_APP_TYPE || r instanceof unifiedDataChannel.ApplicationDefinedRecord) {
      const app = r as unifiedDataChannel.ApplicationDefinedRecord;
      if (app.applicationDefinedType === INKJ_APP_TYPE) {
        out.inkj = new util.TextDecoder().decodeToString(app.rawData);
      }
    } else if (type === uniformTypeDescriptor.UniformDataType.PLAIN_TEXT ||
      type === uniformTypeDescriptor.UniformDataType.TEXT || r instanceof unifiedDataChannel.PlainText) {
      if (out.text.length === 0) {
        out.text = recordText(r);
      }
    } else if (r instanceof unifiedDataChannel.Image || isImageType(type)) {
      const uri = recordUri(r);
      if (uri.length > 0) {
        out.images.push(uri);
      }
    }
  }
  return out;
}

/** The drop point in vp inside the component with this id, or undefined when it is not on screen. */
export function dropPoint(event: DragEvent, ui: UIContext, componentId: string): number[] | undefined {
  try {
    const rect = ui.getComponentUtils().getRectangleById(componentId);
    return [event.getWindowX() - px2vp(rect.windowOffset.x), event.getWindowY() - px2vp(rect.windowOffset.y)];
  } catch (e) {
    return undefined;
  }
}

/** The file name extension of a dropped image, `png` when it has none. */
export function imageExtOf(uri: string): string {
  const name = uri.split('?')[0];
  const dot = name.lastIndexOf('.');
  const slash = name.lastIndexOf('/');
  const ext = dot > slash ? name.substring(dot + 1).toLowerCase() : '';
  return ext.length > 0 && ext.length <= 5 ? ext : 'png';
}

/** Copies a dropped file into `dir` under a new name and returns the path, or '' when it failed. */
export function copyDropped(uri: string, dir: string, baseName: string): string {
  const path = `${dir}/${baseName}.${imageExtOf(uri)}`;
  try {
    const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      fs.copyFileSync(src.fd, path);
    } finally {
      fs.closeSync(src);
    }
    return path;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'drop: could not read the image');
    return '';
  }
}

/** Draws an SVG into a PNG file in `dir` (a lasso selection dropped on a note); '' when it failed. */
export async function svgToPng(svg: string, dir: string, baseName: string): Promise<string> {
  if (svg.length === 0) {
    return '';
  }
  const bytes = new util.TextEncoder().encodeInto(svg);
  const source = image.createImageSource(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
  try {
    const pixels = await source.createPixelMap();
    const packer = image.createImagePacker();
    const packed = await packer.packing(pixels, { format: 'image/png', quality: 100 });
    packer.release();
    pixels.release();
    const path = `${dir}/${baseName}.png`;
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, packed);
    fs.closeSync(file);
    return path;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'drop: could not draw the selection');
    return '';
  } finally {
    source.release();
  }
}
