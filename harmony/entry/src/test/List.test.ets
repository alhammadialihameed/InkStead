// SPDX-License-Identifier: GPL-3.0-or-later

import breakpointsTest from './Breakpoints.test';
import inkEditorTest from './InkEditor.test';

export default function testsuite() {
  breakpointsTest();
  inkEditorTest();
}
