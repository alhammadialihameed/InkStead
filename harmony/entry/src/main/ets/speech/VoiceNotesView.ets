// SPDX-License-Identifier: GPL-3.0-or-later

import { WaitingForModel } from './TranscriptView';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { InkLibrary, TranscriptInfo, VoiceConversation, VoiceMessage } from 'libinkstead_ohos.so';
import { peaksLoader } from '../audio/AudioDecoder';
import { VOICE_BARS, WaveformCache } from '../audio/AudioDecodeModel';
import { mmss } from '../audio/AudioModel';
import { AudioPlayer } from '../audio/AudioPlayer';
import { AppSettings } from '../common/AppSettings';
import { edges } from '../common/Format';
import { CanvasIcons } from '../canvas/CanvasIcons';
import { InkIcon } from '../components/InkIcon';
import { appLibrary, errorText, libraryRootPath } from '../core/CoreBridge';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { hasSpeech, SpeechCenter, SpeechPrefs } from './SpeechCenter';
import { cleanSpeechError, DayGroup, groupByDay, INBOX_PATH, isRtl, positionAt, pressOf, TAP_MS, WordRef } from './SpeechModel';
import { VoiceRecorder } from './VoiceRecorder';
import { inkContextMenu, inkDialog, inkSheet } from '../design/SheetStyle';
import { Breakpoints } from '../common/Breakpoints';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkPlayButton, InkTextField, InkToolbarButton } from 'inkdesign';

// Voice notes (AUD-07): the conversations of Voice notes/ as a chat of voice, text and photo
// messages. The sidebar place on tablets and the Voice tab on phones.

/** About three lines of live text on a tablet. */
const LIVE_CHARS = 240;

/** One word of a transcript as the view shows it. */
class ShownWord {
  key: string;
  text: string;
  atMs: number;
  low: boolean;
  here: boolean;

  constructor(key: string, text: string, atMs: number, low: boolean, here: boolean) {
    this.key = key;
    this.text = text;
    this.atMs = atMs;
    this.low = low;
    this.here = here;
  }
}

