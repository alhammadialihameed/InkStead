// SPDX-License-Identifier: GPL-3.0-or-later

import breakpointsTest from './Breakpoints.test';
import canvasTest from './Canvas.test';
import canvasInputTest from './CanvasInput.test';
import inkBlockTest from './InkBlock.test';
import plannerTest from './Planner.test';
import darkPagesTest from './DarkPages.test';
import documentTest from './Document.test';
import inkEditorTest from './InkEditor.test';
import knowledgeTest from './Knowledge.test';
import lanTest from './Lan.test';
import libraryTest from './Library.test';
import markdownTest from './Markdown.test';
import syncTest from './Sync.test';
import audioTest from './Audio.test';
import speechTest from './Speech.test';
import searchMathTest from './SearchMath.test';
import aiTest from './Ai.test';
import notebookImportTest from './NotebookImport.test';
import backupTest from './Backup.test';
import historyTest from './History.test';
import exchangeTest from './Exchange.test';
import encryptionTest from './Encryption.test';
import biometricTest from './Biometric.test';
import locationTest from './Location.test';
import workspaceTest from './Workspace.test';
import graphTest from './Graph.test';
import displayTest from './Display.test';

export default function testsuite() {
  breakpointsTest();
  inkEditorTest();
  libraryTest();
  markdownTest();
  darkPagesTest();
  syncTest();
  lanTest();
  documentTest();
  knowledgeTest();
  canvasTest();
  canvasInputTest();
  inkBlockTest();
  plannerTest();
  audioTest();
  speechTest();
  searchMathTest();
  aiTest();
  notebookImportTest();
  backupTest();
  historyTest();
  exchangeTest();
  encryptionTest();
  biometricTest();
  locationTest();
  workspaceTest();
  graphTest();
  displayTest();
}
