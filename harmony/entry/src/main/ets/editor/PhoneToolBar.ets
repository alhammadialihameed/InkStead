// SPDX-License-Identifier: GPL-3.0-or-later

import { Breakpoints } from '../common/Breakpoints';
import { colorLabel } from '../common/Accessibility';
import { DisplaySettings } from '../common/DisplaySettings';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Radius, Size, Spacing, ThemeColors } from '../design/Tokens';
import { CanvasIcons } from '../canvas/CanvasIcons';
import { coreColor, INK_BLACK_CORE, rgbPart } from './InkGeometry';
import { CLASSIC_PENS, isPenTool, PEN_TOOLS, toolIcon, toolLabel, TRAY_COLORS, TRAY_TOOLS } from './PenState';
import { hasTrayObject } from './TrayObject';
import { InkPenSwatch, InkToolButton, InkTrayColorWheel, InkTrayPen, InkTrayPenSlot } from 'inkdesign';

/** The tools in the fan: six, then More tools (e2-phone-write, as on the iPhone's fan). */
const FAN_TOOLS: number = 6;

/**
 * How many of the three quick colours fit beside the pen, More colours, More tools and Draw with
 * finger; `item` is 48 vp, or 56 in e-ink. Pure.
 */
export function phoneBarColors(room: number, colorCount: number, item: number = Size.hitTarget): number {
  const fixed = 4;
  const fits = Math.floor((room - 2 * Spacing.s2) / item) - fixed;
  return Math.max(0, Math.min(colorCount, fits));
}

/**
 * The phone's tool bar (flow 2 `e2-phone-write`, HarmonyOS phone and folded foldable): the tool in
 * hand ("Ballpoint pen, hold for tools"; a tap or a hold opens the fan of tools), Black, Blue, Red,
 * More colours (the pen box), More tools and Draw with finger. A phone never shows the many-pen
 * tray; where the width is short, the quick colours leave first (every control stays 48 vp).
 */
