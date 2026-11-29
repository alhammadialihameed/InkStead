// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { DocType, DocumentScanner, DocumentScannerConfig, FilterId, SaveOption, ShootingMode } from '@kit.VisionKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { LibraryItem } from 'libinkstead_ohos.so';
import { isolate } from '../common/Format';
import { LibraryApi } from '../core/LibraryApi';
import { pictureSize, PREVIEW_MAX, renderPage } from './ScanImages';
import {
  cleanScanName, deletePage, folderOfPath, insertedRange, isWhole, moveCorner, movePage, NoteChoice, noteChoices,
  ocrSeconds, rotatedLeft, saveProblem, ScanDestination, ScanFilter, ScanInsert, SCAN_INSERTS,
  scanPathLine, ScanPage, ScanPoint, SCAN_FILTERS, selectionAfterDelete, usableQuad, wholeQuad
} from './ScanModel';
import { canRecognize } from './ScanOcr';
import { ScanSamples } from './ScanSamples';
import { SaveForm, saveScan, SavedScan, ScanNotebookTarget } from './ScanSave';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton,
  InkButtonVariant,
  InkSearchField,
  InkSelection,
  InkSwitch,
  InkTextField,
  InkToolbarButton
} from 'inkdesign';
import { Breakpoints } from '../common/Breakpoints';

/** The dark desk the pages lie on, in light and dark theme alike (the prototype's). */
const DESK = '#262B2C'; // ink-content: the camera view: dark desk and labels over the live picture
const STRIP_W = 132;

/**
 * Scanning on HarmonyOS (flow 10): Vision Kit's document scanner (the system scanner) finds the
 * edges, captures and crops; then Review scan (Review A1) with the pages on the leading side, the
 * crop with four corners, Rotate, the three filters, Retake and Delete; then Save scan (Save A1).
 */
