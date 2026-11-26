// SPDX-License-Identifier: GPL-3.0-or-later

import { IconPaths } from '../design/IconPaths';

/** A place in the sidebar or a phone tab. */
export interface NavItem {
  id: string;
  label: Resource;
  icon: string;
}

/** Sidebar, above the folders, in the order of design/app-frame.md. */
export const SIDEBAR_TOP: NavItem[] = [
  { id: 'recent', label: $r('app.string.recent'), icon: IconPaths.recent },
  { id: 'pinned', label: $r('app.string.pinned'), icon: IconPaths.pin },
  { id: 'allNotes', label: $r('app.string.all_notes'), icon: IconPaths.note }
];

/** Sidebar, below the folders. */
export const SIDEBAR_BOTTOM: NavItem[] = [
  { id: 'tags', label: $r('app.string.tags'), icon: IconPaths.tag },
  { id: 'voiceNotes', label: $r('app.string.voice_notes'), icon: IconPaths.mic },
  { id: 'study', label: $r('app.string.study'), icon: IconPaths.study },
  { id: 'tasks', label: $r('app.string.tasks'), icon: IconPaths.tasks },
  { id: 'trash', label: $r('app.string.trash'), icon: IconPaths.trash }
];

/** The phone's tabs: Notes first and Today second (Ali's start-tab decision, 26 Nov 2026). */
export const PHONE_TABS: NavItem[] = [
  { id: 'notes', label: $r('app.string.notes'), icon: IconPaths.note },
  { id: 'today', label: $r('app.string.today'), icon: IconPaths.today },
  { id: 'study', label: $r('app.string.study'), icon: IconPaths.study },
  { id: 'tasks', label: $r('app.string.tasks'), icon: IconPaths.tasks },
  { id: 'voice', label: $r('app.string.voice'), icon: IconPaths.mic }
];

/** Where `id` is in the phone's tab bar, or the Notes tab's place when it is not a tab. */
export function phoneTabIndex(id: string): number {
  const i = PHONE_TABS.findIndex((tab: NavItem) => tab.id === id);
  return i < 0 ? PHONE_TABS.findIndex((tab: NavItem) => tab.id === 'notes') : i;
}

/**
 * The tab the phone opens on: Notes for a new or empty library (nothing to come back to yet), and
 * otherwise the tab used last; a stored tab that no longer exists falls back to Notes.
 */
export function phoneStartTab(lastTab: string, libraryEmpty: boolean): string {
  if (libraryEmpty || !PHONE_TABS.some((tab: NavItem) => tab.id === lastTab)) {
    return 'notes';
  }
  return lastTab;
}

/**
 * Sidebar, below the folder tree and the Tags row with its tag tree, down to Tasks; Trash comes
 * after Today, todo.txt and calendar.txt, as on Android and the iPad.
 */
export const SIDEBAR_AFTER_TAGS: NavItem[] = SIDEBAR_BOTTOM.filter((item: NavItem) => item.id !== 'tags' && item.id !== 'trash');

/** The last place in the sidebar. */
export const SIDEBAR_END: NavItem[] = SIDEBAR_BOTTOM.filter((item: NavItem) => item.id === 'trash');

/** M6: Today, todo.txt and calendar.txt, below Tasks. Tasks is already listed. */
export const SIDEBAR_KNOWLEDGE: NavItem[] = [
  { id: 'today', label: $r('app.string.today'), icon: IconPaths.today },
  { id: 'todo', label: $r('app.string.kn_todo'), icon: IconPaths.check },
  { id: 'calendar', label: $r('app.string.kn_calendar'), icon: IconPaths.today }
];

/** Places the phone's Notes tab can show through its menu. */
export const PHONE_NOTES_MENU: NavItem[] = [
  { id: 'recent', label: $r('app.string.recent'), icon: IconPaths.recent },
  // M9: pinned notes, notebooks, files and folders, as in the sidebar.
  { id: 'pinned', label: $r('app.string.pinned'), icon: IconPaths.pin },
  { id: 'tags', label: $r('app.string.tags'), icon: IconPaths.tag },
  { id: 'trash', label: $r('app.string.trash'), icon: IconPaths.trash }
];

/** Ids that show the library folder screen. */
export function showsLibrary(id: string): boolean {
  return id === 'allNotes' || id === 'notes';
}

/** Title for the top bar of a place. */
export function titleFor(id: string): Resource {
  switch (id) {
    case 'search':
      return $r('app.string.search');
    case 'recent':
      return $r('app.string.recent');
    case 'pinned':
      return $r('app.string.pinned');
    case 'tags':
      return $r('app.string.tags');
    case 'voiceNotes':
      return $r('app.string.voice_notes');
    case 'study':
      return $r('app.string.study');
    case 'tasks':
      return $r('app.string.tasks');
    case 'trash':
      return $r('app.string.trash');
    case 'today':
      return $r('app.string.today');
    case 'voice':
      return $r('app.string.voice');
    case 'todo':
      return $r('app.string.kn_todo');
    case 'calendar':
      return $r('app.string.kn_calendar');
    default: // 'allNotes', 'notes'
      return $r('app.string.all_notes');
  }
}
