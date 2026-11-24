// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { CheckboxTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/** The colors of a Checkbox in one state (design/elements/checkbox.json). Pure, for the local tests. */
export class InkCheckboxLook {
  /** The edge of the empty box. */
  edge: string = '';
  /** The filled box when checked. */
  box: string = '';
  check: string = '';
  label: string = '';
  meta: string = '';

  static of(c: ThemeColors, isOn: boolean, enabled: boolean, done: boolean): InkCheckboxLook {
    const look = new InkCheckboxLook();
    if (enabled) {
      look.edge = CheckboxTokens.edge(c);
      look.box = CheckboxTokens.boxOn(c);
      look.check = CheckboxTokens.check(c);
      look.label = done && isOn ? CheckboxTokens.labelDone(c) : CheckboxTokens.label(c);
      look.meta = CheckboxTokens.meta(c);
    } else {
      look.edge = CheckboxTokens.edgeDisabled(c);
      look.box = CheckboxTokens.boxDisabledOn(c);
      look.check = CheckboxTokens.checkDisabled(c);
      look.label = CheckboxTokens.labelDisabled(c);
      look.meta = CheckboxTokens.labelDisabled(c);
    }
    return look;
  }
}

/**
 * Checkbox (group 1, element 3): the box alone. HarmonyOS ladder step: native, the ArkUI Checkbox
 * with rounded corners in our colors; press effect, haptic and the checkbox role are the system's.
 * `label` is what the screen reader says with it. On HarmonyOS a settings choice also uses the box,
 * at the leading end (InkCheckboxRow); a single on/off setting is a Switch.
 */
@Component
export struct InkCheckbox {
  @Prop @Watch('follow') isOn: boolean = false;
  /** What the control shows: follows `isOn`, and goes back to it when the screen doesn't take a tap. */
  @State shown: boolean = false;
  /** false: shown and read out as unavailable. */
  @Prop available: boolean = true;
  @Prop label: ResourceStr = '';
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: (isOn: boolean) => void = () => {};

  build() {
    Checkbox()
      .select(this.shown)
      .shape(CheckBoxShape.ROUNDED_SQUARE)
      .selectedColor(this.look().box)
      .unselectedColor(this.look().edge)
      .mark({ strokeColor: this.look().check })
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
      .id(this.controlId)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      // The box's touch target, not its drawing, is at least the target size.
      .responseRegion({ x: -Spacing.s3, y: -Spacing.s3, width: '150%', height: '150%' })
      .onChange((isOn: boolean) => {
        if (isOn === this.shown) {
          return;
        }
        this.shown = isOn;
        if (isOn !== this.isOn) {
          this.onToggle(isOn);
        }
        // The screen decides: once it has drawn again, show what it holds (it may say no, or ask first).
        setTimeout(() => this.follow(), InkTheme.RESYNC_MS);
      })
  }

  aboutToAppear(): void {
    this.shown = this.isOn;
  }

  private follow(): void {
    if (this.shown !== this.isOn) {
      this.shown = this.isOn;
    }
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }

  private look(): InkCheckboxLook {
    return InkCheckboxLook.of(this.colors(), this.isOn, this.available, false);
  }
}

/**
 * The Checkbox with its label: a settings choice, or a task (`task` set: a done task is struck
 * through in the muted color). The box sits at the leading edge, the right in Arabic, on the first
 * line of the label; label and `meta` (due date, the note it comes from) wrap. For a task the box,
 * the text (`onOpen`) and the date (`onMeta`) are separate targets; for a choice the whole row
 * flips the box.
 */
@Component
export struct InkCheckboxRow {
  @Prop label: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop isOn: boolean = false;
  /** false: shown and read out as unavailable. */
  @Prop available: boolean = true;
  @Prop task: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: (isOn: boolean) => void = () => {};
  /** A task's text: opens the task. */
  onOpen: () => void = () => {};
  /** A task's date: opens the date picker. */
  onMeta: () => void = () => {};

  build() {
    Row({ space: Spacing.s3 }) {
      Row() {
        InkCheckbox({
          controlId: this.controlId,
          isOn: this.isOn,
          available: this.available,
          label: this.label,
          theme: this.theme,
          onToggle: (isOn: boolean) => this.onToggle(isOn)
        })
      }
      .height(LineHeight.body)
      .alignItems(VerticalAlign.Center)

      Column({ space: Spacing.s1 / 2 }) {
        Text(this.label)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontWeight(FontWeights.body)
          .fontColor(this.look().label)
          .decoration({
            type: this.task && this.isOn ? TextDecorationType.LineThrough : TextDecorationType.None,
            color: this.look().label
          })
          .accessibilityLevel(this.task ? 'yes' : 'no')
          .onClick(() => {
            if (this.task && this.available) {
              this.onOpen();
            }
          })
        if (this.hasMeta()) {
          Text(this.meta)
            .fontSize(TypeSize.subhead)
            .lineHeight(LineHeight.subhead)
            .fontColor(this.look().meta)
            .accessibilityLevel(this.task ? 'yes' : 'no')
            .onClick(() => {
              if (this.task && this.available) {
                this.onMeta();
              }
            })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ top: Spacing.s3, bottom: Spacing.s3 })
    .alignItems(VerticalAlign.Top)
    .accessibilityLevel('no')
    .onClick(() => {
      if (!this.task && this.available) {
        this.onToggle(!this.isOn);
      }
    })
  }

  private hasMeta(): boolean {
    return typeof this.meta !== 'string' || this.meta.length > 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCheckboxLook {
    return InkCheckboxLook.of(InkTheme.colors(this.mode()), this.isOn, this.available, this.task);
  }
}
