// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { calloutSnippet, EMBED_START } from '../main/ets/markdown/Callouts';
import { openLinkQuery } from '../main/ets/markdown/MdRuns';
import { templateName } from '../main/ets/knowledge/SaveAsTemplate';

export default function ownerRowsMarkdownTest() {
  describe('OwnerRowsMarkdown', () => {
    it('aFoldableCalloutStartsFolded', 0, () => {
      expect(calloutSnippet('tip', '', true)).assertEqual('> [!tip]-\n> ');
      expect(calloutSnippet('tip', 'Remember', true)).assertEqual('> [!tip]- Remember\n> ');
      // Not foldable: as before.
      expect(calloutSnippet('tip', '')).assertEqual('> [!tip]\n> ');
    });

    it('aTemplateIsNamedAfterItsNote', 0, () => {
      expect(templateName('Lab report', 'Template')).assertEqual('Lab report');
      expect(templateName('  ', 'Template')).assertEqual('Template');
    });

    it('anEmbedStartsWhereTheNotePickerOpens', 0, () => {
      // Insert › Embed writes `![[` and the caret after it: the `[[` picker opens with an empty query, and the
      // name it writes closes the embed as ![[Name]].
      const text = `Intro\n${EMBED_START}`;
      const q = openLinkQuery(text, text.length);
      expect(q !== undefined).assertTrue();
      expect(q?.query).assertEqual('');
      expect(text.charAt((q?.start ?? 0) - 3)).assertEqual('!');
    });
  });
}