@Component
export struct VoiceNotesView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.speechVersion') @Watch('reload') speechVersion: number = 0;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;

  @State conversations: VoiceConversation[] = [];
  @State current: string = INBOX_PATH;
  @State days: DayGroup[] = [];
  @State count: number = 0;
  @State input: string = '';
  @State recording: boolean = false;
  @State locked: boolean = false;
  @State elapsedMs: number = 0;
  @State level: number = 0;
  @State liveStable: string = '';
  @State liveTentative: string = '';
  @State liveOn: boolean = false;
  @State livePaused: boolean = false;
  @State playingId: string = '';
  @State playing: boolean = false;
  @State positionMs: number = 0;
  @State transcript: TranscriptInfo | null = null;
  @State available: boolean = true;
  @State editing: string = '';
  @State editText: string = '';
  @State waveVersion: number = 0;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /** Flow 5 R15 (Ali 2026-11-27): on a phone, a message's player, text and actions in one sheet. */
  @State sheetOpen: boolean = false;
  @State sheetMsg: VoiceMessage | null = null;

  private lib: InkLibrary | undefined = undefined;
  private recorder: VoiceRecorder | undefined = undefined;
  private player: AudioPlayer = new AudioPlayer();
  private downX: number = 0;
  private downY: number = 0;
  private downAt: number = 0;
  private holding: boolean = false;
  private scroller: Scroller = new Scroller();
  private waves: WaveformCache = new WaveformCache(peaksLoader(), VOICE_BARS);

  aboutToAppear(): void {
    const lib = appLibrary(getContext(this));
    this.lib = lib;
    this.available = hasSpeech(lib);
    if (!this.available) {
      return;
    }
    const recorder = new VoiceRecorder(lib, getContext(this).filesDir);
    recorder.onState = () => {
      this.recording = recorder.isRecording();
      this.locked = recorder.locked;
      this.elapsedMs = recorder.elapsedMs;
      this.level = recorder.level;
      const live = recorder.live;
      this.liveOn = live !== null;
      // The last lines: older text drops off the start.
      const stable = live === null ? '' : live.stable;
      const room = Math.max(0, LIVE_CHARS - (live === null ? 0 : live.tentative.length));
      this.liveStable = stable.length > room ? stable.substring(stable.length - room) : stable;
      this.liveTentative = live === null ? '' : live.tentative;
      this.livePaused = live !== null && live.paused;
    };
    this.recorder = recorder;
    this.waves.onLoaded = () => {
      this.waveVersion++;
    };
    this.player.onState = () => {
      this.playing = this.player.playing;
      this.positionMs = this.player.positionMs;
    };
    this.reload();
    // Flow 1: the library's Record starts a locked recording in the inbox, a new voice note.
    if (AppStorage.get<boolean>('inkstead.voiceRecordOnOpen') === true) {
      AppStorage.setOrCreate<boolean>('inkstead.voiceRecordOnOpen', false);
      try {
        this.current = lib.voiceInbox();
      } catch (e) {
        // The inbox stays the conversation reload picked.
      }
      this.startRecording(true);
    }
  }

  aboutToDisappear(): void {
    this.player.close();
    if (this.recorder !== undefined && this.recorder.isRecording()) {
      this.recorder.cancel();
    }
  }

  reload(): void {
    const lib = this.lib;
    if (lib === undefined || !this.available) {
      return;
    }
    try {
      const inbox = lib.voiceInbox();
      const list = lib.voiceConversations();
      this.conversations = list;
      if (list.findIndex((c: VoiceConversation) => c.path === this.current) < 0) {
        this.current = inbox;
      }
      const messages = lib.voiceMessages(this.current);
      this.count = messages.length;
      this.days = groupByDay(messages);
    } catch (e) {
      this.toast(errorText(e));
    }
    if (SpeechCenter.notice.length > 0) {
      const n = SpeechCenter.notice;
      SpeechCenter.notice = '';
      if (n === 'nopcm') {
        this.toast($r('app.string.speech_no_pcm'));
      } else {
        this.toast(n);
      }
    }
  }

  build() {
    Column() {
      // The phone's actions sheet (R15) hangs off an empty node so the list keeps its layout.
      Column()
        .width(0)
        .height(0)
        .bindSheet($$this.sheetOpen, this.actionsSheet(), inkSheet({
          height: SheetSize.MEDIUM,
          dragBar: true,
          onDisappear: () => {
            this.sheetOpen = false;
          }
        }))
      if (!this.available) {
        Text($r('app.string.voice_unavailable'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
          .padding(Spacing.s8)
          .layoutWeight(1)
      } else {
        this.header()
        this.chips()
        Divider().color(this.c().outline)
        if (this.count === 0) {
          Column({ space: Spacing.s2 }) {
            InkIcon({ path: IconPaths.mic, color: this.c().accent, iconSize: 36 })
            Text($r('app.string.voice_empty_title'))
              .fontSize(TypeSize.headline)
              .fontFamily(ReadingFont.SEMIBOLD)
              .fontColor(this.c().onSurface)
            Text($r('app.string.voice_empty_body'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(Spacing.s8)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: Spacing.s3, scroller: this.scroller, initialIndex: Math.max(0, this.days.length - 1) }) {
            ForEach(this.days, (d: DayGroup) => {
              ListItemGroup({ header: this.dayHeader(d) }) {
                ForEach(d.messages, (m: VoiceMessage) => {
                  ListItem() {
                    this.message(m)
                  }
                }, (m: VoiceMessage) => `${m.id}:${m.transcript}:${m.text.length}`)
              }
            }, (d: DayGroup) => `${d.key}:${d.messages.length}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        }
        this.composer()
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.c().surface)
    .id('voiceNotes')
  }

  @Builder
  header() {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        // Flow 5: the conversation's name in the sans face, bold.
        Text(this.currentTitle())
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.c().onSurface)
        Text(this.subtitle())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkToolbarButton({
        icon: IconPaths.plus,
        label: $r('app.string.voice_new_conversation'),
        controlId: 'voiceNewConversation',
        onTap: () => this.newConversation()
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, 0))
  }

  @Builder
  chips() {
    Scroll() {
      Row({ space: Spacing.s2 }) {
        // Flow 5: a pill per conversation with its icon, name and count; the open one raised and
        // ringed in the accent.
        ForEach(this.conversations, (c: VoiceConversation) => {
          Row({ space: 7 }) {
            InkIcon({ path: c.path === INBOX_PATH ? IconPaths.inbox : IconPaths.waveform,
              color: c.path === this.current ? this.c().accent : this.c().onSurface, iconSize: 16 })
            Text(c.path === INBOX_PATH ? $r('app.string.voice_inbox') : c.title)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.title)
              .fontColor(c.path === this.current ? this.c().accent : this.c().onSurface)
            Text(`${c.messages}`)
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
          }
            .height(34)
            .padding(edges(10, 12, 0, 0))
            .responseRegion([{ x: 0, y: -7, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .borderRadius(Radius.full)
            .backgroundColor(c.path === this.current ? this.c().surfaceRaised : Color.Transparent)
            .border({ width: c.path === this.current ? 1.5 : 1, color: c.path === this.current ? this.c().accent : this.c().outlineStrong })
            .accessibilitySelected(c.path === this.current)
            .onClick(() => {
              this.player.close();
              this.playingId = '';
              this.current = c.path;
              this.reload();
            })
            .id('voiceConversation')
        }, (c: VoiceConversation) => c.path)
      }
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  dayHeader(d: DayGroup) {
    Row({ space: 12 }) {
      Divider().color(this.c().outline).layoutWeight(1)
      Text(this.dayTitle(d.dayMs))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
      Divider().color(this.c().outline).layoutWeight(1)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding(edges(0, 0, Spacing.s2, Spacing.s2))
  }

  @Builder
  message(m: VoiceMessage) {
    // Flow 5: every message starts at the leading edge, as in the prototype.
    Row() {
      Column({ space: Spacing.s2 }) {
        if (m.kind === 'voice') {
          this.voiceBody(m)
        } else if (m.kind === 'photo') {
          if (m.photoPath !== null && libraryRootPath().length > 0) {
            Image(`file://${libraryRootPath()}/${m.photoPath}`)
              .width(240)
              .borderRadius(Radius.m)
              .objectFit(ImageFit.Contain)
              .accessibilityText($r('app.string.voice_photo'))
          }
          if (m.text.length > 0) {
            Text(m.text).fontSize(TypeSize.body).fontFamily(ReadingFont.REGULAR).fontColor(this.c().onSurface)
          }
        } else {
          Text(m.text)
            .fontSize(TypeSize.body)
            .fontFamily(ReadingFont.REGULAR)
            .fontColor(this.c().onAccentContainer)
            .direction(isRtl(m.text) ? Direction.Rtl : Direction.Ltr)
        }
        Text(this.meta(m))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 520 })
      .width(m.kind === 'voice' ? '100%' : undefined)
      .padding(m.kind === 'voice' ? edges(12, 16, 12, 12) : edges(16, 16, 10, 10))
      .borderRadius(18)
      .backgroundColor(m.kind === 'text' ? this.c().accentContainer : this.c().surfaceRaised) // selected-edge: a message bubble, not a state
      .border({ width: m.kind === 'text' ? 0 : 1, color: this.c().outline })
      .bindContextMenu(this.messageMenu(m), ResponseType.LongPress, inkContextMenu())
      .id('voiceMessage')
      Blank()
    }
    .width('100%')
  }

  @Builder
  voiceBody(m: VoiceMessage) {
    Row({ space: Spacing.s3 }) {
      InkPlayButton({
        playing: this.playingId === m.id && this.playing,
        playLabel: $r('app.string.voice_play'),
        pauseLabel: $r('app.string.voice_pause'),
        controlId: 'voicePlay',
        onPlay: () => this.togglePlay(m)
      })
      Row({ space: 2 }) {
        ForEach(this.bars(m, this.waveVersion), (h: number, i: number) => {
          Column()
            .width(3)
            .height(4 + 24 * h)
            .borderRadius(2)
            .backgroundColor(this.playedBar(m, i) ? this.c().accent : this.c().outlineStrong)
        }, (h: number, i: number) => `${i}:${h}`)
      }
      .height(28)
      .alignItems(VerticalAlign.Center)
      .accessibilityLevel('no')
      Blank().layoutWeight(1)
      Text(this.playingId === m.id && this.positionMs > 0 ? `${mmss(this.positionMs)} / ${mmss(m.durationMs)}` : mmss(m.durationMs))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      if (this.onPhone()) {
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.voice_more'),
          controlId: 'voiceMore',
          onTap: () => this.openActions(m)
        })
      } else {
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.voice_more'),
          controlId: 'voiceMore',
          hasMenu: true,
          menu: (): void => this.messageMenu(m)
        })
      }
    }
    .width('100%')
    if (m.transcript === 'queued' || m.transcript === 'running' || m.transcript === 'paused') {
      Row({ space: Spacing.s2 }) {
        LoadingProgress().width(16).height(16).color(this.c().accent)
        Text($r('app.string.voice_transcribing'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    } else if (m.transcript === 'waitingmodel') {
      WaitingForModel()
    } else if (m.transcript === 'nospeech') {
      Text($r('app.string.voice_no_speech'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    } else if (m.transcript === 'failed') {
      Text(m.message.length > 0 ? cleanSpeechError(m.message) : this.str($r('app.string.speech_failed')))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().danger)
    } else if (this.playingId === m.id && this.transcript !== null) {
      // Following playback: the word spoken now, tap a word to play from it (AUD-07 point 5).
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.shownWords(), (w: ShownWord) => {
          Text(w.text)
            .fontSize(TypeSize.body)
            .fontFamily(ReadingFont.REGULAR)
            .fontColor(w.here ? this.c().onAccent : this.c().onSurface)
            .backgroundColor(w.here ? this.c().accent : Color.Transparent)
            .decoration({ type: w.low ? TextDecorationType.Underline : TextDecorationType.None,
              color: this.c().outlineStrong })
            .borderRadius(5)
            .padding(edges(w.here ? 3 : 1, 3, 0, 0))
            .onClick(() => this.player.seek(w.atMs))
        }, (w: ShownWord) => `${w.key}:${w.here}`)
      }
      .direction(isRtl(m.text) ? Direction.Rtl : Direction.Ltr)
    } else if (m.text.length > 0) {
      Text(m.text)
        .fontSize(TypeSize.body)
        .fontFamily(ReadingFont.REGULAR)
        .fontColor(this.c().onSurface)
        .direction(isRtl(m.text) ? Direction.Rtl : Direction.Ltr)
    }
  }

  @Builder
  messageMenu(m: VoiceMessage) {
    Menu() {
      if (m.text.length > 0) {
        MenuItem({ content: $r('app.string.voice_copy') }).onClick(() => this.copy(m))
      }
      MenuItem({ content: m.kind === 'voice' ? $r('app.string.voice_edit_transcript') : $r('app.string.voice_edit') })
        .onClick(() => {
          this.editing = m.id;
          this.editText = m.text;
        })
      if (m.kind === 'voice' && m.audioPath !== null) {
        MenuItem({ content: $r('app.string.voice_transcribe_again'), labelInfo: $r('app.string.voice_accurate') })
          .onClick(() => this.transcribeAgain(m))
        if (m.transcript === 'done' && this.speakerLabels()) {
          MenuItem({ content: $r('app.string.speech_set_speakers') }).onClick(() => this.identifySpeakers(m))
        }
      }
      MenuItem({ content: $r('app.string.voice_move_to_note') }).onClick(() => this.moveToNewNote(m))
      if (m.text.length > 0) {
        MenuItem({ content: $r('app.string.voice_make_task') }).onClick(() => this.makeTask(m))
      }
      MenuItem({ content: $r('app.string.voice_delete') }).onClick(() => this.remove(m))
    }
  }

  /** R15: the message's player, its text, then its actions, as one sheet on a phone. */
  @Builder
  actionsSheet() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        if (this.sheetMsg !== null) {
          if ((this.sheetMsg as VoiceMessage).kind === 'voice') {
            Row({ space: Spacing.s3 }) {
              InkPlayButton({
                playing: this.playingId === (this.sheetMsg as VoiceMessage).id && this.playing,
                playLabel: $r('app.string.voice_play'),
                pauseLabel: $r('app.string.voice_pause'),
                controlId: 'voiceSheetPlay',
                onPlay: () => this.togglePlay(this.sheetMsg as VoiceMessage)
              })
              Text(this.playingId === (this.sheetMsg as VoiceMessage).id && this.positionMs > 0 ?
                `${mmss(this.positionMs)} / ${mmss((this.sheetMsg as VoiceMessage).durationMs)}` :
                mmss((this.sheetMsg as VoiceMessage).durationMs))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .width('100%')
          }
          if ((this.sheetMsg as VoiceMessage).text.length > 0) {
            Text((this.sheetMsg as VoiceMessage).text)
              .fontSize(TypeSize.body)
              .fontFamily(ReadingFont.REGULAR)
              .fontColor(this.c().onSurface)
              .direction(isRtl((this.sheetMsg as VoiceMessage).text) ? Direction.Rtl : Direction.Ltr)
              .width('100%')
              .maxLines(8)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Column() {
            if ((this.sheetMsg as VoiceMessage).text.length > 0) {
              this.sheetAction($r('app.string.voice_copy'), false, 'voiceSheetCopy', (m: VoiceMessage) => this.copy(m))
            }
            this.sheetAction((this.sheetMsg as VoiceMessage).kind === 'voice' ? $r('app.string.voice_edit_transcript') :
              $r('app.string.voice_edit'), false, 'voiceSheetEdit', (m: VoiceMessage) => {
              this.editing = m.id;
              this.editText = m.text;
            })
            if ((this.sheetMsg as VoiceMessage).kind === 'voice' && (this.sheetMsg as VoiceMessage).audioPath !== null) {
              this.sheetAction($r('app.string.voice_transcribe_again'), false, 'voiceSheetAgain',
                (m: VoiceMessage) => this.transcribeAgain(m))
              if ((this.sheetMsg as VoiceMessage).transcript === 'done' && this.speakerLabels()) {
                this.sheetAction($r('app.string.speech_set_speakers'), false, 'voiceSheetSpeakers',
                  (m: VoiceMessage) => this.identifySpeakers(m))
              }
            }
            this.sheetAction($r('app.string.voice_move_to_note'), false, 'voiceSheetMove',
              (m: VoiceMessage) => this.moveToNewNote(m))
            if ((this.sheetMsg as VoiceMessage).text.length > 0) {
              this.sheetAction($r('app.string.voice_make_task'), false, 'voiceSheetTask', (m: VoiceMessage) => this.makeTask(m))
            }
            this.sheetAction($r('app.string.voice_delete'), true, 'voiceSheetDelete', (m: VoiceMessage) => this.remove(m))
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(Spacing.s4)
    }
    .scrollBar(BarState.Auto)
  }

  @Builder
  sheetAction(label: Resource, danger: boolean, id: string, action: (m: VoiceMessage) => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(danger ? this.c().danger : this.c().onSurface)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .onClick(() => {
      const m = this.sheetMsg;
      this.sheetOpen = false;
      if (m !== null) {
        action(m);
      }
    })
    .id(id)
  }

  private onPhone(): boolean {
    return this.breakpoint === Breakpoints.SM;
  }

  private openActions(m: VoiceMessage): void {
    this.sheetMsg = m;
    this.sheetOpen = true;
  }

  /** The live transcript: stable text, then the text that may still change, lighter. */
  @Builder
  liveText() {
    Column({ space: Spacing.s1 }) {
      if (this.liveStable.length === 0 && this.liveTentative.length === 0) {
        Text($r('app.string.voice_live_listening'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurfaceMuted)
      } else {
        Text() {
          Span(this.liveStable).fontColor(this.c().onSurface)
          Span((this.liveStable.length > 0 && this.liveTentative.length > 0 ? ' ' : '') + this.liveTentative)
            .fontColor(this.c().onSurfaceMuted)
        }
        .fontSize(TypeSize.callout)
        .maxLines(3)
        .width('100%')
      }
      if (this.livePaused) {
        Text($r('app.string.voice_live_paused'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.voice_live_label'))
    .id('voiceLive')
  }

  @Builder
  composer() {
    Column({ space: Spacing.s2 }) {
      if (this.editing.length > 0) {
        Row({ space: Spacing.s2 }) {
          InkTextField({
            value: this.editText,
            controlId: 'voiceEdit',
            editMenu: aiTextMenu(),
            onValue: (v: string) => {
              this.editText = v;
            },
            onDone: () => this.saveEdit()
          })
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.voice_save'),
            variant: InkButtonVariant.PRIMARY,
            onTap: () => this.saveEdit()
          })
          InkButton({
            label: $r('app.string.cancel'),
            variant: InkButtonVariant.QUIET,
            onTap: () => {
              this.editing = '';
            }
          })
        }
        .width('100%')
      } else if (this.recording) {
        if (this.liveOn) {
          this.liveText()
        }
        Row({ space: Spacing.s3 }) {
          Circle().width(10).height(10).fill(this.c().danger)
          Text(mmss(this.elapsedMs))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Progress({ value: this.level * 100, total: 100, type: ProgressType.Linear })
            .color(this.c().accent)
            .layoutWeight(1)
            .accessibilityLevel('no')
          if (this.locked) {
            InkButton({
              label: $r('app.string.cancel'),
              variant: InkButtonVariant.QUIET_DANGER,
              controlId: 'voiceCancel',
              onTap: () => this.cancelRecording()
            })
          } else {
            Text($r('app.string.voice_slide_cancel'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
            InkIcon({ path: CanvasIcons.lock, color: this.c().onSurfaceMuted, iconSize: 18 })
          }
        }
        .width('100%')
        .height(Size.hitTarget)
        .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline })
      } else {
        Row({ space: Spacing.s2 }) {
          InkTextField({
            value: this.input,
            placeholder: $r('app.string.voice_type_hint'),
            enterKey: EnterKeyType.Send,
            controlId: 'voiceText',
            editMenu: aiTextMenu(),
            onValue: (v: string) => {
              this.input = v;
            },
            onDone: () => this.addText()
          })
            .layoutWeight(1)
        }
        .width('100%')
      }
      Stack() {
        Circle()
          .width(64)
          .height(64)
          .fill(this.recording ? this.c().danger : this.c().accent)
        InkIcon({ path: this.recording && this.locked ? IconPaths.check : IconPaths.mic,
          color: this.recording ? this.c().onDanger : this.c().onAccent, iconSize: 28 })
      }
      .width(64)
      .height(64)
      .accessibilityText(this.recording ? $r('app.string.voice_send') : $r('app.string.voice_record'))
      .accessibilityGroup(true)
      .onTouch((event: TouchEvent) => this.onMicTouch(event))
      .id('voiceMic')
      Text(SpeechPrefs.load(getContext(this)).recordMode === 'tap' ? $r('app.string.voice_tap_hint') :
        $r('app.string.voice_hold_hint'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
    .backgroundColor(this.c().surface)
    .border({ width: { top: 1 }, color: this.c().outline })
  }

  // The microphone (AUD-07 points 2 and 3)

  private onMicTouch(event: TouchEvent): void {
    if (event.touches.length === 0 && event.changedTouches.length === 0) {
      return;
    }
    const t = event.changedTouches.length > 0 ? event.changedTouches[0] : event.touches[0];
    if (event.type === TouchType.Down) {
      this.downX = t.windowX;
      this.downY = t.windowY;
      this.downAt = Date.now();
      if (this.recording) {
        this.holding = false;
        return;
      }
      const hold = SpeechPrefs.load(getContext(this)).recordMode !== 'tap';
      this.holding = hold;
      this.startRecording(!hold);
    } else if (event.type === TouchType.Move) {
      if (!this.holding || !this.recording || this.locked) {
        return;
      }
      const rtl = AppSettings.languageTag().startsWith('ar');
      const press = pressOf(t.windowX - this.downX, t.windowY - this.downY, rtl);
      if (press === 'cancel') {
        this.holding = false;
        this.cancelRecording();
      } else if (press === 'lock') {
        this.holding = false;
        this.recorder?.lock();
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      const quick = Date.now() - this.downAt < TAP_MS;
      if (this.holding) {
        this.holding = false;
        if (quick) {
          this.recorder?.lock();
        } else {
          this.finishRecording();
        }
      } else if (this.recording && this.locked && quick && this.elapsedMs > 400) {
        this.finishRecording();
      }
    }
  }

  private async startRecording(locked: boolean): Promise<void> {
    const recorder = this.recorder;
    if (recorder === undefined) {
      return;
    }
    if (!(await this.ensureMic())) {
      this.holding = false;
      return;
    }
    this.player.close();
    this.playingId = '';
    const prefs = SpeechPrefs.load(getContext(this));
    const ok = await recorder.begin(this.current, locked, prefs.liveTranscript ? prefs.language : null);
    if (!ok) {
      this.holding = false;
      this.toast($r('app.string.voice_start_failed'));
    } else if (!this.holding && !locked) {
      // The finger came up before the microphone was ready: a tap, which locks.
      recorder.lock();
    }
  }

  private async finishRecording(): Promise<void> {
    const recorder = this.recorder;
    const lib = this.lib;
    if (recorder === undefined || lib === undefined) {
      return;
    }
    try {
      const message = await recorder.finish();
      if (message === null) {
        this.toast($r('app.string.voice_too_short'));
      } else if (message.audioPath !== null) {
        const when = SpeechPrefs.load(getContext(this)).whenToRun;
        if (when === 'always') {
          SpeechCenter.queue(getContext(this), lib, message.audioPath, false, false, '');
        } else if (when === 'ask') {
          // Flow 5 R2: Ask offers it after Stop (HarmonyOS toasts carry no buttons, so a short question).
          this.offerTranscribe(lib, message.audioPath);
        }
      }
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  private offerTranscribe(lib: InkLibrary, audioPath: string): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.speech_ask_title'),
      message: $r('app.string.speech_ask_line'),
      buttons: [
        { text: $r('app.string.speech_ask_not_now'), color: this.c().accent },
        { text: $r('app.string.speech_ask_transcribe'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1) {
        SpeechCenter.queue(getContext(this), lib, audioPath, false, true, '');
      }
    }).catch(() => {
    });
  }

  private cancelRecording(): void {
    this.recorder?.cancel();
  }

  private async ensureMic(): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(getContext(this) as common.UIAbilityContext,
        ['ohos.permission.MICROPHONE']);
      const granted = result.authResults.length > 0 && result.authResults[0] === 0;
      if (!granted) {
        this.toast($r('app.string.voice_mic_denied'));
      }
      return granted;
    } catch (e) {
      return false;
    }
  }

  // Playback

  private async togglePlay(m: VoiceMessage): Promise<void> {
    const lib = this.lib;
    if (m.audioPath === null || lib === undefined) {
      return;
    }
    if (this.playingId === m.id) {
      this.player.toggle();
      return;
    }
    const root = libraryRootPath();
    if (root.length === 0) {
      return;
    }
    try {
      this.transcript = lib.transcript(m.audioPath, SpeechPrefs.load(getContext(this)).pauseMs());
    } catch (e) {
      this.transcript = null;
    }
    this.playingId = m.id;
    await this.player.open(`${root}/${m.audioPath}`, m.id, m.heading, getContext(this) as common.UIAbilityContext);
    await this.player.play();
  }

  private shownWords(): ShownWord[] {
    const t = this.transcript;
    if (t === null) {
      return [];
    }
    const now: WordRef | null = this.playing || this.positionMs > 0 ? positionAt(t.cues, this.positionMs) : null;
    const out: ShownWord[] = [];
    for (let c = 0; c < t.cues.length; c++) {
      const words = t.cues[c].words;
      for (let w = 0; w < words.length; w++) {
        const here = now !== null && now.cue === c && now.word === w;
        out.push(new ShownWord(`${c}.${w}`, words[w].text, words[w].atMs, words[w].lowConfidence, here));
      }
    }
    return out;
  }

  /** Bar heights read from the audio by the system decoder; from the id until then. */
  private bars(m: VoiceMessage, version: number): number[] {
    const root = libraryRootPath();
    const path = m.audioPath !== null && root.length > 0 ? `${root}/${m.audioPath}` : '';
    return this.waves.get(m.id, path);
  }

  private playedBar(m: VoiceMessage, i: number): boolean {
    return this.playingId === m.id && m.durationMs > 0 && i / VOICE_BARS < this.positionMs / m.durationMs;
  }

  // Menu actions (AUD-07 point 7)

  private copy(m: VoiceMessage): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, m.text);
      pasteboard.getSystemPasteboard().setDataSync(data);
    } catch (e) {
      this.toast(errorText(e));
    }
  }

  private saveEdit(): void {
    const lib = this.lib;
    const id = this.editing;
    this.editing = '';
    if (lib === undefined || id.length === 0) {
      return;
    }
    try {
      lib.editVoiceMessage(this.current, id, this.editText);
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  private transcribeAgain(m: VoiceMessage): void {
    const lib = this.lib;
    if (lib === undefined || m.audioPath === null) {
      return;
    }
    SpeechCenter.queue(getContext(this), lib, m.audioPath, true, true, '');
    this.reload();
  }

  private speakerLabels(): boolean {
    const lib = this.lib;
    return lib !== undefined && typeof lib.speakerLabelsAvailable === 'function' && lib.speakerLabelsAvailable();
  }

  /** Labels the speakers of the transcript there is (AUD-10). */
  private identifySpeakers(m: VoiceMessage): void {
    const lib = this.lib;
    if (lib === undefined || m.audioPath === null) {
      return;
    }
    SpeechCenter.queue(getContext(this), lib, m.audioPath, false, true, '', true);
    this.reload();
  }

  /** "Move to note": a new note named after the message's time. */
  private moveToNewNote(m: VoiceMessage): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    try {
      const path = lib.moveVoiceMessage(this.current, m.id, null, m.heading);
      this.toast(`${this.str($r('app.string.voice_moved'))} ${path}`);
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  private makeTask(m: VoiceMessage): void {
    try {
      Knowledge.of(getContext(this)).todoAdd('todo.txt', m.text.replace(/\n/g, ' ').trim());
      this.toast($r('app.string.voice_task_added'));
    } catch (e) {
      this.toast(errorText(e));
    }
  }

  private remove(m: VoiceMessage): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    if (this.playingId === m.id) {
      this.player.close();
      this.playingId = '';
    }
    try {
      lib.deleteVoiceMessage(this.current, m.id);
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  private addText(): void {
    const lib = this.lib;
    const text = this.input.trim();
    if (lib === undefined || text.length === 0) {
      return;
    }
    try {
      lib.addVoiceText(this.current, text);
      this.input = '';
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  private newConversation(): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    // Named "Conversation 2" and so on; the note can be renamed like any other.
    const name = `${this.str($r('app.string.voice_conversation_default'))} ${this.conversations.length}`;
    try {
      this.current = lib.createVoiceConversation(name).path;
    } catch (e) {
      this.toast(errorText(e));
    }
    this.reload();
  }

  // Labels

  private currentTitle(): ResourceStr {
    if (this.current === INBOX_PATH) {
      return $r('app.string.voice_inbox');
    }
    const c = this.conversations.find((x: VoiceConversation) => x.path === this.current);
    return c === undefined ? '' : c.title;
  }

  private subtitle(): string {
    const count = this.plural($r('app.plural.voice_message_count'), this.count);
    return `${count} · ${this.str($r('app.string.voice_markdown_file'))} · ${this.str($r('app.string.voice_on_device'))}`;
  }

  private dayTitle(dayMs: number): ResourceStr {
    const today = new Date();
    const start = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
    if (dayMs === start) {
      return $r('app.string.voice_today');
    }
    if (dayMs === start - 86400000) {
      return $r('app.string.voice_yesterday');
    }
    return new Date(dayMs).toLocaleDateString(AppSettings.localeTag());
  }

  private meta(m: VoiceMessage): string {
    const d = new Date(m.atMs);
    const time = `${d.getHours()}:${d.getMinutes() < 10 ? '0' : ''}${d.getMinutes()}`;
    const parts: string[] = [time];
    if (m.transcript === 'waitingmodel') {
      parts.push(this.str($r('app.string.voice_not_transcribed')));
    } else if (m.lang.length > 0) {
      parts.push(m.lang);
    }
    if (m.kind === 'voice') {
      parts.push(this.str($r('app.string.voice_meta_on_device')));
    }
    return parts.join(' · ');
  }

  private str(r: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id);
    } catch (e) {
      return '';
    }
  }

  private plural(r: Resource, n: number): string {
    try {
      return getContext(this).resourceManager.getPluralStringValueSync(r.id, n);
    } catch (e) {
      return `${n}`;
    }
  }

  private toast(message: ResourceStr): void {
    promptAction.showToast({ message: message, duration: Motion.toastHold });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
