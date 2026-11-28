// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { AppSettings } from '../common/AppSettings';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { MIN_TOUCH, touchArea } from '../common/A11yRules';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { PlannerSpec } from '../canvas/CanvasApi';
import { SheetHeader } from '../canvas/InsertSheets';
import {
  addMonths, defaultPlanner, monthsBetween, PLANNER_MAX_MONTHS, PLANNER_PAGE_KINDS, PLANNER_STYLES,
  PLANNER_WEEK_STARTS, plannerPageCount, plannerProblem, togglePageKind
} from './PlannerModel';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkSwitch, InkTextField } from 'inkdesign';

// The planner builder (PAG-22, LRN-15): range, page kinds, week start, Hijri dates and style. The core
// generates the notebook with computed templates; this sheet only collects the spec.

@Component
export struct PlannerBuilder {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The default title, already translated. */
  title: string = 'Planner';
  onCreate: (spec: PlannerSpec) => void = () => {
  };
  onClose: () => void = () => {
  };
  @State private v: number = 0;
  private spec: PlannerSpec = defaultPlanner(new Date(), 'Planner', 'en');

  aboutToAppear(): void {
    const lang = AppSettings.languageTag().substring(0, 2);
    this.spec = defaultPlanner(new Date(), this.title, lang === 'ar' || lang === 'nl' ? lang : 'en');
  }

  build() {
    Column({ space: Spacing.s3 }) {
      SheetHeader({ title: $r('app.string.planner_new'), onClose: () => this.onClose() })
      Scroll() {
        Column({ space: Spacing.s3 }) {
          InkTextField({
            value: this.spec.title,
            placeholder: $r('app.string.planner_title'),
            editMenu: aiTextMenu(),
            onValue: (t: string) => {
              this.spec.title = t;
              this.v++;
            }
          })

          this.label($r('app.string.planner_range'))
          Row({ space: Spacing.s2 }) {
            this.monthStepper(true)
            Text('–').fontColor(this.c().onSurfaceMuted)
            this.monthStepper(false)
          }

          this.label($r('app.string.planner_pages'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
            ForEach(PLANNER_PAGE_KINDS, (k: string) => {
              this.chip(this.kindLabel(k), this.hasKind(this.v, k), () => {
                togglePageKind(this.spec, k);
                this.v++;
              })
            }, (k: string) => k)
          }

          this.label($r('app.string.planner_week_start'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
            ForEach(PLANNER_WEEK_STARTS, (k: string) => {
              this.chip(this.weekLabel(k), this.isWeekStart(this.v, k), () => {
                this.spec.weekStart = k;
                this.v++;
              })
            }, (k: string) => k)
          }

          this.label($r('app.string.planner_style'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
            ForEach(PLANNER_STYLES, (k: string) => {
              this.chip(this.styleLabel(k), this.isStyle(this.v, k), () => {
                this.spec.style = k;
                this.v++;
              })
            }, (k: string) => k)
          }

          Row() {
            Text($r('app.string.planner_hijri'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            InkSwitch({
              isOn: this.isHijri(this.v),
              label: $r('app.string.planner_hijri'),
              onToggle: (on: boolean) => {
                this.spec.hijri = on;
                this.v++;
              }
            })
          }
          .width('100%')

          Text(this.problemText(this.v))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      InkButton({
        label: $r('app.string.planner_create'),
        variant: InkButtonVariant.PRIMARY,
        available: this.problem(this.v).length === 0,
        fill: true,
        onTap: () => this.onCreate(this.spec)
      })
        .width('100%')
        .margin({ bottom: Spacing.s4 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  label(text: ResourceStr) {
    Text(text)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurfaceMuted)
  }

  @Builder
  chip(text: ResourceStr, on: boolean, action: () => void) {
    Text(text)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().onAccent : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .height(32)
      // 48 vp of touch area above and below the 32 vp chip (design/accessibility.md).
      .responseRegion({ x: 0, y: (32 - MIN_TOUCH) / 2, width: '100%', height: MIN_TOUCH })
      .borderRadius(Radius.full)
      .backgroundColor(on ? this.c().accent : this.c().surface)
      .border({ width: 1, color: on ? this.c().accent : this.c().outlineStrong })
      .onClick(action)
  }

  @Builder
  monthStepper(start: boolean) {
    Row({ space: Spacing.s1 }) {
      InkButton({
        label: '‹',
        variant: InkButtonVariant.PRIMARY,
        onTap: () => this.step(start, -1)
      })
        .width(32)
        .responseRegion(touchArea(32, 32))
      Text(this.monthText(this.v, start))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .direction(Direction.Ltr)
        .constraintSize({ minWidth: 72 })
        .textAlign(TextAlign.Center)
      InkButton({
        label: '›',
        variant: InkButtonVariant.PRIMARY,
        onTap: () => this.step(start, 1)
      })
        .width(32)
        .responseRegion(touchArea(32, 32))
    }
    .direction(Direction.Ltr)
  }

  private step(start: boolean, n: number): void {
    if (start) {
      this.spec.from = addMonths(this.spec.from, n);
      if (monthsBetween(this.spec.from, this.spec.to) === 0) {
        this.spec.to = this.spec.from;
      }
    } else {
      const to = addMonths(this.spec.to, n);
      if (monthsBetween(this.spec.from, to) > 0 && monthsBetween(this.spec.from, to) <= PLANNER_MAX_MONTHS) {
        this.spec.to = to;
      }
    }
    this.v++;
  }

  private monthText(v: number, start: boolean): string {
    const key = start ? this.spec.from : this.spec.to;
    const d = new Date(parseInt(key.substring(0, 4), 10), parseInt(key.substring(5, 7), 10) - 1, 1);
    try {
      return d.toLocaleDateString(AppSettings.localeTag(), { month: 'short', year: 'numeric' });
    } catch (e) {
      return key;
    }
  }

  private hasKind(v: number, k: string): boolean {
    return this.spec.pages.indexOf(k) >= 0;
  }

  private isWeekStart(v: number, k: string): boolean {
    return this.spec.weekStart === k;
  }

  private isStyle(v: number, k: string): boolean {
    return this.spec.style === k;
  }

  private isHijri(v: number): boolean {
    return this.spec.hijri;
  }

  private problem(v: number): string {
    return plannerProblem(this.spec);
  }

  private problemText(v: number): ResourceStr {
    switch (plannerProblem(this.spec)) {
      case 'title':
        return $r('app.string.planner_need_title');
      case 'noPages':
        return $r('app.string.planner_need_pages');
      case 'range':
      case 'tooLong':
        return $r('app.string.planner_bad_range', PLANNER_MAX_MONTHS);
      default:
        return $r('app.string.planner_page_count', plannerPageCount(this.spec));
    }
  }

  private kindLabel(k: string): ResourceStr {
    switch (k) {
      case 'year':
        return $r('app.string.planner_year');
      case 'month':
        return $r('app.string.planner_month');
      case 'week':
        return $r('app.string.planner_week');
      default:
        return $r('app.string.planner_day');
    }
  }

  private weekLabel(k: string): ResourceStr {
    switch (k) {
      case 'sunday':
        return $r('app.string.planner_sunday');
      case 'saturday':
        return $r('app.string.planner_saturday');
      default:
        return $r('app.string.planner_monday');
    }
  }

  private styleLabel(k: string): ResourceStr {
    switch (k) {
      case 'light':
        return $r('app.string.planner_style_light');
      case 'colorful':
        return $r('app.string.planner_style_colorful');
      default:
        return $r('app.string.planner_style_calm');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
