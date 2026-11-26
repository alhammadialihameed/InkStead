// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { NoteProperty } from 'libinkstead_ohos.so';
import { parseSeen } from '../main/ets/common/Onboarding';
import { statusColors } from '../main/ets/knowledge/Flow3Logic';
import { DEFAULT_COLOR_MODE, inkColors } from '../main/ets/design/Theme';
import { setFrontmatterList } from '../main/ets/knowledge/TextEdits';
import {
  chipLineAt,
  cleanTag,
  cycleStatus,
  frontMatterEnd,
  PropChip,
  propertyChips,
  propertyKey,
  propertyValues,
  withTag
} from '../main/ets/markdown/PropertyLine';

const NOTE = '---\ncourse: Physics 2\ndate: 2026-10-25\nstatus: Draft\ntags: [lab, physics/mechanics]\n---\n' +
  '# The pendulum\n\nSecond lab of the mechanics unit.\n';

function prop(key: string, value: string): NoteProperty {
  return { key: key, value: value };
}

function props(): NoteProperty[] {
  return [prop('course', 'Physics 2'), prop('date', '2026-10-25'), prop('status', 'Draft'),
    prop('tags', '["lab","physics/mechanics"]')];
}

/** Flow 3 (Write A1): the property chips under the title, the status cycle and Note info's additions. */
export default function propertyLineTest() {
  describe('PropertyLine', () => {
    it('chipsFollowTheProperties', 0, () => {
      const chips = propertyChips(props());
      expect(chips.map((c: PropChip) => `${c.kind}:${c.value}`).join('|'))
        .assertEqual('plain:Physics 2|date:2026-10-25|status:Draft|tag:lab|tag:physics/mechanics');
      expect(propertyValues('["a", "b"]').join('|')).assertEqual('a|b');
      expect(propertyValues('  ').length).assertEqual(0);
      // An empty status draws no chip.
      expect(propertyChips([prop('status', '')]).length).assertEqual(0);
    });

    it('theLineGoesUnderTheTitle', 0, () => {
      const end = frontMatterEnd(NOTE);
      expect(NOTE.substring(end - 3, end)).assertEqual('---');
      expect(NOTE.charAt(end)).assertEqual('\n');
      const at = chipLineAt(NOTE);
      expect(NOTE.substring(0, at).endsWith('# The pendulum')).assertTrue();
      // Without a title right after the front matter, the line follows the front matter.
      const plain = '---\nstatus: Draft\n---\nJust text\n';
      expect(chipLineAt(plain)).assertEqual(frontMatterEnd(plain));
      expect(chipLineAt('# No front matter\n')).assertEqual(-1);
      expect(frontMatterEnd('---\nstatus: open')).assertEqual(-1);
      const crlf = '---\r\nstatus: Draft\r\n---\r\n# T\r\n';
      expect(crlf.substring(0, chipLineAt(crlf)).endsWith('# T\r')).assertTrue();
    });

    it('statusChipCyclesAsMain', 0, () => {
      const r = cycleStatus(NOTE, 'Draft');
      expect(r[1]).assertEqual('In review');
      expect(r[0].indexOf('status: In review\n') >= 0).assertTrue();
      expect(r[0].indexOf('course: Physics 2\n') >= 0).assertTrue();
      expect(cycleStatus(NOTE, 'Done')[1]).assertEqual('Planned');
      expect(cycleStatus('# T\n', 'doing')[0]).assertEqual('---\nstatus: Done\n---\n# T\n');
      const c = inkColors(DEFAULT_COLOR_MODE);
      const review = statusColors('In review', c);
      expect(review.length).assertEqual(3);
      expect(review[2]).assertEqual(c.accent);
      expect(statusColors('Waiting', c).length).assertEqual(0);
    });

    it('noteInfoAddsTagsAndProperties', 0, () => {
      const tagged = withTag(NOTE, props(), cleanTag('#optics'));
      expect(tagged.indexOf('tags: [lab, physics/mechanics, optics]\n') >= 0).assertTrue();
      expect(withTag(NOTE, props(), 'Lab')).assertEqual(NOTE);
      expect(withTag('# T\n', [], 'idea')).assertEqual('---\ntags: [idea]\n---\n# T\n');
      expect(setFrontmatterList('---\ntags:\n  - a\n---\nx', 'tags', ['a', 'two words']))
        .assertEqual('---\ntags: [a, "two words"]\n---\nx');
      expect(cleanTag(' #lab ')).assertEqual('lab');
      expect(cleanTag('two words')).assertEqual('');
      expect(propertyKey(' due date ')).assertEqual('due_date');
      expect(propertyKey('a:b')).assertEqual('');
    });

    it('theBaseTipIsKept', 0, () => {
      expect(parseSeen('baseCellEdit,lassoDrag,other').join('|')).assertEqual('baseCellEdit|lassoDrag');
    });
  });
}
