// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { ImportReport } from 'libinkstead_ohos.so';
import { importFindings, ImportFinding } from '../core/ExchangeBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** A count and its label in the report. */
class Stat {
  count: number;
  label: Resource;

  constructor(count: number, label: Resource) {
    this.count = count;
    this.label = label;
  }
}

/**
 * The import report (ORG-15 step 7, ORG-16 step 8; flow 1, Report A2): what came in, and the
 * things that need a look, over a scrim like the other library overlays.
 */
@Component
export struct ImportReportView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop report: ImportReport;
  onClose: () => void = () => {
  };
  onShow: (folder: string) => void = () => {
  };
  onSave: () => void = () => {
  };

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onClose())

      Column() {
        Scroll() {
          Column({ space: Spacing.s6 }) {
            this.header()
            this.stats()
            this.findings()
          }
          .alignItems(HorizontalAlign.Start)
          .padding(Spacing.s6)
        }
        .layoutWeight(1)
        .align(Alignment.Top)

        Divider().color(this.c().outline)
        Row({ space: Spacing.s3 }) {
          Button($r('app.string.ex_report_save'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .borderWidth(1)
            .borderColor(this.c().outline)
            .height(Size.hitTarget)
            .onClick(() => this.onSave())
            .id('reportSave')
          Blank()
          Button($r('app.string.ex_report_show'))
            .fontColor(this.c().onAccent)
            .backgroundColor(this.c().accent)
            .height(Size.hitTarget)
            .onClick(() => this.onShow(this.report.folder))
            .id('reportShow')
        }
        .width('100%')
        .padding(Spacing.s4)
      }
      .width('92%')
      .constraintSize({ maxWidth: 640, maxHeight: '90%' })
      .borderRadius(Radius.xl)
      .backgroundColor(this.c().surface)
      .id('importReport')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  header() {
    Column({ space: Spacing.s2 }) {
      Row() {
        InkIcon({ path: IconPaths.importFile, color: this.c().accent, iconSize: 32 })
        Blank()
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.doc_close'))
        .onClick(() => this.onClose())
        .id('reportClose')
      }
      .width('100%')
      Text($r('app.string.ex_report_title', this.folderName()))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .id('reportTitle')
      Text(this.subtitle())
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  stats() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s3) } }) {
      ForEach(this.statList(), (s: Stat) => {
        Column({ space: Spacing.s1 }) {
          Text(s.count.toLocaleString())
            .fontSize(TypeSize.largeTitle)
            .fontWeight(FontWeights.largeTitle)
            .fontColor(this.c().onSurface)
          Text(s.label)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ minWidth: 140 })
        .padding(Spacing.s4)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
      }, (s: Stat) => `${s.label.id}`)
    }
    .width('100%')
  }

  @Builder
  findings() {
    if (importFindings(this.report).length === 0) {
      Text($r('app.string.ex_report_clean'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
    } else {
      Column({ space: Spacing.s3 }) {
        Text($r('app.string.ex_report_look'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Column() {
          ForEach(importFindings(this.report), (f: ImportFinding, i: number) => {
            if (i > 0) {
              Divider().color(this.c().outline)
            }
            this.findingRow(f)
          }, (f: ImportFinding) => f.id)
        }
        .width('100%')
        .borderRadius(Radius.m)
        .borderWidth(1)
        .borderColor(this.c().outline)
        .backgroundColor(this.c().surfaceRaised)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
  }

  @Builder
  findingRow(f: ImportFinding) {
    Row({ space: Spacing.s3 }) {
      Stack() {
        InkIcon({ path: IconPaths.info, color: this.c().warning, iconSize: 18 })
      }
      .width(32)
      .height(32)
      .borderRadius(Radius.full)
      .backgroundColor(this.c().warningContainer)
      Column({ space: Spacing.s1 }) {
        Text(findingTitle(f))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(this.findingDetail(f))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(f.id === 'plugins' ? [] : f.entries.slice(0, 3), (e: string) => {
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
    }
    .alignItems(VerticalAlign.Top)
    .width('100%')
    .padding(Spacing.s4)
    .id(`finding-${f.id}`)
  }

  private folderName(): string {
    const i = this.report.folder.lastIndexOf('/');
    return i < 0 ? this.report.folder : this.report.folder.substring(i + 1);
  }

  private subtitle(): Resource {
    if (this.report.source === 'obsidian') {
      return $r('app.string.ex_report_from_obsidian', this.report.folder);
    }
    if (this.report.source === 'inkstead') {
      return $r('app.string.ex_report_from_inkstead', this.report.folder);
    }
    if (this.report.source === 'evernote') {
      return $r('app.string.ex_report_from_evernote', this.report.folder);
    }
    if (this.report.source === 'onenote') {
      return $r('app.string.ex_report_from_onenote', this.report.folder);
    }
    return $r('app.string.ex_report_from_folder', this.report.folder);
  }

  private statList(): Stat[] {
    const list: Stat[] = [new Stat(Number(this.report.notes), $r('app.string.ex_stat_notes'))];
    if (Number(this.report.notebooks) > 0) {
      list.push(new Stat(Number(this.report.notebooks), $r('app.string.ex_stat_notebooks')));
    }
    list.push(new Stat(Number(this.report.files), $r('app.string.ex_stat_files')));
    if (Number(this.report.relinked) > 0) {
      list.push(new Stat(Number(this.report.relinked), $r('app.string.ex_stat_relinked')));
    }
    return list;
  }

  private findingDetail(f: ImportFinding): Resource {
    switch (f.id) {
      case 'links':
        return $r('app.string.ex_finding_links_detail');
      case 'unsafe':
        return $r('app.string.ex_finding_unsafe_detail');
      case 'encrypted':
        // A OneNote section is unlocked in OneNote, not unzipped.
        return this.report.source === 'onenote' ? $r('app.string.ex_finding_encrypted_onenote_detail')
          : $r('app.string.ex_finding_encrypted_detail');
      case 'unreadable':
        return $r('app.string.ex_finding_unreadable_detail');
      case 'settings':
        return $r('app.string.ex_finding_settings_detail');
      case 'trash':
        return $r('app.string.ex_finding_trash_detail');
      case 'encryptedText':
        return $r('app.string.ex_finding_encrypted_text_detail');
      case 'missing':
        return $r('app.string.ex_finding_missing_detail');
      case 'unsupported':
        return $r('app.string.ex_finding_unsupported_detail');
      case 'appLinks':
        return $r('app.string.ex_finding_app_links_detail');
      default:
        return $r('app.string.ex_finding_plugins_detail', this.report.plugins.join(', '));
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The title of a finding, with its count. */
export function findingTitle(f: ImportFinding): Resource {
  switch (f.id) {
    case 'links':
      return $r('app.string.ex_finding_links', f.count);
    case 'unsafe':
      return $r('app.string.ex_finding_unsafe', f.count);
    case 'encrypted':
      return $r('app.string.ex_finding_encrypted', f.count);
    case 'unreadable':
      return $r('app.string.ex_finding_unreadable', f.count);
    case 'settings':
      return $r('app.string.ex_finding_settings');
    case 'trash':
      return $r('app.string.ex_finding_trash');
    case 'encryptedText':
      return $r('app.string.ex_finding_encrypted_text', f.count);
    case 'missing':
      return $r('app.string.ex_finding_missing', f.count);
    case 'unsupported':
      return $r('app.string.ex_finding_unsupported', f.count);
    case 'appLinks':
      return $r('app.string.ex_finding_app_links', f.count);
    default:
      return $r('app.string.ex_finding_plugins');
  }
}

/** A small card while an export or import runs. */
@Component
export struct ExchangeProgress {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop message: ResourceStr = '';

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(inkColors(this.colorMode).scrim)
      Row({ space: Spacing.s3 }) {
        LoadingProgress()
          .width(28)
          .height(28)
          .color(inkColors(this.colorMode).accent)
        Text(this.message)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(inkColors(this.colorMode).onSurface)
      }
      .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4, bottom: Spacing.s4 })
      .borderRadius(Radius.l)
      .backgroundColor(inkColors(this.colorMode).surfaceRaised)
    }
    .width('100%')
    .height('100%')
    .id('exchangeProgress')
  }
}
