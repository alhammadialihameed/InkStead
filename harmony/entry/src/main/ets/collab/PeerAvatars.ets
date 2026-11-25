// SPDX-License-Identifier: GPL-3.0-or-later

import { AuthorSpan, FollowTarget, Peer } from 'libinkstead_ohos.so';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CollabCenter } from './CollabCenter';
import { argbColor, initialsOf, namesOf, onPeerColor, peersOn } from './CollabModel';
import { inkMenu } from '../design/SheetStyle';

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

/** A person's text in a note, as lines, for the "Show authors" legend. */
class AuthorLines {
  key: string;
  name: string;
  color: number;
  from: number;
  to: number;

  constructor(key: string, name: string, color: number, from: number, to: number) {
    this.key = key;
    this.name = name;
    this.color = color;
    this.from = from;
    this.to = to;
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
      .fontColor(onPeerColor(this.color))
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
  /** Goes up when the note's text was saved or synced, to read the authors again. */
  @Prop @Watch('reloadAuthors') textVersion: number = 0;
  @State private peers: Peer[] = [];
  @State private everyone: Peer[] = [];
  @State private lines: PeerLine[] = [];
  @State private shared: boolean = false;
  @State private target: FollowTarget | null = null;
  @State private followers: Peer[] = [];
  @State private authors: boolean = false;
  @State private authorLines: AuthorLines[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.everyone = CollabCenter.peers();
    this.shared = CollabCenter.isShared();
    this.target = CollabCenter.followTarget();
    this.followers = CollabCenter.followers();
    const authors = CollabCenter.showAuthors();
    if (authors !== this.authors) {
      this.authors = authors;
      this.reloadAuthors();
    }
    this.peers = peersOn(this.everyone, this.item);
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

  /** Who wrote which lines of a note ("Show authors"; the editor can't color its text yet). */
  reloadAuthors(): void {
    const lineOf = this.lineOf;
    if (!this.authors || lineOf === undefined) {
      this.authorLines = [];
      return;
    }
    const out: AuthorLines[] = [];
    CollabCenter.textAuthors(this.item).forEach((a: AuthorSpan, i: number) => {
      const from = lineOf(a.start);
      const to = lineOf(Math.max(a.start, a.end - 1));
      const last = out.length > 0 ? out[out.length - 1] : undefined;
      if (last !== undefined && last.name === a.name && last.color === a.color && from <= last.to + 1) {
        last.to = Math.max(last.to, to);
      } else {
        out.push(new AuthorLines(`${i}|${a.personId}`, a.name, a.color, from, to));
      }
    });
    this.authorLines = out;
  }

  @Builder
  peopleMenu() {
    Menu() {
      ForEach(this.everyone, (p: Peer) => {
        MenuItem({ content: $r('app.string.collab_follow', p.name) })
          .enabled(this.target?.personId !== p.personId)
          .onClick(() => {
            CollabCenter.follow(p.personId);
            this.reload();
          })
          .id(`follow.${p.name}`)
      }, (p: Peer) => p.personId)
      if (this.target !== null) {
        MenuItem({ content: $r('app.string.collab_stop_following') })
          .onClick(() => {
            CollabCenter.unfollow();
            this.reload();
          })
      }
      MenuItem({ content: $r('app.string.collab_show_authors') })
        .selected(this.authors)
        .selectIcon(true)
        .onClick(() => {
          CollabCenter.setShowAuthors(!this.authors);
          this.reload();
        })
        .id('showAuthors')
    }
  }

  build() {
    Column() {
      if (this.shared) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.collab_people_menu'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .padding({ left: Spacing.s2, right: Spacing.s2, top: Spacing.s1, bottom: Spacing.s1 })
            .bindMenu(this.peopleMenu(), inkMenu())
            .id('collabBar')
          if (this.target !== null) {
            Text($r('app.string.collab_following', this.target.name))
              .fontSize(TypeSize.footnote)
              .fontColor(onPeerColor(this.target.color))
              .padding({ left: Spacing.s3, right: Spacing.s3, top: 2, bottom: 2 })
              .borderRadius(12)
              .backgroundColor(argbColor(this.target.color))
              .onClick(() => {
                CollabCenter.unfollow();
                this.reload();
              })
              .id('following')
          } else if (this.followers.length > 0) {
            Text($r('app.string.collab_followers', namesOf(this.followers)))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .maxLines(1)
              .id('followers')
          }
          if (this.authorLines.length > 0) {
            Scroll() {
              Row({ space: Spacing.s3 }) {
                ForEach(this.authorLines, (a: AuthorLines) => {
                  Row({ space: Spacing.s1 }) {
                    Column()
                      .width(8)
                      .height(8)
                      .borderRadius(4)
                      .backgroundColor(argbColor(a.color))
                    Text($r('app.string.collab_author_lines', a.name, a.from, a.to))
                      .fontSize(TypeSize.footnote)
                      .fontColor(this.c().onSurfaceMuted)
                      .maxLines(1)
                  }
                }, (a: AuthorLines) => `${a.key}|${a.from}|${a.to}`)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .layoutWeight(1)
            .id('authorLines')
          }
        }
        .width('100%')
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s1 })
      }
      this.avatarRow()
    }
  }

  @Builder
  avatarRow() {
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
