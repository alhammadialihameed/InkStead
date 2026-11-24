// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { LengthMetrics } from '@kit.ArkUI';
import { InkTheme } from '../InkTheme';
import { InkButton, InkButtonVariant } from '../controls/InkButton';
import { InkCheckbox, InkCheckboxRow } from '../controls/InkCheckbox';
import { InkSwitch, InkSwitchRow } from '../controls/InkSwitch';
import { InkSegment, InkSegmentedControl } from '../controls/InkSegmentedControl';
import { InkTabs } from '../controls/InkTabs';
import { InkSlider, InkSliderRow } from '../controls/InkSlider';
import { InkStepper, InkStepperRow } from '../controls/InkStepper';
import { InkTextField, InkTextFieldKind } from '../controls/InkTextField';
import { InkSearchField } from '../controls/InkSearchField';
import { InkNewChip, InkTagChip } from '../controls/InkTagChip';
import { InkFilterMenuChip, InkFilterValue } from '../controls/InkFilterMenuChip';
import { InkChoiceCard } from '../controls/InkChoiceCard';
import { InkDateQuickPicks, InkDateRow } from '../controls/InkDateQuickPicks';
import {
  InkCalendarEntry,
  InkCalendarMath,
  InkCalendarMonth,
  InkStudyYear,
  InkWeekColumns,
  InkWeekStrip
} from '../controls/InkCalendar';
import { InkComposer, InkComposerKind, InkRecording } from '../controls/InkComposer';
import { InkDialog, InkDialogContent } from '../controls/InkDialog';
import { InkFont, InkFontMenu, InkFontRow, InkFontState } from '../controls/InkFontPicker';
import { InkOverlay } from '../containers/InkOverlay';
import { InkCard } from '../containers/InkCard';
import { InkSectionHeader, InkSectionHeaderKind } from '../containers/InkSectionHeader';
import { InkMenuItemStyle } from '../containers/InkMenuItemStyle';
import { InkFindBar } from '../containers/InkFindBar';
import { InkToolbar, InkToolbarButton } from '../containers/InkToolbar';
import { InkTabBarItem, InkTabBarLook } from '../containers/InkTabBar';
import { InkSidebarLook, InkSidebarRow } from '../containers/InkSidebar';
import { InkSidePanelHeader, InkSidePanelLook } from '../containers/InkSidePanel';
import {
  InkDocumentTab,
  InkDocumentTabsLook,
  InkEditBarLook,
  InkFloatingWindowLook,
  InkPagePill,
  InkQuickSwitcherLook,
  InkSplitDivider
} from '../containers/InkWorkspace';
import { InkBanner, InkBannerKind, InkContextBar, InkTip, InkToastView } from '../feedback/InkNotices';
import {
  InkBadge,
  InkBadgeKind,
  InkNumberedSteps,
  InkProgress,
  InkStatTile,
  InkSyncState,
  InkSyncStatus
} from '../feedback/InkStatus';
import { InkConsentPoint, InkConsentSheet, InkEmptyState, InkReminderCard } from '../feedback/InkBlocks';
import { InkGlyphs } from '../feedback/InkGlyphs';
import {
  InkListRow,
  InkSearchHit,
  InkSearchResult,
  InkSettingsGroup,
  InkSettingsRow,
  InkSettingsRowKind,
  InkTrashRow,
  InkVersionRow
} from '../lists/InkRows';
import { InkNotebookTile, InkQuickCaptureTile, InkSwatch, InkTemplateTile } from '../lists/InkTiles';
import { InkPenSwatch, InkToolButton, InkWidthPicker, InkWidthSlider } from '../tools/InkToolControls';
import {
  InkPenBoxLabel,
  InkPenBoxSetting,
  InkPenTile,
  InkToolTray,
  InkToolTrayLook,
  InkTrayColorWheel,
  InkTrayPenSlot
} from '../tools/InkToolTray';
import {
  InkOptionsDangerRow,
  InkOptionsRow,
  InkPaletteItem,
  InkPalettePoint,
  InkPanelChoice,
  InkPanelIconButton,
  InkPanelLabel,
  InkPanelTile,
  InkQuickPalette,
  InkToolPanel,
  InkToolPanelKind
} from '../tools/InkToolPanels';
import {
  InkAddPageTile,
  InkLayerRow,
  InkLockBadge,
  InkOutlineRow,
  InkPageThumb,
  InkPaperSwatch,
  InkZoomWindow
} from '../tools/InkPagePieces';
import { InkCanvasDraw, InkRect } from '../tools/InkCanvasHelpers';
import {
  InkBacklinkCard,
  InkCallout,
  InkCalloutKind,
  InkCodeBlock,
  InkEmbedBox,
  InkFormatBar,
  InkFormatSeparator,
  InkFormatTool,
  InkHighlightColorRow,
  InkNoteInfoRow,
  InkQuote,
  InkSuggestionRow,
  InkTaskLine
} from '../reading/InkEditorPieces';
import {
  InkExcerpt,
  InkFormFieldFrame,
  InkGraphCard,
  InkGraphDraw,
  InkGraphKind,
  InkKanbanCard,
  InkKanbanHeader,
  InkLookUpAction,
  InkLookUpCard,
  InkMarginHandle,
  InkPageColorOption,
  InkPresenterBar,
  InkPresenterButton,
  InkSelectionAction,
  InkSelectionMenu,
  InkTableHeader,
  InkTableRow
} from '../reading/InkReaderPieces';
import { InkLocalGraphLook } from '../reading/InkReadingLooks';
import { InkLiveViewPreview, InkWidgetPreview } from '../system/InkSystemPieces';
import {
  InkAppLock,
  InkAuthor,
  InkAuthorLegend,
  InkAuthorRun,
  InkCameraBottomBar,
  InkCameraTool,
  InkCropBar,
  InkCropRatios,
  InkDeviceDetail,
  InkDeviceKind,
  InkDeviceRow,
  InkDeviceSync,
  InkJoinRequest,
  InkLabelAction,
  InkLockedTab,
  InkOnboardingStep,
  InkPairingCode,
  InkPairingDigits,
  InkPairingWords,
  InkPromise,
  InkRecoveryActions,
  InkRecoveryField,
  InkRecoveryWarning,
  InkRecoveryWords,
  InkScanDraw,
  InkSharingRow,
  InkWhoWrote,
  inkAuthorColors
} from '../security/InkSecurityPieces';
import { InkCropHandlesLook } from '../security/InkSecurityLooks';
import {
  InkAskCard,
  InkAudioPlayer,
  InkMessageBubble,
  InkRecognitionCard,
  InkRecordingButton,
  InkRecordingCapsule,
  InkRecordingCard,
  InkSourceNumber,
  InkTranscribingCard,
  InkTranscriptPassage,
  InkViewActionItem,
  InkViewStaleNotice,
  InkViewTab
} from '../audio/InkAudioPieces';
import {
  InkCardMark,
  InkCardTypeTile,
  InkDeckTile,
  InkFlashcard,
  InkQuizOption,
  InkQuizScore,
  InkQuizState,
  InkReviewButton,
  InkSessionSegments,
  InkStatsCard,
  InkStatsDraw,
  InkStreak,
  InkStreakPill,
  InkStudyTimer,
  InkTaskRow,
  InkTimerPreset,
  InkWritingPad
} from '../study/InkStudyPieces';
import { InkStudyStatisticsLook } from '../study/InkStudyLooks';
import {
  InkConnectorLook,
  InkFingerChipLook,
  InkFormulaGraphLook,
  InkGuideLineLook,
  InkLaserPointerLook,
  InkLassoSelectionLook,
  InkLinkChipLook,
  InkLiveMathAnswerLook,
  InkPresenceCursorLook,
  InkRulerLook,
  InkStickyNoteLook,
  InkTableLook,
  InkTapeStripLook,
  InkTextBoxLook,
  InkVideoOnPageLook,
  InkWhiteboardMinimapLook
} from '../tools/InkToolLooks';

/** One element in the gallery: its id in design/elements and its name there. */
export class InkGalleryEntry {
  id: string = '';
  name: string = '';
  group: number = 1;

  constructor(id: string, name: string, group: number) {
    this.id = id;
    this.name = name;
    this.group = group;
  }
}

/** The widths the gallery shows an element at (vp). */
export class InkGalleryDevice {
  id: string = '';
  name: string = '';
  /** 0: the whole window. */
  width: number = 0;

  constructor(id: string, name: string, width: number) {
    this.id = id;
    this.name = name;
    this.width = width;
  }
}

/**
 * The component gallery (Phase 3 gate: "a component gallery per platform matches its own design").
 * Every element of the library has an entry, drawn in each of the six themes, in its states from
 * its element page, at the width of a phone (and a foldable's outer screen), a foldable's inner
 * screen or a tablet. Debug builds open it from Settings › Crash reports.
 */
export class InkGalleryCatalog {
  static readonly ENTRIES: InkGalleryEntry[] = [
    new InkGalleryEntry('switch', 'Switch', 1),
    new InkGalleryEntry('button', 'Button', 1),
    new InkGalleryEntry('checkbox', 'Checkbox', 1),
    new InkGalleryEntry('segmented-control', 'Segmented control', 1),
    new InkGalleryEntry('tabs', 'Tabs', 1),
    new InkGalleryEntry('slider', 'Slider', 1),
    new InkGalleryEntry('stepper', 'Stepper', 1),
    new InkGalleryEntry('text-field', 'Text field', 1),
    new InkGalleryEntry('search-field', 'Search field', 1),
    new InkGalleryEntry('tag-chip', 'Tag chip', 1),
    new InkGalleryEntry('filter-menu-chip', 'Filter menu chip', 1),
    new InkGalleryEntry('choice-card', 'Choice card', 1),
    new InkGalleryEntry('date-quick-picks', 'Date quick picks', 1),
    new InkGalleryEntry('calendar', 'Calendar', 1),
    new InkGalleryEntry('composer', 'Composer', 1),
    new InkGalleryEntry('dialog', 'Dialog', 1),
    new InkGalleryEntry('font-picker', 'Font picker', 1),
    new InkGalleryEntry('sheet', 'Sheet', 2),
    new InkGalleryEntry('popover', 'Popover', 2),
    new InkGalleryEntry('list-menu', 'List menu', 2),
    new InkGalleryEntry('card', 'Card', 2),
    new InkGalleryEntry('section-header', 'Section header', 2),
    new InkGalleryEntry('find-bar', 'Find bar', 2),
    new InkGalleryEntry('toolbar', 'Toolbar', 2),
    new InkGalleryEntry('tab-bar', 'Tab bar (phones)', 2),
    new InkGalleryEntry('sidebar', 'Sidebar (tablets, a foldable opened)', 2),
    new InkGalleryEntry('side-panel', 'Side panel', 2),
    new InkGalleryEntry('edit-bar', 'Edit bar', 2),
    new InkGalleryEntry('document-tabs', 'Document tabs (tablets)', 2),
    new InkGalleryEntry('floating-window', 'Floating window (tablets)', 2),
    new InkGalleryEntry('quick-switcher', 'Quick switcher', 2),
    new InkGalleryEntry('split-view', 'Split view (tablets, a foldable opened)', 2),
    new InkGalleryEntry('page-position-pill', 'Page position pill', 2),
    new InkGalleryEntry('banner', 'Banner', 3),
    new InkGalleryEntry('toast', 'Toast', 3),
    new InkGalleryEntry('tip', 'Tip', 3),
    new InkGalleryEntry('sync-status', 'Sync status', 3),
    new InkGalleryEntry('progress', 'Progress', 3),
    new InkGalleryEntry('empty-state', 'Empty state', 3),
    new InkGalleryEntry('context-bar', 'Context bar', 3),
    new InkGalleryEntry('badge', 'Badge', 3),
    new InkGalleryEntry('reminder-card', 'Reminder card', 3),
    new InkGalleryEntry('stat-tile', 'Stat tile', 3),
    new InkGalleryEntry('numbered-steps', 'Numbered steps', 3),
    new InkGalleryEntry('consent-sheet', 'Consent sheet', 3),
    new InkGalleryEntry('list-row', 'List row', 4),
    new InkGalleryEntry('settings-rows', 'Settings rows', 4),
    new InkGalleryEntry('notebook-tile', 'Notebook tile', 4),
    new InkGalleryEntry('cover-picker', 'Cover picker', 4),
    new InkGalleryEntry('folder-look-picker', 'Folder look picker', 4),
    new InkGalleryEntry('search-result', 'Search result', 4),
    new InkGalleryEntry('trash-row', 'Trash row', 4),
    new InkGalleryEntry('version-history', 'Version history', 4),
    new InkGalleryEntry('quick-capture', 'Quick capture', 4),
    new InkGalleryEntry('template-tile', 'Template tile', 4),
    new InkGalleryEntry('swatch', 'Swatch', 5),
    new InkGalleryEntry('width-picker', 'Width picker', 5),
    new InkGalleryEntry('width-slider', 'Width slider', 5),
    new InkGalleryEntry('tool-button', 'Tool button', 5),
    new InkGalleryEntry('tool-tray', 'Tool tray (pen panel)', 5),
    new InkGalleryEntry('pen-box', 'Pen box', 5),
    new InkGalleryEntry('color-picker', 'Color picker', 5),
    new InkGalleryEntry('quick-palette', 'Quick palette', 5),
    new InkGalleryEntry('tool-options-panel', 'Tool options panel', 5),
    new InkGalleryEntry('shape-picker', 'Shape picker', 5),
    new InkGalleryEntry('layers-panel', 'Layers panel', 5),
    new InkGalleryEntry('add-page-options', 'Add page options', 5),
    new InkGalleryEntry('sticker-picker', 'Sticker picker', 5),
    new InkGalleryEntry('lock-badge', 'Lock badge', 5),
    new InkGalleryEntry('page-strip', 'Page strip', 5),
    new InkGalleryEntry('page-thumbnail', 'Page thumbnail', 5),
    new InkGalleryEntry('outline', 'Outline', 5),
    new InkGalleryEntry('zoom-window', 'Zoom window', 5),
    new InkGalleryEntry('lasso-selection', 'Lasso selection', 5),
    new InkGalleryEntry('ruler', 'Ruler', 5),
    new InkGalleryEntry('guide-line', 'Guide line', 5),
    new InkGalleryEntry('laser-pointer', 'Laser pointer', 5),
    new InkGalleryEntry('finger-chip', 'Finger chip', 5),
    new InkGalleryEntry('text-box', 'Text box', 5),
    new InkGalleryEntry('table', 'Table', 5),
    new InkGalleryEntry('link-chip', 'Link chip', 5),
    new InkGalleryEntry('whiteboard-minimap', 'Whiteboard minimap', 5),
    new InkGalleryEntry('connector', 'Connector', 5),
    new InkGalleryEntry('tape-strip', 'Tape strip', 5),
    new InkGalleryEntry('presence-cursor', 'Presence cursor', 5),
    new InkGalleryEntry('sticky-note', 'Sticky note', 5),
    new InkGalleryEntry('video-on-page', 'Video on the page', 5),
    new InkGalleryEntry('live-math-answer', 'Live math answer', 5),
    new InkGalleryEntry('formula-graph', 'Formula and graph', 5),
    new InkGalleryEntry('editor-blocks', 'Editor blocks', 6),
    new InkGalleryEntry('format-bar', 'Format bar', 6),
    new InkGalleryEntry('link-suggestions', 'Link suggestions', 6),
    new InkGalleryEntry('backlinks', 'Backlinks', 6),
    new InkGalleryEntry('note-info', 'Note info', 6),
    new InkGalleryEntry('local-graph', 'Local graph', 6),
    new InkGalleryEntry('table-view', 'Table view', 6),
    new InkGalleryEntry('kanban-board', 'Kanban board', 6),
    new InkGalleryEntry('presenter-bar', 'Presenter bar', 6),
    new InkGalleryEntry('pdf-selection-menu', 'PDF selection menu', 6),
    new InkGalleryEntry('highlight-colors', 'Highlight colors', 6),
    new InkGalleryEntry('extra-margin', 'Extra margin', 6),
    new InkGalleryEntry('excerpt', 'Excerpt', 6),
    new InkGalleryEntry('pdf-form-field', 'PDF form field', 6),
    new InkGalleryEntry('epub-reader-settings', 'ePub reader settings', 6),
    new InkGalleryEntry('look-up-card', 'Look up card', 6),
    new InkGalleryEntry('flashcard', 'Flashcard', 7),
    new InkGalleryEntry('review-buttons', 'Review buttons', 7),
    new InkGalleryEntry('study-statistics', 'Study statistics', 7),
    new InkGalleryEntry('streak', 'Streak', 7),
    new InkGalleryEntry('study-timer', 'Study timer', 7),
    new InkGalleryEntry('deck-tile', 'Deck tile', 7),
    new InkGalleryEntry('quiz', 'Quiz', 7),
    new InkGalleryEntry('card-mark', 'Card mark', 7),
    new InkGalleryEntry('writing-pad', 'Writing pad', 7),
    new InkGalleryEntry('task-row', 'Task row', 7),
    new InkGalleryEntry('recording-bar', 'Recording bar', 8),
    new InkGalleryEntry('audio-player', 'Audio player', 8),
    new InkGalleryEntry('transcript', 'Transcript', 8),
    new InkGalleryEntry('assistant-messages', 'Assistant messages', 8),
    new InkGalleryEntry('recognition-result', 'Recognition result', 8),
    new InkGalleryEntry('ask-card', 'Ask card', 8),
    new InkGalleryEntry('note-views-panel', 'Note views panel', 8),
    new InkGalleryEntry('camera-controls', 'Camera controls', 9),
    new InkGalleryEntry('crop-handles', 'Crop handles', 9),
    new InkGalleryEntry('qr-pairing', 'QR pairing', 9),
    new InkGalleryEntry('recovery-code', 'Recovery code', 9),
    new InkGalleryEntry('device-row', 'Device row', 9),
    new InkGalleryEntry('sharing-row', 'Sharing row', 9),
    new InkGalleryEntry('author-colors', 'Author colors (proposal)', 9),
    new InkGalleryEntry('app-lock', 'App lock', 9),
    new InkGalleryEntry('onboarding-step', 'Onboarding step', 9),
    new InkGalleryEntry('widget', 'Widget (service widget)', 10),
    new InkGalleryEntry('live-activity', 'Live view', 10),
    new InkGalleryEntry('control-center-control', 'Control Center control (not on HarmonyOS)', 10)
  ];

