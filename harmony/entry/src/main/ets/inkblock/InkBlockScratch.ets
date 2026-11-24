// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { InkLibrary } from 'libinkstead_ohos.so';
import { InkBlockInfo } from '../canvas/CanvasApi';
import { InkIcon } from '../components/InkIcon';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { InkBlockEditor } from './InkBlockEditor';
import { InkButton, InkButtonVariant } from 'inkdesign';

/** The note the scratch blocks belong to; their files go to `_ink/` next to it. */
const SCRATCH_NOTE = 'Handwriting block test.md';

/**
 * A test screen for handwriting blocks (debug builds, from the notebook's more menu): makes a block
 * the way the Markdown editor will after the merge and shows it in a scrolling column between
 * paragraphs, so pen drawing, finger scrolling, growing, resizing and the 1 s SVG save can be
 * tried without M6.
 */
@Component
export struct InkBlockScratch {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  onClose: () => void = () => {
  };
  @State private blocks: InkBlockInfo[] = [];
  @State private areaWidth: number = 600;
  private library: InkLibrary | undefined = undefined;

  aboutToAppear(): void {
    this.library = appLibrary(getContext(this));
  }

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, directional: true, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => this.onClose())
        Text($r('app.string.ink_block_test'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.ink_block_add'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'inkBlockAdd',
          onTap: () => this.add()
        })
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding({ left: Spacing.s2, right: Spacing.s4 })

      Scroll() {
        Column({ space: Spacing.s4 }) {
          Text($r('app.string.ink_block_test_hint'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
          ForEach(this.blocks, (b: InkBlockInfo) => {
            Column({ space: Spacing.s1 }) {
              InkBlockEditor({
                library: this.library,
                notePath: SCRATCH_NOTE,
                svgPath: b.svgPath,
                inkjPath: b.inkjPath,
                blockWidth: this.areaWidth
              })
              Text(b.embed)
                .fontSize(TypeSize.caption)
                .fontFamily('monospace')
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
          }, (b: InkBlockInfo) => b.inkjPath)
          ForEach([1, 2, 3, 4, 5, 6], (n: number) => {
            Text($r('app.string.ink_block_filler', n))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
          }, (n: number) => `${n}`)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s4)
      }
      .layoutWeight(1)
      .width('100%')
      .onAreaChange((oldArea: Area, newArea: Area) => {
        this.areaWidth = Math.max(200, (newArea.width as number) - 2 * Spacing.s4);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private add(): void {
    const lib = this.library;
    if (lib === undefined) {
      return;
    }
    try {
      const info = lib.createInkBlock(SCRATCH_NOTE, 600, 200, 'blank');
      this.blocks = this.blocks.concat([info]);
    } catch (e) {
      promptAction.showToast({ message: (e as Error).message, duration: Motion.toastHold });
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
