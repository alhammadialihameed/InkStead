// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { WebNote } from 'libinkstead_ohos.so';
import { InkButton, InkButtonVariant, InkCheckboxRow, InkRadioRow, InkTextField } from 'inkdesign';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings } from '../common/DeviceSettings';
import { clearOfCrease } from '../common/Folds';
import { edges } from '../common/Format';
import { isolate } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { appLibrary, errorText } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { normalizeWebUrl } from './DocModel';
import { nextAfterNoteFailure, rememberedChoice, shownAddress, storedChoice, WebSaveChoice } from './WebNoteModel';
import { WebNoteSaver } from './WebNoteSaver';

/** HDS centre sheet width from 600 vp (PLATFORM-harmony §3). */
const CENTRE_SHEET_WIDTH = 480;

/** What the sheet says under its choices after a failed Save. */
type WebSheetFailure = '' | 'noText' | 'failed';

/**
 * "Save this web page" (DOC-16, design f4-m12 "Save a web page"): the address, then Save as note (clean, searchable
 * text with its pictures) or Save as PDF (keeps how the page looks: DOC-12's full page), and Remember my choice. A
 * bottom sheet on phones, an HDS centre sheet on tablets. From the library's New › More › Web page the address is
 * typed here; a link shared from another app shows as the subtitle, as the design draws it.
 *
 * The page is fetched only on Save, by the core, as an anonymous visitor. Save as note waits here: a page with no
 * readable part switches to Save as PDF and says so; with no connection the link is kept and saved as a note once the
 * library shows again. Save as PDF hands the address back to the library, which saves it as DOC-12 does.
 */
