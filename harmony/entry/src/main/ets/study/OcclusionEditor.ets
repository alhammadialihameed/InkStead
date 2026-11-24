// SPDX-License-Identifier: GPL-3.0-or-later

import { OcclusionMask } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { previewUri } from './FlashcardPanel';
import { NotebookCards, OcclusionDraft } from './NotebookCards';
import { plural, strArgs } from './StudyText';
import { aiTextMenu } from '../ai/AiTextMenu';

/** Shapes smaller than this share of the picture are a slip of the finger. */
const MIN_SHARE = 0.02;

function clamp01(v: number): number {
  return Math.max(0, Math.min(1, v));
}

/**
 * The occlusion editor (flow 6 "Tape" A2/A3) over the whole window: the lassoed picture with the
 * shapes to hide (tape in the lasso gives the first ones). Drag over a part to add a shape, tap a
 * shape to label or delete it. Each shape is one card; "Hide all, guess one" covers every shape
 * on each card, "Hide one, guess one" only the one asked.
 */
@Component
export struct OcclusionEditor {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink cards: NotebookCards;
  @ObjectLink draft: OcclusionDraft;
  @State picture: string = '';
  @State boxW: number = 0;
  @State boxH: number = 0;
  @State selected: number = -1;
  @State drag: number[] = [];
  @State failed: string = '';
  onClose: () => void = () => {
  };
  /** After a save: how many cards it made. */
  onSaved: (made: number) => void = () => {
  };

  aboutToAppear(): void {
    this.picture = previewUri(getContext(this).cacheDir, this.draft.side);
  }

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.study_close'))
        .onClick(() => this.onClose())
        .id('occlusionClose')

        Text($r('app.string.study_occlusion_card'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button(plural(getContext(this), $r('app.plural.study_save_n'), this.draft.shapes.length),
          { type: ButtonType.Capsule })
          .height(40)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .enabled(this.draft.shapes.length > 0)
          .opacity(this.draft.shapes.length > 0 ? 1 : 0.5)
          .onClick(() => this.save())
          .id('occlusionSave')
      }
      .width('100%')
      .height(60)
      .padding({ left: Spacing.s3, right: Spacing.s4 })

      Column({ space: Spacing.s4 }) {
        Text($r('app.string.study_occlusion_hint')).fontSize(TypeSize.subhead).fontColor(this.c().onSurfaceMuted)
        Row({ space: 2 }) {
          this.mode(true, $r('app.string.study_hide_all'))
          this.mode(false, $r('app.string.study_hide_one'))
        }
        .padding(2)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)

        Stack({ alignContent: Alignment.TopStart }) {
          Image(this.picture)
            .objectFit(ImageFit.Fill)
            .width('100%')
            .aspectRatio(Math.max(0.1, this.draft.box.width / Math.max(1, this.draft.box.height)))
            .backgroundColor(Color.White)
          ForEach(this.draft.shapes, (m: OcclusionMask, i: number) => {
            Text(`${i + 1}`)
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.title)
              .fontColor(Color.White)
              .textAlign(TextAlign.Center)
              .position({ x: m.x * this.boxW, y: m.y * this.boxH })
              .width(m.width * this.boxW)
              .height(m.height * this.boxH)
              .backgroundColor(i === this.selected ? '#E6E53935' : '#CC2C8C99')
              .borderRadius(3)
              .onClick(() => {
                this.selected = this.selected === i ? -1 : i;
              })
          }, (m: OcclusionMask, i: number) => `${i}:${m.x}:${m.y}:${m.width}:${m.height}:${this.boxW}:${this.selected}`)
          if (this.drag.length === 4) {
            Column()
              .position({ x: Math.min(this.drag[0], this.drag[2]), y: Math.min(this.drag[1], this.drag[3]) })
              .width(Math.abs(this.drag[2] - this.drag[0]))
              .height(Math.abs(this.drag[3] - this.drag[1]))
              .border({ width: 2, color: '#2C8C99', style: BorderStyle.Dashed })
          }
        }
        .width('100%')
        .direction(Direction.Ltr)
        .border({ width: 1, color: this.c().outline, radius: Radius.s })
        .clip(true)
        .onAreaChange((o: Area, n: Area) => {
          this.boxW = Number(n.width);
          this.boxH = Number(n.height);
        })
        .gesture(PanGesture({ distance: 4 })
          .onActionStart((e: GestureEvent) => {
            const f = e.fingerList[0];
            if (f !== undefined) {
              this.drag = [f.localX, f.localY, f.localX, f.localY];
            }
          })
          .onActionUpdate((e: GestureEvent) => {
            const f = e.fingerList[0];
            if (f !== undefined && this.drag.length === 4) {
              this.drag = [this.drag[0], this.drag[1], f.localX, f.localY];
            }
          })
          .onActionEnd(() => this.addDragged()))
        .id('occlusionPicture')

