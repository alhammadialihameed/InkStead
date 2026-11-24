// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import BuildProfile from 'BuildProfile';
import { CrashReportSummary } from 'libinkstead_ohos.so';
import { inkSheet } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { CrashCenter } from './CrashCenter';
import { CRASH_SETTINGS, CrashSettingValue, CrashTarget, promptAnswer, targetValid } from './CrashModel';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkCheckbox, InkGallery, InkTextField } from 'inkdesign';

function settingText(s: CrashSettingValue): Resource {
  if (s === 'never') {
    return $r('app.string.crash_setting_never');
  }
  if (s === 'always') {
    return $r('app.string.crash_setting_always');
  }
  return $r('app.string.crash_setting_ask');
}

function targetText(kind: string): Resource {
  if (kind === 'email') {
    return $r('app.string.crash_dest_email');
  }
  if (kind === 'custom') {
    return $r('app.string.crash_dest_custom');
  }
  return $r('app.string.crash_dest_inkstead');
}

const KINDS: string[] = ['inkstead', 'email', 'custom'];

/** Sends every waiting report: to the server, or into the mail app. */
async function sendAll(context: common.UIAbilityContext): Promise<void> {
  if (CrashCenter.target().kind === 'email') {
    const mail = CrashCenter.email();
    if (mail === undefined) {
      return;
    }
    try {
      await context.openLink(mail.mailtoUrl);
      // The mail app has it now; whether it goes out is the person's call.
      CrashCenter.deleteAll();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'crash reports: no mail app');
    }
    return;
  }
  const ok = await CrashCenter.sendAll();
  let message: Resource = $r('app.string.crash_sent');
  if (!ok) {
    message = CrashCenter.target().kind === 'inkstead' && !CrashCenter.hasBuiltInServer() ?
      $r('app.string.crash_no_server') : $r('app.string.crash_send_failed');
  }
  try {
    promptAction.showToast({ message: message, duration: Motion.toastHold });
  } catch (e) {
    // No window to show it in.
  }
}

/** A report as text, exactly what would be sent: English technical text, left to right. */
@Component
export struct CrashReportText {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  text: string = '';

  build() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.crash_view_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(inkColors(this.colorMode).onSurfaceMuted)
      Scroll() {
        Text(this.text)
          .fontSize(TypeSize.caption)
          .fontFamily('monospace')
          .fontColor(inkColors(this.colorMode).onSurface)
          .copyOption(CopyOptions.LocalDevice)
          .direction(Direction.Ltr)
          .textAlign(TextAlign.Start)
          .id('crashReportText')
      }
      .scrollable(ScrollDirection.Vertical)
      .layoutWeight(1)
      .width('100%')
      .direction(Direction.Ltr)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * The prompt on the next launch (PLT-14): "Inkstead quit unexpectedly last time…" with View,
 * Send, Not now and "Always send from now on". In safe mode it says so too.
 */
@Component
export struct CrashPromptPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State always: boolean = false;
  @State viewing: string = '';
  @State reports: CrashReportSummary[] = [];
  onDone: () => void = () => {
  };

  aboutToAppear(): void {
    this.reports = CrashCenter.list();
  }