@Component
export struct WebPageSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @StorageProp('inkstead.folds') foldsJson: string = '';
  /** A link shared from another app: shown, not typed. '' when the address is typed here. */
  @Prop address: string = '';
  @State typed: string = '';
  @State choice: WebSaveChoice = 'note';
  @State remember: boolean = false;
  @State saving: boolean = false;
  @State failure: WebSheetFailure = '';
  /** Saved as a note; the library opens it. */
  onSavedNote: (note: WebNote) => void = () => {
  };
  /** Save as PDF: the library saves the full page (DOC-12). */
  onSavePdf: (url: string) => void = () => {
  };
  /** No connection: the link was kept for later. */
  onKept: () => void = () => {
  };
  onCancel: () => void = () => {
  };
  /** Cancelled while the note was being saved: the result is not opened. */
  private gone: boolean = false;

  aboutToAppear(): void {
    const remembered = rememberedChoice(DeviceSettings.webSaveChoice());
    if (remembered !== undefined) {
      this.choice = remembered;
      this.remember = true;
    }
  }

  aboutToDisappear(): void {
    this.gone = true;
  }

  build() {
    Stack({ alignContent: this.onPhone() ? Alignment.Bottom : Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .accessibilityLevel('no')
        .onClick(() => this.cancel())

      Column() {
        Scroll() {
          Column({ space: Spacing.s3 }) {
            Column({ space: Spacing.s1 }) {
              Text($r('app.string.web_note_title'))
                .fontSize(TypeSize.title)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .width('100%')
                .accessibilityLevel('yes')
              if (this.address.length > 0) {
                Text(isolate(shownAddress(this.address)))
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurfaceMuted)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .wordBreak(WordBreak.BREAK_ALL)
                  .width('100%')
                  .id('webAddressShown')
              }
            }
            .alignItems(HorizontalAlign.Start)

            if (this.address.length === 0) {
              InkTextField({
                label: $r('app.string.web_note_address'),
                value: this.typed,
                placeholder: 'https://',
                inputType: InputType.URL,
                ltr: true,
                focusFirst: true,
                enterKey: EnterKeyType.Go,
                available: !this.saving,
                controlId: 'webAddress',
                onValue: (v: string) => {
                  this.typed = v;
                  this.failure = '';
                },
                onDone: () => this.save()
              })
            }

            Column({ space: Spacing.s1 }) {
              this.choiceRow('note', IconPaths.text, $r('app.string.web_note_as_note'),
                $r('app.string.web_note_as_note_line'))
              this.choiceRow('pdf', IconPaths.reading, $r('app.string.web_note_as_pdf'),
                $r('app.string.web_note_as_pdf_line'))
            }
            .width('100%')

            InkCheckboxRow({
              label: $r('app.string.web_note_remember'),
              isOn: this.remember,
              available: !this.saving,
              controlId: 'webRemember',
              onToggle: (on: boolean) => {
                this.remember = on;
              }
            })

            Text($r('app.string.web_note_private'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')

            if (this.failure.length > 0) {
              Text(this.failure === 'noText' ? $r('app.string.web_note_no_text') : $r('app.string.doc_web_page_failed'))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().danger)
                .width('100%')
                .id('webFailure')
            }
          }
          .width('100%')
          .padding(edges(Spacing.s6, Spacing.s6, Spacing.s6, Spacing.s3))
        }
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.None)
        .flexShrink(1)

        this.actions()
      }
      .width(this.onPhone() ? '100%' : '92%')
      .constraintSize({
        maxWidth: this.onPhone() ? '100%' : clearOfCrease(this.foldsJson, CENTRE_SHEET_WIDTH)[1],
        maxHeight: '90%'
      })
      .offset({ x: this.onPhone() ? 0 : clearOfCrease(this.foldsJson, CENTRE_SHEET_WIDTH)[0] })
      .borderRadius(this.onPhone() ?
        { topLeft: Radius.xl, topRight: Radius.xl, bottomLeft: 0, bottomRight: 0 } : Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
      .id('webPageSheet')
    }
    .width('100%')
    .height('100%')
  }

  /** One way to keep the page, as the design draws it: icon, name and line; the chosen one filled, with a check. */
  @Builder
  choiceRow(choice: WebSaveChoice, icon: string, title: ResourceStr, line: ResourceStr) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.choice === choice ? this.c().onAccentContainer : this.c().onSurface })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.choice === choice ? this.c().onAccentContainer : this.c().onSurface)
        Text(line)
          .fontSize(TypeSize.footnote)
          .fontColor(this.choice === choice ? this.c().onAccentContainer : this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.choice === choice) {
        InkIcon({ path: IconPaths.check, color: this.c().onAccentContainer })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 8 })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(this.choice === choice ? this.c().accentContainer : Color.Transparent) // selected-edge: the check marks it
    .accessibilityGroup(true)
    .attributeModifier(new InkRadioRow(this.choice === choice))
    .enabled(!this.saving)
    .onClick(() => {
      this.choice = choice;
      this.failure = '';
    })
    .id(choice === 'note' ? 'webAsNote' : 'webAsPdf')
  }

  /** Cancel and Save: side by side on a phone (HDS bottom sheet), at the end on a tablet. */
  @Builder
  actions() {
    Row({ space: Spacing.s3 }) {
      if (this.onPhone()) {
        Column() {
          this.cancelButton(true)
        }
        .layoutWeight(1)
        Column() {
          this.saveButton(true)
        }
        .layoutWeight(1)
      } else {
        Blank()
        if (this.saving) {
          LoadingProgress()
            .width(Size.hitTarget)
            .height(Size.hitTarget)
            .color(this.c().accent)
            .accessibilityText($r('app.string.web_import_saving'))
        }
        this.cancelButton(false)
        this.saveButton(false)
      }
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s4))
  }

  @Builder
  cancelButton(fill: boolean) {
    InkButton({
      label: $r('app.string.cancel'),
      variant: InkButtonVariant.SECONDARY,
      fill: fill,
      controlId: 'webCancel',
      onTap: () => this.cancel()
    })
  }

  @Builder
  saveButton(fill: boolean) {
    InkButton({
      label: this.saving ? $r('app.string.web_import_saving') : $r('app.string.web_import_action'),
      variant: InkButtonVariant.PRIMARY,
      fill: fill,
      available: !this.saving && this.url().length > 0,
      controlId: 'webSave',
      onTap: () => this.save()
    })
  }

  /** The address the page is saved from, cleaned up; '' while it is no web address. */
  private url(): string {
    return normalizeWebUrl(this.address.length > 0 ? this.address : this.typed);
  }

  /** The person's own Save: the only time the page is fetched. */
  private save(): void {
    const url = this.url();
    if (this.saving || url.length === 0) {
      return;
    }
    DeviceSettings.setWebSaveChoice(storedChoice(this.choice, this.remember));
    this.failure = '';
    if (this.choice === 'pdf') {
      this.onSavePdf(url);
      return;
    }
    this.saving = true;
    const lib = appLibrary(getContext(this));
    WebNoteSaver.save(lib, url).then((note: WebNote) => {
      // The note is there even when the sheet was closed meanwhile.
      bumpLibrary();
      if (!this.gone) {
        this.saving = false;
        this.onSavedNote(note);
      }
    }).catch((e: Error) => {
      const message = errorText(e);
      hilog.warn(0x0000, 'Inkstead', 'saveWebNote failed: %{public}s', message);
      if (this.gone) {
        return;
      }
      this.saving = false;
      switch (nextAfterNoteFailure(message)) {
        case 'offerPdf':
          // Mostly script or pictures: the PDF keeps it.
          this.choice = 'pdf';
          this.failure = 'noText';
          break;
        case 'keepForLater':
          if (WebNoteSaver.keepForLater(lib, url)) {
            this.onKept();
          } else {
            this.failure = 'failed';
          }
          break;
        default:
          this.failure = 'failed';
      }
    });
  }

  private cancel(): void {
    this.gone = true;
    this.onCancel();
  }

  private onPhone(): boolean {
    return Breakpoints.isPhone(this.breakpoint);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
