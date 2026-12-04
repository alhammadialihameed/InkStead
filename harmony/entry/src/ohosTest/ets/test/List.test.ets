// SPDX-License-Identifier: GPL-3.0-or-later

// The device tests of the Phase 2, 3 and 4 gates on HarmonyOS. tools/gate/run-harmony.sh runs one class at a time
// (-s class <Name>); this list runs them all.

import appLockTest from './AppLock.test';
import closedCloudLibraryStartTest from './ClosedCloudLibraryStart.test';
import closedLibraryStartTest from './ClosedLibraryStart.test';
import designGalleryTest from './DesignGallery.test';
import editorFlowTest from './EditorFlow.test';
import flashcardsFlowTest from './FlashcardsFlow.test';
import libraryFlowTest from './LibraryFlow.test';
import liveMathTest from './LiveMath.test';
import markdownFlowTest from './MarkdownFlow.test';
import pageChangeBuildsTest from './PageChangeBuilds.test';
import ownerRowsSettingsTest from './OwnerRowsSettings.test';
import pageMenuTest from './PageMenu.test';
import pdfFlowTest from './PdfFlow.test';
import penWritingTest from './PenWriting.test';
import pinchTest from './Pinch.test';
import recordingFlowTest from './RecordingFlow.test';
import scanFlowTest from './ScanFlow.test';
import screenReaderLabelsTest from './ScreenReaderLabels.test';
import scrollGlideTest from './ScrollGlide.test';
import settingsFirstRunFlowTest from './SettingsFirstRunFlow.test';
import syncSmartNotesFlowTest from './SyncSmartNotesFlow.test';
import tapeTest from './Tape.test';
import tasksTrashFlowTest from './TasksTrashFlow.test';
import windowLayoutTest from './WindowLayout.test';

export default function testsuite() {
  // First, in a fresh process: the library is opened once per process (STUB-1).
  closedLibraryStartTest();
  closedCloudLibraryStartTest();
  penWritingTest();
  scrollGlideTest();
  pinchTest();
  pageMenuTest();
  tapeTest();
  liveMathTest();
  screenReaderLabelsTest();
  appLockTest();
  pageChangeBuildsTest();
  designGalleryTest();
  windowLayoutTest();
  libraryFlowTest();
  editorFlowTest();
  markdownFlowTest();
  pdfFlowTest();
  flashcardsFlowTest();
  recordingFlowTest();
  tasksTrashFlowTest();
  settingsFirstRunFlowTest();
  syncSmartNotesFlowTest();
  scanFlowTest();
  ownerRowsSettingsTest();
}