  build() {
    Column({ space: Spacing.s4 }) {
      Text($r('app.string.crash_prompt_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      if (this.viewing.length > 0) {
        CrashReportText({ text: this.viewing }).layoutWeight(1)
        InkButton({
          label: $r('app.string.crash_close'),
          variant: InkButtonVariant.PRIMARY,
          onTap: () => {
            this.viewing = '';
          }
        })
      } else {
        if (CrashCenter.safeModeShown) {
          Text($r('app.string.crash_prompt_safe_mode'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
        }
        if (this.reports.length > 0) {
          Text($r('app.string.crash_prompt_body'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
          Text($r('app.string.crash_prompt_privacy'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
          Row({ space: Spacing.s2 }) {
            InkCheckbox({
              isOn: this.always,
              label: $r('app.string.crash_always'),
              controlId: 'crashAlways',
              onToggle: (on: boolean) => {
                this.always = on;
              }
            })
            Text($r('app.string.crash_always'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
          }
          .constraintSize({ minHeight: Size.hitTarget })
          Row({ space: Spacing.s2 }) {
            InkButton({
              label: $r('app.string.crash_view'),
              variant: InkButtonVariant.SECONDARY,
              controlId: 'crashView',
              onTap: () => {
                this.viewing = this.reports.map((r: CrashReportSummary) => CrashCenter.view(r.id)).join('\n\n');
              }
            })
            InkButton({
              label: $r('app.string.crash_not_now'),
              variant: InkButtonVariant.SECONDARY,
              controlId: 'crashNotNow',
              onTap: () => this.onDone()
            })
            InkButton({
              label: $r('app.string.crash_send'),
              variant: InkButtonVariant.PRIMARY,
              controlId: 'crashSend',
              onTap: () => {
                const answer = promptAnswer(CrashCenter.setting(), true, this.always);
                CrashCenter.setSetting(answer.setting);
                const context = getContext(this) as common.UIAbilityContext;
                this.onDone();
                sendAll(context);
              }
            })
          }
        } else {
          InkButton({
            label: $r('app.string.crash_close'),
            variant: InkButtonVariant.PRIMARY,
            onTap: () => this.onDone()
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s6)
    .alignItems(HorizontalAlign.Start)
    .id('crashPrompt')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Settings › Privacy: whether and where reports go, and the reports kept on this device. */
@Component
export struct CrashSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State setting: CrashSettingValue = 'ask';
  @State target: CrashTarget = new CrashTarget('inkstead', '');
  @State reports: CrashReportSummary[] = [];
  @State viewing: string = '';
  @State showReport: boolean = false;
  /** Developer builds: the design system's component gallery (Phase 3). */
  @State showGallery: boolean = false;

  aboutToAppear(): void {
    this.setting = CrashCenter.setting();
    this.target = CrashCenter.target();
    this.reports = CrashCenter.list();
  }

  build() {
    Column() {
      SettingsSectionHeader({ title: $r('app.string.crash_settings') })
      Column() {
        Text($r('app.string.crash_settings_body'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        ForEach(CRASH_SETTINGS, (s: CrashSettingValue) => {
          this.choice(settingText(s), this.setting === s, `crashSetting:${s}`, () => {
            this.setting = s;
            CrashCenter.setSetting(s);
          })
        }, (s: CrashSettingValue) => `${s}:${this.setting}`)
        Divider().color(this.c().outline)
        Text($r('app.string.crash_destination'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
        ForEach(KINDS, (kind: string) => {
          this.choice(targetText(kind), this.target.kind === kind, `crashTarget:${kind}`, () => {
            this.target = new CrashTarget(kind, kind === this.target.kind ? this.target.address : '');
            CrashCenter.setTarget(this.target);
          })
        }, (kind: string) => `${kind}:${this.target.kind}`)
        if (this.target.kind !== 'inkstead') {
          InkTextField({
            value: this.target.address,
            placeholder: this.target.kind === 'email' ? $r('app.string.crash_email_hint') : $r('app.string.crash_dsn_hint'),
            inputType: this.target.kind === 'email' ? InputType.Email : InputType.URL,
            ltr: true,
            controlId: 'crashAddress',
            editMenu: aiTextMenu(),
            onValue: (value: string) => {
              const next = new CrashTarget(this.target.kind, value);
              this.target = next;
              if (targetValid(next)) {
                CrashCenter.setTarget(next);
              }
            }
          })
            .margin({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
          if (!targetValid(this.target)) {
            Text($r('app.string.crash_invalid'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().danger)
              .padding({ left: Spacing.s4, right: Spacing.s4 })
          }
        }
        Divider().color(this.c().outline)
        Text($r('app.string.crash_saved_reports'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
        if (this.reports.length === 0) {
          Text($r('app.string.crash_none'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurfaceMuted)
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        }
        ForEach(this.reports, (r: CrashReportSummary) => {
          Row({ space: Spacing.s2 }) {
            Text(`⁦${r.title}⁩`)
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurface)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            InkButton({
              label: $r('app.string.crash_delete'),
              variant: InkButtonVariant.QUIET,
              onTap: () => {
                CrashCenter.delete(r.id);
                this.reports = CrashCenter.list();
              }
            })
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding({ left: Spacing.s4, right: Spacing.s2 })
          .onClick(() => {
            this.viewing = CrashCenter.view(r.id);
            this.showReport = true;
          })
          .id('crashReport')
        }, (r: CrashReportSummary) => r.id)
        if (this.reports.length > 0) {
          Row({ space: Spacing.s2 }) {
            InkButton({
              label: $r('app.string.crash_send'),
              variant: InkButtonVariant.QUIET,
              onTap: () => {
                sendAll(getContext(this) as common.UIAbilityContext).then(() => {
                  this.reports = CrashCenter.list();
                });
              }
            })
            InkButton({
              label: $r('app.string.crash_delete_all'),
              variant: InkButtonVariant.QUIET,
              controlId: 'crashDeleteAll',
              onTap: () => {
                CrashCenter.deleteAll();
                this.reports = [];
              }
            })
          }
          .padding({ left: Spacing.s2, right: Spacing.s2 })
        }
        // Developer builds: a deliberate crash, to see the report and the prompt.
        if (BuildProfile.DEBUG) {
          Divider().color(this.c().outline)
          Row({ space: Spacing.s2 }) {
            InkButton({
              label: $r('app.string.crash_test_arkts'),
              variant: InkButtonVariant.QUIET,
              controlId: 'crashTestArkts',
              onTap: () => {
                throw new Error('deliberate test crash');
              }
            })
            if (CrashCenter.available()) {
              InkButton({
                label: $r('app.string.crash_test_rust'),
                variant: InkButtonVariant.QUIET,
                controlId: 'crashTestRust',
                onTap: () => CrashCenter.testPanic()
              })
            }
            InkButton({
              label: $r('app.string.design_gallery'),
              variant: InkButtonVariant.QUIET,
              onTap: () => {
                this.showGallery = true;
              }
            })
              .id('designGallery')
          }
          .padding({ left: Spacing.s2, right: Spacing.s2 })
          .bindContentCover($$this.showGallery, this.galleryCover(), { modalTransition: ModalTransition.DEFAULT })
        }
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .id('crashSettings')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .bindSheet($$this.showReport, this.reportSheet(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.showReport = false;
      }
    }))
  }

  @Builder
  galleryCover() {
    Column() {
      if (this.showGallery) {
        InkGallery({
          onClose: () => {
            this.showGallery = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  @Builder
  reportSheet() {
    Column() {
      if (this.showReport) {
        CrashReportText({ text: this.viewing })
      }
    }
    .padding(Spacing.s4)
    .width('100%')
    .height('100%')
  }

  @Builder
  choice(label: Resource, selected: boolean, id: string, onPick: () => void) {
    Row({ space: Spacing.s3 }) {
      Radio({ value: id, group: id.split(':')[0] })
        .checked(selected)
        .onChange((on: boolean) => {
          if (on) {
            onPick();
          }
        })
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4 })
    .onClick(() => onPick())
    .id(id)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
