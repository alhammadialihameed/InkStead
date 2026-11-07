// SPDX-License-Identifier: GPL-3.0-or-later

import { GetStarted, ImportApp } from '../core/ImportFlow';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** One quick action of the empty library. */
class QuickAction {
  id: string;
  icon: string;
  label: Resource;
  meta: Resource;
  tone: string;

  constructor(id: string, icon: string, label: Resource, meta: Resource, tone: string) {
    this.id = id;
    this.icon = icon;
    this.label = label;
    this.meta = meta;
    this.tone = tone;
  }
}

/** The prototype's ink squiggle (M12 48c10-22 …) in a 150 by 70 box. */
const SQUIGGLE = 'M 12 48 c 10 -22 18 -30 24 -26 c 6 4 -6 26 2 26 c 8 0 12 -30 22 -30 c 10 0 2 30 12 30 ' +
  'c 10 0 10 -22 18 -22 c 8 0 4 22 12 22 c 8 0 10 -14 16 -18';

/**
 * Empty library A1 (flow 1): the quick actions (New notebook, Record where voice notes exist,
 * Scan where the device has the document scanner, Import; Quick note has no feature here yet),
 * "Get started" with its four steps and the empty shelf on dotted paper.
 */
@Component
export struct EmptyLibrary {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.fontScale') fontScale: number = 1;
  @Prop syncOn: boolean = false;
  @Prop canRecord: boolean = true;
  /** Flow 10: Vision Kit's document scanner is on this device. */
  @Prop canScan: boolean = false;
  /** Where the library lives, for the first step. */
  @Prop place: ResourceStr = '';
  /** The import sheet's apps, for "Goodnotes, Notability, OneNote and 6 more". */
  @Prop apps: ImportApp[] = [];
  @Prop wide: boolean = true;
  onNewNotebook: () => void = () => {
  };
  onRecord: () => void = () => {
  };
  onScan: () => void = () => {
  };
  onImport: () => void = () => {
  };
  onSetUpSync: () => void = () => {
  };
  private dots: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  build() {
    Scroll() {
      Column({ space: 28 }) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.actions(), (a: QuickAction) => {
            this.quickCard(a)
          }, (a: QuickAction) => a.id)
        }
        .width('100%')
        .margin({ left: -6, right: -6 })

