// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { BaseRow } from 'libinkstead_ohos.so';
import {
  BaseFilter,
  cardFields,
  ColumnKind,
  columnKinds,
  fieldCount,
  filterRows,
  initialOf,
  inGroup,
  markedParts,
  nextStatus,
  orderGroups,
  parseProgress,
  PreviewLine,
  sortByKind,
  StatusTone,
  statusTone,
  summaryOf,
  templateCategories,
  templateCategory,
  TemplateField,
  templateFields,
  templatePreview,
  templateSummary
} from '../main/ets/knowledge/Flow3Logic';
import { setFrontmatterValue } from '../main/ets/knowledge/TextEdits';

function row(name: string, course: string, status: string, date: string, partner: string, tasks: string, tags: string): BaseRow {
  return { path: `Lab notes/${name}.md`, cells: [name, course, status, date, partner, tasks, tags], group: status };
}

const COLUMNS: string[] = ['file.name', 'course', 'status', 'date', 'partner', 'tasks', 'tags'];

function rows(): BaseRow[] {
  return [
    row('The pendulum', 'Physics 2', 'Draft', '2026-10-25', 'Sara', '2/4', '["lab"]'),
    row('Flame tests', 'Chemistry', 'Draft', '2026-10-23', 'Tom', '1/5', '["chemistry"]'),
    row('Titration', 'Chemistry', 'In review', '2026-10-21', 'Tom', '5/5', '["chemistry"]'),
    row('Lab 3: springs', 'Physics 2', 'Done', '2026-10-18', 'Sara', '4/4', '["lab"]'),
    row('Error analysis', 'Physics 2', 'Done', '2026-10-12', '', '3/3', '["lab"]'),
    row('Lab 5: optics', 'Physics 2', 'Planned', '2026-11-01', 'Sara', '0/4', '["lab"]'),
    row('Osmosis in potato', 'Biology', 'Planned', '2026-10-30', 'Lina', '0/3', '["biology"]')
  ];
}

const LAB = '---\ncourse: {{prompt:Course}}\ndate: {{date}}\nstatus: draft\n---\n# {{title}}\n\n> [!note] Goal\n> {{cursor}}\n\n' +
  '## Method\n- [ ] Set up\n\n## Data\n| Value | Run 1 |\n|---|---|\nOn {{date:YYYY}} \\{{not a field}}';

/** Flow 3 recheck: the table, filters, kanban and the new note gallery. */
export default function flow3Test() {
  describe('Flow3', () => {
    it('columnKindsComeFromKeysAndValues', 0, () => {
      const k = columnKinds(COLUMNS, rows());
      expect(JSON.stringify(k)).assertEqual(JSON.stringify([ColumnKind.Name, ColumnKind.Category, ColumnKind.Status,
        ColumnKind.Date, ColumnKind.Person, ColumnKind.Progress, ColumnKind.List]));
    });

    it('summaryRowCountsAndRanges', 0, () => {
      const r = rows();
      const k = columnKinds(COLUMNS, r);
      const cells = (i: number): string[] => r.map((x: BaseRow) => x.cells[i]);
      expect(summaryOf(k[0], cells(0))?.a).assertEqual(7);
      expect(summaryOf(k[1], cells(1))?.a).assertEqual(3);
      expect(summaryOf(k[2], cells(2))?.a).assertEqual(2);
      expect(summaryOf(k[3], cells(3))?.from).assertEqual('2026-10-12');
      expect(summaryOf(k[3], cells(3))?.to).assertEqual('2026-11-01');
      expect(summaryOf(k[4], cells(4)) === undefined).assertTrue();
      expect(summaryOf(k[5], cells(5))?.a).assertEqual(15);
      expect(summaryOf(k[5], cells(5))?.b).assertEqual(28);
    });

    it('filtersMatchValuesAndListItems', 0, () => {
      const physics = filterRows(rows(), [new BaseFilter(1, 'physics 2', false)], '');
      expect(physics.length).assertEqual(4);
      const notPlanned = filterRows(physics, [new BaseFilter(2, 'Planned', true)], '');
      expect(notPlanned.map((x: BaseRow) => x.cells[0]).join('|')).assertEqual('The pendulum|Lab 3: springs|Error analysis');
      expect(filterRows(rows(), [new BaseFilter(6, 'chemistry', false)], '').length).assertEqual(2);
      expect(filterRows(rows(), [], 'titr').length).assertEqual(1);
    });

    it('sortsWithEmptyLast', 0, () => {
      const k = columnKinds(COLUMNS, rows());
      const byPartner = sortByKind(rows(), 4, true, k[4]).map((x: BaseRow) => x.cells[4]);
      expect(byPartner[0]).assertEqual('Tom');
      expect(byPartner[byPartner.length - 1]).assertEqual('');
      const byStatus = sortByKind(rows(), 2, false, k[2]).map((x: BaseRow) => x.cells[2]);
      expect(byStatus.join('|')).assertEqual('Planned|Planned|Draft|Draft|In review|Done|Done');
    });

    it('kanbanOrderAndCards', 0, () => {
      expect(orderGroups(['', 'Done', 'Draft', 'In review', 'Planned'], 'note.status').join('|'))
        .assertEqual('Planned|Draft|In review|Done|');
      expect(orderGroups(['b', 'a'], 'course').join('|')).assertEqual('b|a');
      const f = cardFields(columnKinds(COLUMNS, rows()), COLUMNS, 'status');
      expect(`${f.chip},${f.date},${f.person},${f.progress}`).assertEqual('1,3,4,5');
      expect(initialOf(' sara')).assertEqual('S');
    });

    it('statusCyclesAndMovingWritesTheProperty', 0, () => {
      expect(nextStatus('Planned')).assertEqual('Draft');
      expect(nextStatus('draft')).assertEqual('In review');
      expect(nextStatus('doing')).assertEqual('Done');
      expect(nextStatus('Done')).assertEqual('Planned');
      expect(nextStatus('someday')).assertEqual('Planned');
      expect(statusTone('In review')).assertEqual(StatusTone.Review);
      expect(statusTone('planned')).assertEqual(StatusTone.Planned);
      expect(orderGroups(['done', 'draft', 'Draft'], 'status').join('|')).assertEqual('Draft|Done');
      expect(inGroup('draft', 'Draft')).assertTrue();
      expect(parseProgress('5/4') === undefined).assertTrue();
      const moved = setFrontmatterValue('---\nstatus: Draft\n---\n# T\n', 'status', 'In review');
      expect(moved.indexOf('status: In review') >= 0).assertTrue();
    });

    it('templateFieldsAndCategories', 0, () => {
      const names = templateFields(LAB).map((f: TemplateField) => f.name);
      expect(names.join('|')).assertEqual('Course|date|title|cursor|date');
      expect(fieldCount(LAB)).assertEqual(4);
      expect(markedParts('# {{title}}\n').join('|')).assertEqual('# |title|');
      expect(templateCategory('Templates/Study/Lab report.md', 'Templates')).assertEqual('Study');
      expect(templateCategory('Templates/Daily note.md', 'Templates')).assertEqual('');
      expect(templateCategories(['Templates/Work/A.md', 'Templates/Study/B.md', 'Templates/C.md'], 'Templates').join('|'))
        .assertEqual('Study|Work');
      expect(templateSummary(LAB)).assertEqual('Method, Data');
      expect(templatePreview(LAB, 7).map((p: PreviewLine) => p.kind).join('|'))
        .assertEqual('heading|quote|quote|heading|task|heading|table');
    });
  });
}