@Component
export struct PhoneToolBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.toolbar') @Watch('reportHidden') toolbarJson: string = '';
  /** E-ink keeps the glyphs (pen.md T8), 56 vp controls, no shadow and a 2 vp edge. */
  @StorageProp('inkstead.eink') eink: boolean = false;
  @Prop tool: string = 'ballpoint';
  /** Color of each pen, in PEN_TOOLS order, "#RRGGBBAA". */
  @Prop penColors: string[] = [];
  @Prop @Watch('reportHidden') canvasTools: boolean = false;
  @Prop fingerOn: boolean = false;
  /** The width the bar may take, vp; 0 = no limit. */
  @Prop room: number = 0;
  @State fanOpen: boolean = false;
  onPick: (tool: string) => void = () => {
  };
  onColor: (color: string) => void = () => {
  };
  onTools: () => void = () => {
  };
  onOpenPenBox: () => void = () => {
  };
  onFinger: () => void = () => {
  };
  /** The tools past the fan's six: More tools shows them. */
  onHidden: (tools: string[]) => void = () => {
  };

  aboutToAppear(): void {
    this.reportHidden();
  }

  private reportHidden(): void {
    this.onHidden(this.phoneTools().slice(FAN_TOOLS));
  }

  build() {
    Row() {
      // The tool in hand: a tap or a hold opens the fan.
      Column() {
        this.toolSlot(this.tool, () => {
          this.fanOpen = !this.fanOpen;
        }, 'phoneToolPen')
      }
      .gesture(LongPressGesture().onAction(() => {
        this.fanOpen = true;
      }))
      .accessibilityText(this.penName())
      .bindPopup(this.fanOpen, {
        builder: this.fan(),
        placement: Placement.Top,
        popupColor: this.c().surfaceRaised,
        onStateChange: (e) => {
          if (!e.isVisible) {
            this.fanOpen = false;
          }
        }
      })
      ForEach(TRAY_COLORS.slice(0, phoneBarColors(this.room, TRAY_COLORS.length,
        this.eink ? Size.hitTargetEink : Size.hitTarget)), (color: string) => {
        InkPenSwatch({
          color: rgbPart(color),
          label: colorLabel(getContext(this), color),
          selected: isPenTool(this.tool) && rgbPart(this.colorOf(this.tool)) === rgbPart(color),
          onChoose: () => this.onColor(coreColor(color))
        })
      }, (color: string) => color)
      // More colours: the pen box with every colour and the pen's settings.
      InkTrayColorWheel({
        label: $r('app.string.pen_box'),
        controlId: 'tool-penBox',
        onTap: () => this.onOpenPenBox()
      })
      if (this.canvasTools) {
        InkToolButton({
          icon: toolIcon('tools'),
          label: toolLabel('tools'),
          selected: this.phoneTools().indexOf(this.tool) < 0,
          controlId: 'tool-tools',
          onTap: () => this.onTools()
        })
      }
      InkToolButton({
        icon: CanvasIcons.fingerDraw,
        label: $r('app.string.settings_draw_finger'),
        on: this.fingerOn,
        controlId: 'fingerDrawing',
        onTap: () => this.onFinger()
      })
    }
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .alignItems(VerticalAlign.Center)
    .borderRadius(Radius.full)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: this.eink ? 2 : 1, color: this.c().outline }) // outline-ok: the bar's container
    .shadow(this.eink ? { radius: 0 } : ShadowStyle.OUTER_DEFAULT_SM)
    .id('phoneToolBar')
  }

  /** The fan: six tools and More tools, above the pen. */
  @Builder
  fan() {
    Row({ space: Spacing.s1 }) {
      ForEach(this.phoneTools().slice(0, FAN_TOOLS), (t: string) => {
        this.toolSlot(t, () => {
          this.fanOpen = false;
          this.onPick(t);
        }, `phoneFan-${t}`)
      }, (t: string) => t)
      if (this.canvasTools) {
        InkToolButton({
          icon: toolIcon('tools'),
          label: toolLabel('tools'),
          controlId: 'phoneFan-tools',
          onTap: () => {
            this.fanOpen = false;
            this.onTools();
          }
        })
      }
    }
    .padding(Spacing.s2)
    .id('phoneToolFan')
  }

  /** A tool as the tray draws it: the pen object where it has one, else its icon. */
  @Builder
  toolSlot(tool: string, action: () => void, id: string) {
    if (hasTrayObject(tool) && !this.eink) {
      InkTrayPenSlot({
        label: toolLabel(tool),
        inkName: isPenTool(tool) ? colorLabel(getContext(this), this.colorOf(tool)) : '',
        selected: this.tool === tool,
        slotWidth: Size.hitTarget,
        slotHeight: Size.hitTarget + 8,
        controlId: id,
        onTap: action
      }) {
        InkTrayPen({ tool: tool, ink: isPenTool(tool) ? rgbPart(this.colorOf(tool)) : this.c().accent })
      }
    } else {
      InkToolButton({
        icon: toolIcon(tool),
        label: toolLabel(tool),
        selected: this.tool === tool,
        controlId: id,
        onTap: action
      })
    }
  }

  /** This device's tools, the phone's first seven, as the tray takes them (M9). */
  private phoneTools(): string[] {
    const tools = Breakpoints.trayTools(DisplaySettings.parseToolbar(this.toolbarJson).tools, true);
    if (!this.canvasTools) {
      const basic = tools.filter((t: string) => CLASSIC_PENS.indexOf(t) >= 0 || t === 'eraser' || t === 'lasso');
      return basic.length > 0 ? basic : TRAY_TOOLS.filter((t: string) => t !== 'art');
    }
    return tools;
  }

  /** "Ballpoint pen, hold for tools". */
  private penName(): string {
    const ctx = getContext(this);
    return ctx.resourceManager.getStringByNameSync('phone_pen_hold',
      ctx.resourceManager.getStringSync(toolLabel(this.tool).id));
  }

  private colorOf(tool: string): string {
    const i = PEN_TOOLS.indexOf(tool);
    return i >= 0 && i < this.penColors.length ? this.penColors[i] : INK_BLACK_CORE;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