  static readonly DEVICES: InkGalleryDevice[] = [
    new InkGalleryDevice('phone', 'Phone · foldable outer', 360),
    new InkGalleryDevice('foldable', 'Foldable inner', 720),
    new InkGalleryDevice('tablet', 'Tablet', 0)
  ];

  static readonly THEME_NAMES: string[] = ['Light', 'Dark', 'Paper', 'High contrast light', 'High contrast dark',
    'E-ink'];
}

@Component
export struct InkGallery {
  @State device: string = 'phone';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onClose: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: 'Close',
          variant: InkButtonVariant.ICON,
          icon: $r('sys.media.ohos_ic_public_cancel'),
          onTap: () => this.onClose()
        })
          .id('gallery-close')
        ForEach(InkGalleryCatalog.DEVICES, (d: InkGalleryDevice) => {
          InkButton({
            label: d.name,
            variant: d.id === this.device ? InkButtonVariant.PRIMARY : InkButtonVariant.SECONDARY,
            onTap: () => {
              this.device = d.id;
            }
          })
            .id(`gallery-device-${d.id}`)
        }, (d: InkGalleryDevice) => d.id)
      }
      .padding(Spacing.s4)

      List({ space: Spacing.s8 }) {
        ForEach(InkGalleryCatalog.ENTRIES, (e: InkGalleryEntry) => {
          ListItem() {
            Column({ space: Spacing.s3 }) {
              Text(`${e.group}. ${e.name}`)
                .fontSize(TypeSize.title)
                .lineHeight(LineHeight.title)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .accessibilityLevel('yes')
              ForEach(InkTheme.IDS, (theme: string, i: number) => {
                Column({ space: Spacing.s2 }) {
                  Text(InkGalleryCatalog.THEME_NAMES[i])
                    .fontSize(TypeSize.footnote)
                    .fontColor(InkTheme.colors(InkTheme.modeOf(theme)).onSurfaceMuted)
                  InkGallerySamples({ entry: e.id, theme: theme })
                }
                .width(this.panelWidth())
                .padding(Spacing.s4)
                .borderRadius(Radius.l)
                .backgroundColor(InkTheme.colors(InkTheme.modeOf(theme)).surface)
                .alignItems(HorizontalAlign.Start)
                .id(`gallery-${e.id}-${theme}`)
              }, (theme: string) => theme)
            }
            .alignItems(HorizontalAlign.Start)
            .id(`gallery-${e.id}`)
          }
        }, (e: InkGalleryEntry) => e.id)
      }
      .layoutWeight(1)
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
      .id('gallery-list')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private panelWidth(): Length {
    for (const d of InkGalleryCatalog.DEVICES) {
      if (d.id === this.device && d.width > 0) {
        return d.width;
      }
    }
    return '100%';
  }

  private c(): ThemeColors {
    return InkTheme.colors(this.appColorMode);
  }
}

