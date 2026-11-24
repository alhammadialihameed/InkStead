// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedButton } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { InkPalettePoint } from '../tools/InkToolPanels';
import {
  InkAppLockLook,
  InkAuthorColorsLook,
  InkCameraControlsLook,
  InkCropHandlesLook,
  InkDeviceRowLook,
  InkOnboardingStepLook,
  InkQrPairingLook,
  InkRecoveryCodeLook,
  InkSharingRowLook
} from './InkSecurityLooks';

// Group 9 (security, devices and sharing). The names match Android's InkSecurityPieces.kt; the
// device row's state is InkDeviceSync here, since InkSyncState is group 3's Sync status.

/** An action in words: its label, whether it works now, and its id for the tests. */
export class InkLabelAction {
  label: ResourceStr = '';
  available: boolean = true;
  id: string = '';

  constructor(label: ResourceStr, available: boolean = true, id: string = '') {
    this.label = label;
    this.available = available;
    this.id = id;
  }
}

const SHIELD: string = 'M 12 3.25 L 19 6 L 19 11.5 C 19 15.7 16.1 19.1 12 20.75 C 7.9 19.1 5 15.7 5 11.5 L 5 6 Z';

/**
 * App lock (group 9, element 8): the lock tile (it turns to the warning tile after a failed try),
 * "Inkstead is locked", what to do, Unlock (filled, with the biometric icon) and the other ways
 * (quiet). HarmonyOS ladder step: none, our lock page over User Authentication Kit.
 */
@Component
export struct InkAppLock {
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop unlock: InkLabelAction = new InkLabelAction('');
  @Prop others: InkLabelAction[] = [];
  @Prop failed: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onUnlock: () => void = () => {};
  onOther: (id: string) => void = () => {};