@Component
export struct ScanView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop folder: string = '';
  /** A scan started in a notebook: the pages can go into it (Capture A3). */
  target: ScanNotebookTarget | undefined = undefined;
  onSaved: (saved: SavedScan, folder: string) => void = () => {
  };
  onClose: () => void = () => {
  };
  @State phase: string = 'scanner';
  @State pages: ScanPage[] = [];
  @State sel: number = 0;
  @State retake: number = -1;
  @State cropping: boolean = false;
  @State draft: ScanPoint[] = [];
  @State preview: image.PixelMap | undefined = undefined;
  @State stageW: number = 0;
  @State stageH: number = 0;
  @State saveOpen: boolean = false;
  @State discardOpen: boolean = false;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  /** The crop corner the nudge bar moves (-1: none). */
  @State nudgeCorner: number = -1;
  @State dest: ScanDestination = 'pdf';
  @State name: string = '';
  @State recognize: boolean = true;
  @State saving: boolean = false;
  // Note attachment (Save A3): the note, and the picker that finds it.
  @State notePath: string = '';
  @State noteName: string = '';
  @State pickerOpen: boolean = false;
  @State noteQuery: string = '';
  @State notes: NoteChoice[] = [];
  // Notebook pages into the open notebook (Save A2): where they go.
  @State insertAt: ScanInsert = 'after';
  private nextId: number = 1;
  private dragStart: ScanPoint = new ScanPoint(0, 0);
  private renderRun: number = 0;

  aboutToAppear(): void {
    this.name = this.text($r('app.string.sc_default_name'), new Date().toLocaleDateString());
    // Without Core Vision Kit or the Inkstead core there is nothing to recognize with.
    this.recognize = canRecognize();
    if (this.target !== undefined) {
      this.dest = 'notebook';
      this.insertAt = this.target.current >= this.target.pageCount - 1 ? 'end' : 'after';
    }
    // A device test's pictures (ScanSamples) instead of the camera: straight to Review.
    const samples = ScanSamples.take();
    if (samples.length > 0) {
      this.phase = 'review';
      this.scanned(0, samples);
    }
  }

  /** The folder a new PDF or notebook goes into: the library's, or the notebook's for a scan from one. */
  private saveFolder(): string {
    return this.target !== undefined ? folderOfPath(this.target.path) : this.folder;
  }

  aboutToDisappear(): void {
    this.preview?.release();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  private text(res: Resource, arg: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(res.id, arg);
    } catch (e) {
      return arg;
    }
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }

  private config(): DocumentScannerConfig {
    const config = new DocumentScannerConfig();
    config.supportType = [DocType.DOC];
    config.maxShotCount = this.retake >= 0 ? 1 : 20;
    // Picking pictures from the gallery is part of the system scanner here.
    config.isGallerySupported = true;
    config.defaultFilterId = FilterId.ORIGINAL;
    config.defaultShootingMode = ShootingMode.AUTO;
    config.isShareable = false;
    config.saveOptions = [SaveOption.JPG];
    return config;
  }

  /** The system scanner's pictures join the scan, or replace the page being retaken. */
  private async scanned(code: number, uris: string[]): Promise<void> {
    if (code !== 0 || uris.length === 0) {
      this.retake = -1;
      if (this.pages.length === 0) {
        this.onClose();
      } else {
        this.phase = 'review';
      }
      return;
    }
    const dir = `${getContext(this).cacheDir}/scan`;
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir);
    }
    const added: ScanPage[] = [];
    for (const uri of uris) {
      try {
        const id = this.nextId++;
        const path = `${dir}/p${id}-${Date.now()}.jpg`;
        const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
        fs.copyFileSync(src.fd, path);
        fs.closeSync(src);
        const size = await pictureSize(path);
        added.push(new ScanPage(id, 'file://' + path, size[0], size[1]));
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'scan page could not be read');
      }
    }
    if (this.retake >= 0 && added.length > 0) {
      const old = this.pages[this.retake];
      const next = this.pages.slice();
      added[0].filter = old.filter;
      next[this.retake] = added[0];
      this.pages = next;
      this.sel = this.retake;
    } else {
      this.sel = this.pages.length;
      this.pages = this.pages.concat(added);
    }
    this.retake = -1;
    this.phase = 'review';
    this.refreshPreview();
  }

  private selected(): ScanPage | undefined {
    return this.pages.length > this.sel ? this.pages[this.sel] : undefined;
  }

  private update(change: (p: ScanPage) => void): void {
    const page = this.selected();
    if (page === undefined) {
      return;
    }
    const next = this.pages.slice();
    const copy = page.copy();
    change(copy);
    next[this.sel] = copy;
    this.pages = next;
    this.refreshPreview();
  }

  /** The page as it will be saved, rendered off the build. */
  private refreshPreview(): void {
    const page = this.selected();
    if (page === undefined) {
      return;
    }
    const run = ++this.renderRun;
    renderPage(page, PREVIEW_MAX).then((pixels: image.PixelMap) => {
      if (run !== this.renderRun) {
        pixels.release();
        return;
      }
      const old = this.preview;
      this.preview = pixels;
      old?.release();
    }).catch(() => {
      hilog.warn(0x0000, 'Inkstead', 'scan preview failed');
    });
  }

  private close(): void {
    if (this.pages.length === 0) {
      this.onClose();
    } else {
      this.discardOpen = true;
    }
  }

  private intoNotebook(): boolean {
    return this.dest === 'notebook' && this.target !== undefined;
  }

  private problem(): string {
    return this.intoNotebook() ? '' : saveProblem(this.dest, this.name, this.notePath);
  }

  private async save(): Promise<void> {
    const problem = this.problem();
    if (problem.length > 0) {
      this.toast(problem === 'note' ? $r('app.string.sc_need_note') : $r('app.string.sc_need_name'));
      return;
    }
    const form = new SaveForm();
    form.dest = this.dest;
    form.name = this.name;
    form.folder = this.saveFolder();
    form.recognize = this.recognize;
    form.notePath = this.notePath;
    form.insertAt = this.insertAt;
    this.saving = true;
    try {
      const saved = await saveScan(getContext(this), this.pages, form, this.intoNotebook() ? this.target : undefined);
      this.saving = false;
      this.saveOpen = false;
      this.onSaved(saved, this.dest === 'note' ? folderOfPath(this.notePath) : form.folder);
    } catch (e) {
      this.saving = false;
      this.toast($r('app.string.sc_save_failed'));
    }
  }

  build() {
    Stack() {
      if (this.phase === 'scanner') {
        DocumentScanner({
          scannerConfig: this.config(),
          onResult: (code: number, _saveType: SaveOption, uris: string[]) => {
            this.scanned(code, uris);
          }
        })
          .width('100%')
          .height('100%')
      } else {
        this.review()
      }
      if (this.saveOpen) {
        this.saveSheet()
      }
      if (this.pickerOpen) {
        this.notePicker()
      }
      if (this.discardOpen) {
        this.discardDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('scanView')
  }

  @Builder
  review() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.sc_discard_a11y'),
          controlId: 'scanClose',
          onTap: () => this.close()
        })
        Column() {
          Text(this.subtitle())
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.sc_review_title'))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkButton({
          label: $r('app.string.sc_add_pages'),
          variant: InkButtonVariant.SECONDARY,
          available: !this.cropping,
          controlId: 'scanAddPages',
          onTap: () => {
            this.retake = -1;
            this.phase = 'scanner';
          }
        })
        InkButton({
          label: this.plural($r('app.plural.sc_save_pages'), this.pages.length),
          variant: InkButtonVariant.PRIMARY,
          available: !this.cropping && this.pages.length > 0,
          controlId: 'scanSaveOpen',
          onTap: () => {
            this.saveOpen = true;
          }
        })
      }
      .width('100%')
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      Divider().color(this.c().outline)
      Row() {
        this.strip()
        Stack() {
          if (this.cropping) {
            this.cropEditor()
          } else {
            this.pagePreview()
          }
        }
        .layoutWeight(1)
        .height('100%')
        .backgroundColor(DESK)
        .borderRadius(18)
        .margin(Spacing.s4)
        .onAreaChange((_o: Area, a: Area) => {
          this.stageW = Number(a.width);
          this.stageH = Number(a.height);
        })
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.c().surfaceSunken)
      if (this.cropping) {
        this.cropBar()
      } else {
        this.toolBar()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** Flow 10 C8 (Ali, 27 Nov 2026): the review subtitle is the page count only ("4 pages"). */
  private subtitle(): string {
    return this.plural($r('app.plural.sc_pages'), this.pages.length);
  }

  private plural(res: Resource, n: number): string {
    try {
      return getContext(this).resourceManager.getPluralStringValueSync(res.id, n);
    } catch (e) {
      return String(n);
    }
  }

  private fmt(res: Resource, a: number, b: number, s?: string): string {
    try {
      return s === undefined ? getContext(this).resourceManager.getStringSync(res.id, a, b) :
        getContext(this).resourceManager.getStringSync(res.id, a, b, s);
    } catch (e) {
      return '';
    }
  }

  @Builder
  strip() {
    Column() {
      List({ space: Spacing.s3 }) {
        ForEach(this.pages, (p: ScanPage, i: number) => {
          ListItem() {
            Column({ space: Spacing.s1 }) {
              Image(p.uri)
                .width(76)
                .aspectRatio(p.rotation % 180 === 0 ? p.width / p.height : p.height / p.width)
                .objectFit(ImageFit.Contain)
                .rotate({ angle: p.rotation })
                .grayscale(p.filter === 'original' ? 0 : 1)
                .contrast(p.filter === 'bw' ? 2.5 : 1)
                .borderRadius(4)
                .border({ width: i === this.sel ? 2.5 : 1, color: i === this.sel ? this.c().accent : this.c().outline, radius: 4 })
              Row({ space: 2 }) {
                if (i === this.sel && i > 0) {
                  InkToolbarButton({
                    icon: IconPaths.arrowUp,
                    label: $r('app.string.sc_move_up'),
                    onTap: () => this.move(i, i - 1)
                  })
                }
                Text(String(i + 1))
                  .fontSize(TypeSize.footnote)
                  .fontWeight(i === this.sel ? FontWeights.headline : FontWeight.Normal)
                  .fontColor(i === this.sel ? this.c().accent : this.c().onSurfaceMuted)
                if (i === this.sel && i < this.pages.length - 1) {
                  InkToolbarButton({
                    icon: IconPaths.arrowDown,
                    label: $r('app.string.sc_move_down'),
                    onTap: () => this.move(i, i + 1)
                  })
                }
              }
            }
            .padding(Spacing.s2)
            .borderRadius(12)
            .backgroundColor(i === this.sel ? this.c().surfaceRaised : Color.Transparent)
            .border({ width: i === this.sel ? 2 : 0, color: this.c().accent })
            .accessibilitySelected(i === this.sel)
            .accessibilityText(this.fmt($r('app.string.sc_scanned_page'), i + 1, 0))
            .onClick(() => {
              this.sel = i;
              this.cropping = false;
              this.refreshPreview();
            })
          }
        }, (p: ScanPage) => String(p.id) + ':' + p.rotation + p.filter)
      }
      .layoutWeight(1)
      .width('100%')
      .alignListItem(ListItemAlign.Center)
      .padding({ top: 14, bottom: 14 })
      .onItemDragStart((_e: ItemDragInfo, index: number) => {
        this.sel = index;
      })
      .onItemDrop((_e: ItemDragInfo, from: number, to: number, ok: boolean) => {
        if (ok) {
          this.move(from, Math.min(to, this.pages.length - 1));
        }
      })
      .id('scanStrip')
      Text($r('app.string.sc_drag_to_reorder'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .textAlign(TextAlign.Center)
        .padding(Spacing.s3)
    }
    .width(STRIP_W)
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private move(from: number, to: number): void {
    const keep = this.selected()?.id;
    this.pages = movePage(this.pages, from, to);
    this.sel = Math.max(0, this.pages.findIndex((p: ScanPage) => p.id === keep));
  }

  @Builder
  pagePreview() {
    if (this.preview !== undefined) {
      Image(this.preview)
        .objectFit(ImageFit.Contain)
        .width('100%')
        .height('100%')
        .padding({ left: Spacing.s8, right: Spacing.s8, top: 64, bottom: Spacing.s8 })
        .accessibilityText(this.fmt($r('app.string.sc_scanned_page'), this.sel + 1, 0))
        .id('scanPagePreview')
    }
    Text(this.pillText())
      .fontSize(TypeSize.subhead)
      .fontColor(Color.White) // ink-content: the camera view: dark desk and labels over the live picture
      .backgroundColor('#CC0E1415') // ink-content: the camera view: dark desk and labels over the live picture
      .borderRadius(Radius.full)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .position({ top: Spacing.s4 })
      .id('scanPill')
  }

  private pillText(): string {
    const page = this.selected();
    const state = page !== undefined && isWhole(page.quad) ? this.text($r('app.string.sc_whole_state'), '') :
      this.text($r('app.string.sc_hand_state'), '');
    return this.fmt($r('app.string.sc_pill'), this.sel + 1, this.pages.length, state);
  }

  /** The photo with the four corners; drag them, or use Whole photo. Laid out left to right like the photo. */
  @Builder
  cropEditor() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(this.selected()?.uri ?? '')
        .objectFit(ImageFit.Fill)
        .width(this.fit()[2])
        .height(this.fit()[3])
        .position({ x: this.fit()[0], y: this.fit()[1] })
      Polygon()
        .points(this.draft.map((q: ScanPoint) => this.toStage(q)))
        .fill('#00000000') // ink-content: the camera view: dark desk and labels over the live picture
        .stroke(this.c().accent)
        .strokeWidth(3)
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
      ForEach(this.draft, (q: ScanPoint, i: number) => {
        Column() {
          Circle({ width: 22, height: 22 })
            .fill(Color.White) // ink-content: the camera view: dark desk and labels over the live picture
            .stroke(this.c().accent)
            .strokeWidth(2)
        }
        .width(44)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .position({ x: this.toStage(q)[0] - 22, y: this.toStage(q)[1] - 22 })
        .accessibilityText(this.fmt($r('app.string.sc_corner'), i + 1, 0))
        .accessibilityDescription($r('app.string.sc_corner_nudge_hint'))
        // Flow 10 bug: a corner can't be dragged with a screen reader; a tap picks it for the nudge bar.
        .onClick(() => {
          this.nudgeCorner = i;
        })
        .gesture(PanGesture({ distance: 1 })
          .onActionStart(() => {
            this.dragStart = new ScanPoint(this.draft[i].x, this.draft[i].y);
          })
          .onActionUpdate((e: GestureEvent) => {
            const f = this.fit();
            this.draft = moveCorner(this.draft, i, this.dragStart.x + e.offsetX / f[2], this.dragStart.y + e.offsetY / f[3]);
          }))
        .id('scanCorner' + i)
      }, (q: ScanPoint, i: number) => i + ':' + q.x + ',' + q.y)
      if (this.nudgeCorner >= 0 && this.nudgeCorner < this.draft.length) {
        this.nudgeBar()
      }
      Text(this.fmt($r('app.string.sc_crop_hint'), this.sel + 1, this.pages.length))
        .fontSize(TypeSize.subhead)
        .fontColor(Color.White) // ink-content: the camera view: dark desk and labels over the live picture
        .backgroundColor('#CC0E1415') // ink-content: the camera view: dark desk and labels over the live picture
        .borderRadius(Radius.full)
        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
        .position({ x: Spacing.s4, y: Spacing.s4 })
    }
    .width('100%')
    .height('100%')
    .direction(Direction.Ltr)
  }

  /** Where the photo sits on the stage: x, y, width, height. */
  private fit(): number[] {
    const page = this.selected();
    if (page === undefined || this.stageW <= 0) {
      return [0, 0, 1, 1];
    }
    const pad = 48;
    const k = Math.min((this.stageW - pad * 2) / page.width, (this.stageH - pad * 2) / page.height);
    const w = page.width * k;
    const h = page.height * k;
    return [(this.stageW - w) / 2, (this.stageH - h) / 2, w, h];
  }

  private toStage(q: ScanPoint): number[] {
    const f = this.fit();
    return [f[0] + q.x * f[2], f[1] + q.y * f[3]];
  }

  @Builder
  cropBar() {
    Row({ space: Spacing.s3 }) {
      InkButton({
        label: $r('app.string.sc_whole_photo'),
        variant: InkButtonVariant.SECONDARY,
        controlId: 'scanCropWhole',
        onTap: () => {
          this.draft = wholeQuad();
        }
      })
      Blank()
      InkButton({
        label: $r('app.string.sc_cancel'),
        variant: InkButtonVariant.QUIET,
        onTap: () => {
          this.cropping = false;
        }
      })
      InkButton({
        label: $r('app.string.sc_done'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'scanCropDone',
        onTap: () => {
          if (!usableQuad(this.draft)) {
            this.toast($r('app.string.sc_crop_unusable'));
            return;
          }
          const quad = this.draft;
          this.cropping = false;
          this.update((p: ScanPage) => {
            p.quad = quad;
          });
        }
      })
    }
    .width('100%')
    .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s3, bottom: Spacing.s3 })
    .backgroundColor(this.c().surface)
  }

  @Builder
  toolButton(icon: string, label: Resource, id: string, action: () => void) {
    Column({ space: 2 }) {
      InkIcon({ path: icon, color: this.c().onSurface, iconSize: 20 })
      Text(label).fontSize(TypeSize.footnote).fontColor(this.c().onSurface).maxLines(1)
    }
    .constraintSize({ minWidth: 56, minHeight: 52 })
    .justifyContent(FlexAlign.Center)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .borderRadius(12)
    .accessibilityGroup(true)
    .onClick(action)
    .id(id)
  }

  @Builder
  toolBar() {
    Row() {
      Scroll() {
        Row({ space: Spacing.s1 }) {
          this.toolButton(IconPaths.fit, $r('app.string.sc_crop'), 'scanCrop', () => {
            const page = this.selected();
            if (page !== undefined) {
              this.draft = page.quad.map((q: ScanPoint) => new ScanPoint(q.x, q.y));
              this.cropping = true;
            }
          })
          this.toolButton(IconPaths.undo, $r('app.string.sc_rotate'), 'scanRotate', () => {
            this.update((p: ScanPage) => {
              p.rotation = rotatedLeft(p.rotation);
            });
          })
          Row() {
            ForEach(SCAN_FILTERS, (f: ScanFilter) => {
              Text(f === 'original' ? $r('app.string.sc_original') : f === 'grey' ? $r('app.string.sc_grey') : $r('app.string.sc_bw'))
                .fontSize(TypeSize.subhead)
                .fontWeight(this.selected()?.filter === f ? FontWeights.headline : FontWeight.Medium)
                .fontColor(this.selected()?.filter === f ? this.c().accent : this.c().onSurface)
                .backgroundColor(this.selected()?.filter === f ? this.c().surfaceRaised : this.c().surfaceSunken)
                .border(InkSelection.edge(this.c(), this.selected()?.filter === f))
                .accessibilitySelected(this.selected()?.filter === f)
                .borderRadius(10)
                .padding({ left: Spacing.s3, right: Spacing.s3, top: 10, bottom: 10 })
                .accessibilityChecked(this.selected()?.filter === f)
                .onClick(() => this.update((p: ScanPage) => {
                  p.filter = f;
                }))
                .id('scanFilter-' + f)
            }, (f: ScanFilter) => f)
          }
          .padding(3)
          .borderRadius(12)
          .backgroundColor(this.c().surfaceSunken)
          InkButton({
            label: $r('app.string.sc_use_for_all'),
            variant: InkButtonVariant.QUIET,
            controlId: 'scanFilterAll',
            onTap: () => {
              const f = this.selected()?.filter ?? 'original';
              this.pages = this.pages.map((p: ScanPage) => {
                const c = p.copy();
                c.filter = f;
                return c;
              });
            }
          })
          this.toolButton(IconPaths.scan, $r('app.string.sc_retake'), 'scanRetake', () => {
            this.retake = this.sel;
            this.phase = 'scanner';
          })
          this.toolButton(IconPaths.trash, $r('app.string.sc_delete'), 'scanDelete', () => {
            // Flow 10 bug (as on Android): deleting the last page relaunched the camera, and cancelling that lost the
            // scan with no way back. The last page asks the Discard question instead; Keep keeps it.
            if (this.pages.length <= 1) {
              this.discardOpen = true;
              return;
            }
            const count = this.pages.length;
            this.pages = deletePage(this.pages, this.sel);
            this.sel = selectionAfterDelete(this.sel, count);
            if (this.pages.length === 0) {
              this.phase = 'scanner';
            } else {
              this.refreshPreview();
            }
          })
        }
        .padding({ left: Spacing.s2, right: Spacing.s2, top: Spacing.s1, bottom: Spacing.s1 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline, radius: 18 })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ bottom: Spacing.s3 })
    .backgroundColor(this.c().surfaceSunken)
    .id('scanTools')
  }

  @Builder
  destination(value: ScanDestination, icon: string, title: Resource, sub: Resource) {
    Column({ space: Spacing.s1 }) {
      InkIcon({ path: icon, color: this.dest === value ? this.c().accent : this.c().onSurface, iconSize: 20 })
      Text(title).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
      Text(sub).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
    }
    .flexGrow(1)
    .flexBasis(150)
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(16)
    .backgroundColor(this.dest === value ? this.c().accentContainer : this.c().surfaceRaised)
    .border(InkSelection.controlEdge(this.c(), this.dest === value))
    .accessibilityGroup(true)
    .accessibilityChecked(this.dest === value)
    .onClick(() => {
      this.dest = value;
    })
    .id('scanDest-' + value)
  }

  /**
   * Save scan (Save A1 to A3): New PDF, Notebook pages or Note attachment; the name, the notebook
   * place or the note; Recognize text. The button names the choice.
   */
  @Builder
  saveSheet() {
    Column() {
      Scroll() {
        Column({ space: Spacing.s4 }) {
          Row() {
            Column() {
              Text($r('app.string.sc_save_title')).fontSize(TypeSize.title).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
              Text(this.plural($r('app.plural.sc_pages'), this.pages.length)).fontSize(TypeSize.subhead).fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s3) } }) {
            this.destination('pdf', IconPaths.importFile, $r('app.string.sc_dest_pdf'), $r('app.string.sc_dest_pdf_sub'))
            this.destination('notebook', IconPaths.notebook, $r('app.string.sc_dest_notebook'), $r('app.string.sc_dest_notebook_sub'))
            this.destination('note', IconPaths.link, $r('app.string.sc_dest_note'), $r('app.string.sc_dest_note_sub'))
          }
          .width('100%')
          if (this.intoNotebook()) {
            this.insertChoices()
          } else if (this.dest === 'note') {
            this.noteChoice()
          } else {
            InkTextField({
              value: this.name,
              placeholder: $r('app.string.sc_name'),
              spoken: $r('app.string.sc_name'),
              controlId: 'scanName',
              editMenu: aiTextMenu(),
              onValue: (v: string) => {
                this.name = v;
              }
            })
            Text(this.dest === 'pdf' ? scanPathLine(this.saveFolder(), this.name) : this.text($r('app.string.sc_new_notebook_hint'), ''))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .id('scanPathLine')
          }
          if (canRecognize()) {
            this.recognizeRow()
          }
          Row({ space: Spacing.s3 }) {
            InkButton({
              label: $r('app.string.sc_cancel'),
              variant: InkButtonVariant.SECONDARY,
              available: !this.saving,
              fill: true,
              onTap: () => {
                this.saveOpen = false;
              }
            })
              .layoutWeight(1)
            InkButton({
              label: this.saveLabel(),
              variant: InkButtonVariant.PRIMARY,
              available: !this.saving && this.problem().length === 0,
              fill: true,
              controlId: 'scanSaveGo',
              onTap: () => {
                this.save();
              }
            })
              .layoutWeight(2)
          }
          .width('100%')
        }
        .width('100%')
        .padding(Spacing.s6)
      }
      .width('100%')
      .constraintSize({ maxWidth: 640, maxHeight: '100%' })
      .scrollBar(BarState.Auto)
      .backgroundColor(this.c().surfaceRaised)
      .borderRadius(24)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s6)
    .backgroundColor(this.c().scrim)
    .id('scanSaveSheet')
  }

  @Builder
  recognizeRow() {
    Row() {
      Column() {
        Text($r('app.string.sc_recognize')).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
        Text($r('app.string.sc_recognize_sub')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
        if (this.recognize) {
          Text(this.fmt($r('app.string.sc_about_seconds'), ocrSeconds(this.pages.length), 0))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkSwitch({
        isOn: this.recognize,
        label: $r('app.string.sc_recognize'),
        controlId: 'scanRecognize',
        onToggle: (on: boolean) => {
          this.recognize = on;
        }
      })
    }
    .width('100%')
    .padding(Spacing.s4)
    .border({ width: 1, color: this.c().outline, radius: 16 })
  }

  /** "Save PDF", "Create notebook", "Add 4 pages to Physics lab" or "Attach to note". */
  private saveLabel(): string {
    if (this.dest === 'pdf') {
      return this.text($r('app.string.sc_save_pdf'), '');
    }
    if (this.dest === 'note') {
      return this.text($r('app.string.sc_attach'), '');
    }
    const t = this.target;
    if (t === undefined) {
      return this.text($r('app.string.sc_create_notebook'), '');
    }
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.sc_add_to').id,
        this.plural($r('app.plural.sc_pages'), this.pages.length), isolate(t.title));
    } catch (e) {
      return '';
    }
  }

  /** Save A2: before or after the open page, or at the end, and which page numbers they get. */
  @Builder
  insertChoices() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.sc_insert')).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
      Row({ space: Spacing.s2 }) {
        ForEach(SCAN_INSERTS, (at: ScanInsert) => {
          Text(this.insertLabel(at))
            .fontSize(TypeSize.subhead)
            .fontWeight(this.insertAt === at ? FontWeights.headline : FontWeight.Medium)
            .fontColor(this.insertAt === at ? this.c().accent : this.c().onSurface)
            .backgroundColor(this.insertAt === at ? this.c().accentContainer : this.c().surfaceSunken)
            .border(InkSelection.controlEdge(this.c(), this.insertAt === at))
            .accessibilitySelected(this.insertAt === at)
            .borderRadius(10)
            .padding({ left: Spacing.s3, right: Spacing.s3, top: 10, bottom: 10 })
            .constraintSize({ minHeight: Size.hitTarget })
            .accessibilityRole(AccessibilityRoleType.RADIO)
            .accessibilityChecked(this.insertAt === at)
            .onClick(() => {
              this.insertAt = at;
            })
            .id('scanInsert-' + at)
        }, (at: ScanInsert) => at)
      }
      .width('100%')
      Text(this.insertHint())
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .id('scanInsertHint')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private insertLabel(at: ScanInsert): string {
    const page = (this.target?.current ?? 0) + 1;
    if (at === 'before') {
      return this.fmt($r('app.string.sc_before_page'), page, 0);
    }
    if (at === 'after') {
      return this.fmt($r('app.string.sc_after_page'), page, 0);
    }
    return this.text($r('app.string.sc_at_end'), '');
  }

  /** "They become pages 49 to 52 of Physics lab, with the scan as the paper." */
  private insertHint(): string {
    const t = this.target;
    if (t === undefined) {
      return '';
    }
    const r = insertedRange(this.insertAt, t.current, t.pageCount, this.pages.length);
    try {
      const rm = getContext(this).resourceManager;
      return r[0] === r[1] ? rm.getStringSync($r('app.string.sc_insert_hint_one').id, r[0], isolate(t.title)) :
        rm.getStringSync($r('app.string.sc_insert_hint').id, r[0], r[1], isolate(t.title));
    } catch (e) {
      return '';
    }
  }

  /** Save A3: the note (picked from the library), the file name and where the PDF is kept. */
  @Builder
  noteChoice() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.sc_note')).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.note, color: this.c().onSurface, iconSize: 18 })
        Column() {
          Text(this.notePath.length > 0 ? isolate(this.noteName) : this.text($r('app.string.sc_pick_note'), ''))
            .fontSize(TypeSize.body)
            .fontColor(this.notePath.length > 0 ? this.c().onSurface : this.c().accent)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.notePath.length > 0) {
            Text(this.folderLabel(folderOfPath(this.notePath)))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .maxLines(1)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, color: this.c().onSurfaceMuted, iconSize: 16 })
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .borderRadius(12)
      .border({ width: 1, color: this.c().outline, radius: 12 })
      .accessibilityGroup(true)
      .accessibilityText(this.notePath.length > 0 ? this.noteName : this.text($r('app.string.sc_pick_note'), ''))
      .onClick(() => this.openPicker())
      .id('scanPickNote')
      Text($r('app.string.sc_note_end')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      Text($r('app.string.sc_file_name')).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
        .margin({ top: Spacing.s2 })
      InkTextField({
        value: this.name,
        placeholder: $r('app.string.sc_file_name'),
        spoken: $r('app.string.sc_file_name'),
        controlId: 'scanFileName',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.name = v;
        }
      })
      if (this.notePath.length > 0) {
        Text(this.text($r('app.string.sc_saved_in'), isolate(this.folderLabel(folderOfPath(this.notePath)))))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .id('scanSavedIn')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private folderLabel(folder: string): string {
    return folder.length > 0 ? folder : this.text($r('app.string.sc_all_notes'), 'All notes');
  }

  private openPicker(): void {
    this.noteQuery = '';
    this.refreshNotes();
    this.pickerOpen = true;
  }

  /** The library's notes: by name for a query, else the recently opened ones and those in this folder. */
  private refreshNotes(): void {
    const items: LibraryItem[] = [];
    try {
      const api = LibraryApi.of(getContext(this));
      api.quickSwitch(this.noteQuery.trim(), 60).forEach((i: LibraryItem) => items.push(i));
      if (this.noteQuery.trim().length === 0) {
        api.list(this.saveFolder(), { field: 'modified', ascending: false, foldersFirst: false })
          .forEach((i: LibraryItem) => items.push(i));
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'scan: notes could not be listed');
    }
    this.notes = noteChoices(items.map((i: LibraryItem) => i.path), items.map((i: LibraryItem) => i.name),
      items.map((i: LibraryItem) => `${i.kind}`.toLowerCase()), items.map((i: LibraryItem) => i.encrypted === true),
      this.noteQuery, 40);
  }

  /** "Choose a note": a search field and the notes, as a dialog over the save sheet. */
  @Builder
  notePicker() {
    Column() {
      Column({ space: Spacing.s3 }) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.sc_pick_note'))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkToolbarButton({
            icon: IconPaths.close,
            label: $r('app.string.sc_cancel'),
            onTap: () => {
              this.pickerOpen = false;
            }
          })
        }
        .width('100%')
        InkSearchField({
          value: this.noteQuery,
          placeholder: $r('app.string.sc_find_note'),
          controlId: 'scanNoteQuery',
          editMenu: aiTextMenu(),
          onQuery: (v: string) => {
            this.noteQuery = v;
            this.refreshNotes();
          }
        })
        if (this.notes.length === 0) {
          Text($r('app.string.sc_no_notes'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .padding(Spacing.s4)
        }
        List({ space: 2 }) {
          ForEach(this.notes, (n: NoteChoice) => {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: IconPaths.note, color: this.c().onSurfaceMuted, iconSize: 18 })
                Column() {
                  Text(n.name)
                    .fontSize(TypeSize.body)
                    .fontColor(this.c().onSurface)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.folderLabel(n.folder))
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().onSurfaceMuted)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .constraintSize({ minHeight: 52 })
              .padding({ left: Spacing.s3, right: Spacing.s3 })
              .borderRadius(12)
              .backgroundColor(n.path === this.notePath ? this.c().accentContainer : Color.Transparent)
              .border(InkSelection.edge(this.c(), n.path === this.notePath))
              .accessibilityGroup(true)
              .accessibilityText(n.name)
              .onClick(() => {
                this.notePath = n.path;
                this.noteName = n.name;
                this.pickerOpen = false;
              })
            }
          }, (n: NoteChoice) => n.path)
        }
        .layoutWeight(1)
        .width('100%')
        .id('scanNoteList')
      }
      .width('100%')
      .height('80%')
      .constraintSize({ maxWidth: 520 })
      .padding(Spacing.s6)
      .backgroundColor(this.c().surfaceRaised)
      .borderRadius(24)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s6)
    .backgroundColor(this.c().scrim)
    .id('scanNotePicker')
  }

  /** Up, Down, Left and Right move the picked corner a little (1 % of the page); Done ends it. */
  @Builder
  nudgeBar() {
    Row({ space: Spacing.s1 }) {
      Text(this.fmt($r('app.string.sc_corner'), this.nudgeCorner + 1, 0))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurface)
        .padding({ left: Spacing.s2, right: Spacing.s2 })
      InkToolbarButton({ icon: IconPaths.arrowUp, label: $r('app.string.sc_corner_up'), controlId: 'cornerUp',
        onTap: () => this.nudge(0, -0.01) })
      InkToolbarButton({ icon: IconPaths.arrowDown, label: $r('app.string.sc_corner_down'), controlId: 'cornerDown',
        onTap: () => this.nudge(0, 0.01) })
      InkToolbarButton({ icon: IconPaths.back, label: $r('app.string.sc_corner_left'), controlId: 'cornerLeft',
        onTap: () => this.nudge(-0.01, 0) })
      InkToolbarButton({ icon: IconPaths.chevronRight, label: $r('app.string.sc_corner_right'), controlId: 'cornerRight',
        onTap: () => this.nudge(0.01, 0) })
      InkButton({
        label: $r('app.string.done'),
        variant: InkButtonVariant.QUIET,
        controlId: 'cornerDone',
        onTap: () => {
          this.nudgeCorner = -1;
        }
      })
    }
    .padding(Spacing.s1)
    .borderRadius(Radius.full)
    .backgroundColor(this.c().surfaceRaised)
    .position({ x: '50%', y: '100%' })
    .markAnchor({ x: '50%', y: 64 })
    .id('scanNudgeBar')
  }

  private nudge(dx: number, dy: number): void {
    const i = this.nudgeCorner;
    const q = this.draft[i];
    if (q === undefined) {
      return;
    }
    this.draft = moveCorner(this.draft, i, q.x + dx, q.y + dy);
  }

  @Builder
  discardDialog() {
    // Flow 10 C7 (Ali, 27 Nov 2026): a bottom sheet with Discard first on phones; a dialog on tablets.
    Column() {
      Column({ space: Spacing.s3 }) {
        Text(this.plural($r('app.plural.sc_discard_title'), this.pages.length))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.sc_discard_body')).fontSize(TypeSize.body).fontColor(this.c().onSurfaceMuted)
        if (Breakpoints.isPhone(this.breakpoint)) {
          Column({ space: Spacing.s2 }) {
            InkButton({
              label: $r('app.string.sc_discard'),
              variant: InkButtonVariant.QUIET_DANGER,
              fill: true,
              controlId: 'scanDiscardConfirm',
              onTap: () => {
                this.discardOpen = false;
                this.onClose();
              }
            })
            InkButton({
              label: $r('app.string.sc_keep'),
              variant: InkButtonVariant.SECONDARY,
              fill: true,
              controlId: 'scanDiscardKeep',
              onTap: () => {
                this.discardOpen = false;
              }
            })
          }
          .width('100%')
        } else {
          Row({ space: Spacing.s3 }) {
            Blank()
            InkButton({
              label: $r('app.string.sc_keep'),
              variant: InkButtonVariant.QUIET,
              controlId: 'scanDiscardKeep',
              onTap: () => {
                this.discardOpen = false;
              }
            })
            InkButton({
              label: $r('app.string.sc_discard'),
              variant: InkButtonVariant.QUIET_DANGER,
              controlId: 'scanDiscardConfirm',
              onTap: () => {
                this.discardOpen = false;
                this.onClose();
              }
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: Breakpoints.isPhone(this.breakpoint) ? '100%' : 440 })
      .padding(Spacing.s6)
      .backgroundColor(this.c().surfaceRaised)
      .borderRadius(Breakpoints.isPhone(this.breakpoint) ?
        { topLeft: 24, topRight: 24, bottomLeft: 0, bottomRight: 0 } : 24)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .justifyContent(Breakpoints.isPhone(this.breakpoint) ? FlexAlign.End : FlexAlign.Center)
    .backgroundColor(this.c().scrim)
  }
}