        if (this.selected >= 0 && this.selected < this.draft.shapes.length) {
          Row({ space: Spacing.s2 }) {
            TextInput({
              text: this.draft.shapes[this.selected].label ?? '',
              placeholder: $r('app.string.study_label')
            })
              .editMenuOptions(aiTextMenu())
              .layoutWeight(1)
              .height(Size.hitTarget)
              .backgroundColor(this.c().surfaceSunken)
              .onChange((v: string) => this.setLabel(v))
              .id('occlusionLabel')
            Button({ type: ButtonType.Circle }) {
              InkIcon({ path: IconPaths.trash, color: this.c().danger, iconSize: 20 })
            }
            .width(Size.hitTarget)
            .height(Size.hitTarget)
            .backgroundColor(Color.Transparent)
            .accessibilityText(strArgs(getContext(this), $r('app.string.study_delete_shape'), [`${this.selected + 1}`]))
            .onClick(() => this.deleteSelected())
            .id('occlusionDelete')
          }
          .width('100%')
        }
        if (this.failed.length > 0) {
          Text(this.failed).fontSize(TypeSize.footnote).fontColor(this.c().danger)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .constraintSize({ maxWidth: 820 })
      .padding(Spacing.s6)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .padding({ top: 24 })
    .id('occlusionEditor')
  }

  @Builder
  mode(hideAll: boolean, label: Resource) {
    Button(label, { type: ButtonType.Normal })
      .height(36)
      .fontSize(TypeSize.footnote)
      .fontColor(this.draft.hideAll === hideAll ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(this.draft.hideAll === hideAll ? this.c().accentContainer : Color.Transparent)
      .borderRadius(Radius.s)
      .onClick(() => {
        this.draft.hideAll = hideAll;
      })
  }

  private addDragged(): void {
    const d = this.drag;
    this.drag = [];
    if (d.length !== 4 || this.boxW <= 0 || this.boxH <= 0) {
      return;
    }
    const x0 = clamp01(Math.min(d[0], d[2]) / this.boxW);
    const y0 = clamp01(Math.min(d[1], d[3]) / this.boxH);
    const x1 = clamp01(Math.max(d[0], d[2]) / this.boxW);
    const y1 = clamp01(Math.max(d[1], d[3]) / this.boxH);
    if (x1 - x0 < MIN_SHARE || y1 - y0 < MIN_SHARE) {
      return;
    }
    const shapes = this.draft.shapes.slice();
    shapes.push({ id: shapes.length + 1, shape: 'rect', x: x0, y: y0, width: x1 - x0, height: y1 - y0, d: '', label: null });
    this.draft.shapes = shapes;
    this.selected = shapes.length - 1;
  }

  private setLabel(v: string): void {
    const i = this.selected;
    if (i < 0 || i >= this.draft.shapes.length) {
      return;
    }
    const shapes = this.draft.shapes.slice();
    const m = shapes[i];
    shapes[i] = { id: m.id, shape: m.shape, x: m.x, y: m.y, width: m.width, height: m.height, d: m.d,
      label: v.trim().length > 0 ? v.trim() : null };
    this.draft.shapes = shapes;
  }

  private deleteSelected(): void {
    const i = this.selected;
    if (i < 0) {
      return;
    }
    this.draft.shapes = this.draft.shapes.filter((m: OcclusionMask, j: number) => j !== i);
    this.selected = -1;
  }

  private save(): void {
    const n = this.draft.shapes.length;
    this.failed = this.cards.saveOcclusion();
    if (this.failed.length === 0) {
      this.onSaved(n);
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
