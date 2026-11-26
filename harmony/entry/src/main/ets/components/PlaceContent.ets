// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { showsLibrary } from '../common/Destinations';
import { LibraryView } from './LibraryView';
import { PlaceholderView } from './Overlays';
import { PinnedView, RecentView, TagsView, TrashView } from './Places';
import { SearchView } from './SearchView';
import { TodayView } from '../knowledge/TodayView';
import { CalendarView } from '../tasks/CalendarView';
import { TasksView } from '../tasks/TasksView';
import { TodoView } from '../tasks/TodoView';
import { VoiceNotesView } from '../speech/VoiceNotesView';
import { StudyView } from '../study/StudyView';

/** The content of the selected place: a folder, Recent, Tags, Trash, Search or a placeholder. */
@Component
export struct PlaceContent {
  @Prop place: string = 'allNotes';
  @Link folderPath: string;
  @Link selectedTag: string;
  @Prop columns: number = 2;
  /** Tablet: the library draws its own title bar, with Import and New in it (flow 1). */
  @Prop ownTitleBar: boolean = false;
  onQuickSwitch: () => void = () => {
  };
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };
  /** Flow 1: the empty library's Record and "Set up". */
  onPlace: (id: string) => void = () => {
  };
  onOpenSync: () => void = () => {
  };
  /** Phone: the Notes home's My library row. */
  onOpenLibraries: () => void = () => {
  };

  build() {
    Column() {
      if (showsLibrary(this.place)) {
        LibraryView({
          folderPath: $folderPath,
          columns: this.columns,
          ownTitleBar: this.ownTitleBar,
          onQuickSwitch: this.onQuickSwitch,
          onOpenItem: this.onOpenItem,
          onPlace: this.onPlace,
          onOpenSync: this.onOpenSync,
          home: this.place === 'notes',
          onOpenLibraries: this.onOpenLibraries
        })
      } else if (this.place === 'recent') {
        RecentView({ onOpenItem: this.onOpenItem, onPlace: this.onPlace })
      } else if (this.place === 'pinned') {
        PinnedView({ onOpenItem: this.onOpenItem })
      } else if (this.place === 'tags') {
        TagsView({ selectedTag: $selectedTag, onOpenItem: this.onOpenItem })
      } else if (this.place === 'trash') {
        TrashView()
      } else if (this.place === 'search') {
        SearchView({ onOpenHit: this.onOpenHit })
      } else if (this.place === 'today') {
        TodayView({ onOpenItem: this.onOpenItem, onOpenHit: this.onOpenHit })
      } else if (this.place === 'tasks') {
        TasksView({ onOpenHit: this.onOpenHit })
      } else if (this.place === 'todo') {
        TodoView()
      } else if (this.place === 'calendar') {
        CalendarView()
      } else if (this.place === 'study') {
        StudyView({ onOpenItem: this.onOpenItem, onOpenHit: this.onOpenHit })
      } else if (this.place === 'voiceNotes' || this.place === 'voice') {
        VoiceNotesView()
      } else {
        PlaceholderView()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }
}
