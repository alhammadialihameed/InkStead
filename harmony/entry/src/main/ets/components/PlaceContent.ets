// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { showsLibrary } from '../common/Destinations';
import { LibraryView } from './LibraryView';
import { PlaceholderView } from './Overlays';
import { RecentView, TagsView, TrashView } from './Places';
import { SearchView } from './SearchView';

/** The content of the selected place: a folder, Recent, Tags, Trash, Search or a placeholder. */
@Component
export struct PlaceContent {
  @Prop place: string = 'allNotes';
  @Link folderPath: string;
  @Link selectedTag: string;
  @Prop columns: number = 2;
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };

  build() {
    Column() {
      if (showsLibrary(this.place)) {
        LibraryView({ folderPath: $folderPath, columns: this.columns, onOpenItem: this.onOpenItem })
      } else if (this.place === 'recent') {
        RecentView({ onOpenItem: this.onOpenItem })
      } else if (this.place === 'tags') {
        TagsView({ selectedTag: $selectedTag, onOpenItem: this.onOpenItem })
      } else if (this.place === 'trash') {
        TrashView()
      } else if (this.place === 'search') {
        SearchView({ onOpenHit: this.onOpenHit })
      } else {
        PlaceholderView()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }
}
