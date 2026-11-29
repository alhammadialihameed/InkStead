// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from './SettingsGroups';
import { InkIcon } from './InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { BOOK_TEXT_SIZES, DocumentKeys, DocumentPrefs, PdfTwoFingerTap } from '../document/DocumentPrefs';
import { InkSegment, InkSegmentedControl, InkSelection, InkSwitch } from 'inkdesign';

class TapChoice {
  id: PdfTwoFingerTap;
  label: Resource;

  constructor(id: PdfTwoFingerTap, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const TAPS: TapChoice[] = [
  new TapChoice('nothing', $r('app.string.okr_tap_nothing')),
  new TapChoice('undo', $r('app.string.okr_tap_undo')),
  new TapChoice('pages', $r('app.string.okr_tap_pages'))
];

/**
 * Settings › PDF and ePub on this device (flow 8, owner-kept rows, `8:set-documents`): the text size a new book starts
 * at, the pages beside a PDF when it opens, what a two-finger tap does in a PDF, and the question when a PDF looks
 * like a scan. Device settings (DocumentPrefs), read when a reader opens.
 */
@Component
export struct DocumentSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State prefs: DocumentPrefs = new DocumentPrefs();

  aboutToAppear(): void {
    this.prefs = DocumentPrefs.load(getContext(this));
  }

  build() {
    Column() {
      SettingsSectionHeader({ title: $r('app.string.okr_reading'), scope: 'device' })
      Column() {
        // Text size for new books: each book keeps its own size once it was changed there.
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.okr_book_text')).fontSize(TypeSize.body).fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          Text($r('app.string.okr_book_text_detail')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
          Row({ space: Spacing.s2 }) {
            ForEach(BOOK_TEXT_SIZES, (n: number) => {
              // As the reader shows a book's size (EpubReader).
              Text(`${n} %`)
                .fontSize(TypeSize.subhead)
                .fontColor(this.prefs.bookText === n ? this.c().onAccentContainer : this.c().onSurface)
                .backgroundColor(this.prefs.bookText === n ? this.c().accentContainer : this.c().surfaceSunken)
                .border(InkSelection.controlEdge(this.c(), this.prefs.bookText === n))
                .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
                .accessibilitySelected(this.prefs.bookText === n)
                .borderRadius(Radius.full)
                .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
                .onClick(() => this.set(DocumentKeys.BOOK_TEXT, `${n}`))
                .id(`bookText-${n}`)
            }, (n: number) => `${n}:${this.prefs.bookText}`)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        Divider().color(this.c().outline)
        // Page turn: a continuous scroll, or a page at a time.
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.okr_page_turn')).fontSize(TypeSize.body).fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          InkSegmentedControl({
            segments: [new InkSegment($r('app.string.okr_page_turn_scroll')),
              new InkSegment($r('app.string.okr_page_turn_pages'))],
            selected: this.prefs.pageTurn === 'pages' ? 1 : 0,
            onSelect: (index: number) => this.set(DocumentKeys.PAGE_TURN, index === 1 ? 'pages' : 'scroll')
          })
            .id('docPageTurn')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        Divider().color(this.c().outline)
        this.switchRow($r('app.string.okr_show_pages'), $r('app.string.okr_show_pages_detail'), this.prefs.showPages,
          'docShowPages', DocumentKeys.SHOW_PAGES)
        Divider().color(this.c().outline)
        this.switchRow($r('app.string.okr_offer_ocr'), $r('app.string.okr_offer_ocr_detail'), this.prefs.offerOcr,
          'docOfferOcr', DocumentKeys.OFFER_OCR)
        Divider().color(this.c().outline)
        // Two-finger tap in a PDF: one of three.
        Text($r('app.string.okr_two_finger_tap'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
          .width('100%')
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
          .accessibilityLevel('no')
        ForEach(TAPS, (t: TapChoice) => {
          Row() {
            Text(t.label)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            if (this.prefs.twoFingerTap === t.id) {
              InkIcon({ path: IconPaths.check, color: this.c().accent })
            }
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
          .accessibilityGroup(true)
          .accessibilitySelected(this.prefs.twoFingerTap === t.id)
          .onClick(() => this.set(DocumentKeys.TWO_FINGER_TAP, t.id))
          .id(`pdfTap-${t.id}`)
        }, (t: TapChoice) => `${t.id}:${this.prefs.twoFingerTap}`)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .id('documentSettings')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  switchRow(title: Resource, detail: Resource, on: boolean, id: string, key: string) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text(title).fontSize(TypeSize.body).fontWeight(FontWeights.callout).fontColor(this.c().onSurface)
        Text(detail).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: title,
        hint: detail,
        controlId: id,
        onToggle: (value: boolean) => this.set(key, value ? 'true' : 'false')
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
  }

  private set(key: string, value: string): void {
    DocumentPrefs.put(getContext(this), key, value);
    this.prefs = DocumentPrefs.load(getContext(this));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
