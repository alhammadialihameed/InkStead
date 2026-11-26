// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { AppKeys } from '../common/Breakpoints';
import { AppSettings } from '../common/AppSettings';
import { edges } from '../common/Format';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { Spacing } from '../design/Tokens';
import { InkSettingsGroup, InkSettingsRow, InkSettingsRowKind } from 'inkdesign';

/** What the phone's Notes home counts: pinned items, tags and the top-level folders. */
export interface NotesHomeCounts {
  pinned: number;
  tags: number;
  folders: LibraryItem[];
}

/** The top-level folders of `items`, in their order. */
export function topFolders(items: LibraryItem[]): LibraryItem[] {
  return items.filter((i: LibraryItem) => i.kind === 'folder');
}

/**
 * Flow 1 `library-phone` (decision 1 = A, design/phone.md): the phone's Notes tab opens on a list, the tablet
 * sidebar's job. Recent, Pinned, All notes and Tags with their counts, then the folders with their counts, each row
 * with a chevron to its own screen; Trash and My library as a small group at the end (Ali, 26 Nov 2026). The library
 * view draws the title bar with New and Import over it, and the empty library in its place.
 */
@Component
export struct NotesHome {
  @StorageProp(AppKeys.LIBRARY_VERSION) @Watch('reload') libraryVersion: number = 0;
  @State counts: NotesHomeCounts = { pinned: 0, tags: 0, folders: [] };
  /** Opens a place: 'recent', 'pinned', 'allNotes', 'tags' or 'trash'. */
  onPlace: (id: string) => void = () => {
  };
  onOpenFolder: (path: string) => void = () => {
  };
  onOpenLibraries: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const api = LibraryApi.of(getContext(this) as common.UIAbilityContext);
    let pinned = 0;
    let tags = 0;
    let folders: LibraryItem[] = [];
    try {
      pinned = api.pinnedItems().length;
    } catch (e) {
      pinned = 0;
    }
    try {
      tags = api.tags().length;
    } catch (e) {
      tags = 0;
    }
    try {
      folders = topFolders(api.list('', { field: 'name', ascending: true, foldersFirst: true }));
    } catch (e) {
      folders = [];
    }
    this.counts = { pinned: pinned, tags: tags, folders: folders };
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        InkSettingsGroup({ controlId: 'notesHomePlaces', rows: (): void => this.placeRows() })
        if (this.counts.folders.length > 0) {
          InkSettingsGroup({
            header: $r('app.string.folders'),
            controlId: 'notesHomeFolders',
            rows: (): void => this.folderRows()
          })
        }
        InkSettingsGroup({ controlId: 'notesHomeEnd', rows: (): void => this.endRows() })
      }
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s6))
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .id('notesHome')
  }

  @Builder
  placeRows() {
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.recent'),
      tileIcon: IconPaths.recent,
      controlId: 'home-recent',
      onTap: () => this.onPlace('recent')
    })
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.pinned'),
      value: this.count(this.counts.pinned),
      tileIcon: IconPaths.pin,
      controlId: 'home-pinned',
      onTap: () => this.onPlace('pinned')
    })
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.all_notes'),
      tileIcon: IconPaths.note,
      controlId: 'home-allNotes',
      onTap: () => this.onPlace('allNotes')
    })
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.tags'),
      value: this.count(this.counts.tags),
      tileIcon: IconPaths.tag,
      divider: false,
      controlId: 'home-tags',
      onTap: () => this.onPlace('tags')
    })
  }

  @Builder
  folderRows() {
    ForEach(this.counts.folders, (f: LibraryItem, i: number) => {
      InkSettingsRow({
        kind: InkSettingsRowKind.VALUE,
        title: f.name,
        value: this.count(f.childCount),
        tileIcon: IconPaths.folder,
        divider: i < this.counts.folders.length - 1,
        controlId: `home-folder-${f.path}`,
        onTap: () => this.onOpenFolder(f.path)
      })
    }, (f: LibraryItem) => `${f.path}|${f.childCount}`)
  }

  @Builder
  endRows() {
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.trash'),
      tileIcon: IconPaths.trash,
      controlId: 'home-trash',
      onTap: () => this.onPlace('trash')
    })
    InkSettingsRow({
      kind: InkSettingsRowKind.VALUE,
      title: $r('app.string.collab_my_library'),
      tileIcon: IconPaths.notebook,
      divider: false,
      controlId: 'home-libraries',
      onTap: () => this.onOpenLibraries()
    })
  }

  /** A count in the app's digits, or '' for none. */
  private count(n: number): string {
    return n > 0 ? n.toLocaleString(AppSettings.localeTag()) : '';
  }
}
