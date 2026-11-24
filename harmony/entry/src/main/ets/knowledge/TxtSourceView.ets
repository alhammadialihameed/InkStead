// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkNote, TxtSpan } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { isoOfMs } from './Dates';
import { calendarSpans, Knowledge, todoSpans } from './KnowledgeCore';
import { aiTextMenu } from '../ai/AiTextMenu';

const SAVE_DELAY_MS = 800;
const RESTYLE_DELAY_MS = 200;

/** The color of a span kind (LRN-13 and LRN-14 highlighting), from the theme tokens. */
export function spanColor(kind: string, level: number, c: ThemeColors): string {
  switch (kind) {
    case 'priority':
      return level === 0 ? c.danger : level === 1 ? c.warning : c.accent;
    case 'project':
    case 'tag':
      return c.accent;
    case 'context':
    case 'place':
      return c.success;
    case 'due':
    case 'today':
      return c.warning;
    case 'overdue':
      return c.danger;
    case 'done':
    case 'past':
      return c.onSurfaceMuted;
    case 'date':
    case 'week':
    case 'time':
    case 'keyvalue':
    case 'weekend':
      return c.onSurfaceMuted;
    default:
      return c.onSurface;
  }
}

/**
 * todo.txt or calendar.txt as text, with the core's highlighting (LRN-13 step 2, LRN-14 step 2).
 * Edits go to the file's text document; it saves 800 ms after the last edit. Monospace, left to
 * right, as both formats are line based and start with dates.
 */
@Component
export struct TxtSourceView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop path: string = '';
  /** 'todo' or 'calendar'. */
  @Prop kind: string = 'todo';
  onChanged: () => void = () => {
  };

  private controller: RichEditorStyledStringController = new RichEditorStyledStringController();
  private note: InkNote | undefined = undefined;
  private text: string = '';
  private applying: boolean = false;
  private saveTimer: number = -1;
  private styleTimer: number = -1;

  aboutToAppear(): void {
    try {
      this.note = Knowledge.of(getContext(this)).openText(this.path);
      this.text = (this.note as InkNote).text();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'open text failed: %{public}s', errorText(e));
    }
  }

  aboutToDisappear(): void {
    clearTimeout(this.styleTimer);
    this.saveNow();
  }

  build() {
    RichEditor({ controller: this.controller })
      .editMenuOptions(aiTextMenu())
      .width('100%')
      .layoutWeight(1)
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s12))
      .caretColor(this.c().accent)
      .direction(Direction.Ltr)
      .enableDataDetector(false)
      .onReady(() => {
        this.controller.onContentChanged({
          onWillChange: (value: StyledStringChangeValue) => this.onWillChange(value),
          onDidChange: () => this.onDidChange()
        });
        this.restyle(0);
      })
      .id('txtSource')
  }

  private spans(): TxtSpan[] {
    const today = isoOfMs(Date.now());
    return this.kind === 'calendar' ? calendarSpans(this.text, today) : todoSpans(this.text, today);
  }

  private restyle(caret: number): void {
    const c = this.c();
    const styles: StyleOptions[] = [{
      start: 0,
      length: this.text.length,
      styledKey: StyledStringKey.FONT,
      styledValue: new TextStyle({
        fontColor: c.onSurface,
        fontSize: LengthMetrics.fp(TypeSize.code),
        fontFamily: 'monospace'
      })
    }];
    for (const s of this.spans()) {
      if (s.end <= s.start || s.end > this.text.length) {
        continue;
      }
      styles.push({
        start: s.start,
        length: s.end - s.start,
        styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({
          fontColor: spanColor(s.kind, s.level, c),
          fontSize: LengthMetrics.fp(TypeSize.code),
          fontFamily: 'monospace',
          fontWeight: s.kind === 'priority' || s.kind === 'today' ? FontWeight.Bold : FontWeight.Normal
        })
      });
      if (s.kind === 'done' || s.kind === 'past') {
        styles.push({
          start: s.start,
          length: s.end - s.start,
          styledKey: StyledStringKey.DECORATION,
          styledValue: new DecorationStyle({
            type: s.kind === 'done' ? TextDecorationType.LineThrough : TextDecorationType.None,
            color: c.onSurfaceMuted
          })
        });
      }
    }
    this.applying = true;
    try {
      const ms = new MutableStyledString(this.text, []);
      for (const st of styles) {
        ms.setStyle({ start: st.start ?? 0, length: st.length ?? 0, styledKey: st.styledKey, styledValue: st.styledValue });
      }
      this.controller.setStyledString(ms);
      this.controller.setCaretOffset(Math.min(caret, this.text.length));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'txt restyle failed: %{public}s', errorText(e));
    }
    this.applying = false;
  }

  private onWillChange(value: StyledStringChangeValue): boolean {
    if (this.applying) {
      return true;
    }
    const s = value.range.start ?? 0;
    const e = value.range.end ?? s;
    const start = Math.min(s, e);
    const len = Math.abs(e - s);
    const insert = value.replacementString.getString();
    const note = this.note;
    if (note !== undefined) {
      try {
        note.replace(start, len, insert);
      } catch (err) {
        hilog.warn(0x0000, 'Inkstead', 'txt edit failed: %{public}s', errorText(err));
      }
    }
    this.text = this.text.substring(0, start) + insert + this.text.substring(start + len);
    return true;
  }

  private onDidChange(): void {
    if (this.applying) {
      return;
    }
    clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout(() => this.saveNow(), SAVE_DELAY_MS);
    clearTimeout(this.styleTimer);
    this.styleTimer = setTimeout(() => this.restyle(this.controller.getCaretOffset()), RESTYLE_DELAY_MS);
  }

  private saveNow(): void {
    clearTimeout(this.saveTimer);
    const note = this.note;
    if (note === undefined) {
      return;
    }
    try {
      note.save();
      this.onChanged();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'txt save failed: %{public}s', errorText(e));
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
