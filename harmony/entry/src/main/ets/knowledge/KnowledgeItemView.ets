// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CalendarView } from '../tasks/CalendarView';
import { TodoView } from '../tasks/TodoView';
import { BasesView } from './BasesView';
import { Knowledge } from './KnowledgeCore';
import { KnowledgeKeys, settingBool } from './KnowledgeSettings';

/** Which M6 view opens a library file: 'base', 'todo', 'calendar', or '' for none. */
export function knowledgeKindOf(path: string): string {
  const lower = path.toLowerCase();
  const slash = lower.lastIndexOf('/');
  const name = slash < 0 ? lower : lower.substring(slash + 1);
  if (name.endsWith('.base')) {
    return 'base';
  }
  if (name === 'todo.txt' || name === 'done.txt') {
    return 'todo';
  }
  if (name === 'calendar.txt') {
    return 'calendar';
  }
  return '';
}

/** Today's daily note when the "open on launch" setting is on (MD-14), otherwise undefined. */
export function dailyOnLaunch(context: common.Context): LibraryItem | undefined {
  try {
    const k = Knowledge.of(context);
    if (!settingBool(k.library(), KnowledgeKeys.DAILY_ON_LAUNCH, false)) {
      return undefined;
    }
    return k.dailyNote('');
  } catch (e) {
    return undefined;
  }
}

/** A .base, todo.txt or calendar.txt opened from the library, under a bar with Back. */
@Component
export struct KnowledgeItemView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop path: string = '';
  onClose: () => void = () => {
  };
  onOpenNote: (path: string) => void = () => {
  };

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.kn_back'))
        .onClick(() => this.onClose())
        Text(this.title())
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: Spacing.s2, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })

      if (knowledgeKindOf(this.path) === 'base') {
        BasesView({ source: this.path, onOpenNote: this.onOpenNote })
          .layoutWeight(1)
      } else if (knowledgeKindOf(this.path) === 'todo') {
        TodoView({ path: this.path })
          .layoutWeight(1)
      } else {
        CalendarView({ path: this.path })
          .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private title(): string {
    const slash = this.path.lastIndexOf('/');
    const name = slash < 0 ? this.path : this.path.substring(slash + 1);
    return name.endsWith('.base') ? name.substring(0, name.length - 5) : name;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
