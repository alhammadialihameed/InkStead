// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 10 (Scanning) on HarmonyOS, from Review to the result as Android's ScanFlowTest walks it, in English
// and in Arabic, with sample pages fed in (UiTest can't hold paper to the camera): two pictures of a sheet on a dark
// desk go to the scan view through the debug build's `scan.samples` (ScanSamples.ets), which opens on Review → page 2
// → turn it → Grey for every page → its crop to the whole photo → Save as a PDF named for the test → the PDF opens
// in the reader. And Close asks before throwing the pages away. The saved PDF goes to the Trash at the end. A device
// test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver, ON } from '@kit.TestKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import {
  appCacheFolder, closeEditor, find, firstNumber, FLOW_LANGUAGES, gone, sendToApp, shows, startApp, trashItem, uniqueName
} from './GateSupport';

/** A sheet of paper photographed on a dark desk, as a JPEG at `path`. */
async function samplePicture(path: string): Promise<void> {
  const w = 600;
  const h = 800;
  const pixels = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const paper = x >= 60 && x < 540 && y >= 50 && y < 750;
      // Grey lines of "print" on the paper, every 55 px.
      const line = paper && x >= 90 && x < 480 && (y - 130) % 55 >= 0 && (y - 130) % 55 < 8;
      const v = line ? 30 : paper ? 244 : 40;
      const i = (y * w + x) * 4;
      pixels[i] = v;
      pixels[i + 1] = v;
      pixels[i + 2] = v;
      pixels[i + 3] = 255;
    }
  }
  const map = await image.createPixelMap(pixels.buffer,
    { size: { width: w, height: h }, pixelFormat: image.PixelMapFormat.RGBA_8888, editable: false });
  const packer = image.createImagePacker();
  const jpeg = await packer.packing(map, { format: 'image/jpeg', quality: 90 });
  await packer.release();
  await map.release();
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
  fileIo.writeSync(file.fd, jpeg);
  fileIo.closeSync(file);
}

let samples = '';

/** The scan view on the two sample pages, on Review. */
async function scanSamples(driver: Driver): Promise<void> {
  await sendToApp(driver, { 'scan.samples': samples });
  await find(driver, 'scanView');
  await find(driver, 'scanTools', 15000);
  await find(driver, 'scanSaveOpen');
}

export default function scanFlowTest() {
  describe('ScanFlow', () => {
    const driver = Driver.create();
    const saved: string[] = [];
    beforeAll(async () => {
      samples = `${await appCacheFolder()}/scan-samples`;
      if (!fileIo.accessSync(samples)) {
        fileIo.mkdirSync(samples);
      }
      await samplePicture(`${samples}/1.jpg`);
      await samplePicture(`${samples}/2.jpg`);
    });
    afterEach(async () => {
      if (await shows(driver, 'scanClose')) {
        await (await find(driver, 'scanClose')).click();
        if (await shows(driver, 'scanDiscardConfirm')) {
          await (await find(driver, 'scanDiscardConfirm')).click();
        }
      }
      if (await shows(driver, 'docBack')) {
        await (await find(driver, 'docBack')).click();
      }
      await closeEditor(driver);
      while (saved.length > 0) {
        await trashItem(driver, saved.pop() as string);
      }
    });
    afterAll(async () => {
      // The device's language again.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`reviewTurnFilterCropThenSaveAsAPdfThatOpens_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await scanSamples(driver);

        // The second page: turn it, Grey for every page, its crop to the whole photo.
        await find(driver, 'scanStrip');
        const thumbs = await driver.findComponents(ON.within(ON.id('scanStrip')).type('ListItem'));
        expect(thumbs.length).assertEqual(2);
        await thumbs[1].click();
        await driver.delayMs(400);
        // "Page 2 of 2 · …"
        expect(firstNumber(await (await find(driver, 'scanPill')).getText())).assertEqual(2);
        await (await find(driver, 'scanRotate')).click();
        await (await find(driver, 'scanFilter-grey')).click();
        await (await find(driver, 'scanFilterAll')).click();
        await (await find(driver, 'scanCrop')).click();
        expect(await shows(driver, 'scanCorner0')).assertTrue();
        await (await find(driver, 'scanCropWhole')).click();
        await (await find(driver, 'scanCropDone')).click();
        await gone(driver, 'scanCorner0');

        // Save as a new PDF under a name of its own; the PDF opens in the reader.
        await (await find(driver, 'scanSaveOpen')).click();
        await find(driver, 'scanSaveSheet');
        const name = uniqueName('Lab 4 worksheet');
        const field = await find(driver, 'scanName');
        await field.clearText();
        await field.inputText(name);
        await (await find(driver, 'scanDest-pdf')).click();
        await (await find(driver, 'scanSaveGo')).click();
        saved.push(`${name}.pdf`);
        await find(driver, 'docBack', 30000);
        await find(driver, 'pdfCanvas', 20000);
      });

      it(`closingAsksBeforeThrowingThePagesAway_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await scanSamples(driver);
        await (await find(driver, 'scanClose')).click();
        // Keep stays on Review; Discard throws the pages away.
        await (await find(driver, 'scanDiscardKeep')).click();
        expect(await shows(driver, 'scanSaveOpen')).assertTrue();
        await (await find(driver, 'scanClose')).click();
        await (await find(driver, 'scanDiscardConfirm')).click();
        await gone(driver, 'scanView');
      });
    }
  });
}
