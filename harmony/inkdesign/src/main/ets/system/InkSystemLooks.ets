// SPDX-License-Identifier: GPL-3.0-or-later

import {
  ControlCenterControlTokens,
  LiveActivityTokens,
  WidgetTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 10, System surfaces: the colors of each element, straight from its element tokens. The components
// pick from these.

/** The colors of Widget (design/elements/widget.json), one per element token. Pure, for the tests. */
export class InkWidgetLook {
  fill: string = '';
  title: string = '';
  icon: string = '';
  text: string = '';
  meta: string = '';
  taskMark: string = '';
  overdue: string = '';
  button: string = '';
  buttonLabel: string = '';
  button2: string = '';
  button2Edge: string = '';
  button2Label: string = '';
  accessory: string = '';
  accessoryContent: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkWidgetLook {
    const look = new InkWidgetLook();
    look.fill = WidgetTokens.fill(c);
    look.title = WidgetTokens.title(c);
    look.icon = WidgetTokens.icon(c);
    look.text = WidgetTokens.text(c);
    look.meta = WidgetTokens.meta(c);
    look.taskMark = WidgetTokens.taskMark(c);
    look.overdue = WidgetTokens.overdue(c);
    look.button = WidgetTokens.button(c);
    look.buttonLabel = WidgetTokens.buttonLabel(c);
    look.button2 = WidgetTokens.button2(c);
    look.button2Edge = WidgetTokens.button2Edge(c);
    look.button2Label = WidgetTokens.button2Label(c);
    look.accessory = WidgetTokens.accessory(c);
    look.accessoryContent = WidgetTokens.accessoryContent(c);
    look.focus = WidgetTokens.focus(c);
    return look;
  }
}

/** The colors of Live Activity (design/elements/live-activity.json), one per element token. Pure, for the tests. */
export class InkLiveActivityLook {
  fill: string = '';
  icon: string = '';
  title: string = '';
  text: string = '';
  time: string = '';
  recording: string = '';
  track: string = '';
  progress: string = '';
  button: string = '';
  buttonEdge: string = '';
  buttonLabel: string = '';
  action: string = '';
  focus: string = '';
  island: string = '';
  islandText: string = '';

  static of(c: ThemeColors): InkLiveActivityLook {
    const look = new InkLiveActivityLook();
    look.fill = LiveActivityTokens.fill(c);
    look.icon = LiveActivityTokens.icon(c);
    look.title = LiveActivityTokens.title(c);
    look.text = LiveActivityTokens.text(c);
    look.time = LiveActivityTokens.time(c);
    look.recording = LiveActivityTokens.recording(c);
    look.track = LiveActivityTokens.track(c);
    look.progress = LiveActivityTokens.progress(c);
    look.button = LiveActivityTokens.button(c);
    look.buttonEdge = LiveActivityTokens.buttonEdge(c);
    look.buttonLabel = LiveActivityTokens.buttonLabel(c);
    look.action = LiveActivityTokens.action(c);
    look.focus = LiveActivityTokens.focus(c);
    look.island = LiveActivityTokens.island(c);
    look.islandText = LiveActivityTokens.islandText(c);
    return look;
  }
}

/** The colors of Control Center control (design/elements/control-center-control.json), one per element token. Pure, for the tests. */
export class InkControlCenterControlLook {
  tile: string = '';
  symbol: string = '';
  title: string = '';
  subtitle: string = '';
  active: string = '';
  activeLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkControlCenterControlLook {
    const look = new InkControlCenterControlLook();
    look.tile = ControlCenterControlTokens.tile(c);
    look.symbol = ControlCenterControlTokens.symbol(c);
    look.title = ControlCenterControlTokens.title(c);
    look.subtitle = ControlCenterControlTokens.subtitle(c);
    look.active = ControlCenterControlTokens.active(c);
    look.activeLabel = ControlCenterControlTokens.activeLabel(c);
    look.focus = ControlCenterControlTokens.focus(c);
    return look;
  }
}
