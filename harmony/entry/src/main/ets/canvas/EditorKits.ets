// SPDX-License-Identifier: GPL-3.0-or-later

import { common, Want } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { imageExt } from './Inserts';
import { PickedVideo, VIDEO_MAX_BYTES } from './PageVideo';
import { media } from '@kit.MediaKit';
import { LockState } from '../encryption/LockState';

// The system services the canvas editor uses: the photo picker with re-encoding, the pasteboard, the browser
// and the save dialog for PDF export. Kept apart from the editor so the editor reads as layout.

/** A picked photo, re-encoded so that EXIF data (with any GPS position) is gone. */
export class PickedImage {
  bytes: Uint8Array;
  ext: string;
  width: number;
  height: number;

  constructor(bytes: Uint8Array, ext: string, width: number, height: number) {
    this.bytes = bytes;
    this.ext = ext;
    this.width = width;
    this.height = height;
  }
}

/** The longest side of an optimized image, in pixels (the "Optimize images" setting). */
const OPTIMIZED_MAX_PX = 2400;

/**
 * Lets the person pick one photo and re-encodes it: JPEG at quality 90, or PNG when it has transparency.
 * Re-encoding drops all metadata, which is how the location is stripped (PAG-15). `optimize` scales large
 * photos down.
 */
export async function pickPhoto(optimize: boolean): Promise<PickedImage | undefined> {
  const options = new photoAccessHelper.PhotoSelectOptions();
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
  options.maxSelectNumber = 1;
  const result = await new photoAccessHelper.PhotoViewPicker().select(options);
  if (result.photoUris.length === 0) {
    return undefined;
  }
  return encodeImage(result.photoUris[0], optimize);
}

/**
 * Lets the person take one photo with the system camera and re-encodes it like a picked photo.
 * Resolves undefined when they cancelled.
 */
export async function takePhoto(context: common.Context, optimize: boolean): Promise<PickedImage | undefined> {
  const profile: cameraPicker.PickerProfile = { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK };
  const result = await cameraPicker.pick(context, [cameraPicker.PickerMediaType.PHOTO], profile);
  if (result.resultCode !== 0 || result.resultUri.length === 0) {
    return undefined;
  }
  return encodeImage(result.resultUri, optimize);
}

export async function encodeImage(uri: string, optimize: boolean): Promise<PickedImage | undefined> {
  const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    const source = image.createImageSource(file.fd);
    const pixels = await source.createPixelMap();
    let info = pixels.getImageInfoSync();
    const longest = Math.max(info.size.width, info.size.height);
    if (optimize && longest > OPTIMIZED_MAX_PX) {
      const k = OPTIMIZED_MAX_PX / longest;
      await pixels.scale(k, k);
      info = pixels.getImageInfoSync();
    }
    const hasAlpha = info.alphaType !== image.AlphaType.OPAQUE && info.alphaType !== image.AlphaType.UNKNOWN;
    const ext = imageExt(uri, hasAlpha);
    const packer = image.createImagePacker();
    const packed = await packer.packing(pixels, { format: ext === 'png' ? 'image/png' : 'image/jpeg', quality: 90 });
    const out = new PickedImage(new Uint8Array(packed), ext, info.size.width, info.size.height);
    packer.release();
    pixels.release();
    source.release();
    return out;
  } finally {
    fs.closeSync(file);
  }
}

/** Copies text to the system pasteboard; false when that failed. */
export function copyText(text: string): boolean {
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setDataSync(data);
    return true;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'pasteboard: %{public}s', (e as Error).message);
    return false;
  }
}

/** Opens a web address in the browser. */
export function openWebUrl(context: common.UIAbilityContext, url: string): void {
  const want: Want = {
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: url
  };
  context.startAbility(want).catch((err: BusinessError) => {
    hilog.warn(0x0000, 'Inkstead', 'opening a link failed: %{public}d', err.code);
  });
}

/**
 * Asks where to save a PDF, lets `write` produce it in the cache, then copies it there. Resolves false when
 * the person cancelled.
 */
export async function savePdf(context: common.UIAbilityContext, name: string,
  write: (path: string) => void): Promise<boolean> {
  const options = new picker.DocumentSaveOptions();
  options.newFileNames = [`${name}.pdf`];
  options.fileSuffixChoices = ['.pdf'];
  const uris = await LockState.whileUnlocked(context, () => new picker.DocumentViewPicker(context).save(options));
  if (uris.length === 0) {
    return false;
  }
  const tmp = `${context.cacheDir}/export-${Date.now()}.pdf`;
  write(tmp);
  const src = fs.openSync(tmp, fs.OpenMode.READ_ONLY);
  const dest = fs.openSync(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    fs.copyFileSync(src.fd, dest.fd);
  } finally {
    fs.closeSync(src);
    fs.closeSync(dest);
    fs.unlinkSync(tmp);
  }
  return true;
}

/**
 * Lets the person pick one video (PAG-27) and reads it: its bytes, its first image as JPEG, its size and
 * length. Resolves undefined when they cancelled; `tooBig` when it is over 500 MB.
 */
export async function pickVideo(tooBig: () => void): Promise<PickedVideo | undefined> {
  const options = new photoAccessHelper.PhotoSelectOptions();
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE;
  options.maxSelectNumber = 1;
  const result = await new photoAccessHelper.PhotoViewPicker().select(options);
  if (result.photoUris.length === 0) {
    return undefined;
  }
  const uri = result.photoUris[0];
  const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    const size = fs.statSync(file.fd).size;
    if (size > VIDEO_MAX_BYTES) {
      tooBig();
      return undefined;
    }
    const out = new PickedVideo();
    const bytes = new ArrayBuffer(size);
    fs.readSync(file.fd, bytes);
    out.bytes = new Uint8Array(bytes);
    const name = uri.substring(uri.lastIndexOf('/') + 1);
    const dot = name.lastIndexOf('.');
    out.ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : 'mp4';
    out.title = dot > 0 ? name.substring(0, dot) : name;
    try {
      const extractor = await media.createAVMetadataExtractor();
      extractor.fdSrc = { fd: file.fd };
      const meta = await extractor.fetchMetadata();
      out.seconds = Number(meta.duration ?? '0') / 1000;
      out.width = Number(meta.videoWidth ?? '0');
      out.height = Number(meta.videoHeight ?? '0');
      await extractor.release();
      const generator = await media.createAVImageGenerator();
      generator.fdSrc = { fd: file.fd };
      const frame = await generator.fetchFrameByTime(0, media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST_SYNC,
        { width: -1, height: -1 });
      const packer = image.createImagePacker();
      out.poster = new Uint8Array(await packer.packing(frame, { format: 'image/jpeg', quality: 80 }));
      packer.release();
      frame.release();
      await generator.release();
    } catch (e) {
      // A frame without its first image still plays.
      hilog.warn(0x0000, 'Inkstead', 'video first image: %{public}s', (e as Error).message);
    }
    return out;
  } finally {
    fs.closeSync(file);
  }
}
