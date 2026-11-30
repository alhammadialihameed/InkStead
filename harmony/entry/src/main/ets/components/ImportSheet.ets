// SPDX-License-Identifier: GPL-3.0-or-later

import { clearOfCrease } from '../common/Folds';
import { common } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ImportReport, LibraryItem, NotebookImport, NotebookIssue, OneNoteNotebook } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges, isolate, lastSegment } from '../common/Format';
import { errorText } from '../core/CoreBridge';
import { ImportFinding, libraryExchanges, libraryImportsAppExports } from '../core/ExchangeBridge';
import { copyTree, freshCacheDir, removeDir, saveExports, writeTextFile } from '../core/ExchangeFiles';
import {
  IMPORT_APPS, ImportApp, ImportAppGroup, ImportFailure, importFailureOf, importGroups, ImportGroupId, ImportOutcome,
  ImportProgress, ImportStat, importsIntoOwnFolder
} from '../core/ImportFlow';
import {
  backupAsNotebook, ImportChoices, ImportOptionId, isBackupName, isPdfName, libraryImportsOptions, ONENOTE_REDIRECT_URI,
  oneNoteClientId, oneNoteConfigured, oneNoteService, OneNoteService, optionOn, optionsOf, optionToggled,
  readsPdfExports, signsIn, takesBackup
} from '../core/ImportOptions';
import { ImportJob, ImportRunner, ImportStepResult } from '../core/ImportRunner';
import { freeName } from './ItemSource';
import { HandwritingQueue } from '../search/HandwritingQueue';
import { LibraryApi } from '../core/LibraryApi';
import {
  importNotebook, isNotebookName, issueLine, libraryImportsNotebooks, NOTEBOOK_IMPORT_SUFFIXES
} from '../core/NotebookImport';
import { DOC_IMPORT_SUFFIXES } from '../document/DocModel';
import {
  importOffice, isOfficeName, libraryImportsOffice, OFFICE_IMPORT_SUFFIXES, officeFailureOf, OfficeOutcome, officeSummary
} from '../document/OfficeImport';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { BrandMark } from './FirstRunView';
import { findingDetail, findingTitle } from './ImportReportView';
import { InkIcon } from './InkIcon';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkCheckbox, InkSearchField, InkSwitch, InkToolbarButton } from 'inkdesign';

/** HDS sheet (PLATFORM-harmony §3): the centre sheet from 600 vp is 480 vp wide; corners from the design system (xl). */
const HDS_CENTRE_SHEET_WIDTH = 480;

// Flow 1's import sheet: Choose app A1 (the apps in groups, with a search), Choose backup A1 (how
// to get the notes out, then the file or folder), Importing A2 (the shelf fills up) and Report A2
// (what came in and what needs a look). Every app goes through an import the library already had.

/** Plain files the library's Import always took. */
export const PLAIN_IMPORT_SUFFIXES: string[] = ['.md', '.markdown', '.txt', '.png', '.jpg', '.jpeg', '.heic', '.webp'];

/** Everything the library's Import takes, for "Other files". */
export function anyImportSuffixes(): string[] {
  return PLAIN_IMPORT_SUFFIXES.concat(DOC_IMPORT_SUFFIXES).concat(NOTEBOOK_IMPORT_SUFFIXES).concat(OFFICE_IMPORT_SUFFIXES);
}

/** The apps this library can read. */
export function availableImportApps(api: LibraryApi): ImportApp[] {
  const exchange = libraryExchanges(api.raw());
  const appExports = libraryImportsAppExports(api.raw());
  const notebooks = libraryImportsNotebooks(api.raw());
  return IMPORT_APPS.filter((a: ImportApp) => a.available(exchange, notebooks) &&
    (a.pick !== 'appExport' || appExports));
}

/** A row under "N things need a look". */
class LookRow {
  icon: string;
  title: ResourceStr;
  detail: ResourceStr;
  entries: string[];
  /** The path to open ("Open pages"), or ''. */
  open: string = '';
  /** The app whose password is to be removed ("How to unlock"), or ''. */
  unlock: string = '';
  /** Did not come over at all (failed, unreadable): danger, not a warning. */
  danger: boolean = false;

  constructor(icon: string, title: ResourceStr, detail: ResourceStr, entries: string[]) {
    this.icon = icon;
    this.title = title;
    this.detail = detail;
    this.entries = entries;
  }
}

