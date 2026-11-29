// SPDX-License-Identifier: GPL-3.0-or-later

import { InkGlyphs } from './feedback/InkGlyphs';

/** The design's icons that are drawn filled (design/icons, fill on the path): play (#650). */
const FILLED_PATHS: string[] = [InkGlyphs.play];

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
      .fill(this.fill())
      .stroke(this.color)
      .strokeWidth(1.75 * this.iconSize / 24)
      .strokeLineCap(LineCapStyle.Round)
      .strokeLineJoin(LineJoinStyle.Round)
      .scale({ x: this.directional && this.layoutRtl ? -1 : 1, y: 1 })
      // Decorative: the button around it carries the label (UI-20).
      .accessibilityLevel('no')
  }

  /** The fill: the screen's, or the stroke color for an icon the design draws filled. */
  private fill(): ResourceColor {
    if (this.fillColor.length > 0) {
      return this.fillColor;
    }
    return FILLED_PATHS.indexOf(this.path) >= 0 ? this.color : Color.Transparent;
  }

  private scaledCommands(): string {
    const k = vp2px(this.iconSize) / 24;
    // IconPaths separates every command letter and number with one space. After an arc (A), the
    // 3rd to 5th numbers are its rotation and two flags, not lengths: they stay as they are.
    const tokens = this.path.split(' ');
    const out: Array<string> = [];
    let arcAt = -1;
    for (const token of tokens) {
      if (Number.isNaN(Number(token))) {
        arcAt = token === 'A' || token === 'a' ? 0 : -1;
        out.push(token);
        continue;
      }
      out.push(arcAt >= 2 && arcAt <= 4 ? token : (Number(token) * k).toFixed(2));
      if (arcAt >= 0) {
        arcAt = (arcAt + 1) % 7;
      }
    }
    return out.join(' ');
  }

}