  build() {
    Column({ space: Spacing.s4 }) {
      Stack() {
        InkIcon({ path: this.failed ? InkGlyphs.warning : InkGlyphs.lock,
          color: this.failed ? this.look().failedIcon : this.look().icon, iconSize: 32 })
      }
      .width(72)
      .height(72)
      .borderRadius(Radius.l)
      .backgroundColor(this.failed ? this.look().failedTile : this.look().tile)
      .border({ width: 1, color: this.look().tileEdge })
      .accessibilityLevel('no')
      Text(this.title).fontSize(TypeSize.title).fontWeight(FontWeights.title).fontColor(this.look().title)
        .textAlign(TextAlign.Center)
      Text(this.line).fontSize(TypeSize.body).fontColor(this.look().text).textAlign(TextAlign.Center)
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text(this.unlock.label)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.unlock.available ? this.look().unlockLabel : this.look().disabled)
          .padding({ left: Spacing.s6, right: Spacing.s6 })
      }
      .height(InkTheme.hitTarget(this.mode()) + Spacing.s1)
      .backgroundColor(this.unlock.available ? this.look().unlockFill : this.look().disabledFill)
      .enabled(this.unlock.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(`${this.controlId}Unlock`)
      .onClick(() => this.onUnlock())
      ForEach(this.others, (a: InkLabelAction) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(a.label).fontSize(TypeSize.subhead).fontColor(a.available ? this.look().quiet : this.look().disabled)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .enabled(a.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}-${a.id}`)
        .onClick(() => this.onOther(a.id))
      }, (a: InkLabelAction) => `${a.id}:${a.available}`)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s6)
    .backgroundColor(this.look().screen)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAppLockLook {
    return InkAppLockLook.of(InkTheme.colors(this.mode()));
  }
}

/** The app switcher's blank screen while the app is locked: only the mark. */
@Component
export struct InkLockShield {
  @Prop name: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s2 }) {
      InkIcon({ path: SHIELD, color: this.look().mark, iconSize: 40 })
      Text(this.name).fontSize(TypeSize.subhead).fontColor(this.look().mark)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.look().screen)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.name))
  }

  private look(): InkAppLockLook {
    return InkAppLockLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A locked notebook's document tab: the lock and "Locked" instead of its title. */
@Component
export struct InkLockedTab {
  @Prop label: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s1 }) {
      InkIcon({ path: InkGlyphs.lock, color: this.look().tabMuted, iconSize: 16 })
      Text(this.label).fontSize(TypeSize.footnote).fontColor(this.look().tabLabel)
    }
    .height(36)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .borderRadius(Radius.m)
    .backgroundColor(this.look().tab)
    .border({ width: 1, color: this.look().tabEdge })
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
  }

  private look(): InkAppLockLook {
    return InkAppLockLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A person whose writing is marked: name, initials, and their line and wash colors. */
export class InkAuthor {
  name: string = '';
  initials: string = '';
  line: string = '';
  wash: string = '';

  constructor(name: string, initials: string, line: string, wash: string) {
    this.name = name;
    this.initials = initials;
    this.line = line;
    this.wash = wash;
  }
}

/** One person's colors: the underline and the wash behind their text. */
export class InkAuthorPair {
  line: string = '';
  wash: string = '';

  constructor(line: string, wash: string) {
    this.line = line;
    this.wash = wash;
  }
}

/**
 * Author colors (group 9, element 7; a proposal until the design system map's #310 is decided):
 * the people's colors in the order they are handed out. Pure, for the tests.
 */
export function inkAuthorColors(c: ThemeColors): InkAuthorPair[] {
  const look = InkAuthorColorsLook.of(c);
  return [new InkAuthorPair(look.p1Line, look.p1Wash), new InkAuthorPair(look.p2Line, look.p2Wash)];
}

/**
 * A run of text by an author: their wash behind it and a 2 vp underline in their color; the text
 * itself keeps its color. The screen reader reads "… Written by Sam." (`writtenBy`); a tap shows
 * who wrote it. With no author (`author` name empty) it is plain text.
 */
@Component
export struct InkAuthorRun {
  @Prop text: string = '';
  @Prop author: InkAuthor = new InkAuthor('', '', '', '');
  @Prop writtenBy: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Text() {
      Span(this.text)
        .textBackgroundStyle({ color: this.author.name.length > 0 ? this.author.wash : '#00000000', radius: 2 })
        .decoration({ type: this.author.name.length > 0 ? TextDecorationType.Underline : TextDecorationType.None,
          color: this.author.line })
    }
    .fontSize(TypeSize.body)
    .lineHeight(LineHeight.body)
    .fontColor(InkAuthorColorsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))).text)
    .accessibilityText(this.writtenBy.length > 0 ? `${this.text} ${this.writtenBy}` : this.text)
    .onClick(() => this.onTap())
  }
}

/** A person's avatar: initials on their wash with a 2 vp ring in their color. */
@Component
export struct InkAuthorAvatar {
  @Prop author: InkAuthor = new InkAuthor('', '', '', '');
  @Prop avatarSize: number = 28;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Text(this.author.initials)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.headline)
      .fontColor(InkAuthorColorsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))).avatarLabel)
      .textAlign(TextAlign.Center)
      .width(this.avatarSize)
      .height(this.avatarSize)
      .borderRadius(Radius.full)
      .backgroundColor(this.author.wash)
      .border({ width: 2, color: this.author.line })
      .accessibilityLevel('no')
  }
}

/** The bar under the title bar: "Authors", a chip per person with a sample of their color, and Hide. */
@Component
export struct InkAuthorLegend {
  @Prop title: ResourceStr = '';
  @Prop authors: InkAuthor[] = [];
  @Prop hide: InkLabelAction = new InkLabelAction('');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onHide: () => void = () => {};

  build() {
    Row({ space: Spacing.s2 }) {
      Text(this.title).fontSize(TypeSize.footnote).fontColor(this.look().label)
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(this.authors, (a: InkAuthor) => {
            Row({ space: Spacing.s1 }) {
              InkAuthorAvatar({ author: a, avatarSize: 22, theme: this.theme })
              Text(a.name).fontSize(TypeSize.footnote).fontColor(this.look().text)
            }
            .padding({ left: 2, right: Spacing.s2, top: 2, bottom: 2 })
            .borderRadius(Radius.full)
            .backgroundColor(this.look().chip)
            .accessibilityGroup(true)
          }, (a: InkAuthor) => a.name)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text(this.hide.label).fontSize(TypeSize.footnote).fontColor(this.hide.available ? this.look().hide : this.look().disabled)
      }
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor('#00000000')
      .enabled(this.hide.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(`${this.controlId}Hide`)
      .onClick(() => this.onHide())
    }
    .width('100%')
    .padding({ left: Spacing.s3, right: Spacing.s1 })
    .backgroundColor(this.look().legend)
    .border({ width: { bottom: 1 }, color: { bottom: this.look().legendEdge } })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAuthorColorsLook {
    return InkAuthorColorsLook.of(InkTheme.colors(this.mode()));
  }
}

/** "Who wrote this": the person's avatar and name, and when (`line`), on the raised popover. */
@Component
export struct InkWhoWrote {
  @Prop author: InkAuthor = new InkAuthor('', '', '', '');
  @Prop line: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s3 }) {
      InkAuthorAvatar({ author: this.author, avatarSize: 32, theme: this.theme })
      Column({ space: 2 }) {
        Text(this.author.name).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().text)
        Text(this.line).fontSize(TypeSize.footnote).fontColor(this.look().label)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.look().pop)
    .border({ width: 1, color: this.look().popEdge })
    .accessibilityGroup(true)
  }

  private look(): InkAuthorColorsLook {
    return InkAuthorColorsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A camera tool (Flash, Auto take, Filter): its label on the bar, the filled circle behind it while on. */
@Component
export struct InkCameraTool {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop on: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: (on: boolean) => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: this.icon, color: this.on ? this.look().toolOnIcon : this.look().label, iconSize: 22 })
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor(this.on ? this.look().toolOn : '#00000000')
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.on))
    .id(this.controlId)
    .onClick(() => this.onToggle(!this.on))
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCameraControlsLook {
    return InkCameraControlsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Camera controls (group 9, element 1), the bottom bar over the camera: one line (what happened or
 * what to do; a warning in its color), the shutter (ring and disc: "Take page"), the last page's
 * thumbnail with the count ("4 pages, open review"; `lastPage`), and Save once a page is taken.
 */
@Component
export struct InkCameraBottomBar {
  @Prop line: ResourceStr = '';
  @Prop warning: boolean = false;
  @Prop take: InkLabelAction = new InkLabelAction('');
  @Prop count: string = '';
  @Prop reviewLabel: ResourceStr = '';
  @Prop save: InkLabelAction = new InkLabelAction('');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam lastPage: () => void = this.noPage;
  onTake: () => void = () => {};
  onReview: () => void = () => {};
  onSave: () => void = () => {};

  @Builder
  noPage() {
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Text(this.line)
        .fontSize(TypeSize.subhead)
        .fontColor(this.warning ? this.look().warning : this.look().line)
        .textAlign(TextAlign.Center)
      Row() {
        Stack({ alignContent: Alignment.TopEnd }) {
          Column() {
            this.lastPage()
          }
          .width(48)
          .height(64)
          .clip(true)
          .borderRadius(Radius.s)
          .border({ width: 1, color: this.look().thumbEdge })
          if (this.count.length > 0) {
            Text(this.count)
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.headline)
              .fontColor(this.look().countLabel)
              .backgroundColor(this.look().countFill)
              .borderRadius(Radius.full)
              .padding({ left: 5, right: 5 })
          }
        }
        .accessibilityGroup(true)
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.reviewLabel))
        .onClick(() => this.onReview())
        Blank()
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Circle({ width: 56, height: 56 }).fill(this.take.available ? this.look().shutter : this.look().disabled)
        }
        .width(72)
        .height(72)
        .backgroundColor('#00000000')
        .border({ width: 4, color: this.take.available ? this.look().shutter : this.look().disabled })
        .enabled(this.take.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.take.label))
        .id(`${this.controlId}Take`)
        .onClick(() => this.onTake())
        Blank()
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.save.label)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.save.available ? this.look().saveLabel : this.look().disabled)
            .padding({ left: Spacing.s4, right: Spacing.s4 })
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor(this.save.available ? this.look().saveFill : '#00000000')
        .enabled(this.save.available)
        .visibility(typeof this.save.label === 'string' && this.save.label.length === 0 ? Visibility.Hidden :
          Visibility.Visible)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Save`)
        .onClick(() => this.onSave())
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.look().bar)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCameraControlsLook {
    return InkCameraControlsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * The scan helpers for the screen's Canvas: the found page's outline with a dot at each corner
 * (Camera controls) and the crop's edge with its corner handles, the thirds grid and the shade
 * outside (Crop handles). Every color from the element's tokens; the corners' names and moves go
 * to an InkCanvasReaderLayer ("Top left corner").
 */
export class InkScanDraw {
  static outline(ctx: CanvasRenderingContext2D, look: InkCameraControlsLook, corners: InkPalettePoint[],
    k: number): void {
    if (corners.length < 4) {
      return;
    }
    ctx.save();
    ctx.strokeStyle = look.outline;
    ctx.lineWidth = 2 * k;
    ctx.beginPath();
    ctx.moveTo(corners[0].x, corners[0].y);
    for (let i = 1; i < 4; i++) {
      ctx.lineTo(corners[i].x, corners[i].y);
    }
    ctx.closePath();
    ctx.stroke();
    ctx.fillStyle = look.outline;
    for (let i = 0; i < 4; i++) {
      ctx.beginPath();
      ctx.arc(corners[i].x, corners[i].y, 5 * k, 0, 2 * Math.PI);
      ctx.fill();
    }
    ctx.restore();
  }

  static crop(ctx: CanvasRenderingContext2D, look: InkCropHandlesLook, corners: InkPalettePoint[], focused: number,
    grid: boolean, k: number): void {
    if (corners.length < 4) {
      return;
    }
    ctx.save();
    ctx.strokeStyle = look.edge;
    ctx.lineWidth = 2 * k;
    ctx.beginPath();
    ctx.moveTo(corners[0].x, corners[0].y);
    for (let i = 1; i < 4; i++) {
      ctx.lineTo(corners[i].x, corners[i].y);
    }
    ctx.closePath();
    ctx.stroke();
    if (grid) {
      ctx.strokeStyle = look.grid;
      ctx.lineWidth = 1 * k;
      for (let t = 1; t <= 2; t++) {
        const f = t / 3;
        ctx.beginPath();
        ctx.moveTo(corners[0].x + (corners[1].x - corners[0].x) * f, corners[0].y + (corners[1].y - corners[0].y) * f);
        ctx.lineTo(corners[3].x + (corners[2].x - corners[3].x) * f, corners[3].y + (corners[2].y - corners[3].y) * f);
        ctx.moveTo(corners[0].x + (corners[3].x - corners[0].x) * f, corners[0].y + (corners[3].y - corners[0].y) * f);
        ctx.lineTo(corners[1].x + (corners[2].x - corners[1].x) * f, corners[1].y + (corners[2].y - corners[1].y) * f);
        ctx.stroke();
      }
    }
    for (let i = 0; i < 4; i++) {
      ctx.beginPath();
      ctx.arc(corners[i].x, corners[i].y, 9 * k, 0, 2 * Math.PI);
      ctx.fillStyle = look.handleFill;
      ctx.fill();
      ctx.lineWidth = 2 * k;
      ctx.strokeStyle = i === focused ? look.handleFocus : look.handle;
      ctx.stroke();
    }
    ctx.restore();
  }
}

/** Crop handles: the ratio choices (Free, Square, 4:3, 16:9); the chosen one has its fill and edge, read as selected. */
@Component
export struct InkCropRatios {
  @Prop ratios: string[] = [];
  @Prop chosen: number = 0;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: (index: number) => void = () => {};

  build() {
    Row({ space: Spacing.s2 }) {
      ForEach(this.ratios, (r: string, i: number) => {
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(r).fontSize(TypeSize.footnote).fontColor(i === this.chosen ? this.look().ratioLabel : this.look().ratio)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
        }
        .height(36)
        .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
        .backgroundColor(i === this.chosen ? this.look().ratioFill : '#00000000')
        .border(i === this.chosen ? { width: 1.5, color: this.look().ratioEdge } : { width: 0 })
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(r)
        .attributeModifier(new InkSelectedButton(i === this.chosen))
        .id(`${this.controlId}-${i}`)
        .onClick(() => this.onChoose(i))
      }, (r: string, i: number) => `${i}:${r}`)
    }
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCropHandlesLook {
    return InkCropHandlesLook.of(InkTheme.colors(this.mode()));
  }
}

/** Crop handles: the line under the photo, the quiet actions (Find edges, Whole photo, Rotate) and Done. */
@Component
export struct InkCropBar {
  @Prop line: ResourceStr = '';
  @Prop warning: boolean = false;
  @Prop actions: InkLabelAction[] = [];
  @Prop done: InkLabelAction = new InkLabelAction('');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: (id: string) => void = () => {};
  onDone: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.line).fontSize(TypeSize.subhead).fontColor(this.warning ? this.look().warning : this.look().line)
      Row({ space: Spacing.s1 }) {
        ForEach(this.actions, (a: InkLabelAction) => {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text(a.label).fontSize(TypeSize.subhead).fontColor(a.available ? this.look().action : this.look().disabled)
          }
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor('#00000000')
          .enabled(a.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .id(`${this.controlId}-${a.id}`)
          .onClick(() => this.onAction(a.id))
        }, (a: InkLabelAction) => `${a.id}:${a.available}`)
        Blank()
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.done.label)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.done.available ? this.look().doneLabel : this.look().disabled)
            .padding({ left: Spacing.s4, right: Spacing.s4 })
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor(this.look().doneFill)
        .enabled(this.done.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Done`)
        .onClick(() => this.onDone())
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s3)
    .backgroundColor(this.look().desk)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCropHandlesLook {
    return InkCropHandlesLook.of(InkTheme.colors(this.mode()));
  }
}

/** The kind of device a Device row shows: its icon says it. */
export enum InkDeviceKind {
  TABLET = 'tablet',
  PHONE = 'phone',
  LAPTOP = 'laptop'
}

/** Where a device stands with sync: an icon and words at the end of its row. */
export enum InkDeviceSync {
  SYNCED = 'synced',
  SYNCING = 'syncing',
  OFFLINE = 'offline'
}

/** The device icons (stand-ins until design/icons' tablet, phone and laptop are in IconPaths). */
export class InkDeviceIcons {
  static of(kind: InkDeviceKind): string {
    if (kind === InkDeviceKind.PHONE) {
      return 'M 8 3 L 16 3 L 16 21 L 8 21 Z M 11 18 L 13 18';
    }
    if (kind === InkDeviceKind.LAPTOP) {
      return 'M 5 6 L 19 6 L 19 16 L 5 16 Z M 3 19 L 21 19';
    }
    return 'M 5 4 L 19 4 L 19 20 L 5 20 Z M 11 17 L 13 17';
  }

  /** The state's color. Pure, for the tests. */
  static stateColor(look: InkDeviceRowLook, state: InkDeviceSync): string {
    if (state === InkDeviceSync.SYNCING) {
      return look.syncing;
    }
    return state === InkDeviceSync.OFFLINE ? look.offline : look.synced;
  }
}

/**
 * Device row (group 9, element 5): the kind's icon, the device's name (it wraps), when it last
 * synced, "This device" on the one you hold, the state as an icon and words, and the chevron. The
 * screen reader says "iPhone, Synced 2 minutes ago, Synced" (`spoken`). HarmonyOS ladder step:
 * own-style, a row in the screen's List.
 */
@Component
export struct InkDeviceRow {
  @Prop kind: InkDeviceKind = InkDeviceKind.TABLET;
  @Prop name: string = '';
  @Prop meta: string = '';
  @Prop thisDevice: ResourceStr = '';
  @Prop state: InkDeviceSync = InkDeviceSync.SYNCED;
  @Prop stateWords: string = '';
  @Prop divider: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: InkDeviceIcons.of(this.kind), color: this.look().icon })
        Column({ space: 2 }) {
          Row({ space: Spacing.s2 }) {
            Text(this.name).fontSize(TypeSize.body).fontColor(this.look().nameColor).maxLines(2)
            if (typeof this.thisDevice !== 'string' || this.thisDevice.length > 0) {
              Text(this.thisDevice)
                .fontSize(TypeSize.caption)
                .fontColor(this.look().thisLabel)
                .backgroundColor(this.look().thisFill)
                .borderRadius(Radius.full)
                .padding({ left: Spacing.s2, right: Spacing.s2 })
            }
          }
          Text(this.meta).fontSize(TypeSize.footnote).fontColor(this.look().meta)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Row({ space: 4 }) {
          InkIcon({ path: this.state === InkDeviceSync.OFFLINE ? InkGlyphs.cloudOff :
            (this.state === InkDeviceSync.SYNCING ? InkGlyphs.sync : InkGlyphs.check),
            color: InkDeviceIcons.stateColor(this.look(), this.state), iconSize: 16 })
          Text(this.stateWords).fontSize(TypeSize.footnote).fontColor(this.look().state)
        }
        InkIcon({ path: InkGlyphs.chevron, color: this.look().chevron, iconSize: 16, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) + Spacing.s3 })
      .padding({ left: Spacing.s4, right: Spacing.s3 })
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(Spacing.s12) })
      }
    }
    .width('100%')
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(`${this.name}, ${this.meta}, ${this.stateWords}`)
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkDeviceRowLook {
    return InkDeviceRowLook.of(InkTheme.colors(this.mode()));
  }
}

/** A key and value row in a device's details (the fingerprint in the mono face; Remove in danger). */
@Component
export struct InkDeviceDetail {
  @Prop keyName: ResourceStr = '';
  @Prop value: string = '';
  @Prop mono: boolean = false;
  @Prop danger: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s3 }) {
      Text(this.keyName).fontSize(TypeSize.subhead).fontColor(this.look().detailKey).constraintSize({ minWidth: 110 })
      Text(this.value)
        .fontSize(TypeSize.subhead)
        .fontFamily(this.mono ? 'monospace' : 'HarmonyOS Sans')
        .fontColor(this.danger ? this.look().danger : this.look().nameColor)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(InkTheme.modeFor(this.theme, this.appColorMode)) })
    .padding({ left: Spacing.s4, right: Spacing.s4 })
    .accessibilityGroup(true)
  }

  private look(): InkDeviceRowLook {
    return InkDeviceRowLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** One dot per onboarding step, outlined; the current one filled and wide: the selection mark. */
@Component
export struct InkStepDots {
  @Prop count: number = 3;
  @Prop current: number = 0;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: 6 }) {
      ForEach(InkStepDots.range(this.count), (i: number) => {
        Column()
          .width(i === this.current ? 20 : 8)
          .height(8)
          .borderRadius(Radius.full)
          .backgroundColor(i === this.current ? this.look().dotNow : '#00000000')
          .border({ width: 1.5, color: i === this.current ? this.look().dotNow : this.look().dot })
      }, (i: number) => `${i}`)
    }
    .accessibilityLevel('no')
  }

  static range(n: number): number[] {
    const out: number[] = [];
    for (let i = 0; i < Math.max(0, Math.min(n, 20)); i++) {
      out.push(i);
    }
    return out;
  }

  private look(): InkOnboardingStepLook {
    return InkOnboardingStepLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** One of the welcome's promises, with its check. */
@Component
export struct InkPromise {
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 18 })
      Text(this.text).fontSize(TypeSize.body).fontColor(this.look().text).layoutWeight(1)
    }
    .width('100%')
    .accessibilityGroup(true)
  }

  private look(): InkOnboardingStepLook {
    return InkOnboardingStepLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Onboarding step (group 9, element 9): Back, "Step 2 of 3" and Skip at the top, the step's
 * question and line, the screen's choices (`content`), the step dots and Continue (filled). The
 * screen reader says "Step 2 of 3. Which hand do you write with?".
 */
@Component
export struct InkOnboardingStep {
  @Prop count: string = '';
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop steps: number = 3;
  @Prop current: number = 0;
  @Prop next: InkLabelAction = new InkLabelAction('');
  @Prop back: InkLabelAction = new InkLabelAction('');
  @Prop skip: InkLabelAction = new InkLabelAction('');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;
  onNext: () => void = () => {};
  onBack: () => void = () => {};
  onSkip: () => void = () => {};

  @Builder
  noContent() {
  }

  build() {
    Column({ space: Spacing.s4 }) {
      Row() {
        this.quiet(this.back, 'Back', () => this.onBack())
        Text(this.count).fontSize(TypeSize.footnote).fontColor(this.look().count).layoutWeight(1)
          .textAlign(TextAlign.Center)
        this.quiet(this.skip, 'Skip', () => this.onSkip())
      }
      .width('100%')
      Text(this.title)
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.look().title)
        .accessibilityText(`${this.count}. ${inkString(this.getUIContext().getHostContext(), this.title)}`)
      Text(this.line).fontSize(TypeSize.body).fontColor(this.look().text)
      Column() {
        this.content()
      }
      .width('100%')
      .layoutWeight(1)
      InkStepDots({ count: this.steps, current: this.current, theme: this.theme })
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text(this.next.label)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.next.available ? this.look().primaryLabel : this.look().disabledLabel)
      }
      .width('100%')
      .height(InkTheme.hitTarget(this.mode()) + Spacing.s1)
      .backgroundColor(this.next.available ? this.look().primaryFill : this.look().disabledFill)
      .enabled(this.next.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(`${this.controlId}Next`)
      .onClick(() => this.onNext())
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
    .backgroundColor(this.look().page)
    .id(this.controlId)
  }

  @Builder
  quiet(action: InkLabelAction, id: string, tap: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text(action.label).fontSize(TypeSize.subhead).fontColor(action.available ? this.look().quiet : this.look().disabledLabel)
    }
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .enabled(action.available)
    .visibility(typeof action.label === 'string' && action.label.length === 0 ? Visibility.Hidden : Visibility.Visible)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .id(`${this.controlId}${id}`)
    .onClick(tap)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkOnboardingStepLook {
    return InkOnboardingStepLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * QR pairing (group 9, element 3), the code: the screen's QRCode (`code`) on its card in the page
 * color with its edge, and the countdown ring that empties over five minutes with the time left.
 * `expired` fades the code. The screen reader reads `spoken` with the time left.
 */
@Component
export struct InkPairingCode {
  @Prop spoken: string = '';
  @Prop left: number = 1;
  @Prop time: string = '';
  @Prop expired: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam code: () => void = this.standIn;

  @Builder
  standIn() {
    InkCodeStandIn({ theme: this.theme })
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Column() {
        this.code()
      }
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.look().card)
      .border({ width: 1, color: this.look().cardEdge })
      .opacity(this.expired ? 0.3 : 1)
      Row({ space: Spacing.s2 }) {
        Progress({ value: Math.round(100 * Math.min(1, Math.max(0, this.left))), total: 100, type: ProgressType.Ring })
          .width(24)
          .height(24)
          .color(this.look().ring)
          .backgroundColor(this.look().ringTrack)
          .style({ strokeWidth: 3 })
        Text(this.time).fontSize(TypeSize.subhead).fontFeature('"tnum" on').fontColor(this.look().time)
      }
    }
    .accessibilityGroup(true)
    .accessibilityText(this.spoken)
  }

  private look(): InkQrPairingLook {
    return InkQrPairingLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A stand-in for the QR code in the gallery: a checker of squares in the code color. */
@Component
export struct InkCodeStandIn {
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Grid() {
      ForEach(InkStepDots.range(16), (i: number) => {
        GridItem() {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor((i * 7 + Math.floor(i / 4)) % 3 === 0 ? '#00000000' : this.look().code)
        }
      }, (i: number) => `${i}`)
    }
    .columnsTemplate('1fr 1fr 1fr 1fr')
    .rowsTemplate('1fr 1fr 1fr 1fr')
    .width(120)
    .height(120)
    .accessibilityLevel('no')
  }

  private look(): InkQrPairingLook {
    return InkQrPairingLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** QR pairing: the six numbered words in sunken boxes, each read as one item ("Word 3, river"). */
@Component
export struct InkPairingWords {
  @Prop words: string[] = [];
  @Prop wordLabel: string = 'Word';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Grid() {
      ForEach(this.words, (w: string, i: number) => {
        GridItem() {
          Row({ space: Spacing.s2 }) {
            Text(`${i + 1}`).fontSize(TypeSize.caption).fontColor(this.look().number)
            Text(w).fontSize(TypeSize.body).fontFamily('monospace').fontColor(this.look().text)
          }
          .width('100%')
          .padding(Spacing.s2)
          .borderRadius(Radius.s)
          .backgroundColor(this.look().wordFill)
          .accessibilityGroup(true)
          .accessibilityText(`${this.wordLabel} ${i + 1}, ${w}`)
        }
      }, (w: string, i: number) => `${i}:${w}`)
    }
    .columnsTemplate('1fr 1fr')
    .rowsGap(Spacing.s2)
    .columnsGap(Spacing.s2)
    .width('100%')
  }

  private look(): InkQrPairingLook {
    return InkQrPairingLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** QR pairing: the six digits in boxes, to compare on both devices; read as one group. */
@Component
export struct InkPairingDigits {
  @Prop digits: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s1 }) {
      ForEach(this.digits.split(''), (d: string, i: number) => {
        Text(d)
          .fontSize(TypeSize.title)
          .fontFamily('monospace')
          .fontColor(this.look().text)
          .textAlign(TextAlign.Center)
          .width(36)
          .height(44)
          .borderRadius(Radius.s)
          .border({ width: 1, color: this.look().digitEdge })
      }, (d: string, i: number) => `${i}:${d}`)
    }
    .direction(Direction.Ltr)
    .accessibilityGroup(true)
    .accessibilityText(this.digits.split('').join(' '))
  }

  private look(): InkQrPairingLook {
    return InkQrPairingLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * QR pairing, the camera frame on the new device: the screen's camera (`camera`) with four corners
 * that turn accent with a check once the code is read (`read`).
 */
@Component
export struct InkPairingCamera {
  @Prop spoken: string = '';
  @Prop read: boolean = false;
  @Prop frameSize: number = 240;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam camera: () => void = this.noCamera;

  @Builder
  noCamera() {
  }

  build() {
    Stack() {
      Column() {
        this.camera()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.look().camera)
      Path()
        .commands(`M 0 40 L 0 0 L 40 0 M ${vp2px(this.frameSize) - 40} 0 L ${vp2px(this.frameSize)} 0 L ${vp2px(this.frameSize)} 40 M ${vp2px(this.frameSize)} ${vp2px(this.frameSize) - 40} L ${vp2px(this.frameSize)} ${vp2px(this.frameSize)} L ${vp2px(this.frameSize) - 40} ${vp2px(this.frameSize)} M 40 ${vp2px(this.frameSize)} L 0 ${vp2px(this.frameSize)} L 0 ${vp2px(this.frameSize) - 40}`)
        .stroke(this.read ? this.look().cornerRead : this.look().corner)
        .strokeWidth(4)
        .fill('#00000000')
        .width(this.frameSize)
        .height(this.frameSize)
      if (this.read) {
        Stack() {
          InkIcon({ path: InkGlyphs.check, color: this.look().readIcon, iconSize: 32 })
        }
        .width(56)
        .height(56)
        .borderRadius(Radius.full)
        .backgroundColor(this.look().cornerRead)
      }
    }
    .width(this.frameSize)
    .height(this.frameSize)
    .clip(true)
    .borderRadius(Radius.l)
    .accessibilityText(this.spoken)
  }

  private look(): InkQrPairingLook {
    return InkQrPairingLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** Recovery code (group 9, element 4): the twelve words in sunken boxes with their numbers, in the mono face, left to right. */
@Component
export struct InkRecoveryWords {
  @Prop words: string[] = [];
  @Prop wordLabel: string = 'Word';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Grid() {
      ForEach(this.words, (w: string, i: number) => {
        GridItem() {
          Row({ space: Spacing.s2 }) {
            Text(`${i + 1}`).fontSize(TypeSize.caption).fontColor(this.look().number).width(18)
            Text(w).fontSize(TypeSize.body).fontFamily('monospace').fontColor(this.look().word)
          }
          .width('100%')
          .padding(Spacing.s2)
          .borderRadius(Radius.s)
          .backgroundColor(this.look().wordFill)
          .accessibilityGroup(true)
          .accessibilityText(`${this.wordLabel} ${i + 1}, ${w}`)
        }
      }, (w: string, i: number) => `${i}:${w}`)
    }
    .columnsTemplate('1fr 1fr 1fr')
    .rowsGap(Spacing.s2)
    .columnsGap(Spacing.s2)
    .width('100%')
    // The words keep their order in Arabic too.
    .direction(Direction.Ltr)
  }

  private look(): InkRecoveryCodeLook {
    return InkRecoveryCodeLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** Recovery code: who can use the words and where to keep them, on the warning fill with its icon. */
@Component
export struct InkRecoveryWarning {
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: InkGlyphs.warning, color: this.look().warningIcon, iconSize: 18 })
      Text(this.text).fontSize(TypeSize.footnote).lineHeight(LineHeight.footnote).fontColor(this.look().text)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.look().warningFill)
    .accessibilityGroup(true)
  }

  private look(): InkRecoveryCodeLook {
    return InkRecoveryCodeLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** Recovery code: Copy and Save as file (bordered), "I saved it" (filled), a quiet link, and the copied line with its check. */
@Component
export struct InkRecoveryActions {
  @Prop bordered: InkLabelAction[] = [];
  @Prop primary: InkLabelAction = new InkLabelAction('');
  @Prop quiet: InkLabelAction = new InkLabelAction('');
  @Prop copied: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: (id: string) => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        ForEach(this.bordered, (a: InkLabelAction) => {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(a.label).fontSize(TypeSize.subhead).fontColor(a.available ? this.look().actionLabel : this.look().disabled)
          }
          .layoutWeight(1)
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor(this.look().actionFill)
          .border({ width: 1, color: a.available ? this.look().actionEdge : this.look().disabled })
          .enabled(a.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .id(`${this.controlId}-${a.id}`)
          .onClick(() => this.onAction(a.id))
        }, (a: InkLabelAction) => `${a.id}:${a.available}`)
      }
      .width('100%')
      if (this.copied.length > 0) {
        Row({ space: 4 }) {
          InkIcon({ path: InkGlyphs.check, color: this.look().done, iconSize: 14 })
          Text(this.copied).fontSize(TypeSize.footnote).fontColor(this.look().done)
        }
      }
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text(this.primary.label)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.primary.available ? this.look().primaryLabel : this.look().disabled)
      }
      .width('100%')
      .height(InkTheme.hitTarget(this.mode()) + Spacing.s1)
      .backgroundColor(this.primary.available ? this.look().primaryFill : this.look().disabledFill)
      .enabled(this.primary.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(`${this.controlId}-${this.primary.id}`)
      .onClick(() => this.onAction(this.primary.id))
      if (typeof this.quiet.label !== 'string' || this.quiet.label.length > 0) {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.quiet.label).fontSize(TypeSize.subhead).fontColor(this.look().link)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}-${this.quiet.id}`)
        .onClick(() => this.onAction(this.quiet.id))
      }
    }
    .width('100%')
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkRecoveryCodeLook {
    return InkRecoveryCodeLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Recovery code: a field to type a word back, with its label; the 2 vp accent edge while typing,
 * a wrong word's danger edge and the line under it (`error`).
 */
@Component
export struct InkRecoveryField {
  @Prop label: ResourceStr = '';
  @Prop value: string = '';
  @Prop error: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State typing: boolean = false;
  onValue: (value: string) => void = () => {};

  build() {
    Column({ space: 4 }) {
      Text(this.label).fontSize(TypeSize.footnote).fontColor(this.look().muted)
      TextInput({ text: this.value })
        .height(InkTheme.hitTarget(this.mode()))
        .fontFamily('monospace')
        .backgroundColor(this.look().fieldFill)
        .borderRadius(Radius.m)
        .border({ width: this.wrong() || this.typing ? 2 : 1,
          color: this.wrong() ? this.look().error : (this.typing ? this.look().fieldFocus : this.look().fieldEdge) })
        .type(InputType.Normal)
        .enableAutoFill(false)
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
        .id(this.controlId)
        .onFocus(() => {
          this.typing = true;
        })
        .onBlur(() => {
          this.typing = false;
        })
        .onChange((v: string) => this.onValue(v))
      if (this.wrong()) {
        Text(this.error).fontSize(TypeSize.footnote).fontColor(this.look().error)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private wrong(): boolean {
    return typeof this.error !== 'string' || this.error.length > 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkRecoveryCodeLook {
    return InkRecoveryCodeLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Sharing row (group 9, element 6): the person's initials in a circle, their name and detail, and
 * "Owner" in words or the role chip (Can edit) with its chevron, which opens the screen's menu.
 * The screen reader says "Noor Ali, Joined 2 Nov. Can edit, button, opens a menu".
 */
@Component
export struct InkSharingRow {
  @Prop initials: string = '';
  @Prop name: string = '';
  @Prop meta: string = '';
  @Prop owner: ResourceStr = '';
  @Prop role: string = '';
  @Prop divider: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onRole: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        Text(this.initials)
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().avatarLabel)
          .textAlign(TextAlign.Center)
          .width(36)
          .height(36)
          .borderRadius(Radius.full)
          .backgroundColor(this.look().avatarFill)
          .accessibilityLevel('no')
        Column({ space: 2 }) {
          Text(this.name).fontSize(TypeSize.body).fontColor(this.look().nameColor)
          Text(this.meta).fontSize(TypeSize.footnote).fontColor(this.look().meta)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .accessibilityGroup(true)
        .accessibilityText(`${this.name}, ${this.meta}`)
        if (typeof this.owner !== 'string' || this.owner.length > 0) {
          Text(this.owner).fontSize(TypeSize.footnote).fontColor(this.look().owner)
        } else if (this.role.length > 0) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 4 }) {
              Text(this.role).fontSize(TypeSize.footnote).fontColor(this.look().roleLabel)
              InkIcon({ path: 'M 6 9 L 12 15 L 18 9', color: this.look().roleLabel, iconSize: 14 })
            }
            .padding({ left: Spacing.s3, right: Spacing.s2 })
          }
          .height(36)
          .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
          .backgroundColor('#00000000')
          .border({ width: 1, color: this.look().roleEdge })
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .accessibilityText(this.role)
          .id(`${this.controlId}Role`)
          .onClick(() => this.onRole())
        }
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) + Spacing.s3 })
      .padding({ left: Spacing.s4, right: Spacing.s3 })
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(Spacing.s4 + 36 + Spacing.s3) })
      }
    }
    .width('100%')
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSharingRowLook {
    return InkSharingRowLook.of(InkTheme.colors(this.mode()));
  }
}

