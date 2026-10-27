// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { PickedImage, takePhoto } from '../canvas/EditorKits';
import { imageSize, newImage } from '../canvas/Inserts';
import { appLibrary } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';

/** The margin above the photo on its page, in points. */
const PHOTO_TOP_PT = 48;

/**
 * Quick capture "Photo" (ORG-14): the camera takes a photo, and a new notebook in the inbox gets it
 * on its first page, re-encoded without its location like any image on the canvas (PAG-17).
 * Resolves undefined when the person cancelled.
 */
export async function notebookWithPhoto(context: common.UIAbilityContext): Promise<LibraryItem | undefined> {
  const photo: PickedImage | undefined = await takePhoto(context, true);
  if (photo === undefined) {
    return undefined;
  }
  const item = Knowledge.of(context).quickCapture('notebook', 'app');
  const notebookId = item.notebookId;
  if (notebookId === undefined || notebookId === null) {
    throw new Error('Quick capture made no notebook');
  }
  const book = appLibrary(context).openNotebook(notebookId);
  const first = book.pages()[0];
  const page = book.openPage(first.id);
  const src = book.addAsset(photo.bytes, photo.ext);
  const size = imageSize(photo.width, photo.height, first.width);
  page.addObject(newImage(src, (first.width - size[0]) / 2, PHOTO_TOP_PT, size[0], size[1], ''));
  page.save();
  return item;
}