/** Line icons for the gallery (24-unit grid, as the app's IconPaths). */
const GALLERY_PEN: string = 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z';
const GALLERY_UNDO: string = 'M 9 7 L 4 12 L 9 17 M 4 12 L 15 12 C 18 12 20 14 20 17';
const GALLERY_SEARCH: string = 'M 10 4 A 6 6 0 1 1 10 16 A 6 6 0 1 1 10 4 M 15 15 L 20 20';
/** Pen colors from the stored palette (the same in every theme), and their names. */
const GALLERY_INKS: string[] = ['#1A1A1A', '#1F5FBF', '#D62828', '#FFFFFF'];
const GALLERY_INK_NAMES: string[] = ['Black', 'Blue', 'Red', 'White'];
const GALLERY_PRESENTER: InkPresenterButton[] = [
  new InkPresenterButton('previous', 'M 15 5 L 8 12 L 15 19', 'Previous slide'),
  new InkPresenterButton('next', 'M 9 5 L 16 12 L 9 19', 'Next slide'),
  new InkPresenterButton('pen', 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z', 'Pen', true),
  new InkPresenterButton('laser', 'M 12 9 L 12 9.5', 'Laser pointer', false),
  new InkPresenterButton('export', 'M 12 4 L 12 15 M 7 10 L 12 15 L 17 10', 'Export as PDF', undefined, false)
];
const GALLERY_SELECTION: InkSelectionAction[] = [
  new InkSelectionAction('copy', 'Copy', false),
  new InkSelectionAction('note', 'Add note'),
  new InkSelectionAction('lookup', 'Look up')
];
const GALLERY_LOOKUP: InkLookUpAction[] = [
  new InkLookUpAction('book', 'M 10 4 A 6 6 0 1 1 10 16 A 6 6 0 1 1 10 4 M 15 15 L 20 20', 'Search this book, 6 results'),
  new InkLookUpAction('web', 'M 12 3 A 9 9 0 1 1 12 21 A 9 9 0 1 1 12 3', 'Search the web', false)
];
const GALLERY_LEVELS: number[] = [0.3, 0.6, 0.9, 0.5, 0.7, 0.4, 0.8, 0.6, 0.3, 0.5, 0.9, 0.7, 0.4, 0.6, 0.2];
const GALLERY_CROP: InkLabelAction[] = [new InkLabelAction('Find edges', true, 'edges'),
  new InkLabelAction('Rotate', true, 'rotate')];
const GALLERY_RECOVERY: InkLabelAction[] = [new InkLabelAction('Copy', true, 'copy'),
  new InkLabelAction('Save as file', true, 'save')];
const GALLERY_LOCK: InkLabelAction[] = [new InkLabelAction('Use PIN', true, 'pin'),
  new InkLabelAction('Quick note', true, 'quick')];
const GALLERY_PALETTE: InkPaletteItem[] = [
  new InkPaletteItem('blue', 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z', 'Blue fountain pen', '#1F5FBF', true),
  new InkPaletteItem('red', 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z', 'Red ballpoint', '#D62828'),
  new InkPaletteItem('yellow', 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z', 'Yellow highlighter', '#FFE45C'),
  new InkPaletteItem('eraser', 'M 4 16 L 12 8 L 18 14 L 12 20 Z', 'Eraser'),
  new InkPaletteItem('lasso', 'M 6 12 C 6 6 18 6 18 12 C 18 18 6 18 6 12', 'Lasso'),
  new InkPaletteItem('undo', 'M 9 7 L 4 12 L 9 17 M 4 12 L 15 12', 'Undo', '', false, false)
];

/** An element's states from its element page, in one theme. */
@Component
struct InkGallerySamples {
  @Prop entry: string = '';
  @Prop theme: string = '';
  @State switchOn: boolean = true;
  @State checked: boolean = true;
  @State taskDone: boolean = false;
  @State taps: number = 0;
  @State segment: number = 0;
  @State tab: number = 0;
  @State retention: number = 90;
  @State retentionEnd: number = -1;
  @State textSize: number = 3;
  @State perDay: number = 20;
  @State server: string = 'sync.inkstead.org';
  @State query: string = '';
  @State homework: boolean = true;
  @State tags: string[] = ['biology', 'exam'];
  @State place: number = 0;
  @State hand: number = 1;
  @State pick: number = 1;
  @State chosenDay: string = InkCalendarMath.today();
  @State shownYear: number = new Date().getFullYear();
  @State shownMonth: number = new Date().getMonth();
  @State ask: string = '';
  @State voice: InkRecording = InkRecording.OFF;
  @State line: string = 'Hand in lab report due:tomorrow +biology';
  @State answer: string = '';
  @State font: string = 'Atkinson Hyperlegible';
  @State sheetOpen: boolean = false;
  @State popoverOpen: boolean = false;
  @State overdueFolded: boolean = false;
  @State findQuery: string = 'pendulum';
  @State findAt: number = 1;
  @State fingerOn: boolean = false;
  @State tabAt: number = 1;
  @State sidebarPlace: string = 'physics';
  @State inkAt: number = 1;
  @State widthAt: number = 1;
  @State widthMm: number = 0.7;
  @State toolAt: number = 0;
  @State fingerDraw: boolean = false;
  @State trayCollapsed: boolean = false;
  @State trayPen: number = 0;
  @State penAt: number = 0;
  @State wetness: number = 60;
  @State colorTab: number = 0;
  @State dropper: boolean = false;
  @State eraseAt: number = 0;
  @State eraseHighlighter: boolean = true;
  @State shapeAt: number = 0;
  @State stickerTab: number = 0;
  @State layerAt: number = 0;
  @State layerShown: boolean = false;
  @State paperAt: number = 0;
  @State pageAt: number = 48;
  @State blockTaskDone: boolean = false;
  @State bold: boolean = true;
  @State highlightAt: number = 0;
  @State pageColorAt: number = 1;
  @State flashOn: boolean = false;
  @State ratioAt: number = 0;
  @State altAt: number = 0;
  @State viewAt: number = 1;
  @State itemDone: boolean = false;
  @State cardTurned: boolean = false;
  @State presetAt: number = 0;
  @State markOpen: boolean = false;
  @State taskRowDone: boolean = false;
  @State openTab: number = 0;
  @State splitDragging: boolean = false;
  @State stepAt: number = 1;
  @State consentTick: boolean = true;
  @State lockAfter: number = 0;
  @State syncMobile: boolean = false;
  @State cover: number = 1;
  @State folderSymbol: number = 0;
  @State version: number = 1;
  @State template: number = 0;
  @State picked: boolean = false;
  @State folders: InkFilterValue[] = [new InkFilterValue('Biology', 12), new InkFilterValue('Chemistry', 4),
    new InkFilterValue('Very long folder name from last year', 2)];

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.entry === 'switch') {
        Row({ space: Spacing.s4 }) {
          InkSwitch({ isOn: false, label: 'Off', theme: this.theme })
          InkSwitch({ isOn: true, label: 'On', theme: this.theme })
          InkSwitch({ isOn: false, available: false, label: 'Disabled, off', theme: this.theme })
          InkSwitch({ isOn: true, available: false, label: 'Disabled, on', theme: this.theme })
        }
        InkSwitchRow({
          title: 'Show streak',
          hint: 'On the Study screen',
          isOn: this.switchOn,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.switchOn = on;
          }
        })
          .id(`gallery-switch-row-${this.theme}`)
        InkSwitchRow({ title: 'Sync over mobile data', isOn: false, available: false, theme: this.theme })
      } else if (this.entry === 'button') {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({ label: 'Import PDF', variant: InkButtonVariant.PRIMARY, theme: this.theme,
            onTap: () => { this.taps++; } })
            .id(`gallery-button-primary-${this.theme}`)
          InkButton({ label: 'Choose folder', variant: InkButtonVariant.SECONDARY, theme: this.theme })
          InkButton({ label: 'Cancel', variant: InkButtonVariant.QUIET, theme: this.theme })
          InkButton({ label: 'Delete forever', variant: InkButtonVariant.DANGER, theme: this.theme })
          InkButton({ label: 'Remove', variant: InkButtonVariant.QUIET_DANGER, theme: this.theme })
          InkButton({ label: 'More', variant: InkButtonVariant.ICON, icon: $r('sys.media.ohos_ic_public_more'),
            theme: this.theme })
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({ label: 'Import PDF', variant: InkButtonVariant.PRIMARY, available: false, theme: this.theme })
          InkButton({ label: 'Choose folder', variant: InkButtonVariant.SECONDARY, available: false,
            theme: this.theme })
          InkButton({ label: 'Cancel', variant: InkButtonVariant.QUIET, available: false, theme: this.theme })
          InkButton({ label: 'Delete forever', variant: InkButtonVariant.DANGER, available: false, theme: this.theme })
          InkButton({ label: 'Remove', variant: InkButtonVariant.QUIET_DANGER, available: false, theme: this.theme })
          InkButton({ label: 'More', variant: InkButtonVariant.ICON, icon: $r('sys.media.ohos_ic_public_more'),
            available: false, theme: this.theme })
        }
        Text(`${this.taps}`)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-button-taps-${this.theme}`)
      } else if (this.entry === 'checkbox') {
        Row({ space: Spacing.s4 }) {
          InkCheckbox({ isOn: false, label: 'Off', theme: this.theme })
          InkCheckbox({ isOn: true, label: 'On', theme: this.theme })
          InkCheckbox({ isOn: false, available: false, label: 'Disabled, off', theme: this.theme })
          InkCheckbox({ isOn: true, available: false, label: 'Disabled, on', theme: this.theme })
        }
        InkCheckboxRow({
          label: 'Hand in the lab report',
          meta: 'Tomorrow · Biology',
          task: true,
          isOn: this.taskDone,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.taskDone = on;
          }
        })
          .id(`gallery-checkbox-task-${this.theme}`)
        InkCheckboxRow({
          label: 'Back up recordings',
          isOn: this.checked,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.checked = on;
          }
        })
        InkCheckboxRow({ label: 'Back up the models', isOn: false, available: false, theme: this.theme })
      } else if (this.entry === 'segmented-control') {
        InkSegmentedControl({
          segments: [new InkSegment('Pages'), new InkSegment('Outline'), new InkSegment('Bookmarks')],
          selected: this.segment,
          theme: this.theme,
          onSelect: (i: number) => {
            this.segment = i;
          }
        })
          .id(`gallery-segmented-${this.theme}`)
        InkSegmentedControl({
          segments: [new InkSegment('Short'), new InkSegment('Detailed'), new InkSegment('Key points'),
            new InkSegment('Action items')],
          selected: 1,
          theme: this.theme
        })
        InkSegmentedControl({
          segments: [new InkSegment('Grid', $r('sys.media.ohos_ic_public_albums')),
            new InkSegment('List', $r('sys.media.ohos_ic_public_text'))],
          selected: 0,
          theme: this.theme
        })
        InkSegmentedControl({
          segments: [new InkSegment('Pages'), new InkSegment('Outline')],
          selected: 0,
          available: false,
          theme: this.theme
        })
      } else if (this.entry === 'tabs') {
        InkTabs({
          labels: ['Decks', 'Statistics'],
          selected: this.tab,
          theme: this.theme,
          onSelect: (i: number) => {
            this.tab = i;
          },
          view: (i: number) => {
            this.tabView(i)
          }
        })
          .height(160)
          .id(`gallery-tabs-${this.theme}`)
        InkTabs({ labels: ['Decks', 'Statistics', 'Review'], selected: 0, available: false, theme: this.theme,
          view: (i: number) => {
            this.tabView(i)
          }
        })
          .height(120)
      } else if (this.entry === 'slider') {
        InkSliderRow({
          label: 'Target retention',
          hint: 'You remember 9 in 10 cards; about 40 reviews a day.',
          valueText: `${this.retention} %`,
          value: this.retention,
          min: 70,
          max: 97,
          theme: this.theme,
          onValue: (v: number) => {
            this.retention = Math.round(v);
          },
          onValueEnd: (v: number) => {
            this.retentionEnd = Math.round(v);
          }
        })
          .id(`gallery-slider-${this.theme}`)
        // What onValue and onValueEnd last gave: the same after a release (the device test reads them).
        Text(`${this.retention} ${this.retentionEnd}`)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-slider-values-${this.theme}`)
        InkSliderRow({
          label: 'Text size',
          value: this.textSize,
          min: 1,
          max: 5,
          step: 1,
          stops: true,
          theme: this.theme,
          onValue: (v: number) => {
            this.textSize = v;
          }
        })
        Row({ space: Spacing.s3 }) {
          Text('g = 2')
            .fontSize(TypeSize.body)
            .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
          InkSlider({ value: 2, min: -5, max: 5, step: 0.1, label: 'g', theme: this.theme })
            .layoutWeight(1)
        }
        .width('100%')
        InkSliderRow({ label: 'Eye comfort', value: 40, available: false, theme: this.theme })
      } else if (this.entry === 'stepper') {
        InkStepperRow({
          label: 'New cards a day',
          value: this.perDay,
          min: 0,
          max: 100,
          theme: this.theme,
          onValue: (v: number) => {
            this.perDay = v;
          }
        })
          .id(`gallery-stepper-${this.theme}`)
        Text(`${this.perDay}`)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-stepper-value-${this.theme}`)
        InkStepperRow({ label: 'Maximum reviews', hint: 'In steps of 10', value: 200, min: 10, max: 200, step: 10,
          theme: this.theme })
        Row({ space: Spacing.s4 }) {
          InkStepper({ value: 0, min: 0, max: 10, label: 'At the limit', theme: this.theme })
          InkStepper({ value: 5, label: 'Disabled', available: false, theme: this.theme })
        }
      } else if (this.entry === 'text-field') {
        InkTextField({
          label: 'Server address',
          value: this.server,
          placeholder: 'sync.example.org',
          hint: 'Your own Inkstead Sync server.',
          theme: this.theme,
          onValue: (v: string) => {
            this.server = v;
          }
        })
          .id(`gallery-text-field-${this.theme}`)
        InkTextField({ label: 'Notebook name', value: '', error: 'A notebook needs a name.', theme: this.theme })
        InkTextField({ label: 'New password', value: 'correct horse', kind: InkTextFieldKind.NEW_PASSWORD, strength: 2,
          strengthText: 'Fair', theme: this.theme })
        InkTextField({ label: 'Cue', value: 'What does the mitochondrion do?', kind: InkTextFieldKind.MULTI_LINE,
          theme: this.theme })
        InkTextField({ label: 'Due date', optional: true, placeholder: 'Tomorrow', theme: this.theme })
        InkTextField({ label: 'Server address', value: 'sync.inkstead.org', available: false, theme: this.theme })
      } else if (this.entry === 'search-field') {
        InkSearchField({
          value: this.query,
          placeholder: 'Search notes and handwriting',
          theme: this.theme,
          onQuery: (q: string) => {
            this.query = q;
          }
        })
          .id(`gallery-search-${this.theme}`)
        InkSearchField({ placeholder: 'Search templates', action: 'Search', theme: this.theme })
        InkSearchField({ placeholder: 'Search settings', available: false, theme: this.theme })
      } else if (this.entry === 'tag-chip') {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkTagChip({ label: 'homework', selected: this.homework, theme: this.theme,
            onTap: () => {
              this.homework = !this.homework;
            } })
            .id(`gallery-tag-chip-${this.theme}`)
          InkTagChip({ label: 'lab', selectable: false, dot: '#2A9D4B', theme: this.theme })
          ForEach(this.tags, (t: string) => {
            InkTagChip({ label: t, selectable: false, clearable: true, theme: this.theme,
              onClear: () => {
                this.tags = this.tags.filter((x: string) => x !== t);
              } })
          }, (t: string) => t)
          InkTagChip({ label: 'Speaker 1', count: 14, selected: true, theme: this.theme })
          InkTagChip({ label: 'tomorrow', selectable: false, theme: this.theme })
          InkTagChip({ label: 'mitochondria', selected: true, theme: this.theme })
          InkTagChip({ label: 'archived', available: false, theme: this.theme })
          InkNewChip({ label: 'New', theme: this.theme })
        }
      } else if (this.entry === 'filter-menu-chip') {
        Scroll() {
          Row({ space: Spacing.s2 }) {
            InkFilterMenuChip({ name: 'Kind', values: [new InkFilterValue('Notebooks', 30),
              new InkFilterValue('PDFs', 8)], theme: this.theme })
            InkFilterMenuChip({
              name: 'Folder',
              values: this.folders,
              theme: this.theme,
              onToggle: (i: number, on: boolean) => {
                const next = this.folders.map((v: InkFilterValue) => new InkFilterValue(v.label, v.count, v.checked));
                next[i].checked = on;
                this.folders = next;
              },
              onClear: () => {
                this.folders = this.folders.map((v: InkFilterValue) => new InkFilterValue(v.label, v.count, false));
              }
            })
              .id(`gallery-filter-chip-${this.theme}`)
            InkFilterMenuChip({ name: 'Tag', values: [new InkFilterValue('homework', 3, true),
              new InkFilterValue('exam', 5, true)], theme: this.theme })
            InkFilterMenuChip({ name: 'Date', values: [], available: false, theme: this.theme })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      } else if (this.entry === 'choice-card') {
        InkChoiceCard({ title: 'On this device', badge: 'Recommended', line: 'Your notes stay here.',
          selected: this.place === 0, group: `place-${this.theme}`, theme: this.theme,
          onChoose: () => {
            this.place = 0;
          } })
          .id(`gallery-choice-card-${this.theme}`)
        InkChoiceCard({ title: 'In a cloud folder', line: 'Dropbox, OneDrive or WebDAV.', selected: this.place === 1,
          group: `place-${this.theme}`, theme: this.theme,
          onChoose: () => {
            this.place = 1;
          } })
          .id(`gallery-choice-card-2-${this.theme}`)
        InkChoiceCard({ title: 'Inkstead Sync', line: 'End-to-end encrypted.', notYet: 'Not available yet',
          group: `place-${this.theme}`, theme: this.theme })
        Row({ space: Spacing.s2 }) {
          InkChoiceCard({ title: 'Left hand', selected: this.hand === 0, group: `hand-${this.theme}`,
            theme: this.theme, onChoose: () => {
              this.hand = 0;
            } })
            .layoutWeight(1)
          InkChoiceCard({ title: 'Right hand', badge: 'Suggested', selected: this.hand === 1,
            group: `hand-${this.theme}`, theme: this.theme, onChoose: () => {
              this.hand = 1;
            } })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else if (this.entry === 'date-quick-picks') {
        InkDateQuickPicks({
          picks: ['Today', 'Tomorrow', 'Next week', 'Pick a date…', 'No date'],
          chosen: this.pick,
          theme: this.theme,
          onPick: (i: number) => {
            this.pick = i;
          }
        })
          .id(`gallery-date-picks-${this.theme}`)
        Column() {
          InkDateRow({ icon: $r('sys.media.ohos_ic_public_clock'), label: 'Remind me', value: '9:00',
            theme: this.theme })
          InkDateRow({ icon: $r('sys.media.ohos_ic_public_restore'), label: 'Repeat', value: 'Never',
            theme: this.theme })
          InkDateRow({ icon: $r('sys.media.ohos_ic_public_ok'), label: 'Priority', value: 'None',
            reason: 'Notifications are off', divider: false, theme: this.theme })
        }
        .width('100%')
      } else if (this.entry === 'calendar') {
        InkCalendarMonth({
          year: this.shownYear,
          month: this.shownMonth,
          chosen: this.chosenDay,
          marked: [InkCalendarMath.ymd(this.shownYear, this.shownMonth, 3),
            InkCalendarMath.ymd(this.shownYear, this.shownMonth, 17)],
          theme: this.theme,
          onChoose: (ymd: string) => {
            this.chosenDay = ymd;
          },
          onMonth: (delta: number) => {
            const d = new Date(this.shownYear, this.shownMonth + delta, 1);
            this.shownYear = d.getFullYear();
            this.shownMonth = d.getMonth();
          }
        })
          .id(`gallery-calendar-${this.theme}`)
        InkWeekStrip({ marked: [InkCalendarMath.today()], theme: this.theme })
        InkWeekColumns({
          entries: [new InkCalendarEntry(InkCalendarMath.today(), '9:00', 'Biology lab'),
            new InkCalendarEntry(InkCalendarMath.today(), '14:00', 'Study group')],
          stacked: true,
          theme: this.theme
        })
        InkStudyYear({
          studied: [InkCalendarMath.today()],
          summary: 'Studied on 1 day of the last year.',
          theme: this.theme
        })
      } else if (this.entry === 'composer') {
        InkComposer({
          kind: InkComposerKind.CHAT,
          value: this.ask,
          placeholder: 'Ask about your notes',
          theme: this.theme,
          onValue: (v: string) => {
            this.ask = v;
          },
          onSend: () => {
            this.ask = '';
          }
        })
          .id(`gallery-composer-${this.theme}`)
        InkComposer({
          kind: InkComposerKind.VOICE,
          placeholder: 'Voice note',
          recording: this.voice,
          seconds: 7,
          theme: this.theme,
          onRecordStart: (locked: boolean) => {
            this.voice = locked ? InkRecording.LOCKED : InkRecording.HELD;
          },
          onRecordLock: () => {
            this.voice = InkRecording.LOCKED;
          },
          onRecordCancel: () => {
            this.voice = InkRecording.OFF;
          },
          onRecordSend: () => {
            this.voice = InkRecording.OFF;
          }
        })
        InkComposer({
          kind: InkComposerKind.QUICK_ADD,
          value: this.line,
          theme: this.theme,
          onValue: (v: string) => {
            this.line = v;
          }
        })
      } else if (this.entry === 'dialog') {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({ label: 'Delete recording…', variant: InkButtonVariant.SECONDARY, theme: this.theme,
            onTap: () => this.showDialog(0) })
            .id(`gallery-dialog-${this.theme}`)
          InkButton({ label: 'Two ways…', variant: InkButtonVariant.SECONDARY, theme: this.theme,
            onTap: () => this.showDialog(1) })
          InkButton({ label: 'Rename…', variant: InkButtonVariant.SECONDARY, theme: this.theme,
            onTap: () => this.showDialog(2) })
        }
        Text(this.answer)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-dialog-answer-${this.theme}`)
      } else if (this.entry === 'font-picker') {
        InkFontMenu({
          fonts: [new InkFont('System', ''), new InkFont('Atkinson Hyperlegible', 'Atkinson Hyperlegible'),
            new InkFont('Noto Naskh Arabic', 'Noto Naskh Arabic'), new InkFont('Lexend', 'Lexend', false)],
          current: this.font,
          theme: this.theme,
          onPick: (f: InkFont) => {
            this.font = f.name;
          }
        })
          .id(`gallery-font-menu-${this.theme}`)
        InkFontRow({ font: new InkFont('Lexend', 'Lexend'), preview: 'Mitochondria make the energy of the cell.',
          details: 'SIL Open Font License · 180 KB', state: InkFontState.GET, theme: this.theme })
        InkFontRow({ font: new InkFont('Literata', 'Literata'), preview: 'Mitochondria make the energy of the cell.',
          details: 'SIL Open Font License · 420 KB', state: InkFontState.DOWNLOADING, progress: 40, theme: this.theme })
        InkFontRow({ font: new InkFont('Inter', 'Inter'), details: '310 KB · used in 4 notes', state: InkFontState.USED,
          theme: this.theme })
        InkFontRow({ font: new InkFont('Lora', 'Lora'), details: '260 KB · used in no note',
          state: InkFontState.REMOVABLE, divider: false, theme: this.theme })
      } else if (this.entry === 'sheet') {
        // The overlays take the app's theme when they open (the system draws them above the page).
        InkButton({ label: 'New folder…', variant: InkButtonVariant.SECONDARY, theme: this.theme,
          onTap: () => {
            this.sheetOpen = true;
          } })
          .id(`gallery-sheet-${this.theme}`)
          .bindSheet($$this.sheetOpen, this.sheetContent(), InkOverlay.sheet({
            height: SheetSize.MEDIUM,
            dragBar: true,
            onDisappear: () => {
              this.sheetOpen = false;
            }
          }))
      } else if (this.entry === 'popover') {
        InkButton({ label: 'Pen settings', variant: InkButtonVariant.SECONDARY, theme: this.theme,
          onTap: () => {
            this.popoverOpen = !this.popoverOpen;
          } })
          .id(`gallery-popover-${this.theme}`)
          .bindPopup(this.popoverOpen, {
            builder: this.popoverContent(),
            popupColor: InkOverlay.popupColor(),
            enableArrow: true,
            mask: false,
            onStateChange: (e) => {
              if (!e.isVisible) {
                this.popoverOpen = false;
              }
            }
          })
      } else if (this.entry === 'list-menu') {
        InkButton({ label: 'Sort', variant: InkButtonVariant.SECONDARY, theme: this.theme })
          .id(`gallery-menu-${this.theme}`)
          .bindMenu(this.menuContent(), InkOverlay.menu())
      } else if (this.entry === 'card') {
        InkCard({ title: 'Synced', line: '4 devices · last change 2 minutes ago', theme: this.theme }) {
          InkButton({ label: 'Sync now', variant: InkButtonVariant.QUIET, theme: this.theme })
        }
        InkCard({ title: 'Import PDF', line: 'Bring in a PDF to read and write on', action: true, theme: this.theme,
          controlId: `gallery-card-action-${this.theme}`, onTap: () => {
            this.taps++;
          } })
        InkCard({ title: 'Not available yet', line: 'Inkstead Sync', available: false, theme: this.theme })
      } else if (this.entry === 'section-header') {
        InkSectionHeader({
          title: 'Overdue',
          kind: InkSectionHeaderKind.OVERDUE,
          count: 2,
          countText: '2 tasks',
          foldable: true,
          folded: this.overdueFolded,
          actionLabel: 'Move to today',
          theme: this.theme,
          controlId: `gallery-section-${this.theme}`,
          onFold: (f: boolean) => {
            this.overdueFolded = f;
          }
        })
        InkSectionHeader({ title: 'Today', count: 5, theme: this.theme })
        InkSectionHeader({ title: 'Sync', kind: InkSectionHeaderKind.SETTINGS, theme: this.theme })
      } else if (this.entry === 'find-bar') {
        InkFindBar({
          query: this.findQuery,
          placeholder: 'Find in notebook',
          countText: this.findQuery.length > 0 ? `${this.findAt} of 6` : '',
          hasMatches: this.findQuery.length > 0,
          focusFirst: false,
          theme: this.theme,
          controlId: `gallery-find-${this.theme}`,
          onQuery: (q: string) => {
            this.findQuery = q;
          },
          onPrevious: () => {
            this.findAt = this.findAt > 1 ? this.findAt - 1 : 6;
          },
          onNext: () => {
            this.findAt = this.findAt < 6 ? this.findAt + 1 : 1;
          }
        })
        InkFindBar({ query: 'phyx', placeholder: 'Find in notebook', countText: 'No matches', hasMatches: false,
          focusFirst: false, theme: this.theme })
      } else if (this.entry === 'toolbar') {
        InkToolbar({ title: 'Physics lab', context: 'Physics', showBack: true, theme: this.theme,
          controlId: `gallery-toolbar-${this.theme}` }) {
          InkToolbarButton({ icon: GALLERY_PEN, label: 'Draw with finger', on: this.fingerOn, theme: this.theme,
            onTap: () => {
              this.fingerOn = !this.fingerOn;
            } })
          InkToolbarButton({ icon: GALLERY_UNDO, label: 'Undo', theme: this.theme })
          InkToolbarButton({ icon: GALLERY_UNDO, label: 'Redo', available: false, theme: this.theme })
        }
        InkToolbar({ title: 'All notes', large: true, theme: this.theme })
      } else if (this.entry === 'tab-bar') {
        Row() {
          ForEach(['Today', 'Notes', 'Study', 'Tasks', 'Voice'], (label: string, i: number) => {
            Column() {
              InkTabBarItem({ icon: GALLERY_PEN, label: label, selected: i === this.tabAt, theme: this.theme })
            }
            .layoutWeight(1)
            .height(56)
            .onClick(() => {
              this.tabAt = i;
            })
          }, (label: string) => label)
        }
        .width('100%')
        .backgroundColor(InkTabBarLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).bar)
        .border({ width: { top: 1 }, color: { top: InkTabBarLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).divider } })
      } else if (this.entry === 'sidebar') {
        Column({ space: 2 }) {
          InkSidebarRow({ icon: GALLERY_SEARCH, label: 'Search', field: true, theme: this.theme })
          InkSidebarRow({ icon: GALLERY_PEN, label: 'All notes', count: '128', selected: this.sidebarPlace === 'all',
            theme: this.theme, onTap: () => {
              this.sidebarPlace = 'all';
            } })
          InkSidebarRow({ icon: GALLERY_PEN, label: 'Physics', count: '24', selected: this.sidebarPlace === 'physics',
            indent: 1, theme: this.theme, controlId: `gallery-sidebar-${this.theme}`, onTap: () => {
              this.sidebarPlace = 'physics';
            } })
          InkSidebarRow({ label: '#homework', count: '3', small: true, indent: 2, theme: this.theme })
          InkSidebarRow({ icon: GALLERY_PEN, label: 'Shared with me', available: false, theme: this.theme })
        }
        .width(264)
        .padding(Spacing.s2)
        .backgroundColor(InkSidebarLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).pane)
        .border({ width: { right: 1 }, color: { right: InkSidebarLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).edge } })
      } else if (this.entry === 'side-panel') {
        Column({ space: Spacing.s2 }) {
          InkSidePanelHeader({ title: 'Transcript', line: 'On this device · English', closeLabel: 'Close',
            theme: this.theme })
          Text('Pendulums swing with a period that depends on their length.')
            .fontSize(TypeSize.body)
            .fontColor(InkSidePanelLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).text)
        }
        .width(320)
        .padding(Spacing.s3)
        .backgroundColor(InkSidePanelLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).pane)
        .border({ width: { left: 1 }, color: { left: InkSidePanelLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).edge } })
      } else if (this.entry === 'edit-bar') {
        Row({ space: Spacing.s1 }) {
          ForEach(['Copy', 'Cut', 'Color', 'More'], (label: string, i: number) => {
            Text(label)
              .fontSize(TypeSize.footnote)
              .fontColor(i === 3 ? InkEditBarLook.of(this.sampleColors()).openLabel : InkEditBarLook.of(this.sampleColors()).label)
              .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
              .borderRadius(Radius.m)
              .backgroundColor(i === 3 ? InkEditBarLook.of(this.sampleColors()).open : '#00000000')
              .border(i === 3 ? { width: 1.5, color: InkEditBarLook.of(this.sampleColors()).openEdge } : { width: 0 })
          }, (label: string) => label)
        }
        .padding(4)
        .borderRadius(Radius.l)
        .backgroundColor(InkEditBarLook.of(this.sampleColors()).bar)
        .border({ width: 1, color: InkEditBarLook.of(this.sampleColors()).edge })
      } else if (this.entry === 'floating-window') {
        Column() {
          Row() {
            Column().width(36).height(4).borderRadius(Radius.full).backgroundColor(InkFloatingWindowLook.of(this.sampleColors()).grab)
          }
          .width('100%')
          .height(24)
          .justifyContent(FlexAlign.Center)
          Text('Lecture 4.pdf').fontSize(TypeSize.footnote).fontColor(InkFloatingWindowLook.of(this.sampleColors()).title)
          Blank()
        }
        .width(240)
        .height(160)
        .borderRadius(Radius.l)
        .backgroundColor(InkFloatingWindowLook.of(this.sampleColors()).fill)
        .border({ width: 1, color: InkFloatingWindowLook.of(this.sampleColors()).edge })
      } else if (this.entry === 'quick-switcher') {
        Column({ space: Spacing.s2 }) {
          InkSearchField({ placeholder: 'Go to a note', theme: this.theme })
          ForEach(['Pendulum', 'Lab 3: springs'], (name: string, i: number) => {
            Row() {
              Text(name).fontSize(TypeSize.body)
                .fontColor(i === 0 ? InkQuickSwitcherLook.of(this.sampleColors()).topText : InkQuickSwitcherLook.of(this.sampleColors()).name)
                .layoutWeight(1)
              Text('Physics').fontSize(TypeSize.caption).fontColor(InkQuickSwitcherLook.of(this.sampleColors()).place)
            }
            .width('100%')
            .padding(Spacing.s3)
            .borderRadius(Radius.m)
            .backgroundColor(i === 0 ? InkQuickSwitcherLook.of(this.sampleColors()).top : '#00000000')
            .border(i === 0 ? { width: 1.5, color: InkQuickSwitcherLook.of(this.sampleColors()).topEdge } : { width: 0 })
          }, (name: string) => name)
        }
        .width(320)
        .padding(Spacing.s3)
        .borderRadius(Radius.l)
        .backgroundColor(InkQuickSwitcherLook.of(this.sampleColors()).panel)
        .border({ width: 1, color: InkQuickSwitcherLook.of(this.sampleColors()).edge })
      } else if (this.entry === 'document-tabs') {
        Row({ space: Spacing.s1 }) {
          ForEach(['Physics lab', 'Lecture 4.pdf', 'Reading list'], (name: string, i: number) => {
            InkDocumentTab({ icon: GALLERY_PEN, label: name, open: i === this.openTab, closeLabel: `Close ${name}`,
              badge: i === 2 ? GALLERY_SEARCH : '', badgeLabel: 'Beside', theme: this.theme,
              controlId: `gallery-doc-tab-${i}-${this.theme}`, onOpen: () => {
                this.openTab = i;
              } })
          }, (name: string) => name)
        }
        .width('100%')
        .height(48)
        .padding({ left: Spacing.s2 })
        .backgroundColor(InkDocumentTabsLook.of(InkTheme.colors(InkTheme.modeOf(this.theme))).strip)
      } else if (this.entry === 'split-view') {
        Row() {
          Text('Physics lab').layoutWeight(1).fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
            .textAlign(TextAlign.Center)
          InkSplitDivider({ dragging: this.splitDragging, label: 'Divider', theme: this.theme })
            .onTouch((e: TouchEvent) => {
              this.splitDragging = e.type === TouchType.Down || e.type === TouchType.Move;
            })
          Text('Lecture 4.pdf').layoutWeight(1).fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .height(120)
      } else if (this.entry === 'page-position-pill') {
        Row({ space: Spacing.s3 }) {
          InkPagePill({ label: '47 / 48', spoken: 'Page 47 of 48', theme: this.theme })
          InkPagePill({ label: '150 %', spoken: 'Zoom 150 percent', theme: this.theme })
        }
      } else if (this.entry === 'banner') {
        InkBanner({ kind: InkBannerKind.DANGER, title: 'Couldn’t open Lab 4.pdf', message: 'The file is damaged.',
          actionLabel: 'Restore', theme: this.theme, controlId: `gallery-banner-${this.theme}` })
        InkBanner({ kind: InkBannerKind.WARNING, message: 'Sync is paused on mobile data.', actionLabel: 'Settings',
          theme: this.theme })
        InkBanner({ kind: InkBannerKind.SUCCESS, message: 'Imported 12 notebooks.', theme: this.theme })
        InkBanner({ kind: InkBannerKind.QUIET, message: 'A new version of this note is on another device.',
          actionLabel: 'Show', closable: false, theme: this.theme })
      } else if (this.entry === 'toast') {
        InkToastView({ text: 'Moved 3 items to the trash.', actionLabel: 'Undo', theme: this.theme })
        InkToastView({ text: 'Swipe again to go back', theme: this.theme })
      } else if (this.entry === 'tip') {
        InkTip({ text: 'Tap with two fingers to undo.', turnOff: 'Turn off tips', theme: this.theme })
      } else if (this.entry === 'sync-status') {
        InkSyncStatus({ state: InkSyncState.SYNCED, label: 'Synced', detail: 'Up to date', theme: this.theme,
          controlId: `gallery-sync-${this.theme}` })
        InkSyncStatus({ state: InkSyncState.ATTENTION, label: 'Needs attention', detail: 'Sign in again',
          theme: this.theme })
        InkSyncStatus({ state: InkSyncState.INDEXING, label: 'Indexing', detail: '312 of 1,200 pages',
          percent: 26, theme: this.theme })
        InkSyncStatus({ state: InkSyncState.OFFLINE, label: 'Offline', theme: this.theme })
      } else if (this.entry === 'progress') {
        InkProgress({ label: 'Importing from Goodnotes', detail: '3 of 10', value: 30, actionLabel: 'Cancel',
          theme: this.theme })
        InkProgress({ label: 'Downloading the speech model', detail: '120 of 400 MB', value: 30,
          actionLabel: 'Pause', theme: this.theme })
        InkProgress({ label: 'Preparing…', theme: this.theme })
      } else if (this.entry === 'empty-state') {
        InkEmptyState({ title: 'No notebooks yet', line: 'Start one, or bring in your notes from another app.',
          mainLabel: 'New notebook', quietLabel: 'Import', theme: this.theme })
      } else if (this.entry === 'context-bar') {
        InkContextBar({ icon: InkGlyphs.info, words: 'This looks like a scan. Recognize text?', quietLabel: 'Not now',
          mainLabel: 'Recognize', theme: this.theme })
        InkContextBar({ icon: InkGlyphs.info, words: 'Read-only', theme: this.theme })
      } else if (this.entry === 'badge') {
        Row({ space: Spacing.s2 }) {
          InkBadge({ kind: InkBadgeKind.COUNT, text: '3', theme: this.theme })
          InkBadge({ kind: InkBadgeKind.NEUTRAL, text: 'Pinned', theme: this.theme })
          InkBadge({ kind: InkBadgeKind.NEW, text: 'New', theme: this.theme })
          InkBadge({ kind: InkBadgeKind.WARNING, text: 'Leaves this device', icon: InkGlyphs.warning,
            theme: this.theme })
        }
      } else if (this.entry === 'reminder-card') {
        InkReminderCard({ when: 'Today 16:00', task: 'Hand in the lab report', source: 'Week plan, line 12',
          theme: this.theme })
      } else if (this.entry === 'stat-tile') {
        Row({ space: Spacing.s2 }) {
          InkStatTile({ number: '12', label: 'Streak', note: 'days', theme: this.theme })
          InkStatTile({ number: '91 %', label: 'Retention', note: 'target 90 %', theme: this.theme })
          InkStatTile({ number: '3', label: 'Need a look', warning: true, inSheet: true, theme: this.theme })
        }
      } else if (this.entry === 'numbered-steps') {
        InkNumberedSteps({
          steps: ['On your other tablet, open Settings › Sync.', 'Point this camera at the code.',
            'Type the six words if asked.'],
          current: this.stepAt,
          theme: this.theme
        })
          .onClick(() => {
            this.stepAt = (this.stepAt + 1) % 4;
          })
      } else if (this.entry === 'consent-sheet') {
        InkConsentSheet({
          title: 'Record while you write',
          points: [new InkConsentPoint(InkGlyphs.bell, 'The microphone records until you stop.'),
            new InkConsentPoint(InkGlyphs.check, 'The recording stays on this device.')],
          small: 'You can delete it from the note at any time.',
          tickLabel: 'Also remove the model',
          ticked: this.consentTick,
          actionLabel: 'Record',
          theme: this.theme,
          onTick: (on: boolean) => {
            this.consentTick = on;
          }
        })
      } else if (this.entry === 'list-row') {
        InkListRow({ icon: GALLERY_PEN, title: 'Organic chemistry', meta: 'Yesterday · 24 pages', divider: true,
          theme: this.theme })
        InkListRow({ icon: GALLERY_PEN, title: 'Physics lab', meta: 'Today · 3 pages', selected: true,
          theme: this.theme })
        InkListRow({ icon: GALLERY_PEN, title: 'Shared with me', available: false, theme: this.theme })
      } else if (this.entry === 'settings-rows') {
        InkSettingsGroup({ header: 'App lock', where: 'This device only', theme: this.theme }) {
          InkSettingsRow({ title: 'Lock after', value: 'Immediately', tileIcon: GALLERY_PEN, theme: this.theme })
          InkSettingsRow({ kind: InkSettingsRowKind.SWITCH, title: 'Sync over mobile data', hint: 'Uses your plan',
            on: this.syncMobile, theme: this.theme, onToggle: (on: boolean) => {
              this.syncMobile = on;
            } })
          ForEach(['Immediately', 'After 1 minute', 'After 5 minutes'], (label: string, i: number) => {
            InkSettingsRow({ kind: InkSettingsRowKind.CHOICE, title: label, on: this.lockAfter === i,
              group: `lock-${this.theme}`, theme: this.theme, controlId: `gallery-choice-${i}-${this.theme}`,
              onTap: () => {
                this.lockAfter = i;
              } })
          }, (label: string) => label)
          InkSettingsRow({ kind: InkSettingsRowKind.ACTION, title: 'Restore defaults', divider: false,
            theme: this.theme })
        }
      } else if (this.entry === 'notebook-tile') {
        Row({ space: Spacing.s3 }) {
          InkNotebookTile({ title: 'Organic chemistry', meta: 'Synced · 24 pages', theme: this.theme })
            .width(110)
          InkNotebookTile({ title: 'Physics lab', meta: 'Just added', isNew: true, selecting: true,
            selected: this.picked, theme: this.theme, onTap: () => {
              this.picked = !this.picked;
            } })
            .width(110)
          InkNotebookTile({ title: 'New notebook', add: true, theme: this.theme })
            .width(110)
        }
      } else if (this.entry === 'cover-picker' || this.entry === 'folder-look-picker') {
        Row({ space: Spacing.s2 }) {
          ForEach([0, 1, 2, 3], (i: number) => {
            if (this.entry === 'cover-picker') {
              InkSwatch({ fill: [InkTheme.colors(InkTheme.modeOf(this.theme)).success,
                InkTheme.colors(InkTheme.modeOf(this.theme)).danger, InkTheme.colors(InkTheme.modeOf(this.theme)).warning,
                InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted][i], label: ['Green', 'Red', 'Yellow',
                'Grey'][i], selected: this.cover === i, theme: this.theme, onChoose: () => {
                this.cover = i;
              } })
            } else {
              InkSwatch({ symbol: i % 2 === 0 ? GALLERY_PEN : GALLERY_SEARCH, label: ['Pen', 'Search', 'Pen',
                'Search'][i], folder: true, selected: this.folderSymbol === i, theme: this.theme, onChoose: () => {
                this.folderSymbol = i;
              } })
            }
          }, (i: number) => `${i}`)
        }
      } else if (this.entry === 'search-result') {
        InkSearchResult({ icon: GALLERY_PEN, title: 'Physics lab', meta: 'Physics · 2 hits', theme: this.theme,
          hits: [new InkSearchHit('Page 48, handwriting', 'so the ', 'period', ' is 2 s'),
            new InkSearchHit('Page 50, typed', 'the ', 'period', ' of a pendulum')] })
      } else if (this.entry === 'trash-row') {
        InkTrashRow({ icon: GALLERY_PEN, name: 'Lab draft', meta: 'From Physics · deleted 12 November on iPhone',
          days: '24 days left', theme: this.theme })
        InkTrashRow({ icon: GALLERY_PEN, name: 'Old outline', meta: 'From Biology', days: '3 days left', soon: true,
          theme: this.theme })
      } else if (this.entry === 'version-history') {
        InkVersionRow({ time: '10:42', detail: 'Autosave · iPad', current: true, chosen: this.version === 0,
          theme: this.theme, onChoose: () => {
            this.version = 0;
          } })
        InkVersionRow({ time: '09:15', detail: 'Autosave · iPhone', name: 'Before the exam',
          chosen: this.version === 1, theme: this.theme, onChoose: () => {
            this.version = 1;
          } })
        InkVersionRow({ time: '08:30', detail: 'Opened on Android', last: true, chosen: this.version === 2,
          theme: this.theme, onChoose: () => {
            this.version = 2;
          } })
      } else if (this.entry === 'quick-capture') {
        Row({ space: Spacing.s2 }) {
          InkQuickCaptureTile({ icon: GALLERY_PEN, title: 'Notebook', line: 'Pages to write on', theme: this.theme })
            .layoutWeight(1)
          InkQuickCaptureTile({ icon: GALLERY_SEARCH, title: 'Note', line: 'Typed text', theme: this.theme })
            .layoutWeight(1)
        }
        InkQuickCaptureTile({ icon: GALLERY_PEN, title: 'Whiteboard', line: 'An endless canvas', asRow: true,
          available: false, theme: this.theme })
      } else if (this.entry === 'template-tile') {
        Row({ space: Spacing.s3 }) {
          ForEach(['Blank', 'Lined', 'Grid'], (name: string, i: number) => {
            InkTemplateTile({ name: name, selected: this.template === i, theme: this.theme, onChoose: () => {
              this.template = i;
            } })
              .width(88)
          }, (name: string) => name)
          InkTemplateTile({ name: 'Weekly review', line: 'Goals, wins, next steps', card: true, theme: this.theme })
            .width(120)
        }
      } else if (this.entry === 'swatch') {
        Row() {
          ForEach(GALLERY_INKS, (ink: string, i: number) => {
            InkPenSwatch({ color: ink, label: GALLERY_INK_NAMES[i], selected: this.inkAt === i, theme: this.theme,
              controlId: i === 1 ? `gallery-swatch-${this.theme}` : '', onChoose: () => {
                this.inkAt = i;
              } })
          }, (ink: string) => ink)
          InkPenSwatch({ color: '#FFE45C', label: 'Yellow', highlighter: true, theme: this.theme })
          InkPenSwatch({ color: '#1F5FBF', label: 'Blue', available: false, theme: this.theme })
        }
      } else if (this.entry === 'width-picker') {
        InkWidthPicker({ widths: [0.3, 0.5, 1.0], selected: this.widthAt, theme: this.theme,
          controlId: `gallery-width-${this.theme}`, onSelect: (i: number) => {
            this.widthAt = i;
          } })
        InkWidthPicker({ widths: [0.3, 0.5, 1.0], selected: 1, available: false, theme: this.theme })
      } else if (this.entry === 'width-slider') {
        InkWidthSlider({ mm: this.widthMm, ink: '#1F5FBF', theme: this.theme, controlId: `gallery-width-slider-${this.theme}`,
          onValue: (mm: number) => {
            this.widthMm = mm;
          } })
        InkWidthSlider({ mm: 2, ink: '#D62828', available: false, showPreview: false, theme: this.theme })
      } else if (this.entry === 'tool-button') {
        Row({ space: Spacing.s1 }) {
          InkToolButton({ icon: GALLERY_PEN, label: 'Pen', ink: '#1F5FBF', inkName: 'blue', selected: this.toolAt === 0,
            theme: this.theme, controlId: `gallery-tool-${this.theme}`, onTap: () => {
              this.toolAt = 0;
            } })
          InkToolButton({ icon: GALLERY_PEN, label: 'Highlighter', ink: '#FFE45C', inkName: 'yellow',
            selected: this.toolAt === 1, theme: this.theme, onTap: () => {
              this.toolAt = 1;
            } })
          InkToolButton({ icon: GALLERY_SEARCH, label: 'Lasso', selected: this.toolAt === 2, theme: this.theme,
            onTap: () => {
              this.toolAt = 2;
            } })
          InkToolButton({ icon: GALLERY_PEN, label: 'Draw with finger', on: this.fingerDraw, theme: this.theme,
            onTap: () => {
              this.fingerDraw = !this.fingerDraw;
            } })
          InkToolButton({ icon: GALLERY_PEN, label: 'Pen', ink: '#1F5FBF', inkName: 'blue', available: false,
            theme: this.theme })
        }
      } else if (this.entry === 'tool-tray') {
        InkToolTray({ collapsed: this.trayCollapsed, collapsedIcon: GALLERY_PEN, movable: false, theme: this.theme,
          controlId: `gallery-tray-${this.theme}`, onCollapse: (collapsed: boolean) => {
            this.trayCollapsed = collapsed;
          } }) {
          Row({ space: 2 }) {
            ForEach(['Ballpoint pen', 'Fountain pen', 'Highlighter'], (name: string, i: number) => {
              InkTrayPenSlot({ label: name, inkName: i === 2 ? 'yellow' : 'black', selected: this.trayPen === i,
                widthMm: i === 2 ? '5' : '', theme: this.theme, onTap: () => {
                  this.trayPen = i;
                } }) {
                this.galleryPen(i === 2 ? '#FFE45C' : '#1A1A1A')
              }
            }, (name: string) => name)
            InkPenSwatch({ color: '#1A1A1A', label: 'Black', selected: true, theme: this.theme })
            InkPenSwatch({ color: '#1F5FBF', label: 'Blue', theme: this.theme })
            InkTrayColorWheel({ label: 'More colors', theme: this.theme })
          }
          .alignItems(VerticalAlign.Bottom)
        }
      } else if (this.entry === 'pen-box') {
        InkPenBoxLabel({ text: 'Ink', theme: this.theme })
        Row({ space: Spacing.s2 }) {
          InkPenTile({ name: 'Blue', kind: 'Fountain · 0.7', spoken: 'Blue, fountain pen, 0.7 millimeters',
            ink: '#1F5FBF', mm: 0.7, selected: this.penAt === 0, theme: this.theme, controlId: `gallery-pen-${this.theme}`,
            onTap: () => {
              this.penAt = 0;
            } })
            .layoutWeight(1)
          InkPenTile({ name: 'Notes', kind: 'Ballpoint · 0.5', ink: '#1A1A1A', mm: 0.5, selected: this.penAt === 1,
            theme: this.theme, onTap: () => {
              this.penAt = 1;
            } })
            .layoutWeight(1)
          InkPenTile({ name: 'Mark', kind: 'Highlighter · 5', ink: '#FFE45C', mm: 5, highlighter: true,
            selected: this.penAt === 2, theme: this.theme, onTap: () => {
              this.penAt = 2;
            } })
            .layoutWeight(1)
          InkPenTile({ add: true, name: 'Save this pen', available: this.penAt !== 0, theme: this.theme })
            .layoutWeight(1)
        }
        InkPenBoxLabel({ text: 'Brushes', theme: this.theme })
        InkPenBoxSetting({ label: 'Wetness', valueText: `${Math.round(this.wetness)} %`, value: this.wetness,
          theme: this.theme, onValue: (v: number) => {
            this.wetness = v;
          } })
      } else if (this.entry === 'color-picker') {
        InkToolPanel({ kind: InkToolPanelKind.COLOR_PICKER, title: 'Color · Ballpoint pen', theme: this.theme,
          controlId: `gallery-color-${this.theme}` }) {
          Column({ space: Spacing.s3 }) {
            Row() {
              InkPanelChoice({ kind: InkToolPanelKind.COLOR_PICKER, labels: ['Palette', 'Spectrum', 'Sliders'],
                selected: this.colorTab, theme: this.theme, onSelect: (i: number) => {
                  this.colorTab = i;
                } })
                .layoutWeight(1)
              InkPanelIconButton({ kind: InkToolPanelKind.COLOR_PICKER, icon: InkGlyphs.eyedropper, label: 'Eyedropper',
                on: this.dropper, theme: this.theme, onTap: () => {
                  this.dropper = !this.dropper;
                } })
            }
            Row() {
              ForEach(GALLERY_INKS, (ink: string, i: number) => {
                InkPenSwatch({ color: ink, label: GALLERY_INK_NAMES[i], selected: this.inkAt === i, theme: this.theme,
                  onChoose: () => {
                    this.inkAt = i;
                  } })
              }, (ink: string) => ink)
            }
            InkPanelLabel({ kind: InkToolPanelKind.COLOR_PICKER, text: 'Recent', theme: this.theme })
          }
        }
      } else if (this.entry === 'quick-palette') {
        Stack() {
          InkQuickPalette({ items: GALLERY_PALETTE, tipX: 150, tipY: 130, areaWidth: 300, areaHeight: 260, radius: 90,
            theme: this.theme, controlId: `gallery-palette-${this.theme}` })
        }
        .width(300)
        .height(260)
      } else if (this.entry === 'tool-options-panel') {
        Column() {
        InkToolPanel({ kind: InkToolPanelKind.TOOL_OPTIONS, title: 'Eraser', theme: this.theme,
          controlId: `gallery-options-${this.theme}` }) {
          Column({ space: Spacing.s2 }) {
            InkPanelChoice({ labels: ['Whole stroke', 'Part'], selected: this.eraseAt, theme: this.theme,
              onSelect: (i: number) => {
                this.eraseAt = i;
              } })
            InkPanelLabel({ text: 'Size', theme: this.theme })
            InkPanelChoice({ labels: ['Small', 'Medium', 'Large'], dots: true, selected: 1, theme: this.theme })
            InkPanelLabel({ text: 'Erases', theme: this.theme })
            InkOptionsRow({ icon: GALLERY_PEN, label: 'Pen ink', on: true, theme: this.theme })
            InkOptionsRow({ icon: GALLERY_PEN, label: 'Highlighter', on: this.eraseHighlighter, theme: this.theme,
              controlId: `gallery-option-${this.theme}`, onToggle: () => {
                this.eraseHighlighter = !this.eraseHighlighter;
              } })
            InkOptionsDangerRow({ label: 'Clear page', theme: this.theme })
            InkOptionsDangerRow({ label: 'Clear page', available: false, theme: this.theme })
          }
        }
        }
        .width(320)
      } else if (this.entry === 'shape-picker') {
        InkToolPanel({ kind: InkToolPanelKind.SHAPE_PICKER, theme: this.theme }) {
          Row() {
            ForEach(['Line', 'Arrow', 'Rectangle', 'Circle'], (name: string, i: number) => {
              InkPanelTile({ icon: GALLERY_PEN, label: name, selected: this.shapeAt === i, theme: this.theme,
                controlId: i === 0 ? `gallery-shape-${this.theme}` : '', onTap: () => {
                  this.shapeAt = i;
                } })
            }, (name: string) => name)
            InkPanelTile({ icon: GALLERY_PEN, label: 'Arrow ends', available: false, theme: this.theme })
          }
        }
      } else if (this.entry === 'sticker-picker') {
        InkPanelChoice({ kind: InkToolPanelKind.STICKER_PICKER, labels: ['Study', 'Arrows', 'Shapes', 'Mine'],
          selected: this.stickerTab, theme: this.theme, onSelect: (i: number) => {
            this.stickerTab = i;
          } })
        Row() {
          InkPanelTile({ kind: InkToolPanelKind.STICKER_PICKER, label: 'Star', theme: this.theme,
            controlId: `gallery-sticker-${this.theme}` }) {
            Path().commands('M 22 4 L 27 17 L 41 17 L 30 26 L 34 40 L 22 31 L 10 40 L 14 26 L 3 17 L 17 17 Z')
              .fill('#FFE45C').stroke('#1A1A1A').strokeWidth(1.5).width(30).height(30)
          }
          InkPanelTile({ kind: InkToolPanelKind.STICKER_PICKER, label: 'Check', theme: this.theme }) {
            Path().commands('M 6 22 L 16 32 L 38 10').stroke('#2A9D4B').strokeWidth(5).fill('#00000000')
              .width(30).height(30)
          }
        }
      } else if (this.entry === 'layers-panel') {
        Column({ space: 2 }) {
          InkLayerRow({ name: 'Ink', spoken: 'Ink, selected, layer 2 of 3', current: this.layerAt === 0,
            showLabel: 'Show', lockLabel: 'Lock', moreLabel: 'Layer menu', theme: this.theme,
            controlId: `gallery-layer-${this.theme}`, onChoose: () => {
              this.layerAt = 0;
            } })
          InkLayerRow({ name: 'Sketch', current: this.layerAt === 1, shown: this.layerShown, showLabel: 'Show',
            lockLabel: 'Lock', moreLabel: 'Layer menu', theme: this.theme, onChoose: () => {
              this.layerAt = 1;
            }, onShow: (shown: boolean) => {
              this.layerShown = shown;
            } })
          InkLayerRow({ name: 'Background', locked: true, showLabel: 'Show', lockLabel: 'Lock', moreLabel: 'Layer menu',
            lifted: true, theme: this.theme })
        }
        .width(320)
      } else if (this.entry === 'add-page-options') {
        Row() {
          ForEach(['#FFFFFF', '#F6EFDC', '#1A1A1A'], (paper: string, i: number) => {
            InkPaperSwatch({ paper: paper, label: ['White', 'Cream', 'Dark'][i], selected: this.paperAt === i,
              theme: this.theme, controlId: i === 0 ? `gallery-paper-${this.theme}` : '', onChoose: () => {
                this.paperAt = i;
              } })
          }, (paper: string) => paper)
        }
      } else if (this.entry === 'lock-badge') {
        Stack({ alignContent: Alignment.BottomStart }) {
          Column().width(96).height(128).borderRadius(Radius.m).backgroundColor('#7B3FB8')
          InkLockBadge({ theme: this.theme }).margin(Spacing.s2)
        }
      } else if (this.entry === 'page-strip' || this.entry === 'page-thumbnail') {
        Row({ space: Spacing.s2 }) {
          ForEach([46, 47, 48], (n: number) => {
            InkPageThumb({ pageNumber: `${n}`, spoken: `Page ${n}`, current: this.pageAt === n,
              bookmarked: n === 47, notes: n === 46, matches: this.entry === 'page-strip' && n === 48 ? 3 : 0,
              strip: this.entry === 'page-strip', theme: this.theme,
              controlId: n === 47 ? `gallery-${this.entry}-${this.theme}` : '', onTap: () => {
                this.pageAt = n;
              } })
          }, (n: number) => `${n}`)
          if (this.entry === 'page-strip') {
            InkAddPageTile({ label: 'Add page', theme: this.theme })
          } else {
            InkPageThumb({ pageNumber: '49', chosen: true, theme: this.theme })
          }
        }
      } else if (this.entry === 'outline') {
        Column({ space: 2 }) {
          InkOutlineRow({ words: 'Lab 3: springs', page: 'p. 41', spoken: 'Lab 3: springs, page 41, open', open: true,
            theme: this.theme, controlId: `gallery-outline-${this.theme}` })
          InkOutlineRow({ words: 'Setup', page: 'p. 41', level: 2, current: true, spoken: 'Setup, page 41, selected',
            theme: this.theme })
          InkOutlineRow({ words: 'Lab 4: waves', page: 'p. 52', open: false, spoken: 'Lab 4: waves, page 52, collapsed',
            theme: this.theme })
        }
        .width(320)
      } else if (this.entry === 'zoom-window') {
        InkZoomWindow({ backLabel: 'Move back', newLineLabel: 'New line', canGoBack: false, areaHeight: 120,
          theme: this.theme, controlId: `gallery-zoom-${this.theme}` })
          .width(360)
      } else if (this.entry === 'editor-blocks') {
        Column({ space: Spacing.s3 }) {
          InkCallout({ kind: InkCalloutKind.WARNING, title: 'Check the units', text: 'L in meters, T in seconds.',
            theme: this.theme })
          InkQuote({ text: 'Measure ten swings, not one.', theme: this.theme })
          InkTaskLine({ text: 'Plot T² against L', done: this.blockTaskDone, theme: this.theme,
            controlId: `gallery-task-${this.theme}`, onToggle: () => {
              this.blockTaskDone = !this.blockTaskDone;
            } })
          InkCodeBlock({ code: 'T = 2 * pi * sqrt(L / g)', language: 'Python', copyLabel: 'Copy', theme: this.theme })
          InkEmbedBox({ title: 'Lab 3: springs', theme: this.theme }) {
            Text('k = F / x').fontSize(TypeSize.body)
          }
        }
        .width(360)
      } else if (this.entry === 'format-bar') {
        InkFormatBar({ theme: this.theme }) {
          InkFormatTool({ letter: 'B', label: 'Bold', on: this.bold, theme: this.theme,
            controlId: `gallery-bold-${this.theme}`, onTap: () => {
              this.bold = !this.bold;
            } })
          InkFormatTool({ letter: 'I', label: 'Italic', on: false, theme: this.theme })
          InkFormatSeparator({ theme: this.theme })
          InkFormatTool({ letter: 'H', label: 'Heading', theme: this.theme })
          InkFormatTool({ letter: 'Aa', label: 'Styles', available: false, theme: this.theme })
        }
      } else if (this.entry === 'link-suggestions') {
        Column() {
          InkSuggestionRow({ icon: GALLERY_PEN, name: 'Pendulum', typed: 'pen', folder: 'Physics', ready: true,
            theme: this.theme, controlId: `gallery-suggestion-${this.theme}` })
          InkSuggestionRow({ icon: GALLERY_PEN, name: 'Pencil notes', typed: 'pen', folder: 'Art', theme: this.theme })
          InkSuggestionRow({ name: 'Create note "pen"', create: true, theme: this.theme })
        }
        .width(320)
      } else if (this.entry === 'backlinks') {
        InkBacklinkCard({ icon: GALLERY_PEN, title: 'Lab 5: damping', before: 'We repeat the method from ',
          link: 'Pendulum', after: ' with a shorter string.', theme: this.theme, controlId: `gallery-backlink-${this.theme}` })
          .width(340)
        InkBacklinkCard({ icon: GALLERY_PEN, title: 'Exam notes', before: 'The ', link: 'pendulum', after: ' period',
          unlinked: true, linkLabel: 'Link', theme: this.theme })
          .width(340)
      } else if (this.entry === 'note-info') {
        Column() {
          InkNoteInfoRow({ icon: GALLERY_PEN, keyName: 'Tags', tags: ['physics', 'lab'], theme: this.theme,
            controlId: `gallery-info-${this.theme}` })
          InkNoteInfoRow({ icon: GALLERY_PEN, keyName: 'Done', box: true, theme: this.theme })
          InkNoteInfoRow({ icon: GALLERY_PEN, keyName: 'Source', value: 'Lab 3: springs', isLink: true, divider: false,
            theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'local-graph') {
        GalleryCanvas({ which: 'local-graph', theme: this.theme })
        InkGraphCard({ title: 'Lab 3: springs', meta: 'Physics · 2 links', openLabel: 'Open', theme: this.theme,
          controlId: `gallery-graph-${this.theme}` })
          .width(320)
      } else if (this.entry === 'table-view') {
        Column() {
          Row() {
            InkTableHeader({ label: 'Name', cellWidth: 140, theme: this.theme })
            InkTableHeader({ label: 'Status', cellWidth: 110, theme: this.theme })
            InkTableHeader({ label: 'Due', sorted: 1, spoken: 'Due, sorted ascending', cellWidth: 90, theme: this.theme })
          }
          InkTableRow({ cells: ['Pendulum', 'In progress', '14 Nov'], widths: [140, 110, 90], selected: true,
            theme: this.theme, controlId: `gallery-row-${this.theme}` })
          InkTableRow({ cells: ['Springs', 'Done', '9 Nov'], widths: [140, 110, 90], theme: this.theme })
        }
      } else if (this.entry === 'kanban-board') {
        Column({ space: Spacing.s2 }) {
          InkKanbanHeader({ icon: GALLERY_PEN, title: 'To do', count: 2, theme: this.theme })
          InkKanbanCard({ title: 'Exam summary', meta: '#exam · 20 Nov', spoken: 'Exam summary, To do, 1 of 2',
            theme: this.theme, controlId: `gallery-card-${this.theme}` })
          InkKanbanCard({ title: 'Lab 6', meta: '#lab', lifted: true, theme: this.theme })
          InkKanbanCard({ title: 'Status becomes In progress', drop: true, theme: this.theme })
        }
        .width(240)
        .padding(Spacing.s2)
      } else if (this.entry === 'presenter-bar') {
        InkPresenterBar({ buttons: GALLERY_PRESENTER, slideNumber: '4 / 12', spoken: 'Slide 4 of 12', endLabel: 'End',
          theme: this.theme, controlId: `gallery-presenter-${this.theme}` })
      } else if (this.entry === 'pdf-selection-menu') {
        InkSelectionMenu({ colors: ['#FFE45C', '#8EE08E', '#FF9BCB'], colorNames: ['Yellow highlight',
          'Green highlight', 'Pink highlight'], actions: GALLERY_SELECTION, moreLabel: 'More', theme: this.theme,
          controlId: `gallery-selection-${this.theme}` })
      } else if (this.entry === 'highlight-colors') {
        Column() {
          ForEach(['#FFE45C', '#8EE08E', '#FF9BCB'], (color: string, i: number) => {
            InkHighlightColorRow({ color: color, name: ['Yellow', 'Green', 'Pink'][i], chosen: this.highlightAt === i,
              theme: this.theme, controlId: i === 0 ? `gallery-highlight-${this.theme}` : '', onChoose: () => {
                this.highlightAt = i;
              } })
          }, (color: string) => color)
        }
        .width(280)
      } else if (this.entry === 'extra-margin') {
        Row({ space: Spacing.s2 }) {
          InkMarginHandle({ percent: 40, label: 'Extra margin', widthLabel: '40 %', theme: this.theme,
            controlId: `gallery-margin-${this.theme}` })
          InkMarginHandle({ percent: 0, label: 'Extra margin', available: false, theme: this.theme })
        }
      } else if (this.entry === 'excerpt') {
        Column() {
          InkExcerpt({ icon: GALLERY_PEN, source: 'Mechanics, p. 112', theme: this.theme,
            controlId: `gallery-excerpt-${this.theme}` }) {
            Text('For small angles the period does not depend on the amplitude.')
              .fontSize(TypeSize.footnote)
              .padding(Spacing.s3)
          }
        }
        .width(300)
      } else if (this.entry === 'pdf-form-field') {
        Row({ space: Spacing.s3 }) {
          Column() {
            InkFormFieldFrame({ focused: true, theme: this.theme }) {
              Text('Sam de Vries').fontSize(TypeSize.body).padding({ left: 6 })
            }
          }
          .width(160)
          .height(36)
          Column() {
            InkFormFieldFrame({ signature: true, theme: this.theme }) {
              Text('Sign in the PDF app').fontSize(TypeSize.caption)
            }
          }
          .width(140)
          .height(36)
        }
      } else if (this.entry === 'epub-reader-settings') {
        Row({ space: Spacing.s2 }) {
          ForEach(['#FFFFFF', '#F4ECD8', '#1C1C1E'], (page: string, i: number) => {
            InkPageColorOption({ page: page, ink: i === 2 ? '#E8E8E8' : '#1A1A1A', label: ['White', 'Sepia', 'Dark'][i],
              chosen: this.pageColorAt === i, theme: this.theme, controlId: i === 1 ? `gallery-page-color-${this.theme}` : '',
              onChoose: () => {
                this.pageColorAt = i;
              } })
          }, (page: string) => page)
        }
      } else if (this.entry === 'look-up-card') {
        InkLookUpCard({ word: 'Angular frequency', meta: 'noun · physics', text: 'How fast something turns, in radians per second.',
          actions: GALLERY_LOOKUP, linkLabel: 'Change language', theme: this.theme, controlId: `gallery-lookup-${this.theme}` })
          .width(320)
      } else if (this.entry === 'flashcard') {
        Column({ space: Spacing.s3 }) {
          InkSessionSegments({ total: 7, done: 3, count: 'Card 4 of 7', theme: this.theme })
          InkFlashcard({ questionLabel: 'QUESTION', answerLabel: 'ANSWER',
            question: 'What does a pendulum\'s period depend on?', answer: 'Its length and g, not the mass.',
            turned: this.cardTurned, theme: this.theme, controlId: `gallery-flashcard-${this.theme}`, onTurn: () => {
              this.cardTurned = !this.cardTurned;
            } })
          Row({ space: Spacing.s2 }) {
            InkCardTypeTile({ title: 'Simple', line: 'Front to back', chosen: true, theme: this.theme })
              .layoutWeight(1)
            InkCardTypeTile({ title: 'Cloze', line: 'Hide words', theme: this.theme })
              .layoutWeight(1)
          }
        }
        .width(340)
      } else if (this.entry === 'review-buttons') {
        Row({ space: Spacing.s2 }) {
          InkReviewButton({ label: 'Again', interval: '1 min', theme: this.theme }).layoutWeight(1)
          InkReviewButton({ label: 'Hard', interval: '6 min', theme: this.theme }).layoutWeight(1)
          InkReviewButton({ label: 'Good', interval: '1 day', spoken: 'Good, again in 1 day', main: true, theme: this.theme,
            controlId: `gallery-good-${this.theme}` }).layoutWeight(1)
          InkReviewButton({ label: 'Easy', interval: '4 days', available: false, theme: this.theme }).layoutWeight(1)
        }
        .width(360)
      } else if (this.entry === 'study-statistics') {
        Column() {
          InkStatsCard({ title: 'Reviews a day', summary: '212 this week · 86 % right', legend: ['Right', 'Again'],
            spoken: 'Reviews a day, 212 this week, 86 % right', theme: this.theme }) {
            GalleryCanvas({ which: 'study-statistics', theme: this.theme })
          }
        }
        .width(352)
      } else if (this.entry === 'streak') {
        Column({ space: Spacing.s3 }) {
          InkStreak({ count: '12', days: [true, true, false, true, true, false, false], letters: ['M', 'T', 'W', 'T', 'F',
            'S', 'S'], today: 4, note: 'Goal met: 34 of 30 cards', spoken: '12 days in a row. Friday, today, studied.',
            theme: this.theme })
          InkStreakPill({ text: '12', spoken: '12 days in a row', theme: this.theme })
        }
        .width(320)
      } else if (this.entry === 'study-timer') {
        Column({ space: Spacing.s3 }) {
          InkStudyTimer({ seconds: 1084, total: 1500, label: 'Focus · Block 2 of 4', ringSize: 180,
            spoken: 'Study timer, 18 minutes left, block 2 of 4', theme: this.theme })
          Row({ space: Spacing.s2 }) {
            InkTimerPreset({ label: '25 / 5', chosen: this.presetAt === 0, theme: this.theme,
              controlId: `gallery-preset-${this.theme}`, onChoose: () => {
                this.presetAt = 0;
              } })
            InkTimerPreset({ label: '50 / 10', chosen: this.presetAt === 1, theme: this.theme, onChoose: () => {
              this.presetAt = 1;
            } })
          }
        }
      } else if (this.entry === 'deck-tile') {
        Row({ space: Spacing.s3 }) {
          InkDeckTile({ name: 'Physics', sizeText: '48 cards', newCount: '12 new', learning: '5 learning', due: '17 due',
            spoken: 'Physics, 48 cards, 12 new, 5 learning, 17 due', theme: this.theme,
            controlId: `gallery-deck-${this.theme}` })
          InkDeckTile({ name: 'New deck', add: true, theme: this.theme })
        }
      } else if (this.entry === 'quiz') {
        Column({ space: Spacing.s2 }) {
          InkSessionSegments({ total: 10, done: 2, count: 'Question 3 of 10', quiz: true, theme: this.theme })
          InkQuizOption({ letter: 'A', text: 'The length of the string', state: InkQuizState.RIGHT, theme: this.theme })
          InkQuizOption({ letter: 'B', text: 'The mass of the bob', state: InkQuizState.WRONG,
            spoken: 'Wrong. Right answer: The length of the string.', theme: this.theme,
            controlId: `gallery-quiz-${this.theme}` })
          InkQuizOption({ letter: 'C', text: 'The colour of the bob', state: InkQuizState.DIMMED, theme: this.theme })
          InkQuizScore({ right: 7, total: 10, text: '7 of 10 right', theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'card-mark') {
        Row({ space: Spacing.s3 }) {
          InkCardMark({ spoken: 'Flashcard, Physics, due tomorrow', open: this.markOpen, theme: this.theme,
            controlId: `gallery-mark-${this.theme}`, onOpen: () => {
              this.markOpen = !this.markOpen;
            } })
          InkCardMark({ spoken: 'Flashcard, Physics', untinted: true, theme: this.theme })
        }
      } else if (this.entry === 'writing-pad') {
        Column() {
          InkWritingPad({ title: 'Scratch area', notSaved: 'Not saved', placeholder: 'Try the answer here',
            clearLabel: 'Clear', theme: this.theme, controlId: `gallery-pad-${this.theme}` })
        }
        .width(340)
      } else if (this.entry === 'task-row') {
        Column() {
          InkTaskRow({ title: 'Hand in the lab report', date: 'Fri 21 Nov', priority: 'A', tags: '+physics',
            done: this.taskRowDone, spoken: 'Hand in the lab report, Friday 21 November, priority A', theme: this.theme,
            controlId: `gallery-taskrow-${this.theme}`, onToggle: () => {
              this.taskRowDone = !this.taskRowDone;
            } })
          InkTaskRow({ title: 'Read chapter 4', date: 'Overdue · yesterday', overdue: true, divider: false,
            theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'recording-bar') {
        Column({ space: Spacing.s3 }) {
          Row({ space: Spacing.s2 }) {
            InkRecordingCapsule({ time: '12:48', spoken: 'Recording, 12 minutes 48 seconds', theme: this.theme,
              controlId: `gallery-rec-${this.theme}` })
            InkRecordingCapsule({ time: '12:48', paused: true, pausedLabel: 'Paused', theme: this.theme })
          }
          InkRecordingCard({ time: '12:48', timelineLabel: 'Timeline so far', recorded: 0.7, marks: [0.2, 0.55],
            live: 'The period does not depend', tentative: 'on the mass', theme: this.theme }) {
            InkRecordingButton({ icon: GALLERY_PEN, label: 'Mark moment', theme: this.theme })
            InkRecordingButton({ icon: GALLERY_PEN, label: 'Pause', theme: this.theme })
            InkRecordingButton({ label: 'Stop', stop: true, theme: this.theme })
          }
        }
        .width(340)
      } else if (this.entry === 'audio-player') {
        InkAudioPlayer({ title: 'Lecture 4', levels: GALLERY_LEVELS, share: 0.4, marks: [0.25, 0.7], time: '14:02 / 48:10',
          speed: '1.5×', positionText: 'Position, 14 minutes 2 seconds', playLabel: 'Play', pauseLabel: 'Pause',
          backLabel: 'Back 15 seconds', forwardLabel: 'Forward 15 seconds', speedLabel: 'Speed', theme: this.theme,
          controlId: `gallery-player-${this.theme}` })
          .width(360)
      } else if (this.entry === 'transcript') {
        Column({ space: Spacing.s2 }) {
          InkTranscriptPassage({ speaker: 'Sam', time: '04:10', text: 'The period does not depend on the mass.',
            current: true, wordStart: 4, wordEnd: 10, mark: 1, theme: this.theme, controlId: `gallery-passage-${this.theme}` })
          InkTranscriptPassage({ speaker: 'Teacher', time: '04:22', text: 'Only on the length and g.', theme: this.theme })
          InkTranscribingCard({ text: 'Still transcribing, 40 % ready', detail: 'You can read along as it grows.',
            percent: 40, actionLabel: 'Stop transcribing', theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'assistant-messages') {
        Column({ space: Spacing.s3 }) {
          InkMessageBubble({ text: 'What does the period depend on?', mine: true, theme: this.theme })
          InkMessageBubble({ text: 'On the length and on g.', meta: '10:42 · English · on this device', theme: this.theme,
            controlId: `gallery-answer-${this.theme}` }) {
            Row() {
              InkSourceNumber({ numberText: '1', label: 'Source 1, page 41', theme: this.theme })
            }
          }
          InkMessageBubble({ text: 'Translated with the cloud model.', badge: 'Leaves this device', theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'recognition-result') {
        InkRecognitionCard({ title: 'Recognized text', text: 'The period is 2 s', unsureStart: 4, unsureEnd: 10,
          hint: 'Not sure about 1 word. Pick the right one.', alternatives: ['period', 'perid'], picked: this.altAt,
          insertLabel: 'Insert into note', copyLabel: 'Copy', theme: this.theme, controlId: `gallery-recognition-${this.theme}`,
          onPick: (i: number) => {
            this.altAt = i;
          } })
          .width(340)
      } else if (this.entry === 'ask-card') {
        InkAskCard({ title: 'Ask about this', suggestions: ['Explain simply', 'Make a flashcard'],
          placeholder: 'Ask about the selection', sendLabel: 'Send', reads: 'Reads the recognized text · on this device',
          primaryLabel: 'Put on page', theme: this.theme, controlId: `gallery-ask-${this.theme}` })
          .width(340)
      } else if (this.entry === 'note-views-panel') {
        Column({ space: Spacing.s3 }) {
          Row({ space: Spacing.s1 }) {
            ForEach(['Notes', 'Key points', 'Cornell'], (tab: string, i: number) => {
              InkViewTab({ label: tab, selected: this.viewAt === i, theme: this.theme,
                controlId: i === 1 ? `gallery-view-${this.theme}` : '', onOpen: () => {
                  this.viewAt = i;
                } })
            }, (tab: string) => tab)
          }
          InkViewActionItem({ text: 'Hand in the lab report', done: this.itemDone, theme: this.theme, onToggle: () => {
            this.itemDone = !this.itemDone;
          } })
          InkViewStaleNotice({ text: 'The notes changed since this view was made.', actionLabel: 'Update',
            theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'camera-controls') {
        Column() {
          Row({ space: Spacing.s2 }) {
            InkCameraTool({ icon: GALLERY_PEN, label: 'Flash', on: this.flashOn, theme: this.theme,
              controlId: `gallery-flash-${this.theme}`, onToggle: (on: boolean) => {
                this.flashOn = on;
              } })
            InkCameraTool({ icon: GALLERY_PEN, label: 'Auto take', theme: this.theme })
          }
          InkCameraBottomBar({ line: 'Hold still', take: new InkLabelAction('Take page'), count: '4',
            reviewLabel: '4 pages, open review', save: new InkLabelAction('Save'), theme: this.theme,
            controlId: `gallery-camera-${this.theme}` })
        }
        .width(340)
      } else if (this.entry === 'crop-handles') {
        Column({ space: Spacing.s2 }) {
          GalleryCanvas({ which: 'crop-handles', theme: this.theme })
          InkCropRatios({ ratios: ['Free', 'Square', '4:3', '16:9'], chosen: this.ratioAt, theme: this.theme,
            controlId: `gallery-ratio-${this.theme}`, onChoose: (i: number) => {
              this.ratioAt = i;
            } })
          InkCropBar({ line: 'Edges found', actions: GALLERY_CROP, done: new InkLabelAction('Done'), theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'qr-pairing') {
        Column({ space: Spacing.s3 }) {
          InkPairingCode({ spoken: 'Pairing code, 4 minutes left', left: 0.8, time: '4:00', theme: this.theme })
          InkPairingWords({ words: ['river', 'lamp', 'cedar', 'ocean', 'brick', 'maple'], theme: this.theme })
          InkPairingDigits({ digits: '482913', theme: this.theme })
        }
        .width(320)
      } else if (this.entry === 'recovery-code') {
        Column({ space: Spacing.s3 }) {
          InkRecoveryWords({ words: ['river', 'lamp', 'cedar', 'ocean', 'brick', 'maple', 'stone', 'cloud', 'amber',
            'field', 'north', 'quiet'], theme: this.theme })
          InkRecoveryWarning({ text: 'Anyone with these words can open your encrypted notebooks. Keep them offline.',
            theme: this.theme })
          InkRecoveryActions({ bordered: GALLERY_RECOVERY, primary: new InkLabelAction('I saved it', true, 'saved'),
            quiet: new InkLabelAction('Show again later', true, 'later'), copied: 'Copied', theme: this.theme,
            controlId: `gallery-recovery-${this.theme}` })
          InkRecoveryField({ label: 'Word 4', value: 'ocaen', error: 'That isn\'t word 4.', theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'device-row') {
        Column() {
          InkDeviceRow({ kind: InkDeviceKind.TABLET, name: 'MatePad Pro', meta: 'Synced 2 minutes ago',
            thisDevice: 'This device', stateWords: 'Synced', theme: this.theme, controlId: `gallery-device-${this.theme}` })
          InkDeviceRow({ kind: InkDeviceKind.PHONE, name: 'Pura 70', meta: 'Syncing now', state: InkDeviceSync.SYNCING,
            stateWords: 'Syncing', theme: this.theme })
          InkDeviceRow({ kind: InkDeviceKind.LAPTOP, name: 'MateBook', meta: 'Seen 3 days ago',
            state: InkDeviceSync.OFFLINE, stateWords: 'Offline', divider: false, theme: this.theme })
          InkDeviceDetail({ keyName: 'Fingerprint', value: '4F2A 91C0', mono: true, theme: this.theme })
        }
        .width(360)
      } else if (this.entry === 'sharing-row') {
        Column({ space: Spacing.s3 }) {
          Column() {
            InkSharingRow({ initials: 'AH', name: 'Ali', meta: 'You', owner: 'Owner', theme: this.theme })
            InkSharingRow({ initials: 'NA', name: 'Noor Ali', meta: 'Joined 2 Nov', role: 'Can edit', divider: false,
              theme: this.theme, controlId: `gallery-share-${this.theme}` })
          }
          InkJoinRequest({ line: 'Sam wants to join', digits: '482913', note: 'Check that Sam sees the same digits.',
            letIn: new InkLabelAction('Let in'), decline: new InkLabelAction('Decline'), theme: this.theme })
        }
        .width(360)
      } else if (this.entry === 'author-colors') {
        Column({ space: Spacing.s3 }) {
          InkAuthorLegend({ title: 'Authors', authors: this.galleryAuthors(), hide: new InkLabelAction('Hide'),
            theme: this.theme, controlId: `gallery-authors-${this.theme}` })
          InkAuthorRun({ text: 'The period does not depend on the mass.', author: this.galleryAuthors()[0],
            writtenBy: 'Written by Noor.', theme: this.theme })
          InkWhoWrote({ author: this.galleryAuthors()[1], line: 'Wrote this on 12 Nov', theme: this.theme })
        }
        .width(360)
      } else if (this.entry === 'app-lock') {
        Column({ space: Spacing.s3 }) {
          Column() {
            InkAppLock({ title: 'Inkstead is locked', line: 'Unlock to see your notebooks.',
              unlock: new InkLabelAction('Unlock with face'), others: GALLERY_LOCK, theme: this.theme,
              controlId: `gallery-lock-${this.theme}` })
          }
          .height(360)
          InkLockedTab({ label: 'Locked', theme: this.theme })
        }
        .width(340)
      } else if (this.entry === 'onboarding-step') {
        Column() {
          InkOnboardingStep({ count: 'Step 2 of 3', title: 'Which hand do you write with?',
            line: 'So the tools sit on the other side.', steps: 3, current: 1, next: new InkLabelAction('Continue'),
            back: new InkLabelAction('Back'), skip: new InkLabelAction('Skip'), theme: this.theme,
            controlId: `gallery-onboarding-${this.theme}` }) {
            Column({ space: Spacing.s2 }) {
              InkPromise({ text: 'Your notes stay on your devices.', theme: this.theme })
              InkPromise({ text: 'No account needed.', theme: this.theme })
            }
          }
        }
        .width(340)
        .height(420)
      } else if (this.entry === 'widget') {
        Column({ space: Spacing.s3 }) {
          InkWidgetPreview({ theme: this.theme })
          InkWidgetPreview({ title: 'Today', tasks: ['14:00 Group meeting', 'Hand in the lab report', 'Read chapter 4'],
            overdue: 1, theme: this.theme })
        }
      } else if (this.entry === 'live-activity') {
        Column({ space: Spacing.s3 }) {
          InkLiveViewPreview({ title: 'Focus · Biology', line: 'Block 2 of 4', time: '18:42', share: 0.4,
            actions: ['Pause', 'Leave focus'], theme: this.theme })
          InkLiveViewPreview({ title: 'Lecture 4', line: 'Page 12', time: '12:48', share: 0, recording: true,
            actions: ['Stop'], theme: this.theme })
        }
      } else if (this.entry === 'control-center-control') {
        Text('HarmonyOS Control Panel has no place for apps. Quick note stays on the lock screen\'s note entry and the service widget.')
          .fontSize(TypeSize.footnote)
          .fontColor(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT)).onSurfaceMuted)
          .width(320)
      } else if (['lasso-selection', 'ruler', 'guide-line', 'laser-pointer', 'finger-chip', 'text-box', 'table', 'link-chip', 'whiteboard-minimap', 'connector', 'tape-strip', 'presence-cursor', 'sticky-note', 'video-on-page', 'live-math-answer', 'formula-graph'].indexOf(this.entry) >= 0) {
        GalleryCanvas({ which: this.entry, theme: this.theme })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  private sampleColors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT));
  }

  private galleryAuthors(): InkAuthor[] {
    const pairs = inkAuthorColors(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT)));
    return [new InkAuthor('Noor', 'NA', pairs[0].line, pairs[0].wash), new InkAuthor('Sam', 'SV', pairs[1].line, pairs[1].wash)];
  }

  private showDialog(which: number): void {
    const content = new InkDialogContent();
    content.theme = this.theme;
    content.cancel = 'Cancel';
    if (which === 0) {
      content.title = 'Delete this recording?';
      content.message = 'It goes to the trash for 30 days.';
      content.actions = ['Delete'];
      content.danger = true;
    } else if (which === 1) {
      content.title = 'Delete this recording?';
      content.message = 'The timestamps in the note can stay.';
      content.actions = ['Delete recording and timestamps', 'Delete recording, keep timestamps'];
    } else {
      content.title = 'Rename notebook';
      content.fieldLabel = 'Name';
      content.fieldValue = 'Biology';
      content.actions = ['Rename'];
      content.valid = (v: string) => v.trim().length > 0;
    }
    content.onAnswer = (i: number, v: string) => {
      this.answer = i < 0 ? 'Cancelled' : `Answer ${i + 1}${which === 2 ? `: ${v}` : ''}`;
    };
    InkDialog.show(this.getUIContext(), content);
  }

  /** A plain pen for the tray's slots: its barrel, edge and ink tip in the tray's tokens. */
  @Builder
  galleryPen(ink: string) {
    Column() {
      Column()
        .width(8)
        .height(14)
        .borderRadius({ topLeft: 4, topRight: 4 })
        .backgroundColor(ink)
        .border({ width: 1, color: InkToolTrayLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT))).penEdge })
      Column()
        .width(18)
        .height(70)
        .borderRadius({ topLeft: 3, topRight: 3 })
        .backgroundColor(InkToolTrayLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT))).barrel)
        .border({ width: 1, color: InkToolTrayLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT))).penEdge })
    }
  }

  @Builder
  sheetContent() {
    Column({ space: Spacing.s4 }) {
      Row() {
        InkButton({ label: 'Cancel', variant: InkButtonVariant.QUIET, onTap: () => {
          this.sheetOpen = false;
        } })
        Text('New folder')
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(InkOverlay.sheetLook().content)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        InkButton({ label: 'Done', variant: InkButtonVariant.QUIET, onTap: () => {
          this.sheetOpen = false;
        } })
      }
      .width('100%')
      InkTextField({ label: 'Name', value: 'Biology' })
    }
    .padding(Spacing.s4)
  }

  @Builder
  popoverContent() {
    Column({ space: Spacing.s2 }) {
      Text('Ballpoint pen')
        .fontSize(TypeSize.headline)
        .fontColor(InkOverlay.sheetLook().content)
      InkSegmentedControl({ segments: [new InkSegment('Fine'), new InkSegment('Medium'), new InkSegment('Bold')],
        selected: 1 })
    }
    .padding(Spacing.s4)
    .width(280)
    .border({ width: 1, color: InkOverlay.popoverEdge(), radius: Radius.l })
  }

  @Builder
  menuContent() {
    Menu() {
      MenuItem({ content: 'Name' }).attributeModifier(new InkMenuItemStyle())
      MenuItem({ content: 'Date edited' }).selected(true).selectIcon(true).attributeModifier(new InkMenuItemStyle())
      MenuItem({ content: 'Size', labelInfo: '12' }).attributeModifier(new InkMenuItemStyle())
      MenuItem({ content: 'Delete' }).attributeModifier(new InkMenuItemStyle(true))
      MenuItem({ content: 'Not now' }).attributeModifier(new InkMenuItemStyle(false, false))
    }
  }

  @Builder
  tabView(i: number) {
    Column() {
      Text(i === 0 ? 'The decks' : i === 1 ? 'The statistics' : 'The reviews')
        .fontSize(TypeSize.body)
        .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}

/** One of the things the canvas draws, drawn by its helper on a small page, for the gallery. */
@Component
struct GalleryCanvas {
  @Prop which: string = '';
  @Prop theme: string = '';
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.ctx)
      .width(320)
      .height(160)
      .backgroundColor(InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT)).page)
      .borderRadius(Radius.m)
      .onReady(() => this.draw())
  }

  private draw(): void {
    const c: ThemeColors = InkTheme.colors(InkTheme.modeFor(this.theme, InkTheme.LIGHT));
    const mode = InkTheme.modeFor(this.theme, InkTheme.LIGHT);
    const k = vp2px(1);
    const ctx = this.ctx;
    ctx.clearRect(0, 0, vp2px(320), vp2px(160));
    const box = new InkRect(40 * k, 40 * k, 200 * k, 80 * k);
    switch (this.which) {
      case 'lasso-selection':
        InkCanvasDraw.lasso(ctx, InkLassoSelectionLook.of(c), box, '3 strokes', false, k);
        break;
      case 'ruler':
        InkCanvasDraw.ruler(ctx, InkRulerLook.of(c), 30 * k, 60 * k, 260 * k, 0, 10 * k, '0°', k);
        break;
      case 'guide-line':
        InkCanvasDraw.guideLine(ctx, InkGuideLineLook.of(c), 20 * k, 80 * k, 300 * k, 80 * k, 'Horizontal', k);
        break;
      case 'laser-pointer':
        InkCanvasDraw.laser(ctx, InkLaserPointerLook.of(c), '#D62828',
          [40 * k, 100 * k, 120 * k, 60 * k, 200 * k, 90 * k, 280 * k, 50 * k], k, mode);
        break;
      case 'finger-chip':
        InkCanvasDraw.fingerChip(ctx, InkFingerChipLook.of(c), 'Finger draws', 160 * k, 80 * k, k);
        break;
      case 'text-box':
        InkCanvasDraw.textBox(ctx, InkTextBoxLook.of(c), box, true, 60 * k, 60 * k, 20 * k, k);
        break;
      case 'table':
        InkCanvasDraw.table(ctx, InkTableLook.of(c), box, new InkRect(130 * k, 126 * k, 20 * k, 20 * k),
          new InkRect(246 * k, 70 * k, 20 * k, 20 * k), k);
        break;
      case 'link-chip':
        InkCanvasDraw.linkChip(ctx, InkLinkChipLook.of(c), 'Lab 3, page 41', 160 * k, 80 * k, false, k);
        break;
      case 'whiteboard-minimap':
        InkCanvasDraw.minimap(ctx, InkWhiteboardMinimapLook.of(c), new InkRect(100 * k, 30 * k, 120 * k, 100 * k),
          [120 * k, 60 * k, 140 * k, 70 * k, 180 * k, 90 * k, 200 * k, 110 * k], new InkRect(130 * k, 55 * k, 50 * k, 40 * k), k);
        break;
      case 'connector':
        InkCanvasDraw.haloLine(ctx, [60 * k, 110 * k, 260 * k, 50 * k], c.onSurface, c.page, 2 * k, []);
        InkCanvasDraw.connector(ctx, InkConnectorLook.of(c), [60 * k, 110 * k, 260 * k, 50 * k], 1, 'causes',
          160 * k, 70 * k, k);
        break;
      case 'tape-strip':
        InkCanvasDraw.tape(ctx, InkTapeStripLook.of(c), box, '', '1', false, k);
        break;
      case 'presence-cursor':
        InkCanvasDraw.presenceCursor(ctx, InkPresenceCursorLook.of(c), '#3FA7E0', 'Sam', 120 * k, 50 * k, k);
        break;
      case 'sticky-note':
        InkCanvasDraw.stickyHandle(ctx, InkStickyNoteLook.of(c), 160 * k, 80 * k, true, k);
        break;
      case 'video-on-page':
        InkCanvasDraw.videoBar(ctx, InkVideoOnPageLook.of(c), box, '1:24', 0.4, k);
        break;
      case 'live-math-answer':
        InkCanvasDraw.mathAnswer(ctx, InkLiveMathAnswerLook.of(c), '= 5', 120 * k, 90 * k, 28 * k, true, k);
        break;
      case 'study-statistics':
        InkStatsDraw.bars(ctx, InkStudyStatisticsLook.of(c), new InkRect(20 * k, 20 * k, 280 * k, 110 * k),
          [20, 34, 28, 12, 40, 30, 18], [4, 6, 2, 8, 5, 3, 2], 4, k);
        InkStatsDraw.target(ctx, InkStudyStatisticsLook.of(c), new InkRect(20 * k, 20 * k, 280 * k, 110 * k), 0.9,
          '90 %', k);
        break;
      case 'crop-handles':
        InkScanDraw.crop(ctx, InkCropHandlesLook.of(c), [new InkPalettePoint(50 * k, 20 * k),
          new InkPalettePoint(270 * k, 30 * k), new InkPalettePoint(260 * k, 140 * k), new InkPalettePoint(60 * k, 130 * k)],
          0, true, k);
        break;
      case 'local-graph':
        InkGraphDraw.line(ctx, InkLocalGraphLook.of(c), 160 * k, 80 * k, 70 * k, 50 * k, k);
        InkGraphDraw.line(ctx, InkLocalGraphLook.of(c), 160 * k, 80 * k, 250 * k, 110 * k, k);
        InkGraphDraw.node(ctx, InkLocalGraphLook.of(c), InkGraphKind.NOTE, 160 * k, 80 * k, true, false, 'Pendulum', k);
        InkGraphDraw.node(ctx, InkLocalGraphLook.of(c), InkGraphKind.NOTE, 70 * k, 50 * k, false, true, 'Springs', k);
        InkGraphDraw.node(ctx, InkLocalGraphLook.of(c), InkGraphKind.PAGE, 250 * k, 110 * k, false, false, 'Page 4', k);
        break;
      default:
        InkCanvasDraw.graphGrid(ctx, InkFormulaGraphLook.of(c), box, 20 * k, 140 * k, 80 * k, k);
        break;
    }
  }
}
