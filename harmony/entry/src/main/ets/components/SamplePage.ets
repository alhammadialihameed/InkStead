// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText, libraryRootPath } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';

interface BookPage {
  id: string;
  order: string;
}

interface Book {
  pages: BookPage[];
}

/** The SVG preview of a notebook's first page in `book.json` order, or '' without one. */
export function firstPagePreview(folder: string): string {
  try {
    const book = JSON.parse(fs.readTextSync(`${folder}/book.json`)) as Book;
    const pages = book.pages.slice().sort((a: BookPage, b: BookPage) => a.order < b.order ? -1 : a.order > b.order ? 1 : 0);
    if (pages.length === 0) {
      return '';
    }
    const svg = `${folder}/${pages[0].id}.svg`;
    return fs.accessSync(svg) ? svg : '';
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'sample page failed: %{public}s', errorText(e));
    return '';
  }
}

/**
 * The sample notebook's tile (flow 1, Q-UI-14): its first page from the saved preview, with
 * "Sample" on it, as the iPad and Android show it.
 */
@Component
export struct SamplePage {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop path: string = '';
  @Prop modifiedMs: number = 0;
  @State src: string = '';

  aboutToAppear(): void {
    const preview = firstPagePreview(`${libraryRootPath()}/${this.path}`);
    this.src = preview.length > 0 ? `file://${preview}` : '';
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (this.src.length > 0) {
        Image(this.src)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .accessibilityLevel('no')
      }
      Text($r('app.string.tile_sample'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .margin(Spacing.s2)
        .borderRadius(Radius.s)
        .backgroundColor(this.c().surfaceSunken)
    }
    .width('100%')
    .height('100%')
    .borderRadius(Radius.m)
    .backgroundColor(this.c().page)
    .clip(true)
    .id('samplePage')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
