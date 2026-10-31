// SPDX-License-Identifier: GPL-3.0-or-later

import { Peer } from 'libinkstead_ohos.so';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CollabCenter } from './CollabCenter';
import { argbColor, initialsOf, peersOn } from './CollabModel';

/** How many avatars show before "+N". */
const MAX_AVATARS = 4;
const AVATAR_VP = 28;

/** Where another person is in a note, for the line under the avatars. */
class PeerLine {
  id: string;
  name: string;
  line: number;
  color: number;

  constructor(id: string, name: string, line: number, color: number) {
    this.id = id;
    this.name = name;
    this.line = line;
    this.color = color;
  }
}

/** One round avatar: the person's initials on their color. */
@Component
export struct PeerAvatar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop name: string = '';
  @Prop color: number = 0xFF808080;
  @Prop avatarSize: number = AVATAR_VP;

  build() {
    Text(initialsOf(this.name))
      .fontSize(this.avatarSize * 0.4)
      .fontWeight(FontWeights.callout)
      .fontColor(Color.White)
      .textAlign(TextAlign.Center)
      .width(this.avatarSize)
      .height(this.avatarSize)
      .borderRadius(this.avatarSize / 2)
      .backgroundColor(argbColor(this.color))
      .border({ width: 2, color: this.c().surface })
      .accessibilityText(this.name)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * Who else has this note or notebook open (M8, docs/collaboration.md 6.4): a row of avatars at
 * the top of the editor, refreshed on each presence change. With `lineOf`, a Markdown note also
 * says on which line each person's cursor is ("Sara is here, line 12").
 */
@Component
export struct PeerAvatars {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.presenceVersion') @Watch('reload') presenceVersion: number = 0;
  @Prop @Watch('reload') item: string = '';
  /** Line of a UTF-16 offset in the note, or undefined for a notebook. */
  lineOf: ((offset: number) => number) | undefined = undefined;
  @State private peers: Peer[] = [];
  @State private lines: PeerLine[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.peers = peersOn(CollabCenter.peers(), this.item);
    const lineOf = this.lineOf;
    const lines: PeerLine[] = [];
    if (lineOf !== undefined) {
      for (const p of this.peers) {
        if (p.cursor !== null) {
          lines.push(new PeerLine(p.personId, p.name, lineOf(p.cursor.head), p.color));
        }
      }
    }
    this.lines = lines;
  }

  build() {
    if (this.peers.length > 0) {
      Row({ space: Spacing.s2 }) {
        Row({ space: 2 }) {
          ForEach(this.peers.slice(0, MAX_AVATARS), (p: Peer) => {
            PeerAvatar({ name: p.name, color: p.color })
          }, (p: Peer) => `${p.personId}|${p.name}|${p.color}`)
          if (this.peers.length > MAX_AVATARS) {
            Text(`+${this.peers.length - MAX_AVATARS}`)
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurface)
              .textAlign(TextAlign.Center)
              .width(AVATAR_VP)
              .height(AVATAR_VP)
              .borderRadius(AVATAR_VP / 2)
              .backgroundColor(this.c().surfaceSunken)
          }
        }
        if (this.lines.length > 0) {
          Scroll() {
            Row({ space: Spacing.s3 }) {
              ForEach(this.lines, (l: PeerLine) => {
                Row({ space: Spacing.s1 }) {
                  Column()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor(argbColor(l.color))
                  Text($r('app.string.collab_here_line', l.name, l.line))
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().onSurfaceMuted)
                    .maxLines(1)
                }
              }, (l: PeerLine) => `${l.id}|${l.line}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .layoutWeight(1)
        } else {
          Text($r('app.plural.collab_here_count', this.peers.length, this.peers.length))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .layoutWeight(1)
        }
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s1, bottom: Spacing.s1 })
      .id('peerAvatars')
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
