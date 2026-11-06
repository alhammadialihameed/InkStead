// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { BaseRow } from 'libinkstead_ohos.so';
import { BaseFile, BaseFilterChip, BaseSortKey, BaseYaml, FilterOp, quoted, unquote } from '../main/ets/knowledge/BaseFile';
import { chipFor, ColumnKind, filterByChips, groupRows, matchesChip, RowGroup } from '../main/ets/knowledge/Flow3Logic';

const BASE = 'filters:\n' +
  '  and:\n' +
  '    - file.inFolder("School/Lab notes")\n' +
  'views:\n' +
  '  - type: table\n' +
  '    name: Table\n' +
  '    order:\n' +
  '      - file.name\n' +
  '      - course\n' +
  '      - status\n' +
  '  - type: kanban\n' +
  '    name: Kanban\n' +
  '    groupBy: status\n' +
  '    order: [file.name, course]\n';

function sortText(s: BaseSortKey | undefined): string {
  return s === undefined ? 'none' : `${s.property}:${s.descending}`;
}

function row(name: string, course: string, status: string, tags: string): BaseRow {
  return { path: `Lab notes/${name}.md`, cells: [name, course, status, tags], group: status };
}

const COLUMNS: string[] = ['file.name', 'note.course', 'status', 'tags'];

function rows(): BaseRow[] {
  return [
    row('The pendulum', 'Physics 2', 'Draft', '["lab"]'),
    row('Flame tests', 'Chemistry', 'draft', '["chemistry"]'),
    row('Titration', 'Chemistry', 'In review', '["chemistry"]'),
    row('Lab 3: springs', 'Physics 2', 'Done', '["lab"]'),
    row('Lab 5: optics', '', 'Planned', '[]')
  ];
}

