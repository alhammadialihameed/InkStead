// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { InkBlockHost, InkBlockRequest } from '../markdown/InkBlockHost';
import { InkBlockEditor } from './InkBlockEditor';

/** The size of a new block in page points; the note scales it to its width. */
const NEW_BLOCK_WIDTH = 600;
const NEW_BLOCK_HEIGHT = 200;

@Builder
function inkBlockEditor(request: InkBlockRequest) {
  InkBlockEditor({
    library: InkBlockSetup.library(),
    notePath: request.notePath,
    svgPath: request.svgPath,
    inkjPath: request.inkjPath,
    blockWidth: request.width
  })
}

/**
 * Connects the handwriting block editor to the Markdown editor (MD-18): registered once when the
 * app starts. Both calls use the app's current library, so they follow a library switch.
 */
export class InkBlockSetup {
  private static context: common.Context | undefined = undefined;

  static register(context: common.Context): void {
    InkBlockSetup.context = context;
    InkBlockHost.editor = wrapBuilder(inkBlockEditor);
    InkBlockHost.create = (notePath: string): string => {
      const lib = InkBlockSetup.library();
      if (lib === undefined) {
        throw new Error('No library is open');
      }
      return lib.createInkBlock(notePath, NEW_BLOCK_WIDTH, NEW_BLOCK_HEIGHT, 'blank').embed;
    };
  }

  static library(): InkLibrary | undefined {
    const context = InkBlockSetup.context;
    return context === undefined ? undefined : appLibrary(context);
  }
}
