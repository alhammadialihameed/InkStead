// SPDX-License-Identifier: GPL-3.0-or-later

import { ImportReport } from 'libinkstead_ohos.so';
import { ImportFinding } from '../core/ExchangeBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, TypeSize } from '../design/Tokens';

// The words of the core's import findings, for the import sheet's report (flow 1, Report A2),
// and the progress card of an export.

/** The line under a finding's title; some depend on where the import came from. */
export function findingDetail(f: ImportFinding, report: ImportReport): Resource {
  switch (f.id) {
    case 'links':
      return $r('app.string.ex_finding_links_detail');
    case 'unsafe':
      return $r('app.string.ex_finding_unsafe_detail');
    case 'encrypted':
      // A OneNote section is unlocked in OneNote, not unzipped.
      return report.source === 'onenote' ? $r('app.string.ex_finding_encrypted_onenote_detail')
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
      return $r('app.string.ex_finding_plugins_detail', report.plugins.join(', '));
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
