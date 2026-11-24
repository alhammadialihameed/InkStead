// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * The quick capture card (ORG-14): Write opens a new notebook page for the pen, Type a new note,
 * Today the daily note (MD-12). New items go to Inbox; the app does the work. Widget (group 10): the
 * colors are the widget's element tokens as color resources, light and dark (resources/dark).
 */
@Entry
@Component
struct CaptureCard {
  build() {
    Column({ space: 8 }) {
      Text($r('app.string.kn_card_title'))
        .fontSize(13)
        .fontWeight(600)
        .fontColor($r('app.color.widget_title'))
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
    .backgroundColor($r('app.color.widget_fill'))
  }

  /** One button of the card: the router action opens the app with the capture in its parameters. */
  @Builder
  captureButton(label: Resource, glyph: string, capture: string, primary: boolean) {
    Column({ space: 4 }) {
      Text(glyph)
        .fontSize(22)
        .fontColor(primary ? $r('app.color.widget_button_label') : $r('app.color.widget_icon'))
      Text(label)
        .fontSize(12)
        .fontWeight(500)
        .fontColor(primary ? $r('app.color.widget_button_label') : $r('app.color.widget_button_2_label'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .backgroundColor(primary ? $r('app.color.widget_button') : $r('app.color.widget_button_2'))
    .border(primary ? { width: 0 } : { width: 1, color: $r('app.color.widget_button_2_edge') })
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { capture: capture, via: 'widget' }
      });
    })
  }
}
