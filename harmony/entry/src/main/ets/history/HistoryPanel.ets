// SPDX-License-Identifier: GPL-3.0-or-later

import { intl } from '@kit.LocalizationKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DiffSpan, NoteVersion } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { edges } from '../common/Format';
import { appLibrary, errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { groupByDay, HistoryApi, startOfDay, VersionDay } from './HistoryLogic';

const WIDE_VP = 600;
const DAY_MS = 86400000;

function fmt(ms: number, options: intl.DateTimeOptions): string {
  try {
    return new intl.DateTimeFormat(AppSettings.localeTag(), options).format(new Date(ms));
  } catch (e) {
    return new Date(ms).toLocaleString();
  }
}

export function versionMoment(ms: number): string {
  const options: intl.DateTimeOptions = { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' };
  return fmt(ms, options);
}

/**
 * Version history of a note (ORG-12), shown in a sheet: a timeline grouped by day, a read-only
 * preview with "Show changes", and "Restore this version". Wide sheets show both side by side.
 */
@Component
export struct HistoryPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop path: string = '';
  onRestored: (version: NoteVersion) => void = () => {
  };
  @State versions: NoteVersion[] = [];
  @State loaded: boolean = false;
  @State selected: string = '';
  @State wide: boolean = true;
  @State showsChanges: boolean = true;
  @State changes: DiffSpan[] = [];
  @State text: string = '';
  @State naming: boolean = false;
  @State nameText: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private api(): HistoryApi {
    return new HistoryApi(appLibrary(getContext(this)));
  }

  private reload(): void {
    try {
      this.versions = this.api().noteVersions(this.path);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'noteVersions failed: %{public}s', errorText(e));
      this.versions = [];
    }
    this.loaded = true;
    if (this.wide && this.versions.length > 0 && this.current() === undefined) {
      this.select(this.versions[0].id);
    }
  }

  private current(): NoteVersion | undefined {
    return this.versions.find((v: NoteVersion): boolean => v.id === this.selected);
  }

  private select(id: string): void {
    this.selected = id;
    this.loadPreview();
  }

  private loadPreview(): void {
    if (this.selected.length === 0) {
      return;
    }
    try {
      if (this.showsChanges) {
        this.changes = this.api().versionChanges(this.path, this.selected);
      } else {
        this.text = this.api().versionText(this.path, this.selected);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'version preview failed: %{public}s', errorText(e));
      this.changes = [];
      this.text = '';
    }
  }

  build() {
    Column() {
      if (!this.wide && this.current() !== undefined) {
        Row() {
          Button($r('app.string.back'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.selected = '';
            })
            .id('historyBack')
        }
        .width('100%')
      }
      if (this.loaded && this.versions.length === 0) {
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.history_empty'))
            .fontSize(TypeSize.headline)
            .fontColor(this.c().onSurface)
          Text($r('app.string.history_empty_hint'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(Spacing.s8)
        .id('historyEmpty')
      } else if (this.wide) {
        Row() {
          this.timeline()
          Divider().vertical(true).color(this.c().outline)
          if (this.current() !== undefined) {
            this.preview(this.current() as NoteVersion)
          } else {
            Text($r('app.string.history_choose'))
              .fontColor(this.c().onSurfaceMuted)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(VerticalAlign.Top)
      } else if (this.current() !== undefined) {
        this.preview(this.current() as NoteVersion)
      } else {
        this.timeline()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .onAreaChange((_old: Area, area: Area) => {
      const wide = Number(area.width) >= WIDE_VP;
      if (wide !== this.wide) {
        this.wide = wide;
        if (wide && this.current() === undefined && this.versions.length > 0) {
          this.select(this.versions[0].id);
        }
      }
    })
    .id('versionHistory')
  }

  @Builder
  timeline() {
    List() {
      ForEach(groupByDay(this.versions), (day: VersionDay) => {
        ListItemGroup({ header: this.dayHeader(day.day) }) {
          ForEach(day.versions, (v: NoteVersion) => {
            ListItem() {
              this.versionRow(v)
            }
          }, (v: NoteVersion) => v.id)
        }
      }, (day: VersionDay) => `${day.day}`)
    }
    .width(this.wide ? 320 : '100%')
    .height('100%')
    .padding(edges(Spacing.s2, Spacing.s2, 0, Spacing.s4))
    .id('historyTimeline')
  }

  @Builder
  dayHeader(day: number) {
    Text(this.dayLabel(day))
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s3, Spacing.s3, Spacing.s4, Spacing.s1))
      .width('100%')
      .backgroundColor(this.c().surface)
  }

  @Builder
  versionRow(v: NoteVersion) {
    Column({ space: 2 }) {
      Row({ space: Spacing.s2 }) {
        Text(fmt(v.timeMs, { hour: '2-digit', minute: '2-digit' } as intl.DateTimeOptions))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(v.id === this.selected ? this.c().onAccentContainer : this.c().onSurface)
        if (v.name !== null) {
          Text(v.name)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onAccentContainer)
            .backgroundColor(this.c().accentContainer)
            .borderRadius(Radius.full)
            .padding(edges(Spacing.s2, Spacing.s2, 2, 2))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      Text(`${this.reasonText(v)} · ${this.deviceText(v)}`)
        .fontSize(TypeSize.caption)
        .fontColor(v.id === this.selected ? this.c().onAccentContainer : this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .justifyContent(FlexAlign.Center)
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(v.id === this.selected ? this.c().accentContainer : this.c().surface)
    .onClick(() => this.select(v.id))
    .id('historyVersion')
  }

  @Builder
  preview(v: NoteVersion) {
    Column() {
      Row({ space: Spacing.s2 }) {
        Column({ space: 2 }) {
          Text(fmt(v.timeMs, {
            weekday: 'long', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit'
          } as intl.DateTimeOptions))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Text(`${this.reasonText(v)} · ${this.deviceText(v)}`)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Button, isOn: this.showsChanges }) {
          Text($r('app.string.history_show_changes'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.showsChanges ? this.c().onAccentContainer : this.c().onSurface)
            .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
        }
        .selectedColor(this.c().accentContainer)
        .backgroundColor(this.c().surfaceSunken)
        .height(Size.hitTarget - 8)
        .onChange((on: boolean) => {
          this.showsChanges = on;
          this.loadPreview();
        })
        .id('historyShowChanges')
        Button($r('app.string.history_name_version'))
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget - 8)
          .onClick(() => {
            this.nameText = v.name ?? '';
            this.naming = true;
          })
          .id('historyName')
        Button($r('app.string.history_restore_version'))
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .height(Size.hitTarget - 8)
          .enabled(v.id !== this.versions[0]?.id || v.reason === 'before-change')
          .onClick(() => this.confirmRestore(v))
          .id('historyRestore')
      }
      .width('100%')
      .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s3))
      if (this.naming) {
        Row({ space: Spacing.s2 }) {
          TextInput({ text: this.nameText, placeholder: $r('app.string.history_name') })
            .layoutWeight(1)
            .onChange((value: string) => {
              this.nameText = value;
            })
            .id('historyNameField')
          Button($r('app.string.history_save'))
            .onClick(() => this.saveName(v))
          Button($r('app.string.history_cancel'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.naming = false;
            })
        }
        .width('100%')
        .padding(edges(Spacing.s6, Spacing.s6, 0, Spacing.s3))
      }
      Divider().color(this.c().outline)
      Scroll() {
        if (this.showsChanges) {
          Text() {
            ForEach(this.changes, (s: DiffSpan, i: number) => {
              if (s.kind === 'added') {
                Span(s.text)
                  .fontColor(this.c().onSurface)
                  .textBackgroundStyle({ color: this.c().successContainer, radius: 2 })
              } else if (s.kind === 'removed') {
                Span(s.text)
                  .fontColor(this.c().onSurfaceMuted)
                  .decoration({ type: TextDecorationType.LineThrough, color: this.c().onSurfaceMuted })
                  .textBackgroundStyle({ color: this.c().dangerContainer, radius: 2 })
              } else {
                Span(s.text).fontColor(this.c().onSurface)
              }
            }, (s: DiffSpan, i: number) => `${this.selected}-${i}`)
          }
          .fontSize(TypeSize.body)
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
          .padding(Spacing.s6)
        } else {
          Text(this.text)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%')
            .padding(Spacing.s6)
        }
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .id('historyPreview')
    }
    .layoutWeight(1)
    .height('100%')
  }

  private dayLabel(day: number): string {
    const today = startOfDay(Date.now());
    if (day === today) {
      return this.str($r('app.string.history_today'));
    }
    if (day >= today - DAY_MS - 3600000 && day < today) {
      return this.str($r('app.string.history_yesterday'));
    }
    const sameYear = new Date(day).getFullYear() === new Date().getFullYear();
    return fmt(day, sameYear ? { weekday: 'long', day: 'numeric', month: 'long' } as intl.DateTimeOptions
      : { day: 'numeric', month: 'long', year: 'numeric' } as intl.DateTimeOptions);
  }

  private reasonText(v: NoteVersion): string {
    switch (v.reason) {
      case 'first':
        return this.str($r('app.string.history_first'));
      case 'before-change':
        return this.str($r('app.string.history_before_change'));
      case 'external':
        return this.str($r('app.string.history_external'));
      case 'restored':
        if (v.restoredFromMs !== null) {
          return this.str($r('app.string.history_restored_from', versionMoment(v.restoredFromMs)));
        }
        return this.str($r('app.string.history_restored'));
      default:
        return this.str($r('app.string.history_edited'));
    }
  }

  private deviceText(v: NoteVersion): string {
    if (v.thisDevice) {
      return this.str($r('app.string.history_this_device'));
    }
    return v.deviceName.length > 0 ? v.deviceName : this.str($r('app.string.history_other_device'));
  }

  private str(res: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(res);
    } catch (e) {
      return '';
    }
  }

  private saveName(v: NoteVersion): void {
    this.naming = false;
    try {
      this.api().nameVersion(this.path, v.id, this.nameText);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'nameVersion failed: %{public}s', errorText(e));
    }
    this.reload();
  }

  private confirmRestore(v: NoteVersion): void {
    promptAction.showDialog({
      title: $r('app.string.history_restore_title'),
      message: $r('app.string.history_restore_text'),
      buttons: [
        { text: $r('app.string.history_cancel'), color: this.c().accent },
        { text: $r('app.string.history_restore'), color: this.c().accent }
      ]
    }).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        this.api().restoreVersion(this.path, v.id);
        this.onRestored(v);
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'restoreVersion failed: %{public}s', errorText(e));
        promptAction.showToast({ message: $r('app.string.toast_failed'), duration: 2000 });
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
