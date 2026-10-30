// SPDX-License-Identifier: GPL-3.0-or-later

import {
  ModelDownload,
  SpeechJob,
  SpeechJobInput,
  SpeechJobOptions,
  SpeechModel,
  SpeechModelTier,
  TranscriptFormat,
  TranscriptInfo,
  TranscriptMatch,
  VoiceConversation,
  VoiceMessage,
  VoiceNoteStart
} from 'libinkstead_ohos.so';

// The speech part of the stub core (M5): conversations and typed messages in memory, so the voice
// notes screen can be tried without the native core. The stub records no audio and transcribes
// nothing; those calls throw a readable error, like the stub's recording calls.

const INBOX = 'Voice notes/Inbox.md';

class CatalogEntry {
  id: string;
  tier: SpeechModelTier;
  sizeMb: number;
  ramMb: number;
  minRamMb: number;
  english: boolean;

  constructor(id: string, tier: SpeechModelTier, sizeMb: number, ramMb: number, minRamMb: number, english: boolean) {
    this.id = id;
    this.tier = tier;
    this.sizeMb = sizeMb;
    this.ramMb = ramMb;
    this.minRamMb = minRamMb;
    this.english = english;
  }
}

const CATALOG: CatalogEntry[] = [
  new CatalogEntry('tiny-q5_1', 'veryfast', 32, 200, 0, false),
  new CatalogEntry('base-q5_1', 'fast', 60, 300, 1500, false),
  new CatalogEntry('small-q5_1', 'standard', 190, 700, 2500, false),
  new CatalogEntry('large-v3-turbo-q5_0', 'accurate', 575, 1600, 5000, false),
  new CatalogEntry('medium-q5_0', 'veryaccurate', 540, 1400, 5000, false),
  new CatalogEntry('base.en-q5_1', 'english', 60, 300, 1500, true),
  new CatalogEntry('small.en-q5_1', 'english', 190, 700, 2500, true)
];

