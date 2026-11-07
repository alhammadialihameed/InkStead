// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * One of the line icons in IconPaths, drawn as a stroked path so it takes any token color.
 * Path commands are in px, so the 24-unit icon grid is scaled to the requested vp size.
 * Icons with a direction (back, chevrons) pass `directional` and are flipped in right-to-left
 * layouts (UI-08); icons without a direction never flip.
 */
@Component
export struct InkIcon {
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @Prop path: string = '';
  @Prop color: string = '#000000';
  @Prop iconSize: number = 24;
  @Prop directional: boolean = false;
  /** Fills the shape too (a star that is on); empty for none. */
  @Prop fillColor: string = '';

  build() {
    Path()
      .width(this.iconSize)
      .height(this.iconSize)
      .commands(this.scaledCommands())
      .fill(this.fillColor.length > 0 ? this.fillColor : Color.Transparent)
      .stroke(this.color)
      .strokeWidth(1.75 * this.iconSize / 24)
      .strokeLineCap(LineCapStyle.Round)
      .strokeLineJoin(LineJoinStyle.Round)
      .scale({ x: this.directional && this.layoutRtl ? -1 : 1, y: 1 })
      // Decorative: the button around it carries the label (UI-20).
      .accessibilityLevel('no')
  }

  private scaledCommands(): string {
    const k = vp2px(this.iconSize) / 24;
    // IconPaths separates every command letter and number with one space.
    return this.path.split(' ')
      .map((token: string) => Number.isNaN(Number(token)) ? token : (Number(token) * k).toFixed(2))
      .join(' ');
  }
}
