// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ParagraphChange, PendingWebPage, WebRefresh } from 'libinkstead_ohos.so';
import {
  changeRows,
  moreChanges,
  sideText,
  doneStillPending,
  isWebNote,
  nextAfterNoteFailure,
  parseDone,
  pendingKey,
  pendingToSave,
  rememberedChoice,
  sharedWebAddress,
  shownAddress,
  storedChoice,
  webNoteBody,
  webNoteFailureOf,
  webNoteSource,
  webProperty
} from '../main/ets/document/WebNoteModel';

const SAVED: string = [
  '---',
  'source: "https://en.wikipedia.org/wiki/Pendulum"',
  'site: "Wikipedia"',
  'saved: 2026-11-16',
  '---',
  '# Pendulum',
  '',
  'A pendulum is a weight hung from a fixed point so that it can swing freely.',
  '',
  'For small swings the period is close to T = 2π √(L / g).',
  ''
].join('\n');

function page(url: string, parent: string): PendingWebPage {
  const p: PendingWebPage = { url: url, parent: parent };
  return p;
}

// DOC-16: "Save this web page", a web note's properties, "The page changed" and the links kept while offline.
export default function webNoteTest() {
  describe('WebNote', () => {
    it('knowsAWebNoteByItsSource', 0, () => {
      expect(isWebNote(SAVED)).assertTrue();
      expect(webNoteSource(SAVED)).assertEqual('https://en.wikipedia.org/wiki/Pendulum');
      expect(webProperty(SAVED, 'saved')).assertEqual('2026-11-16');
      expect(webProperty(SAVED, 'site')).assertEqual('Wikipedia');
      expect(isWebNote('# Lab notes\n\nNo properties.')).assertFalse();
      expect(isWebNote('---\ntags: [lab]\n---\nText')).assertFalse();
      // A source that is no web address (a book, a person) is no web note.
      expect(isWebNote('---\nsource: Halliday, Physics\n---\nText')).assertFalse();
      // Properties without their closing line are no properties.
      expect(isWebNote('---\nsource: https://example.org\nText')).assertFalse();
      expect(isWebNote(SAVED.replace(/\n/g, '\r\n'))).assertTrue();
    });

    it('listsTheCoresParagraphRowsAndTheRest', 0, () => {
      // f4-m12 "The page changed": the core lists at most 100 paragraphs; the rest is "and N more".
      const changed: ParagraphChange = { kind: 'changed', old: 'For small swings', new: 'For swings under 15°' };
      const added: ParagraphChange = { kind: 'added', new: 'A new paragraph.' };
      const removed: ParagraphChange = { kind: 'removed', old: 'Gone.', new: null };
      const r: WebRefresh = {
        text: '', changed: 1, added: 1, kept: 0, removed: 1, unplacedHighlights: 0, paragraphsDiffer: 103,
        changes: [changed, added, removed]
      };
      expect(changeRows(r).length).assertEqual(3);
      expect(moreChanges(r.paragraphsDiffer, changeRows(r).length)).assertEqual(100);
      expect(moreChanges(3, 3)).assertEqual(0);
      // A side a paragraph does not have shows no row.
      expect(sideText(added.old)).assertEqual('');
      expect(sideText(removed.new)).assertEqual('');
      expect(sideText(changed.new)).assertEqual('For swings under 15°');
    });

    it('leavesThePropertiesOutOfTheBody', 0, () => {
      expect(webNoteBody(SAVED).startsWith('# Pendulum')).assertTrue();
      expect(webNoteBody('No properties')).assertEqual('No properties');
    });

    it('tellsTheCoresFailures', 0, () => {
      expect(webNoteFailureOf('invalid argument: no-readable-part: the page has no readable text')).assertEqual(
        'noReadablePart');
      expect(webNoteFailureOf('invalid argument: network: timed out')).assertEqual('offline');
      expect(webNoteFailureOf('the page is too large')).assertEqual('other');
      expect(nextAfterNoteFailure('no-readable-part: mostly script')).assertEqual('offerPdf');
      expect(nextAfterNoteFailure('network: HTTP 503')).assertEqual('keepForLater');
      expect(nextAfterNoteFailure('not a public web address: a local name')).assertEqual('showError');
    });

    it('remembersTheChoiceOnlyWhenAsked', 0, () => {
      expect(rememberedChoice('')).assertUndefined();
      expect(rememberedChoice('pdf')).assertEqual('pdf');
      expect(rememberedChoice('note')).assertEqual('note');
      expect(rememberedChoice('reader')).assertUndefined();
      expect(storedChoice('pdf', true)).assertEqual('pdf');
      expect(storedChoice('note', false)).assertEqual('');
    });

    it('showsTheAddressWithoutSchemeAndWww', 0, () => {
      expect(shownAddress('https://www.example.org/a')).assertEqual('example.org/a');
      expect(shownAddress('https://en.wikipedia.org/wiki/Pendulum')).assertEqual('en.wikipedia.org/wiki/Pendulum');
      expect(shownAddress(' en.wikipedia.org/wiki/Pendulum ')).assertEqual('en.wikipedia.org/wiki/Pendulum');
    });

    it('findsTheLinkInSharedText', 0, () => {
      expect(sharedWebAddress('https://en.wikipedia.org/wiki/Pendulum')).assertEqual(
        'https://en.wikipedia.org/wiki/Pendulum');
      expect(sharedWebAddress('Look: https://example.org/a?b=1. Nice, right?')).assertEqual('https://example.org/a?b=1');
      expect(sharedWebAddress('(see https://example.org/x)')).assertEqual('https://example.org/x');
      expect(sharedWebAddress('https://en.wikipedia.org/wiki/Pendulum_(mechanics)')).assertEqual(
        'https://en.wikipedia.org/wiki/Pendulum_(mechanics)');
      expect(sharedWebAddress('No link here')).assertEqual('');
      expect(sharedWebAddress('ftp://example.org/file')).assertEqual('');
    });

    it('savesEachKeptLinkOnce', 0, () => {
      const pending = [page('https://a.org', 'Web'), page('https://b.org', 'Web')];
      const done = [pendingKey('https://a.org', 'Web'), pendingKey('https://gone.org', 'Web')];
      const left = pendingToSave(pending, done);
      expect(left.length).assertEqual(1);
      expect(left[0].url).assertEqual('https://b.org');
      // Links the core no longer keeps are forgotten.
      const still = doneStillPending(pending, done);
      expect(still.length).assertEqual(1);
      expect(still[0]).assertEqual(pendingKey('https://a.org', 'Web'));
      expect(parseDone(JSON.stringify(done)).length).assertEqual(2);
      expect(parseDone('not json').length).assertEqual(0);
      expect(parseDone('{"a":1}').length).assertEqual(0);
      expect(parseDone('').length).assertEqual(0);
    });
  });
}