/** Someone asking to join: the request card on the accent container with the digits to compare, Let in and Decline. */
@Component
export struct InkJoinRequest {
  @Prop line: ResourceStr = '';
  @Prop digits: string = '';
  @Prop note: ResourceStr = '';
  @Prop letIn: InkLabelAction = new InkLabelAction('');
  @Prop decline: InkLabelAction = new InkLabelAction('');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onLetIn: () => void = () => {};
  onDecline: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.line).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().askText)
      Text(this.digits).fontSize(TypeSize.title).fontFamily('monospace').fontColor(this.look().askText)
        .accessibilityText(this.digits.split('').join(' '))
      Text(this.note).fontSize(TypeSize.footnote).fontColor(this.look().askText)
      Row({ space: Spacing.s2 }) {
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.letIn.label).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().letInLabel)
        }
        .layoutWeight(1)
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor(this.look().letInFill)
        .enabled(this.letIn.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}LetIn`)
        .onClick(() => this.onLetIn())
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.decline.label).fontSize(TypeSize.subhead).fontColor(this.look().declineLabel)
        }
        .layoutWeight(1)
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor(this.look().declineFill)
        .border({ width: 1, color: this.look().declineEdge })
        .enabled(this.decline.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Decline`)
        .onClick(() => this.onDecline())
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().askFill)
    .border({ width: 1, color: this.look().askEdge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSharingRowLook {
    return InkSharingRowLook.of(InkTheme.colors(this.mode()));
  }
}