function pad(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

const MONTHS: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

function headingOf(ms: number): string {
  const d = new Date(ms);
  return `${MONTHS[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}, ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export class StubSpeech {
  private conversations: Map<string, VoiceMessage[]> = new Map();
  private titles: Map<string, string> = new Map();
  private counter: number = 0;

  private ensureInbox(): void {
    if (!this.conversations.has(INBOX)) {
      this.conversations.set(INBOX, []);
      this.titles.set(INBOX, 'Inbox');
    }
  }

  private messagesOf(path: string): VoiceMessage[] {
    this.ensureInbox();
    const list = this.conversations.get(path);
    if (list === undefined) {
      throw new Error(`Not found: ${path}`);
    }
    return list;
  }

  voiceInbox(): string {
    this.ensureInbox();
    return INBOX;
  }

  voiceConversations(): VoiceConversation[] {
    this.ensureInbox();
    const out: VoiceConversation[] = [];
    this.conversations.forEach((list: VoiceMessage[], path: string) => {
      const last = list.length > 0 ? list[list.length - 1].atMs : 0;
      const c: VoiceConversation = { path: path, title: this.titles.get(path) ?? path, messages: list.length, lastMs: last };
      out.push(c);
    });
    out.sort((a: VoiceConversation, b: VoiceConversation): number => {
      if (a.path === INBOX) {
        return -1;
      }
      if (b.path === INBOX) {
        return 1;
      }
      return b.lastMs - a.lastMs;
    });
    return out;
  }

  createVoiceConversation(title: string): VoiceConversation {
    this.ensureInbox();
    const name = title.trim();
    if (name.length === 0) {
      throw new Error('A conversation needs a name.');
    }
    let path = `Voice notes/${name}.md`;
    let n = 2;
    while (this.conversations.has(path)) {
      path = `Voice notes/${name} (${n}).md`;
      n++;
    }
    this.conversations.set(path, []);
    this.titles.set(path, path.substring('Voice notes/'.length, path.length - 3));
    const c: VoiceConversation = { path: path, title: this.titles.get(path) ?? name, messages: 0, lastMs: 0 };
    return c;
  }

  voiceMessages(conversation: string): VoiceMessage[] {
    return this.messagesOf(conversation).slice();
  }

  startVoiceNote(conversation: string): VoiceNoteStart {
    throw new Error('This build of the core cannot record audio.');
  }

  addVoiceText(conversation: string, text: string): VoiceMessage {
    const list = this.messagesOf(conversation);
    const t = text.trim();
    if (t.length === 0) {
      throw new Error('The message is empty.');
    }
    const now = Date.now();
    this.counter++;
    const m: VoiceMessage = {
      id: `v_stub${this.counter}`,
      kind: 'text',
      atMs: now,
      heading: headingOf(now),
      audioPath: null,
      photoPath: null,
      durationMs: 0,
      lang: '',
      model: '',
      text: t,
      transcript: 'notstarted',
      doneMs: 0,
      message: ''
    };
    list.push(m);
    return m;
  }

  addVoicePhoto(conversation: string, sourcePath: string, caption: string): VoiceMessage {
    throw new Error('This build of the core cannot keep photos.');
  }

  editVoiceMessage(conversation: string, id: string, text: string): VoiceMessage {
    const list = this.messagesOf(conversation);
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        list[i].text = text.trim();
        return list[i];
      }
    }
    throw new Error(`Not found: ${id}`);
  }

  deleteVoiceMessage(conversation: string, id: string): void {
    const list = this.messagesOf(conversation);
    const i = list.findIndex((m: VoiceMessage) => m.id === id);
    if (i < 0) {
      throw new Error(`Not found: ${id}`);
    }
    list.splice(i, 1);
  }

  moveVoiceMessage(conversation: string, id: string, notePath: string | null, newTitle: string): string {
    throw new Error('Moving needs the Inkstead core.');
  }

  noTranscript(): TranscriptInfo {
    throw new Error('There is no transcript yet.');
  }

  searchTranscript(audioPath: string, query: string): TranscriptMatch[] {
    return [];
  }

  exportTranscript(audioPath: string, format: TranscriptFormat, pauseMs: number): string {
    throw new Error('There is no transcript yet.');
  }

  queueTranscription(audioPath: string, options: SpeechJobOptions, user: boolean): SpeechJob {
    throw new Error('Transcription needs the Inkstead core.');
  }

  speechJobInput(id: string): SpeechJobInput {
    throw new Error(`Not found: ${id}`);
  }

  runSpeechJob(id: string): Promise<SpeechJob> {
    return Promise.reject(new Error('Transcription needs the Inkstead core.'));
  }

  speechModels(ramMb: number): SpeechModel[] {
    const recommended: string[] = ramMb === 0 || ramMb >= 5000 ? ['large-v3-turbo-q5_0', 'small-q5_1', 'base-q5_1'] :
      (ramMb >= 2500 ? ['small-q5_1', 'base-q5_1', 'tiny-q5_1'] : ['base-q5_1', 'tiny-q5_1', 'base.en-q5_1']);
    return CATALOG.map((e: CatalogEntry): SpeechModel => {
      const m: SpeechModel = {
        id: e.id,
        tier: e.tier,
        file: `ggml-${e.id}.bin`,
        sizeMb: e.sizeMb,
        ramMb: e.ramMb,
        englishOnly: e.english,
        recommended: recommended.indexOf(e.id) >= 0,
        fits: ramMb === 0 || ramMb >= e.minRamMb,
        available: false,
        installed: false,
        downloadBytes: 0,
        version: null,
        newerVersion: null,
        lastUsedMs: 0,
        unused: false,
        license: 'MIT'
      };
      return m;
    });
  }

  refreshSpeechManifest(baseUrl: string | null): Promise<number> {
    return Promise.reject(new Error('The model list needs the Inkstead core.'));
  }

  downloadSpeechModel(id: string, ramMb: number, baseUrl: string | null): Promise<number> {
    return Promise.reject(new Error('Downloading models needs the Inkstead core.'));
  }

  speechModelDownload(id: string): ModelDownload | null {
    return null;
  }
}
