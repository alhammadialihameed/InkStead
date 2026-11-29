// SPDX-License-Identifier: GPL-3.0-or-later

import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { calendarManager } from '@kit.CalendarKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { MIN_TOUCH } from '../common/A11yRules';
import { Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { SheetHeader } from '../canvas/InsertSheets';
import { isoOfMs } from '../knowledge/Dates';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { agendaEvents, eventText, PlannerEvent } from './PlannerModel';
import { InkButton, InkButtonVariant } from 'inkdesign';

// System calendar events on a planner page (Q-PAG-13), together with the library's own agenda (dated
// tasks and calendar notes): read-only, fetched when the sheet opens and never stored. "Put on page"
// copies one into a text box, which is then ordinary page content.

const READ_CALENDAR: Permissions = 'ohos.permission.READ_CALENDAR';
const FALLBACK_COLOR = '#3F6FB5'; // ink-content: event colors for calendar events without one (the calendars' palette)
/** Agenda items of the library, apart from the calendars' own colors. */
const AGENDA_COLOR = '#2A9D8F'; // ink-content: event colors for calendar events without one (the calendars' palette)

/** Asks for calendar access once; false when the person said no. */
export async function calendarAllowed(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const atManager = abilityAccessCtrl.createAtManager();
    const result = await atManager.requestPermissionsFromUser(context, [READ_CALENDAR]);
    return result.authResults.length > 0 && result.authResults[0] === 0;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'calendar permission: %{public}s', (e as Error).message);
    return false;
  }
}

function colorOf(cal: calendarManager.Calendar): string {
  try {
    const color = cal.getConfig().color;
    if (typeof color === 'string' && color.length > 0) {
      return color;
    }
    if (typeof color === 'number') {
      return `#${(color & 0xffffff).toString(16).padStart(6, '0')}`;
    }
  } catch (e) {
    return FALLBACK_COLOR;
  }
  return FALLBACK_COLOR;
}

/** Events of every calendar between two times, sorted by start. */
export async function calendarEvents(context: common.UIAbilityContext, fromMs: number,
  toMs: number): Promise<PlannerEvent[]> {
  const out: PlannerEvent[] = [];
  const mgr = calendarManager.getCalendarManager(context);
  const calendars = await mgr.getAllCalendars();
  for (const cal of calendars) {
    const color = colorOf(cal);
    const filter = calendarManager.EventFilter.filterByTime(fromMs, toMs);
    const events = await cal.getEvents(filter, ['title', 'startTime', 'endTime', 'isAllDay']);
    for (const e of events) {
      out.push(new PlannerEvent(e.title ?? '', e.startTime, e.endTime, e.isAllDay === true, color));
    }
  }
  return out.sort((a: PlannerEvent, b: PlannerEvent) => a.startMs - b.startMs);
}

/** The time range of a `plannerDate`: a year, a month, an ISO week or a day. */
export function plannerDateRange(date: string): number[] {
  const y = parseInt(date.substring(0, 4), 10);
  if (date.length === 4) {
    return [new Date(y, 0, 1).getTime(), new Date(y + 1, 0, 1).getTime()];
  }
  if (date.charAt(5) === 'W') {
    const week = parseInt(date.substring(6), 10);
    const jan4 = new Date(y, 0, 4);
    const monday = new Date(y, 0, 4 - ((jan4.getDay() + 6) % 7) + (week - 1) * 7);
    return [monday.getTime(), monday.getTime() + 7 * 86400000];
  }
  const m = parseInt(date.substring(5, 7), 10) - 1;
  if (date.length === 7) {
    return [new Date(y, m, 1).getTime(), new Date(y, m + 1, 1).getTime()];
  }
  const d = parseInt(date.substring(8, 10), 10);
  return [new Date(y, m, d).getTime(), new Date(y, m, d + 1).getTime()];
}

/** The calendar sheet of a planner page: the events of its date, each with "Put on page". */
@Component
export struct PlannerCalendarSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop plannerDate: string = '';
  onPut: (text: string) => void = () => {
  };
  onClose: () => void = () => {
  };
  @State private events: PlannerEvent[] = [];
  /** loading, ready, denied or failed */
  @State private state: string = 'loading';

  aboutToAppear(): void {
    this.load();
  }

  build() {
    Column({ space: Spacing.s2 }) {
      SheetHeader({ title: $r('app.string.planner_calendar'), onClose: () => this.onClose() })
      if (this.state !== 'ready' || this.events.length === 0) {
        Text(this.stateText())
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4 })
      }
      List({ space: Spacing.s1 }) {
        ForEach(this.events, (e: PlannerEvent) => {
          ListItem() {
            Row({ space: Spacing.s3 }) {
              Column()
                .width(4)
                .height(32)
                .borderRadius(Radius.full)
                .backgroundColor(e.color)
              Text(eventText(e, (ms: number) => this.time(ms)))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              InkButton({
                label: $r('app.string.planner_put_on_page'),
                variant: InkButtonVariant.PRIMARY,
                onTap: () => this.onPut(eventText(e, (ms: number) => this.time(ms)))
              })
                .responseRegion({ x: 0, y: (32 - MIN_TOUCH) / 2, width: '100%', height: MIN_TOUCH })
            }
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s1, bottom: Spacing.s1 })
          }
        }, (e: PlannerEvent) => `${e.startMs}-${e.title}`)
      }
      .layoutWeight(1)
      Text($r('app.string.planner_calendar_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding(Spacing.s4)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceRaised)
  }

  private async load(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    const range = plannerDateRange(this.plannerDate);
    let agenda: PlannerEvent[] = [];
    try {
      agenda = agendaEvents(Knowledge.of(context).agenda(isoOfMs(range[0]), isoOfMs(range[1] - 1)), AGENDA_COLOR);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'agenda: %{public}s', (e as Error).message);
    }
    if (!await calendarAllowed(context)) {
      this.events = agenda;
      this.state = agenda.length > 0 ? 'ready' : 'denied';
      return;
    }
    try {
      const events = await calendarEvents(context, range[0], range[1]);
      this.events = events.concat(agenda).sort((a: PlannerEvent, b: PlannerEvent) => a.startMs - b.startMs);
      this.state = 'ready';
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'calendar events: %{public}s', (e as Error).message);
      this.events = agenda;
      this.state = agenda.length > 0 ? 'ready' : 'failed';
    }
  }

  private stateText(): ResourceStr {
    switch (this.state) {
      case 'loading':
        return $r('app.string.planner_calendar_loading');
      case 'denied':
        return $r('app.string.planner_calendar_denied');
      case 'failed':
        return $r('app.string.toast_failed');
      default:
        return $r('app.string.planner_calendar_empty');
    }
  }

  private time(ms: number): string {
    try {
      return new Date(ms).toLocaleTimeString(AppSettings.localeTag(), { hour: 'numeric', minute: '2-digit' });
    } catch (e) {
      return '';
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