        if (this.wide) {
          Row({ space: 20 }) {
            Column() {
              this.startCard()
            }
            .layoutWeight(1.15)
            Column() {
              this.shelf()
            }
            .layoutWeight(1)
            .height('100%')
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else {
          this.startCard()
          this.shelf()
        }
      }
      .padding({ left: 28, right: 28, top: Spacing.s6, bottom: Spacing.s8 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .id('emptyState')
  }

  private actions(): QuickAction[] {
    const list: QuickAction[] = [
      new QuickAction('quickNotebook', IconPaths.notebook, $r('app.string.new_notebook'), $r('app.string.lib_quick_notebook_meta'), 'accent')
    ];
    if (this.canRecord) {
      list.push(new QuickAction('quickRecord', IconPaths.mic, $r('app.string.lib_quick_record'), $r('app.string.lib_quick_record_meta'), 'danger'));
    }
    if (this.canScan) {
      list.push(new QuickAction('quickScan', IconPaths.scan, $r('app.string.sc_scan'), $r('app.string.lib_quick_scan_meta'), 'info'));
    }
    list.push(new QuickAction('quickImport', IconPaths.importFile, $r('app.string.import'), $r('app.string.lib_quick_import_meta'), 'neutral'));
    return list;
  }

  @Builder
  quickCard(a: QuickAction) {
    Column({ space: 18 }) {
      Stack() {
        InkIcon({ path: a.icon, color: this.toneFg(a.tone), iconSize: 22 })
      }
      .width(40)
      .height(40)
      .borderRadius(12)
      .backgroundColor(this.toneBg(a.tone))
      Column({ space: 2 }) {
        Text(a.label)
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(a.meta)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .alignItems(HorizontalAlign.Start)
    .flexBasis(0)
    .flexGrow(1)
    .constraintSize({ minWidth: this.wide && this.fontScale < 1.5 ? 140 : 200, minHeight: 112 })
    .margin(6)
    .padding(14)
    .borderRadius(16)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .onClick(() => this.run(a.id))
    .accessibilityGroup(true)
    .id(a.id)
  }

  private run(id: string): void {
    if (id === 'quickNotebook') {
      this.onNewNotebook();
    } else if (id === 'quickRecord') {
      this.onRecord();
    } else if (id === 'quickScan') {
      this.onScan();
    } else {
      this.onImport();
    }
  }

  @Builder
  startCard() {
    Column({ space: 6 }) {
      Row() {
        Text($r('app.string.lib_start_title'))
          .fontSize(26)
          .lineHeight(32)
          .fontWeight(FontWeights.title)
          .fontFamily(ReadingFont.family(FontWeights.title, false))
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text($r('app.string.lib_start_done', this.checklist().doneCount(), this.checklist().total()))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      Stack({ alignContent: Alignment.Start }) {
        Column()
          .width(`${Math.round(this.checklist().fraction() * 100)}%`)
          .height(6)
          .borderRadius(Radius.full)
          .backgroundColor(this.c().accent)
      }
      .width('100%')
      .height(6)
      .borderRadius(Radius.full)
      .backgroundColor(this.c().surfaceSunken)
      .margin({ top: 6, bottom: Spacing.s2 })
      .accessibilityLevel('no')

      this.step($r('app.string.lib_start_place'), this.place, this.checklist().done[0], '', 0)
      Divider().color(this.c().surfaceSunken)
      this.step($r('app.string.lib_start_import'), this.importMeta(), this.checklist().done[1], 'import', 1)
      Divider().color(this.c().surfaceSunken)
      this.step($r('app.string.lib_start_write'), $r('app.string.lib_start_write_meta'), this.checklist().done[2], 'write', 2)
      Divider().color(this.c().surfaceSunken)
      this.step($r('app.string.lib_start_sync'), $r('app.string.lib_start_sync_meta'), this.checklist().done[3],
        this.syncOn ? '' : 'sync', 3)
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 22, bottom: 14 })
    .borderRadius(20)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .id('getStarted')
  }

  @Builder
  step(title: Resource, meta: ResourceStr, done: boolean, action: string, index: number) {
    Row({ space: 14 }) {
      if (done) {
        Stack() {
          InkIcon({ path: IconPaths.check, color: this.c().onAccent, iconSize: 16 })
        }
        .width(28)
        .height(28)
        .borderRadius(Radius.full)
        .backgroundColor(this.c().accent)
      } else {
        Column()
          .width(28)
          .height(28)
          .borderRadius(Radius.full)
          .border({ width: 2, color: this.c().outlineStrong })
      }
      Column() {
        Text(title)
          .fontSize(TypeSize.callout)
          .fontColor(done ? this.c().onSurfaceMuted : this.c().onSurface)
          .decoration({ type: done ? TextDecorationType.LineThrough : TextDecorationType.None })
        Text(meta)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .accessibilityGroup(true)
      .accessibilityDescription(done ? $r('app.string.lib_step_done') : $r('app.string.lib_step_open'))
      if (action.length > 0) {
        Button(this.actionLabel(action))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(action === 'import' ? this.c().onAccent : this.c().onSurface)
          .backgroundColor(action === 'import' ? this.c().accent : this.c().surfaceRaised)
          .border(action === 'import' ? { width: 0 } : { width: 1, color: this.c().outline })
          .borderRadius(10)
          .height(40)
          .padding({ left: Spacing.s4, right: Spacing.s4 })
          .onClick(() => {
            if (action === 'import') {
              this.onImport();
            } else if (action === 'write') {
              this.onNewNotebook();
            } else {
              this.onSetUpSync();
            }
          })
          .id(`start-${action}`)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ top: Spacing.s1, bottom: Spacing.s1 })
    .id(`step-${index}`)
  }

  private actionLabel(action: string): Resource {
    if (action === 'import') {
      return $r('app.string.import');
    }
    return action === 'write' ? $r('app.string.lib_start_write_button') : $r('app.string.lib_start_sync_button');
  }

  /** "Goodnotes, Notability, OneNote and 6 more" from the apps this build can read. */
  private importMeta(): ResourceStr {
    const others = this.apps.filter((a: ImportApp) => a.id !== 'inkstead' && a.id !== 'other');
    const named = others.slice(0, 3).map((a: ImportApp) => a.title).join(', ');
    // "Other files" counts as one more, as in the prototype.
    const more = others.length - 3 + (this.apps.some((a: ImportApp) => a.id === 'other') ? 1 : 0);
    return more > 0 ? $r('app.plural.lib_start_import_meta', more, named, more) : named;
  }

  private checklist(): GetStarted {
    return new GetStarted(false, this.syncOn);
  }

  @Builder
  shelf() {
    Stack() {
      // Dotted paper.
      Canvas(this.dots)
        .width('100%')
        .height('100%')
        .onReady(() => this.drawDots())
        .onAreaChange(() => this.drawDots())
        .accessibilityLevel('no')
      Column({ space: Spacing.s4 }) {
        Stack({ alignContent: Alignment.TopStart }) {
          Path()
            .width(180)
            .height(84)
            .commands(this.squiggle())
            .fill(Color.Transparent)
            .stroke(this.c().accent)
            .strokeWidth(3.6)
            .strokeLineCap(LineCapStyle.Round)
            .strokeLineJoin(LineJoinStyle.Round)
          Circle()
            .width(11)
            .height(11)
            .fill(Ink.hlYellow)
            .position({ x: 134 * 1.2 - 5.5, y: 22 * 1.2 - 5.5 })
        }
        .width(180)
        .height(84)
        .accessibilityLevel('no')
        Column({ space: 6 }) {
          Text($r('app.string.lib_shelf_title'))
            .fontSize(TypeSize.mdH3)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
            .textAlign(TextAlign.Center)
          Text($r('app.string.lib_shelf_text'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.Center)
        }
        .constraintSize({ maxWidth: 300 })
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
      }
      .padding(Spacing.s6)
    }
    .width('100%')
    .constraintSize({ minHeight: 300 })
    .borderRadius(20)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .clip(true)
    .id('emptyShelf')
  }

  /** The squiggle at 1.2 times the prototype's box, in px for Path. */
  private squiggle(): string {
    const k = vp2px(1.2);
    return SQUIGGLE.split(' ')
      .map((token: string) => Number.isNaN(Number(token)) ? token : (Number(token) * k).toFixed(2))
      .join(' ');
  }

  /** Dots every 18 vp, as on the prototype's paper. */
  private drawDots(): void {
    const ctx = this.dots;
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    ctx.fillStyle = this.c().templateLineTinted;
    for (let y = 9; y < ctx.height; y += 18) {
      for (let x = 9; x < ctx.width; x += 18) {
        ctx.beginPath();
        ctx.arc(x, y, 1.3, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  private toneBg(tone: string): string {
    if (tone === 'accent') {
      return this.c().accentContainer;
    }
    if (tone === 'danger') {
      return this.c().dangerContainer;
    }
    // The prototype's blue tile is the success pair of the tokens.
    if (tone === 'info') {
      return this.c().successContainer;
    }
    return this.c().surfaceSunken;
  }

  private toneFg(tone: string): string {
    if (tone === 'accent') {
      return this.c().onAccentContainer;
    }
    if (tone === 'danger') {
      return this.c().danger;
    }
    if (tone === 'info') {
      return this.c().success;
    }
    return this.c().onSurface;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