/** Flow 3: the view settings written into a `.base` file, as Android's BaseFileTest checks them. */
export default function baseFileTest() {
  describe('BaseFile', () => {
    it('viewsAndTheirKeys', 0, () => {
      const file = new BaseFile(BASE);
      expect(file.viewSpans().length).assertEqual(2);
      expect(file.viewName(0)).assertEqual('Table');
      expect(file.viewName(1)).assertEqual('Kanban');
      expect(file.order(0).join('|')).assertEqual('file.name|course|status');
      expect(file.order(1).join('|')).assertEqual('file.name|course');
      expect(file.groupBy(1)).assertEqual('status');
      expect(file.groupBy(0) === undefined).assertTrue();
      expect(JSON.stringify(file.filterExpressions(0))).assertEqual('[]');
      expect(file.viewIndex('Kanban')).assertEqual(1);
      expect(file.viewIndex('')).assertEqual(0);
      expect(file.viewIndex('Gone')).assertEqual(-1);
    });

    it('sortIsWrittenIntoTheView', 0, () => {
      const file = new BaseFile(BASE);
      file.setSort(0, 'status', true);
      expect(sortText(file.sort(0))).assertEqual('status:true');
      // The other view and the base's own filter stay as they were.
      expect(file.order(1).join('|')).assertEqual('file.name|course');
      expect(file.text.startsWith('filters:\n  and:\n    - file.inFolder("School/Lab notes")\n')).assertTrue();
      file.setSort(0, undefined, false);
      expect(sortText(file.sort(0))).assertEqual('none');
      expect(file.text).assertEqual(BASE);
    });

    it('filtersAreChips', 0, () => {
      const file = new BaseFile(BASE);
      const course = new BaseFilterChip('course', FilterOp.Equals, 'Physics 2');
      const status = new BaseFilterChip('status', FilterOp.NotEquals, 'Planned');
      file.setFilterExpressions(0, [course.expression(), status.expression()]);
      expect(JSON.stringify(file.filterExpressions(0))).assertEqual('["course == \\"Physics 2\\"","status != \\"Planned\\""]');
      expect((BaseFilterChip.parse(course.expression()) as BaseFilterChip).equals(course)).assertTrue();
      expect((BaseFilterChip.parse(status.expression()) as BaseFilterChip).equals(status)).assertTrue();
      const tag = new BaseFilterChip('tags', FilterOp.Contains, 'lab');
      expect(tag.expression()).assertEqual('tags.contains("lab")');
      expect((BaseFilterChip.parse(tag.expression()) as BaseFilterChip).equals(tag)).assertTrue();
      expect(BaseFilterChip.parse('file.inFolder("x") || a > 2') === undefined).assertTrue();
      const quote = new BaseFilterChip('title', FilterOp.Equals, 'say "hi"');
      expect((BaseFilterChip.parse(quote.expression()) as BaseFilterChip).value).assertEqual('say "hi"');
      file.setFilterExpressions(0, []);
      expect(file.text).assertEqual(BASE);
      // An "or" is left alone.
      const or = new BaseFile('views:\n  - type: table\n    filters:\n      or:\n        - a == 1\n        - b == 2\n');
      expect(or.filterExpressions(0) === undefined).assertTrue();
    });

    it('columnsAndGrouping', 0, () => {
      const file = new BaseFile(BASE);
      file.setOrder(0, ['file.name', 'status']);
      expect(file.order(0).join('|')).assertEqual('file.name|status');
      file.setGroupBy(0, 'course');
      expect(file.groupBy(0)).assertEqual('course');
      file.setGroupBy(0, undefined);
      expect(file.groupBy(0) === undefined).assertTrue();
      // Keys Inkstead does not know stay where they were.
      const other = new BaseFile('views:\n  - type: table\n    name: T\n    image: cover\n    limit: 5\n');
      other.setSort(0, 'date', false);
      expect(other.text).assertEqual('views:\n  - type: table\n    name: T\n    image: cover\n    limit: 5\n    sort:\n' +
        '      - property: date\n        direction: ASC\n');
    });

    it('keyOnTheDashLine', 0, () => {
      const file = new BaseFile('views:\n- name: Board\n  type: kanban\n  groupBy: status\n');
      expect(file.viewName(0)).assertEqual('Board');
      file.set(0, 'name', BaseYaml.scalar('Lab board'));
      expect(file.text).assertEqual('views:\n- name: Lab board\n  type: kanban\n  groupBy: status\n');
      file.set(0, 'name', undefined);
      expect(file.text).assertEqual('views:\n- type: kanban\n  groupBy: status\n');
      expect(file.groupBy(0)).assertEqual('status');
    });

    it('quotingReadsBack', 0, () => {
      expect(quoted('Physics: 2')).assertEqual('\'Physics: 2\'');
      expect(quoted('yes')).assertEqual('\'yes\'');
      expect(quoted('file.name')).assertEqual('file.name');
      expect(unquote('\'it\'\'s\'')).assertEqual('it\'s');
    });

    it('chipsFilterRowsInMemory', 0, () => {
      // A base block in a note applies its chips itself, by property key ("course" is "note.course").
      const physics = chipFor('note.course', ColumnKind.Category, 'Physics 2');
      expect(physics.expression()).assertEqual('course == "Physics 2"');
      expect(filterByChips(rows(), COLUMNS, [physics], '').length).assertEqual(2);
      const notPlanned = new BaseFilterChip('status', FilterOp.NotEquals, 'Planned');
      expect(filterByChips(rows(), COLUMNS, [notPlanned], '').length).assertEqual(4);
      const lab = chipFor('tags', ColumnKind.List, 'lab');
      expect(lab.op).assertEqual(FilterOp.Contains);
      expect(filterByChips(rows(), COLUMNS, [lab, physics], 'pend').length).assertEqual(1);
      // A filter on a column the view does not show lets every row through.
      expect(matchesChip(rows()[0], COLUMNS, new BaseFilterChip('partner', FilterOp.Equals, 'Sara'))).assertTrue();
    });

    it('tableGroupsFollowTheColumn', 0, () => {
      const byStatus = groupRows(rows(), 2, ColumnKind.Status);
      expect(byStatus.map((g: RowGroup) => `${g.value}:${g.rows.length}`).join('|'))
        .assertEqual('Planned:1|Draft:2|In review:1|Done:1');
      const byCourse = groupRows(rows(), 1, ColumnKind.Category);
      expect(byCourse.map((g: RowGroup) => `${g.value}:${g.rows.length}`).join('|'))
        .assertEqual('Chemistry:2|Physics 2:2|:1');
      const byTag = groupRows(rows(), 3, ColumnKind.List);
      expect(byTag.map((g: RowGroup) => g.value).join('|')).assertEqual('chemistry|lab|');
    });
  });
}