/** The import sheet over a scrim, like the other library overlays. */
@Component
export struct ImportSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.fontScale') fontScale: number = 1;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @StorageProp('inkstead.folds') foldsJson: string = '';
  /** Where Import was pressed; plain files go there. */
  @Prop folderPath: string = '';
  @Prop apps: ImportApp[] = [];
  /** The report to open on, after the toast's "View report"; null starts at step 1. */
  @Prop startOutcome: ImportOutcome | null = null;
  @State step: string = 'pick';
  @State query: string = '';
  @State app: ImportApp | null = null;
  @State pickedUris: string[] = [];
  @State pickedTree: boolean = false;
  @State pickedLabel: ResourceStr = '';
  @State progress: ImportProgress = new ImportProgress(0, 0);
  @State arrived: LibraryItem[] = [];
  @State outcome: ImportOutcome | null = null;
  /** Pages of the notebooks read so far (Goodnotes and Notability), for "pages as ink". */
  @State pages: number = 0;
  /** Flow 1 `import-error`: the file that could not be imported. */
  @State failedName: string = '';
  /** What the failed import was of, and the app it came from. */
  @State failure: ImportFailure = 'export';
  @State failedApp: string = '';
  /** The running import moved on (ImportRunner). */
  @StorageProp('inkstead.importTick') @Watch('onImportTick') importTick: number = 0;
  /** Closes the sheet; the outcome is there after an import, for the toast. */
  onClose: (outcome: ImportOutcome | null) => void = () => {
  };
  onShow: (outcome: ImportOutcome) => void = () => {
  };
  /** "Export library as .zip" under the apps; undefined hides it. */
  onExportLibrary?: () => void;
  /** "Open pages" on a finding. */
  onOpenPath: (path: string) => void = () => {
  };
  /** "3. Options" (ORG-19). */
  @State choices: ImportChoices = new ImportChoices();
  // OneNote through a Microsoft account.
  @State oneNoteHandle: string = '';
  @State oneNoteBooks: OneNoteNotebook[] = [];
  @State chosenBooks: string[] = [];
  @State signingIn: boolean = false;
  @State signInError: string = '';
  /** OneNote from a file (.one, .onepkg, .mht) instead of the account. */
  @State oneNoteFile: boolean = false;
  private oneNote: OneNoteService | null = null;
  /** The browser comes back with the sign-in (EntryAbility). */
  @StorageProp('inkstead.onenoteRedirect') @Watch('onOneNoteRedirect') oneNoteRedirect: string = '';

  aboutToAppear(): void {
    // An import still running in the background comes back into view.
    const job = ImportRunner.running();
    if (job !== null) {
      this.app = job.app;
      this.step = 'importing';
      this.follow(job);
      return;
    }
    // Try again after Stop import: the rest of the picked items, into the same folder.
    const resume = ImportRunner.pending;
    if (resume !== null) {
      ImportRunner.pending = null;
      this.app = resume.app;
      this.pickedUris = resume.uris.slice();
      this.step = 'source';
      this.run(resume.folder);
      return;
    }
    if (this.startOutcome !== null) {
      this.outcome = this.startOutcome;
      this.app = this.startOutcome.app;
      this.step = 'report';
    }
  }

  build() {
    // HDS sheets (PLATFORM-harmony §3): a centre sheet of 480 vp from 600 vp; on phones a bottom sheet across the
    // width with rounded top corners only.
    Stack({ alignContent: this.onPhone() ? Alignment.Bottom : Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.close())

      Column() {
        if (this.step !== 'report') {
          this.header()
          this.stepBar()
        }
        if (this.step === 'pick') {
          this.pickStep()
        } else if (this.ready()) {
          this.readyStep()
        } else if (this.step === 'failed') {
          this.failedStep()
        } else if (this.step === 'source') {
          this.sourceStep()
        } else if (this.step === 'importing') {
          this.importingStep()
        } else if (this.outcome !== null) {
          this.reportStep(this.outcome)
        }
      }
      .width(this.onPhone() ? '100%' : '92%')
      // HDS foldables: half-folded, the centre sheet sits wholly in one half.
      .constraintSize({ maxWidth: this.onPhone() ? '100%' : clearOfCrease(this.foldsJson, HDS_CENTRE_SHEET_WIDTH)[1],
        maxHeight: '90%' })
      .offset({ x: this.onPhone() ? 0 : clearOfCrease(this.foldsJson, HDS_CENTRE_SHEET_WIDTH)[0] })
      .borderRadius(this.onPhone() ?
        { topLeft: Radius.xl, topRight: Radius.xl, bottomLeft: 0, bottomRight: 0 } : Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
      .id('importSheet')
    }
    .width('100%')
    .height('100%')
  }

  private onPhone(): boolean {
    return Breakpoints.isPhone(this.breakpoint);
  }

  /** While importing the sheet closes and the import goes on; the toast comes when it is done. */
  private close(): void {
    this.onClose(this.step === 'report' ? this.outcome : null);
  }

  /** The running import's progress, and its report once it is done. */
  onImportTick(): void {
    const job = ImportRunner.job;
    if (job === null || this.step !== 'importing') {
      return;
    }
    this.follow(job);
  }

  private follow(job: ImportJob): void {
    this.progress = job.progress;
    this.arrived = job.arrived;
    this.pages = job.pages;
    if (!job.finished) {
      return;
    }
    if (job.stopped) {
      // Flow 1 `import-interrupted`: the library says how far it got, with Try again.
      this.onClose(null);
      return;
    }
    job.told = true;
    if (job.failed) {
      this.failure = importFailureOf(job.app, job.uris.length);
      this.failedApp = job.app.title;
      // Flow 1 `import-error`: the sheet stays, says what happened and what to try.
      this.failedName = job.outcome.failed.length > 0 ? job.outcome.failed[0] :
        job.uris.length > 0 ? decodeURIComponent(lastSegment(job.uris[0])) : '';
      this.step = 'failed';
      return;
    }
    this.outcome = job.outcome;
    this.step = 'report';
  }

  @Builder
  header() {
    Row() {
      Row() {
        if (this.step === 'source' || this.step === 'failed') {
          Row({ space: 2 }) {
            InkIcon({ path: IconPaths.back, color: this.c().accent, iconSize: 20, directional: true })
            Text($r('app.string.back'))
              .fontSize(TypeSize.callout)
              .fontColor(this.c().accent)
          }
          .height(Size.hitTarget)
          .padding({ left: Spacing.s2, right: Spacing.s2 })
          .onClick(() => this.goBack())
          .accessibilityGroup(true)
          .id('importBack')
        }
      }
      .width(96)
      Text(this.title())
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
      Row() {
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.close'),
          controlId: 'importClose',
          onTap: () => this.close()
        })
      }
      .width(96)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(64)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .border({ width: { bottom: 1 }, color: this.c().outline })
  }

  /** Back in the sheet: Ready to import and the error go back to the steps, the steps to the apps. */
  private goBack(): void {
    if (this.step === 'failed' || this.ready()) {
      this.pickedUris = [];
      this.step = 'source';
      return;
    }
    this.pickedUris = [];
    this.step = 'pick';
  }

  /** Flow 1 `import-options`: a file is picked, and the options come on their own "Ready to import" view. */
  private ready(): boolean {
    return this.step === 'source' && this.pickedUris.length > 0 && !this.usesAccount();
  }

  /** "Step N of 4": the apps, the source (and Ready to import, or the error), importing, the report. */
  private stepNumber(): number {
    return this.step === 'pick' ? 1 : this.step === 'importing' ? 3 : this.step === 'report' ? 4 : 2;
  }

  @Builder
  stepBar() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.lib4_step_of', this.num(this.stepNumber()), this.num(4)))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .id('importStepOf')
      Row({ space: Spacing.s1 }) {
        ForEach([1, 2, 3, 4], (n: number) => {
          Column()
            .layoutWeight(1)
            .height(4)
            .borderRadius(2)
            .backgroundColor(n <= this.stepNumber() ? this.c().accent : this.c().surfaceSunken)
        }, (n: number) => `${n}`)
      }
      .width('100%')
      .accessibilityLevel('no-hide-descendants')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, 0))
  }

  private title(): ResourceStr {
    if (this.step === 'pick') {
      return $r('app.string.imp_title');
    }
    if (this.ready()) {
      return $r('app.string.lib4_ready_to_import');
    }
    if (this.step === 'failed' && this.app !== null) {
      return this.appName(this.app);
    }
    if (this.step === 'source' && this.app !== null) {
      return this.appName(this.app);
    }
    return $r('app.string.imp_importing');
  }

  private appName(app: ImportApp): ResourceStr {
    return app.id === 'other' ? $r('app.string.imp_other_files') : app.title;
  }

  // Step 1: Choose app A1

  @Builder
  pickStep() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        this.banner()
        InkSearchField({
          value: this.query,
          placeholder: $r('app.string.imp_search_hint'),
          label: $r('app.string.imp_search_label'),
          controlId: 'importSearch',
          editMenu: aiTextMenu(),
          onQuery: (value: string) => {
            this.query = value;
          }
        })
        if (this.groups().length === 0) {
          Text($r('app.string.imp_no_match'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .padding({ top: Spacing.s3, bottom: Spacing.s3 })
            .id('importNoMatch')
        }
        ForEach(this.groups(), (g: ImportAppGroup) => {
          Column({ space: Spacing.s2 }) {
            this.groupTitle(this.groupLabel(g.group))
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(g.apps, (a: ImportApp) => {
                this.appRow(a)
              }, (a: ImportApp) => a.id)
            }
            .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
        }, (g: ImportAppGroup) => `${g.group}|${g.apps.map((a: ImportApp) => a.id).join(',')}`)
        Row({ space: 6 }) {
          InkIcon({ path: IconPaths.info, color: this.c().accent, iconSize: 16 })
          Text($r('app.string.import_how_to'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
        }
        .height(Size.hitTarget)
        .onClick(() => this.showHowTo())
        .accessibilityGroup(true)
        .id('importHowTo')
        if (this.onExportLibrary !== undefined) {
          Row({ space: 6 }) {
            InkIcon({ path: IconPaths.archive, color: this.c().accent, iconSize: 16 })
            Text($r('app.string.ex_export_library'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
          }
          .height(Size.hitTarget)
          .onClick(() => {
            if (this.onExportLibrary !== undefined) {
              this.onExportLibrary();
            }
          })
          .accessibilityGroup(true)
          .id('exportFolder')
        }
      }
      .alignItems(HorizontalAlign.Center)
      .padding({ left: Spacing.s6, right: Spacing.s6, top: 20, bottom: Spacing.s6 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .id('importApps')
  }

  private groups(): ImportAppGroup[] {
    const rm = getContext(this).resourceManager;
    return importGroups(this.query, this.apps, (a: ImportApp) => {
      try {
        return `${rm.getStringByNameSync(`imp_what_${this.wordKey(a)}`)} ${rm.getStringByNameSync(this.acceptsKey(a))}`;
      } catch (e) {
        return '';
      }
    });
  }

  private wordKey(a: ImportApp): string {
    return a.id === 'starnote' ? 'noteful' : a.id;
  }

  private acceptsKey(a: ImportApp): string {
    return a.id === 'noteful' || a.id === 'starnote' ? 'imp_accepts_pdf' : `imp_accepts_${a.id}`;
  }

  private groupLabel(g: ImportGroupId): Resource {
    if (g === 'handwriting') {
      return $r('app.string.imp_group_handwriting');
    }
    return g === 'text' ? $r('app.string.imp_group_text') : $r('app.string.imp_group_other');
  }

  @Builder
  groupTitle(label: ResourceStr) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurfaceMuted)
      // Small capitals as in the prototype; Arabic has no case, and its Latin names stay as written.
      .textCase(this.layoutRtl ? TextCase.Normal : TextCase.UpperCase)
      .letterSpacing(0.4)
      .margin({ top: Spacing.s1 })
  }

  @Builder
  banner() {
    Row({ space: 20 }) {
      // On a phone the art would leave the title about 11 vp: the words alone.
      if (!this.onPhone()) {
        this.bannerArt()
      }
      Column({ space: Spacing.s1 }) {
        Text($r('app.string.imp_banner_title'))
          .fontSize(TypeSize.mdH3)
          .fontWeight(FontWeights.largeTitle)
          .fontColor(this.c().onSurface)
        Text($r('app.string.imp_banner_text'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 18 })
    .borderRadius(16)
    .backgroundColor(this.c().surface)
  }

  /** Other apps' notes moving over to Inkstead; the arrow points the way of reading. */
  @Builder
  bannerArt() {
    Row({ space: 20 }) {
      Stack({ alignContent: Alignment.TopStart }) {
        this.miniTile('N', 0, 14, -8, this.c().onSurfaceMuted)
        this.miniTile('O', 16, 4, 0, this.c().onSurfaceMuted)
        this.miniTile('G', 34, 18, 6, this.c().onSurface)
      }
      .width(76)
      .height(64)
      .accessibilityLevel('no')
      Path()
        .width(40)
        .height(16)
        .commands(`M ${vp2px(2)} ${vp2px(8)} L ${vp2px(34)} ${vp2px(8)} M ${vp2px(30)} ${vp2px(3)} L ${vp2px(36)} ${vp2px(8)} L ${vp2px(30)} ${vp2px(13)}`)
        .fill(Color.Transparent)
        .stroke(this.c().outlineStrong)
        .strokeWidth(2)
        .strokeDashArray([3, 4])
        .strokeLineCap(LineCapStyle.Round)
        .scale({ x: this.layoutRtl ? -1 : 1 })
        .accessibilityLevel('no')
      Stack() {
        BrandMark({ markHeight: 36 })
      }
      .width(56)
      .height(56)
      .borderRadius(14)
      .linearGradient({ angle: 135, colors: [['#18B3C4', 0], ['#00687A', 0.55], ['#00313A', 1]] }) // ink-content: the app's brand mark tile (design/logo), the same in every theme
      .accessibilityLevel('no')
    }
  }

  @Builder
  miniTile(letter: string, x: number, y: number, angle: number, color: string) {
    Text(letter)
      .width(40)
      .height(40)
      .textAlign(TextAlign.Center)
      .fontWeight(FontWeights.largeTitle)
      .fontColor(color)
      .borderRadius(11)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)
      .rotate({ angle: angle })
      .position({ x: x, y: y })
  }

  @Builder
  appRow(a: ImportApp) {
    Row({ space: Spacing.s3 }) {
      Text(a.initial)
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.largeTitle)
        .fontColor(this.c().onSurface)
        .borderRadius(10)
        .backgroundColor(this.c().surfaceSunken)
        .accessibilityLevel('no')
      Column({ space: 2 }) {
        Text(this.appName(a))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(this.whatOf(a))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, color: this.c().outlineStrong, iconSize: 16, directional: true })
    }
    .flexBasis(0)
    .flexGrow(1)
    .constraintSize({ minWidth: 240, minHeight: 68 })
    .margin(5)
    .padding({ left: Spacing.s3, right: Spacing.s3, top: 10, bottom: 10 })
    .borderRadius(14)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .onClick(() => {
      this.app = a;
      this.pickedUris = [];
      this.step = 'source';
    })
    .accessibilityGroup(true)
    .id(`importApp-${a.id}`)
  }

  private whatOf(a: ImportApp): Resource {
    switch (a.id) {
      case 'goodnotes':
        return $r('app.string.imp_what_goodnotes');
      case 'notability':
        return $r('app.string.imp_what_notability');
      case 'onenote':
        return $r('app.string.imp_what_onenote');
      case 'noteful':
      case 'starnote':
        return $r('app.string.imp_what_noteful');
      case 'obsidian':
        return $r('app.string.imp_what_obsidian');
      case 'niman':
        return $r('app.string.imp_what_niman');
      case 'evernote':
        return $r('app.string.imp_what_evernote');
      case 'inkstead':
        return $r('app.string.imp_what_inkstead');
      default:
        return $r('app.string.imp_what_other');
    }
  }

  private acceptsOf(a: ImportApp): Resource {
    switch (a.id) {
      case 'goodnotes':
        return $r('app.string.imp_accepts_goodnotes');
      case 'notability':
        return $r('app.string.imp_accepts_notability');
      case 'onenote':
        return $r('app.string.imp_accepts_onenote');
      case 'noteful':
      case 'starnote':
        return $r('app.string.imp_accepts_pdf');
      case 'obsidian':
        return $r('app.string.imp_accepts_obsidian');
      case 'niman':
        return $r('app.string.imp_accepts_niman');
      case 'evernote':
        return $r('app.string.imp_accepts_evernote');
      case 'inkstead':
        return $r('app.string.imp_accepts_inkstead');
      default:
        return $r('app.string.imp_accepts_other');
    }
  }

  private stepsOf(a: ImportApp): Resource[] {
    switch (a.id) {
      case 'goodnotes':
        return [$r('app.string.imp_step1_goodnotes'), $r('app.string.imp_step2_goodnotes')];
      case 'notability':
        return [$r('app.string.imp_step1_notability'), $r('app.string.imp_step2_notability')];
      case 'onenote':
        return [$r('app.string.imp_step1_onenote'), $r('app.string.imp_step2_onenote')];
      case 'noteful':
        return [$r('app.string.imp_step1_noteful'), $r('app.string.imp_step2_noteful')];
      case 'starnote':
        return [$r('app.string.imp_step1_starnote'), $r('app.string.imp_step2_starnote')];
      case 'obsidian':
        return [$r('app.string.imp_step1_obsidian'), $r('app.string.imp_step2_obsidian')];
      case 'niman':
        return [$r('app.string.imp_step1_niman'), $r('app.string.imp_step2_niman')];
      case 'evernote':
        return [$r('app.string.imp_step1_evernote'), $r('app.string.imp_step2_evernote')];
      case 'inkstead':
        return [$r('app.string.imp_step1_inkstead'), $r('app.string.imp_step2_inkstead')];
      default:
        return [$r('app.string.imp_step1_other'), $r('app.string.imp_step2_other')];
    }
  }

  // Step 2: Choose backup A1

  @Builder
  sourceStep() {
    if (this.app !== null) {
      Scroll() {
        Column({ space: 20 }) {
          Column({ space: 10 }) {
            this.groupTitle($r('app.string.imp_get_out', this.app.id === 'other' ? '' : this.app.title))
            ForEach(this.usesAccount() ? [$r('app.string.import_onenote_step1'), $r('app.string.import_onenote_step2')] :
              this.stepsOf(this.app), (s: Resource, i: number) => {
              Row() {
                Text(`${this.num(i + 1)}.`)
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurface)
                  .width(20)
                Text(s)
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurface)
                  .layoutWeight(1)
              }
              .alignItems(VerticalAlign.Top)
              .width('100%')
            }, (s: Resource, i: number) => `${i}`)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          if (this.usesAccount()) {
            this.accountStep()
          } else {
          Column({ space: 10 }) {
            this.groupTitle($r('app.string.imp_choose_export'))
            if (this.pickedUris.length === 0) {
              Column({ space: 6 }) {
                InkIcon({ path: this.app.pick === 'folder' ? IconPaths.folder : IconPaths.importFile, color: this.c().accent })
                Text($r('app.string.imp_choose_in_files'))
                  .fontSize(TypeSize.callout)
                  .fontWeight(FontWeights.headline)
                  .fontColor(this.c().onSurface)
                Text(this.acceptsOf(this.app))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
                  .textAlign(TextAlign.Center)
              }
              .width('100%')
              .constraintSize({ minHeight: 108 })
              .justifyContent(FlexAlign.Center)
              .padding(Spacing.s4)
              .borderRadius(14)
              .border({ width: 1.5, color: this.c().outlineStrong, style: BorderStyle.Dashed })
              .backgroundColor(this.c().surface)
              .onClick(() => this.choose())
              .accessibilityGroup(true)
              .id('importChoose')
              if (takesBackup(this.app)) {
                Text($r('app.string.import_choose_folder'))
                  .fontSize(TypeSize.subhead)
                  .fontWeight(FontWeights.headline)
                  .fontColor(this.c().accent)
                  .height(Size.hitTarget)
                  .onClick(() => this.chooseBackupFolder())
                  .id('importChooseFolder')
              }
            } else {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: this.pickedTree ? IconPaths.folder : IconPaths.pages, color: this.c().onAccentContainer })
                Text(this.pickedLabel)
                  .fontSize(TypeSize.subhead)
                  .fontWeight(FontWeights.headline)
                  .fontColor(this.c().onAccentContainer)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                InkButton({
                  label: $r('app.string.imp_change'),
                  variant: InkButtonVariant.QUIET,
                  controlId: 'importChange',
                  onTap: () => this.choose()
                })
              }
              .width('100%')
              .padding(edges(14, Spacing.s1, Spacing.s1, Spacing.s1))
              .borderRadius(14)
              .backgroundColor(this.c().accentContainer)
              .id('importPicked')
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          }

          if (signsIn(this.app) && this.oneNoteFile) {
            Text($r('app.string.import_onenote_use_account'))
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().accent)
              .height(Size.hitTarget)
              .onClick(() => {
                this.oneNoteFile = false;
              })
              .id('importOneNoteUseAccount')
          }
          if (this.usesAccount()) {
            if (optionsOf(this.app).length > 0) {
              this.optionsStep()
            }
            InkButton({
              label: $r('app.string.imp_start'),
              variant: InkButtonVariant.PRIMARY,
              available: this.canStart(),
              fill: true,
              controlId: 'importStart',
              onTap: () => this.run()
            })
              .width('100%')
          }
        }
        .padding({ left: Spacing.s6, right: Spacing.s6, top: 20, bottom: Spacing.s6 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
  }

  /**
   * Flow 1 `import-options` ("Ready to import"): the picked file with Change, the options, where it all goes ("They go
   * into a new folder, “Imported from Goodnotes”."), then Back and Start import.
   */
  @Builder
  readyStep() {
    Scroll() {
      Column({ space: 20 }) {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: this.pickedTree ? IconPaths.folder : IconPaths.pages, color: this.c().onAccentContainer })
          Text(this.pickedLabel)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onAccentContainer)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.imp_change'),
            variant: InkButtonVariant.QUIET,
            controlId: 'importChange',
            onTap: () => this.choose()
          })
        }
        .width('100%')
        .padding(edges(14, Spacing.s1, Spacing.s1, Spacing.s1))
        .borderRadius(14)
        .backgroundColor(this.c().accentContainer)
        .id('importPicked')
        if (this.app !== null && optionsOf(this.app).length > 0) {
          this.optionsStep()
        }
        if (this.app !== null && importsIntoOwnFolder(this.app)) {
          Row({ space: Spacing.s2 }) {
            InkIcon({ path: IconPaths.folder, color: this.c().onSurfaceMuted, iconSize: 18 })
            Text($r('app.string.lib4_goes_into', isolate(this.importFolderName(this.app))))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .id('importDestination')
        }
      }
      .padding(edges(Spacing.s6, Spacing.s6, 20, Spacing.s6))
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    Row({ space: Spacing.s3 }) {
      Column() {
        InkButton({
          label: $r('app.string.lib4_back'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'importReadyBack',
          onTap: () => this.goBack()
        })
      }
      .layoutWeight(1)
      Column() {
        InkButton({
          label: $r('app.string.imp_start'),
          variant: InkButtonVariant.PRIMARY,
          available: this.canStart(),
          fill: true,
          controlId: 'importStart',
          onTap: () => this.run()
        })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding(Spacing.s4)
    .border({ width: { top: 1 }, color: this.c().outline })
  }

  /**
   * Flow 1 `import-error`: the whole import could not start. What happened in one line, what to try in three, and a
   * way back. Nothing was changed.
   */
  @Builder
  failedStep() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        InkIcon({ path: IconPaths.alert, color: this.c().danger, iconSize: 32 })
        Text(this.failedTitle())
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .id('importFailedTitle')
        Text(this.failedLine())
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.lib4_what_to_try'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          ForEach(this.failedTips(), (line: Resource, i: number) => {
            Text(line)
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurface)
          }, (line: Resource, i: number) => `${this.failure}-${i}`)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(Spacing.s4)
        .borderRadius(14)
        .border({ width: 1, color: this.c().danger })
        .backgroundColor(this.c().dangerContainer)
      }
      .alignItems(HorizontalAlign.Start)
      .padding(edges(Spacing.s6, Spacing.s6, 20, Spacing.s6))
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    Row({ space: Spacing.s3 }) {
      InkButton({
        label: $r('app.string.lib4_how_to_export'),
        variant: InkButtonVariant.QUIET,
        controlId: 'importHowTo',
        onTap: () => this.showHowTo()
      })
      Blank()
      InkButton({
        label: this.failure === 'account' ? $r('app.string.lib4_try_again') : this.failure === 'folder' ?
          $r('app.string.lib4_choose_another_folder') : $r('app.string.lib4_choose_another_file'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'importChooseAnother',
        onTap: () => this.goBack()
      })
    }
    .width('100%')
    .padding(Spacing.s4)
    .border({ width: { top: 1 }, color: this.c().outline })
  }

  private failedTitle(): Resource {
    switch (this.failure) {
      case 'folder':
        return $r('app.string.lib4_cant_import_folder');
      case 'exports':
        return $r('app.string.lib4_cant_import_files');
      case 'account':
        return $r('app.string.lib4_cant_import_account', this.failedApp);
      default:
        return $r('app.string.lib4_cant_import');
    }
  }

  /** What was chosen, and why it may have failed. */
  private failedLine(): Resource {
    switch (this.failure) {
      case 'folder':
        return $r('app.string.lib4_cant_import_folder_line', isolate(this.failedName));
      case 'archive':
        return $r('app.string.lib4_cant_import_zip_line', isolate(this.failedName));
      case 'exports':
        return $r('app.string.lib4_cant_import_files_line', this.failedApp);
      case 'account':
        return $r('app.string.lib4_cant_import_account_line');
      default:
        return $r('app.string.lib4_cant_import_line', isolate(this.failedName), this.failedApp);
    }
  }

  private failedTips(): Resource[] {
    if (this.failure === 'folder') {
      return [$r('app.string.lib4_try_folder')];
    }
    if (this.failure === 'account') {
      return [$r('app.string.lib4_try_account')];
    }
    return [$r('app.string.lib4_try_export_again'), $r('app.string.lib4_try_no_password'),
      $r('app.string.lib4_try_opens')];
  }

  /** "Imported from Goodnotes", in the app's language. */
  private importFolderName(app: ImportApp): string {
    return this.text($r('app.string.lib4_imported_from', app.title));
  }

  /**
   * Flow 1: a handwriting app's notebooks go into a new folder "Imported from Goodnotes" ("(2)" when that is taken)
   * where Import was pressed; the folder's path, or that place when it can't be made.
   */
  private makeImportFolder(api: LibraryApi, app: ImportApp): string {
    try {
      const taken = api.list(this.folderPath, { field: 'name', ascending: true, foldersFirst: true })
        .filter((i: LibraryItem) => i.kind === 'folder')
        .map((i: LibraryItem) => i.name);
      const base = this.importFolderName(app);
      const name = taken.some((t: string) => t.toLowerCase() === base.toLowerCase()) ? freeName(base, taken) : base;
      api.createFolder(this.folderPath, name);
      bumpLibrary();
      return this.folderPath.length === 0 ? name : `${this.folderPath}/${name}`;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'import folder failed: %{public}s', errorText(e));
      return this.folderPath;
    }
  }

  /** A whole backup folder of a handwriting app: the core keeps its folders. */
  private chooseBackupFolder(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    new picker.DocumentViewPicker(context).select(options).then((uris: string[]) => {
      if (uris.length === 0) {
        return;
      }
      this.pickedUris = uris;
      this.pickedTree = true;
      this.pickedLabel = decodeURIComponent(lastSegment(uris[0]));
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'import picker failed: %{public}s', e.message);
    });
  }

  private usesAccount(): boolean {
    return this.app !== null && signsIn(this.app) && !this.oneNoteFile;
  }

  private canStart(): boolean {
    return this.usesAccount() ? this.oneNoteHandle !== '' && this.chosenBooks.length > 0 : this.pickedUris.length > 0;
  }

  // Step 3: options

  @Builder
  optionsStep() {
    Column({ space: 4 }) {
      this.groupTitle($r('app.string.import_options_title'))
      ForEach(this.app === null ? [] : optionsOf(this.app), (id: ImportOptionId) => {
        Row({ space: Spacing.s3 }) {
          Column({ space: 2 }) {
            Text(this.optionLabel(id))
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
            Text(this.optionMeta(id))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          InkSwitch({
            isOn: optionOn(this.choices, id),
            label: this.optionLabel(id),
            hint: this.optionMeta(id),
            onToggle: () => {
              this.choices = optionToggled(this.choices, id);
            }
          })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding({ top: 4, bottom: 4 })
        .id(`importOption-${id}`)
      }, (id: ImportOptionId) => `${id}|${optionOn(this.choices, id)}`)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  private optionLabel(id: ImportOptionId): Resource {
    return id === 'folders' ? $r('app.string.import_opt_folders') : id === 'ink' ? $r('app.string.import_opt_ink') :
      id === 'audio' ? $r('app.string.import_opt_audio') : $r('app.string.import_opt_search');
  }

  private optionMeta(id: ImportOptionId): Resource {
    return id === 'folders' ? $r('app.string.import_opt_folders_meta') :
      id === 'ink' ? $r('app.string.import_opt_ink_meta') :
        id === 'audio' ? $r('app.string.import_opt_audio_meta') : $r('app.string.import_opt_search_meta');
  }

  // OneNote's step 2: the Microsoft account

  @Builder
  accountStep() {
    Column({ space: 10 }) {
      this.groupTitle($r('app.string.import_connect_title'))
      if (this.signInError !== '') {
        Text(this.signInError)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().danger)
          .id('importOneNoteError')
      }
      if (this.oneNoteHandle === '') {
        InkButton({
          label: $r('app.string.import_onenote_sign_in'),
          variant: InkButtonVariant.PRIMARY,
          available: oneNoteConfigured() && !this.signingIn,
          fill: true,
          controlId: 'importOneNoteSignIn',
          onTap: () => this.signIn()
        })
          .width('100%')
        if (!oneNoteConfigured()) {
          Text($r('app.string.import_not_configured'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .id('importOneNoteNotConfigured')
        }
        Text($r('app.string.import_onenote_read_only'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      } else {
        Column() {
          Row() {
            Text($r('app.string.import_onenote_signed_in'))
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            Text($r('app.string.import_onenote_sign_out'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
              .height(Size.hitTarget)
              .onClick(() => this.signOut())
              .id('importOneNoteSignOut')
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          if (this.oneNoteBooks.length === 0) {
            Text($r('app.string.import_onenote_none'))
              .fontSize(TypeSize.footnote)
              .padding(14)
          }
          ForEach(this.oneNoteBooks, (b: OneNoteNotebook) => {
            Row({ space: Spacing.s3 }) {
              InkCheckbox({
                isOn: this.chosenBooks.indexOf(b.id) >= 0,
                label: b.name,
                onToggle: (on: boolean) => this.setBook(b.id, on)
              })
              Column() {
                Text(b.name)
                  .fontSize(TypeSize.callout)
                  .fontWeight(FontWeights.headline)
                  .fontColor(this.c().onSurface)
                Text($r('app.string.import_onenote_sections', b.sections.length))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .constraintSize({ minHeight: 56 })
            .padding({ left: 14, right: 14 })
            .border({ width: { top: 1 }, color: this.c().outline })
            .onClick(() => this.setBook(b.id, this.chosenBooks.indexOf(b.id) < 0))
            .id(`importOneNoteBook-${b.id}`)
          }, (b: OneNoteNotebook) => `${b.id}|${this.chosenBooks.indexOf(b.id) >= 0}`)
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
        .borderRadius(14)
        .border({ width: 1, color: this.c().outline })
        .backgroundColor(this.c().surface)
      }
      Text($r('app.string.import_onenote_use_file'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().accent)
        .height(Size.hitTarget)
        .onClick(() => {
          this.oneNoteFile = true;
        })
        .id('importOneNoteUseFile')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  private setBook(id: string, on: boolean): void {
    const rest = this.chosenBooks.filter((b: string) => b !== id);
    this.chosenBooks = on ? rest.concat([id]) : rest;
  }

  /** Opens Microsoft's sign-in in the browser; the stub core signs in at once. */
  private signIn(): void {
    const service = oneNoteService();
    if (service === null) {
      return;
    }
    this.oneNote = service;
    this.signInError = '';
    this.signingIn = true;
    let url = '';
    try {
      url = service.start(oneNoteClientId(), ONENOTE_REDIRECT_URI);
    } catch (e) {
      this.signingIn = false;
      this.signInError = errorText(e);
      return;
    }
    if (url.startsWith('https://login.example/')) {
      // The made-up account of the stub core.
      this.finishSignIn(`${ONENOTE_REDIRECT_URI}?code=stub&state=stub`);
      return;
    }
    AppStorage.setOrCreate<string>('inkstead.onenoteRedirect', '');
    const context = getContext(this) as common.UIAbilityContext;
    context.startAbility({ action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'], uri: url })
      .catch((err: Error) => {
        this.signingIn = false;
        this.signInError = err.message;
      });
  }

  onOneNoteRedirect(): void {
    const url = this.oneNoteRedirect;
    if (url === '' || !this.signingIn) {
      return;
    }
    AppStorage.setOrCreate<string>('inkstead.onenoteRedirect', '');
    this.finishSignIn(url);
  }

  private finishSignIn(url: string): void {
    const service = this.oneNote;
    if (service === null) {
      return;
    }
    service.finish(url).then((handle: string) => {
      return service.notebooks(handle).then((books: OneNoteNotebook[]) => {
        this.oneNoteHandle = handle;
        this.oneNoteBooks = books;
        this.chosenBooks = books.map((b: OneNoteNotebook) => b.id);
        this.signingIn = false;
      });
    }).catch((e: Error) => {
      this.signingIn = false;
      this.signInError = errorText(e);
    });
  }

  private signOut(): void {
    if (this.oneNote !== null && this.oneNoteHandle !== '') {
      this.oneNote.signOut(this.oneNoteHandle);
    }
    this.oneNoteHandle = '';
    this.oneNoteBooks = [];
    this.chosenBooks = [];
  }

  /** "How to export from each app": every app with its steps, in a dialog. */
  private showHowTo(): void {
    const lines: string[] = [];
    this.apps.forEach((a: ImportApp) => {
      lines.push(a.id === 'other' ? this.text($r('app.string.imp_other_files')) : a.title);
      this.stepsOf(a).forEach((s: Resource, i: number) => lines.push(`${this.num(i + 1)}. ${this.text(s)}`));
      if (signsIn(a)) {
        lines.push(this.text($r('app.string.import_onenote_step1')));
      }
      lines.push('');
    });
    try {
      this.getUIContext().showAlertDialog({
        title: this.text($r('app.string.import_how_to')),
        message: lines.join('\n'),
        confirm: { value: this.text($r('app.string.done')), action: () => {
        } }
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'how-to dialog failed: %{public}s', errorText(e));
    }
  }

  /** "Choose in Files": a folder, one .zip, or files of the app's kinds. */
  private choose(): void {
    const app = this.app;
    if (app === null) {
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    if (app.pick === 'folder') {
      options.maxSelectNumber = 1;
      options.selectMode = picker.DocumentSelectMode.FOLDER;
    } else {
      options.maxSelectNumber = app.pick === 'archive' ? 1 : 20;
      options.fileSuffixFilters = app.suffixes.length > 0 ?
        (takesBackup(app) ? app.suffixes.concat(['.zip', '.nbk']) : app.suffixes) : anyImportSuffixes();
    }
    new picker.DocumentViewPicker(context).select(options).then((uris: string[]) => {
      if (uris.length === 0) {
        return;
      }
      this.pickedUris = uris;
      this.pickedTree = app.pick === 'folder';
      this.pickedLabel = uris.length === 1 ? decodeURIComponent(lastSegment(uris[0])) :
        $r('app.plural.imp_picked_files', uris.length, uris.length);
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'import picker failed: %{public}s', e.message);
    });
  }

  // Importing A2

  @Builder
  importingStep() {
    Column({ space: 18 }) {
      Row({ space: 18 }) {
        LoadingProgress()
          .width(72)
          .height(72)
          .color(this.c().accent)
        Column({ space: Spacing.s1 }) {
          Text(this.app !== null && this.app.bringsNotebooks() ? $r('app.string.imp_bringing_notebooks') :
            $r('app.string.imp_bringing_notes'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.largeTitle)
            .fontColor(this.c().onSurface)
          Text(this.progressLine())
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .id('importProgressText')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.progress.counted()) {
          Text(this.percent(this.progress.percent()))
            .fontSize(30)
            .fontWeight(FontWeights.largeTitle)
            .fontColor(this.c().accent)
            .accessibilityLevel('no')
        }
      }
      .width('100%')
      Progress({ value: this.progress.counted() ? this.progress.percent() : 0, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(8)
        .color(this.c().accent)
        .backgroundColor(this.c().surfaceSunken)
        .style({ strokeWidth: 8, enableScanEffect: !this.progress.counted() })
        .accessibilityText($r('app.string.imp_progress_label'))
      Column({ space: Spacing.s2 }) {
        Row() {
          Text($r('app.string.imp_just_arrived'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
          if (this.arrived.length > SHELF_PLACES) {
            Text($r('app.string.imp_more', this.arrived.length - SHELF_PLACES))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
        Row({ space: 10 }) {
          ForEach(this.shelfSlots(), (slot: number) => {
            if (slot >= 0) {
              Column()
                .width(52)
                .height(70)
                .borderRadius({ topStart: LengthMetrics.vp(4), bottomStart: LengthMetrics.vp(4), topEnd: LengthMetrics.vp(8), bottomEnd: LengthMetrics.vp(8) })
                .backgroundColor(this.shelfColor(slot))
                .border({ width: 1, color: this.c().outline })
            } else {
              Column()
                .width(52)
                .height(70)
                .borderRadius(8)
                .border({ width: 1.5, color: this.c().outline, style: BorderStyle.Dashed })
            }
          }, (slot: number, i: number) => `${i}|${slot}`)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 14, bottom: 4 })
        .borderRadius(14)
        .backgroundColor(this.c().surface)
        .border({ width: { bottom: 4 }, color: this.c().outline })
        .clip(true)
        .id('importShelf')
        Text(this.arrived.length > 0 ? $r('app.string.imp_arrived', isolate(this.arrived[this.arrived.length - 1].name)) :
          $r('app.string.imp_progress_reading'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      if (this.progress.counted() || this.countsPages()) {
        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.progress.counted()) {
            Column({ space: 2 }) {
              Text(this.num(this.progress.done))
                .fontSize(TypeSize.mdH2)
                .fontWeight(FontWeights.largeTitle)
                .fontColor(this.c().onSurface)
              Text(this.app !== null && this.app.bringsNotebooks() ?
                $r('app.plural.imp_tile_of_notebooks', this.progress.total, this.progress.total) :
                $r('app.plural.imp_tile_of_files', this.progress.total, this.progress.total))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: Spacing.s3, bottom: Spacing.s3 })
            .borderRadius(12)
            .backgroundColor(this.c().surface)
            .width(this.fontScale >= 1.5 ? '100%' : '32%')
            .margin({ end: LengthMetrics.vp(10), bottom: LengthMetrics.vp(10) })
            .accessibilityGroup(true)
            .id('importDoneTile')
          }
          // Goodnotes and Notability notebooks count their pages as they come in (Importing A2).
          if (this.countsPages()) {
            Column({ space: 2 }) {
              Text(this.num(this.pages))
                .fontSize(TypeSize.mdH2)
                .fontWeight(FontWeights.largeTitle)
                .fontColor(this.c().onSurface)
              Text($r('app.string.imp_tile_pages'))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: Spacing.s3, bottom: Spacing.s3 })
            .borderRadius(12)
            .backgroundColor(this.c().surface)
            .width(this.fontScale >= 1.5 ? '100%' : '32%')
            .margin({ bottom: 10 })
            .accessibilityGroup(true)
            .id('importPagesTile')
          }
        }
        .width('100%')
      }
      // The sheet may close while the import goes on; the toast says when it is done.
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        if (ImportRunner.job !== null && ImportRunner.job.stoppable) {
          // Flow 1 (ORG-15): Stop import keeps what already came over.
          InkButton({
            label: $r('app.string.lib4_stop_import'),
            variant: InkButtonVariant.QUIET,
            controlId: 'importStop',
            onTap: () => ImportRunner.stop()
          })
            .margin({ end: LengthMetrics.vp(Spacing.s2), bottom: LengthMetrics.vp(Spacing.s2) })
        }
        Text($r('app.string.imp_background_hint'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .flexGrow(1)
          .flexBasis(200)
          .margin({ end: LengthMetrics.vp(14), bottom: LengthMetrics.vp(Spacing.s2) })
        InkButton({
          label: $r('app.string.imp_background'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'importBackground',
          onTap: () => this.close()
        })
          .constraintSize({ minHeight: 48 })
          .margin({ bottom: Spacing.s2 })
      }
      .width('100%')
    }
    .padding({ left: 28, right: 28, top: Spacing.s6, bottom: 26 })
  }

  private countsPages(): boolean {
    return this.app !== null && this.app.needs === 'notebookImporter';
  }

  private progressLine(): ResourceStr {
    if (!this.progress.counted()) {
      return $r('app.string.imp_progress_reading');
    }
    return this.app !== null && this.app.bringsNotebooks() ?
      $r('app.string.imp_progress_notebook', this.progress.current(), this.progress.total) :
      $r('app.string.imp_progress_file', this.progress.current(), this.progress.total);
  }

  /** Seven places: the index of an arrived item, or -1 for an empty place. */
  private shelfSlots(): number[] {
    const from = Math.max(0, this.arrived.length - SHELF_PLACES);
    const out: number[] = [];
    for (let i = 0; i < SHELF_PLACES; i++) {
      out.push(from + i < this.arrived.length ? from + i : -1);
    }
    return out;
  }

  private shelfColor(i: number): string {
    const item = this.arrived[i];
    if (item.kind !== 'notebook') {
      return this.c().page;
    }
    let key = 0;
    for (let k = 0; k < item.path.length; k++) {
      key += item.path.charCodeAt(k);
    }
    return COVERS[key % COVERS.length];
  }

  /** Runs the import (ImportRunner): files one by one, the core's imports one export at a time. */
  private run(folder?: string): void {
    const app = this.app;
    if (app !== null && this.usesAccount() && this.oneNoteHandle !== '' && ImportRunner.running() === null) {
      this.runOneNote(app);
      return;
    }
    if (app === null || this.pickedUris.length === 0 || this.step === 'importing' || ImportRunner.running() !== null) {
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const api = LibraryApi.of(context);
    const choices = this.choices.copy();
    const withOptions = libraryImportsOptions(api.raw());
    const tree = this.pickedTree;
    const into = folder !== undefined ? folder : importsIntoOwnFolder(app) && !tree ? this.makeImportFolder(api, app) :
      this.folderPath;
    const job = new ImportJob(app, into, this.pickedUris.slice());
    const office: OfficeOutcome[] = [];
    this.arrived = [];
    this.pages = 0;
    this.progress = job.progress;
    this.step = 'importing';
    ImportRunner.start(job, (j: ImportJob, i: number): ImportStepResult => {
      try {
        if (tree && takesBackup(app) && withOptions) {
          // A whole backup folder: the core keeps its folders.
          j.outcome.exchange.push(importBackupFolder(context, api, j.uris[i], j.folder, choices));
          return { item: null, pages: 0 };
        }
        if (app.pick === 'appExport' && withOptions) {
          j.outcome.exchange.push(importCoreExport(context, api, app, j.uris[i], j.folder, choices));
          return { item: null, pages: 0 };
        }
        if (app.pick === 'files') {
          const before = j.outcome.notebooks.length;
          const item = importOneFile(context, api, j.uris[i], j.folder, j.outcome, office,
            withOptions ? choices : null, readsPdfExports(app));
          const pages = j.outcome.notebooks.length > before ? j.outcome.notebooks[before].pages : 0;
          return { item: item, pages: pages };
        }
        j.outcome.exchange.push(importCoreExport(context, api, app, j.uris[i], j.folder));
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'import failed: %{public}s', errorText(e));
        j.outcome.failed.push(decodeURIComponent(lastSegment(j.uris[i])));
      }
      return { item: null, pages: 0 };
    }, (j: ImportJob) => {
      finishImport(context, j, office);
      recognizeNow(j, choices);
    });
  }

  /** OneNote from the account: the core reads the pages; the progress counts them. */
  private runOneNote(app: ImportApp): void {
    const service = this.oneNote;
    if (service === null) {
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const api = LibraryApi.of(context);
    const handle = this.oneNoteHandle;
    const choices = this.choices.copy();
    const ids = this.oneNoteBooks.map((b: OneNoteNotebook) => b.id)
      .filter((id: string) => this.chosenBooks.indexOf(id) >= 0);
    const job = new ImportJob(app, this.folderPath, []);
    job.progress = new ImportProgress(0, 0);
    this.arrived = [];
    this.pages = 0;
    this.progress = job.progress;
    this.step = 'importing';
    ImportRunner.job = job;
    ImportRunner.publish();
    const timer = setInterval(() => {
      const p = service.progress(handle);
      if (p.pages > 0) {
        job.progress = new ImportProgress(p.pagesDone, p.pages);
        ImportRunner.publish();
      }
    }, 300);
    service.importInto(api.raw(), handle, ids, this.folderPath, choices).then((report: ImportReport) => {
      clearInterval(timer);
      const p = service.progress(handle);
      job.progress = new ImportProgress(p.pages, Math.max(p.pages, 1));
      job.outcome.exchange.push(report);
      job.outcome.folder = report.folder;
      try {
        job.arrived = [api.raw().item(report.folder)];
      } catch (e) {
        // Shown without a cover.
      }
      job.pages = report.notes + report.notebooks;
      bumpLibrary();
      recognizeNow(job, choices);
      job.finished = true;
      service.signOut(handle);
      this.oneNoteHandle = '';
      ImportRunner.publish();
    }).catch((e: Error) => {
      clearInterval(timer);
      hilog.error(0x0000, 'Inkstead', 'OneNote import failed: %{public}s', errorText(e));
      service.signOut(handle);
      this.oneNoteHandle = '';
      job.failed = true;
      job.finished = true;
      ImportRunner.publish();
    });
  }

  // Report A2

  @Builder
  reportStep(o: ImportOutcome) {
    Scroll() {
      Column() {
        Stack({ alignContent: Alignment.TopEnd }) {
          Column({ space: 10 }) {
            // Status as icon and words: the check only when everything came over, a warning when things need a look.
            Stack() {
              InkIcon({
                path: this.lookRows(o).length === 0 ? IconPaths.check : IconPaths.alert,
                color: this.lookRows(o).length === 0 ? this.c().onAccent : this.c().warning,
                iconSize: 36
              })
            }
            .width(68)
            .height(68)
            .borderRadius(Radius.full)
            .backgroundColor(this.lookRows(o).length === 0 ? this.c().accent : this.c().warningContainer)
            .id('reportStatus')
            Text(this.headline(o))
              .fontSize(28)
              .fontWeight(FontWeights.largeTitle)
              .fontColor(this.c().onSurface)
              .textAlign(TextAlign.Center)
              .id('reportTitle')
            Text(this.subtitle(o))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 28, right: 28, top: 30, bottom: 22 })
          Column() {
            InkToolbarButton({
              icon: IconPaths.close,
              label: $r('app.string.close'),
              controlId: 'reportClose',
              onTap: () => this.close()
            })
          }
          .margin(14)
        }
        .width('100%')
        .border({ width: { bottom: 1 }, color: this.c().surfaceSunken })

        Column({ space: Spacing.s4 }) {
          Row({ space: 10 }) {
            ForEach(o.stats().slice(0, 3), (s: ImportStat) => {
              Column({ space: 2 }) {
                Text(this.num(s.count))
                  .fontSize(26)
                  .fontWeight(FontWeights.largeTitle)
                  .fontColor(this.c().onSurface)
                Text(this.statLabel(s))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .padding({ left: 14, right: 14, top: Spacing.s3, bottom: Spacing.s3 })
              .borderRadius(14)
              .backgroundColor(this.c().surface)
            }, (s: ImportStat) => s.kind)
            ForEach(this.blanks(o), (n: number) => {
              Blank().layoutWeight(1)
            }, (n: number) => `${n}`)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          if (this.lookRows(o).length === 0) {
            // Flow 1 `import-report-clean`: a success row, icon and words.
            Row({ space: Spacing.s3 }) {
              Stack() {
                InkIcon({ path: IconPaths.check, color: this.c().success, iconSize: 20 })
              }
              .width(36)
              .height(36)
              .borderRadius(10)
              .backgroundColor(this.c().successContainer)
              Text($r('app.string.ex_report_clean'))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(edges(14, 14, Spacing.s3, Spacing.s3))
            .borderRadius(14)
            .backgroundColor(this.c().surface)
            .id('reportClean')
          } else {
            Column({ space: Spacing.s2 }) {
              Text($r('app.plural.imp_report_look', this.lookRows(o).length, this.lookRows(o).length))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
              Column() {
                ForEach(this.lookRows(o), (row: LookRow, i: number) => {
                  if (i > 0) {
                    Divider().color(this.c().warningContainer)
                  }
                  this.lookRow(row, i)
                }, (row: LookRow, i: number) => `${i}`)
              }
              .width('100%')
              .borderRadius(14)
              .border({ width: 1, color: this.c().warningContainer })
              .backgroundColor(this.c().surfaceRaised)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }

          Row({ space: Spacing.s3 }) {
            // A clean report has nothing worth saving (flow 1 `import-report-clean`).
            if (this.lookRows(o).length > 0) {
              InkButton({
                label: $r('app.string.ex_report_save'),
                variant: InkButtonVariant.SECONDARY,
                fill: true,
                controlId: 'reportSave',
                onTap: () => this.saveReport(o)
              })
                .layoutWeight(1)
            }
            InkButton({
              label: $r('app.string.ex_report_show'),
              variant: InkButtonVariant.PRIMARY,
              fill: true,
              controlId: 'reportShow',
              onTap: () => this.onShow(o)
            })
              .layoutWeight(1)
          }
          .width('100%')
        }
        .padding({ left: Spacing.s6, right: Spacing.s6, top: 18, bottom: 22 })
      }
      .id('importReport')
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }

  private blanks(o: ImportOutcome): number[] {
    const out: number[] = [];
    for (let i = o.stats().length; i < 3; i++) {
      out.push(i);
    }
    return out;
  }

  @Builder
  lookRow(row: LookRow, i: number) {
    Row({ space: Spacing.s3 }) {
      Stack() {
        InkIcon({ path: row.icon, color: row.danger ? this.c().danger : this.c().warning, iconSize: 20 })
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(row.danger ? this.c().dangerContainer : this.c().warningContainer)
      Column({ space: 2 }) {
        Text(row.title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(row.detail)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(row.entries, (e: string) => {
          Text(e)
            .fontSize(TypeSize.footnote)
            .fontFamily('monospace')
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }, (e: string) => e)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (row.open !== '' || row.unlock !== '') {
        InkButton({
          label: row.open !== '' ? $r('app.string.import_finding_open') : $r('app.string.import_finding_unlock'),
          variant: InkButtonVariant.SECONDARY,
          controlId: row.open !== '' ? 'findingOpen' : 'findingUnlock',
          onTap: () => {
            if (row.open !== '') {
              this.onOpenPath(row.open);
            } else {
              this.showUnlock(row.unlock);
            }
          }
        })
      }
    }
    .alignItems(VerticalAlign.Top)
    .width('100%')
    .padding({ left: 14, right: 14, top: Spacing.s3, bottom: Spacing.s3 })
    .id(`finding-${i}`)
  }

  /** How to remove a password in the app the notes came from. */
  private showUnlock(app: string): void {
    const help = app === 'OneNote' ? this.text($r('app.string.import_unlock_onenote')) :
      app === 'Evernote' ? this.text($r('app.string.import_unlock_evernote')) :
        this.text($r('app.string.import_unlock_other')).replace('%s', app);
    try {
      this.getUIContext().showAlertDialog({
        title: this.text($r('app.string.import_finding_unlock')),
        message: help,
        confirm: { value: this.text($r('app.string.done')), action: () => {
        } }
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'unlock dialog failed: %{public}s', errorText(e));
    }
  }

  private lookRows(o: ImportOutcome): LookRow[] {
    const rm = getContext(this).resourceManager;
    const rows: LookRow[] = [];
    o.notebooksWithIssues().forEach((n: NotebookImport) => {
      const row = new LookRow(IconPaths.notebook, n.title,
        n.issues.map((issue: NotebookIssue) => issueLine(rm, issue)).join('\n'), []);
      row.open = n.items.length > 0 ? n.items[0].path : '';
      rows.push(row);
    });
    const first = o.exchange.length > 0 ? o.exchange[0] : undefined;
    if (first !== undefined) {
      o.findings().forEach((f: ImportFinding) => {
        const icon = f.id === 'encrypted' || f.id === 'encryptedText' ? IconPaths.lock :
          f.id === 'missing' ? IconPaths.image : f.id === 'links' || f.id === 'appLinks' ? IconPaths.link : IconPaths.info;
        const row = new LookRow(icon, findingTitle(f), findingDetail(f, first), f.id === 'plugins' ? [] : f.entries.slice(0, 3));
        if (f.id === 'encrypted' || f.id === 'encryptedText') {
          row.unlock = o.app.id !== 'other' ? o.app.title : first.source === 'onenote' ? 'OneNote' :
            first.source === 'evernote' ? 'Evernote' : '';
        }
        rows.push(row);
      });
    }
    if (o.failed.length > 0) {
      const failed = new LookRow(IconPaths.alert, $r('app.string.imp_failed_title'), o.failed.join(', '), []);
      failed.danger = true;
      rows.push(failed);
    }
    if (o.officeNote.length > 0) {
      rows.push(new LookRow(IconPaths.pages, $r('app.string.office_title'), o.officeNote, []));
    }
    return rows;
  }

  private headline(o: ImportOutcome): Resource {
    const n = o.count();
    if (o.unit() === 'notebooks') {
      return $r('app.plural.imp_report_notebooks', n, n);
    }
    return o.unit() === 'notes' ? $r('app.plural.imp_report_notes', n, n) : $r('app.plural.imp_report_items', n, n);
  }

  private subtitle(o: ImportOutcome): Resource {
    const folder = o.folder.length === 0 ? this.text($r('app.string.all_notes')) : lastSegment(o.folder);
    return o.app.id === 'other' ? $r('app.string.imp_report_into', isolate(folder)) :
      $r('app.string.imp_report_from', o.app.title, isolate(folder));
  }

  private statLabel(s: ImportStat): Resource {
    switch (s.kind) {
      case 'notebooks':
        return s.skipped > 0 ? $r('app.string.imp_stat_notebooks_skipped', s.skipped) : $r('app.string.imp_stat_notebooks');
      case 'items':
        return s.skipped > 0 ? $r('app.string.imp_stat_items_skipped', s.skipped) : $r('app.string.imp_stat_items');
      case 'notes':
        return $r('app.string.imp_stat_notes');
      case 'files':
        return $r('app.string.imp_stat_files');
      case 'pages':
        return $r('app.string.imp_stat_pages');
      case 'strokes':
        return $r('app.string.imp_stat_strokes');
      default:
        return $r('app.string.imp_stat_links');
    }
  }

  /** The report as a text file, saved where the user picks. */
  private saveReport(o: ImportOutcome): void {
    const context = getContext(this) as common.UIAbilityContext;
    const lines: string[] = [this.text(this.headline(o)), this.text(this.subtitle(o)), ''];
    o.stats().forEach((s: ImportStat) => lines.push(`${s.count} ${this.text(this.statLabel(s))}`));
    this.lookRows(o).forEach((row: LookRow) => {
      lines.push('');
      lines.push(typeof row.title === 'string' ? row.title : this.text(row.title as Resource));
      lines.push(typeof row.detail === 'string' ? row.detail : this.text(row.detail as Resource));
      row.entries.forEach((e: string) => lines.push(`  ${e}`));
    });
    try {
      const dir = freshCacheDir(context, 'export');
      const name = o.folder.length === 0 ? o.app.title : lastSegment(o.folder);
      const file = writeTextFile(dir, `${this.text($r('app.string.ex_report_file'))} ${name}.txt`, lines.join('\n'));
      saveExports(context, [file]).finally(() => removeDir(dir));
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'saveReport failed: %{public}s', errorText(e));
    }
  }

  /** A count in the app's language (Arabic-Indic digits in Arabic). */
  private num(n: number): string {
    try {
      return n.toLocaleString(AppSettings.localeTag());
    } catch (e) {
      return `${n}`;
    }
  }

  private percent(p: number): string {
    try {
      return (p / 100).toLocaleString(AppSettings.localeTag(), { style: 'percent' });
    } catch (e) {
      return `${p}%`;
    }
  }

  private text(res: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(res);
    } catch (e) {
      return '';
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

const SHELF_PLACES = 7;

/** Cover colors from the pen palette, as the plain notebook tiles use. */
const COVERS: string[] = [Ink.inkBlue, Ink.inkRed, Ink.inkGreen, Ink.inkPurple, Ink.inkOrange, Ink.inkPink];

/** The toast after the report closes: "12 notebooks imported. 2 items need a look." */
export function importToast(o: ImportOutcome): Resource[] {
  const n = o.count();
  const head = o.unit() === 'notebooks' ? $r('app.plural.imp_toast_notebooks', n, n) :
    o.unit() === 'notes' ? $r('app.plural.imp_toast_notes', n, n) : $r('app.plural.imp_toast_items', n, n);
  const look = o.lookCount();
  return look > 0 ? [head, $r('app.plural.imp_toast_look', look, look)] : [head];
}

/** One picked file, as the library's Import always did it; returns what came in. */
function importOneFile(context: common.UIAbilityContext, api: LibraryApi, uri: string, folder: string,
  outcome: ImportOutcome, office: OfficeOutcome[], choices: ImportChoices | null = null,
  pdfExport: boolean = false): LibraryItem {
  const dir = freshCacheDir(context, 'import');
  const name = decodeURIComponent(lastSegment(uri));
  const tmp = `${dir}/${name}`;
  try {
    const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    fs.copyFileSync(file.fd, tmp);
    fs.closeSync(file);
    // ORG-19: with the sheet's options, notebooks, PDF exports with their ink, and backups.
    if (choices !== null) {
      if (isNotebookName(name)) {
        const report = api.raw().importNotebookWith(tmp, folder, choices.core());
        outcome.notebooks.push(report);
        return report.items[0];
      }
      if (pdfExport && isPdfName(name)) {
        const report = api.raw().importPdfExport(tmp, folder, choices.core());
        outcome.notebooks.push(report);
        return report.items[0];
      }
      if (pdfExport && isBackupName(name)) {
        const backup = api.raw().importBackup(tmp, folder, choices.core());
        outcome.notebooks.push(backupAsNotebook(backup));
        return api.raw().item(backup.folder);
      }
    }
    if (isNotebookName(name) && libraryImportsNotebooks(api.raw())) {
      const report = importNotebook(api.raw(), tmp, folder);
      outcome.notebooks.push(report);
      return report.items[0];
    }
    if (isOfficeName(name) && libraryImportsOffice(api.raw())) {
      try {
        const pdf = importOffice(api.raw(), tmp, folder);
        office.push({ name: name, failure: '' });
        api.importFile(tmp, folder);
        outcome.files++;
        return pdf;
      } catch (e) {
        office.push({ name: name, failure: officeFailureOf(errorText(e)) });
      }
    }
    const item = api.importFile(tmp, folder);
    outcome.files++;
    return item;
  } finally {
    removeDir(dir);
  }
}

/** A whole backup folder through the core, its folders kept (ORG-19). */
function importBackupFolder(context: common.UIAbilityContext, api: LibraryApi, uri: string, folder: string,
  choices: ImportChoices): ImportReport {
  const dir = freshCacheDir(context, 'import');
  try {
    const target = `${dir}/${decodeURIComponent(lastSegment(uri)) || 'Backup'}`;
    fs.mkdirSync(target, true);
    copyTree(new fileUri.FileUri(uri).path, target, 0);
    return api.raw().importBackup(target, folder, choices.core());
  } finally {
    removeDir(dir);
  }
}

/** With "Recognize handwriting now", the new notebooks go to the front of the handwriting queue. */
function recognizeNow(job: ImportJob, choices: ImportChoices): void {
  if (!choices.recognizeNow) {
    return;
  }
  HandwritingQueue.shared().setOpen(job.arrived.filter((i: LibraryItem) => i.kind === 'notebook').map((i: LibraryItem) => i.path));
}

/** One export through the core: a folder, an Evernote or OneNote export, or an Inkstead .zip. */
function importCoreExport(context: common.UIAbilityContext, api: LibraryApi, app: ImportApp, uri: string,
  folder: string, choices: ImportChoices | null = null): ImportReport {
  const dir = freshCacheDir(context, 'import');
  try {
    if (app.pick === 'folder') {
      const target = `${dir}/${decodeURIComponent(lastSegment(uri)) || 'Vault'}`;
      fs.mkdirSync(target, true);
      copyTree(new fileUri.FileUri(uri).path, target, 0);
      return api.raw().importFolder(target, folder);
    }
    const target = `${dir}/${decodeURIComponent(lastSegment(uri))}`;
    const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    fs.copyFileSync(file.fd, target);
    fs.closeSync(file);
    if (app.pick === 'archive') {
      return api.raw().importArchive(target, folder);
    }
    return choices !== null ? api.raw().importAppExportWith(target, folder, choices.core()) :
      api.raw().importAppExport(target, folder);
  } finally {
    removeDir(dir);
  }
}

/** After the last item: the office note, and where a single core import went; [job.failed] when nothing came in. */
function finishImport(context: common.UIAbilityContext, job: ImportJob, office: OfficeOutcome[]): void {
  bumpLibrary();
  const outcome = job.outcome;
  if (office.some((o: OfficeOutcome) => o.failure !== '')) {
    outcome.officeNote = officeSummary(context.resourceManager, office);
  }
  if (outcome.app.pick !== 'files') {
    if (outcome.exchange.length === 0) {
      job.failed = true;
      return;
    }
    if (outcome.exchange.length === 1) {
      outcome.folder = outcome.exchange[0].folder;
    }
  }
}
