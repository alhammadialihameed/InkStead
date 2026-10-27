// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * The quick capture card (ORG-14): Write opens a new notebook page for the pen, Type a new note,
 * Today the daily note (MD-12). New items go to Inbox; the app does the work.
 */
@Entry
@Component
struct CaptureCard {
  build() {
    Column({ space: 8 }) {
      Text($r('app.string.kn_card_title'))
        .fontSize(13)
        .fontWeight(600)
        .fontColor('#4B5B5D')
        .width('100%')
      Row({ space: 8 }) {
        this.captureButton($r('app.string.kn_card_write'), '✎', 'notebook', true)
        this.captureButton($r('app.string.kn_card_type'), 'T', 'note', false)
        this.captureButton($r('app.string.kn_card_today'), '☀', 'daily', false)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
  }

  /** One button of the card: the router action opens the app with the capture in its parameters. */
  @Builder
  captureButton(label: Resource, glyph: string, capture: string, primary: boolean) {
    Column({ space: 4 }) {
      Text(glyph)
        .fontSize(22)
        .fontColor(primary ? '#FFFFFF' : '#00687A')
      Text(label)
        .fontSize(12)
        .fontWeight(500)
        .fontColor(primary ? '#FFFFFF' : '#152022')
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .backgroundColor(primary ? '#00687A' : '#E9EEEE')
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { capture: capture, via: 'widget' }
      });
    })
  }
}
