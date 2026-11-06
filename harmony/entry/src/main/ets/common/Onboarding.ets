// SPDX-License-Identifier: GPL-3.0-or-later

/*
 * Flow 11: the writing hand (UI-06), the first run's steps and the contextual tips. No UI here,
 * so the rules are tested with hypium; the same rules as the Android app.
 */

/** Settings › Pen and handwriting › Writing hand. '' is not set, which counts as right. */
export type WritingHand = '' | 'left' | 'right';

export function parseHand(value: string): WritingHand {
  return value === 'left' || value === 'right' ? value : '';
}

/** Where the pen box and the other pop-ups over the page sit: physical sides. */
export type PopoverSide = 'left' | 'center' | 'right';

/**
 * Whether the side panel (pages, outline) sits on the physical right. Not set keeps the layout
 * the app always had: the panel at the start of the reading direction.
 */
export function panelOnRight(hand: WritingHand, rtl: boolean): boolean {
  if (hand === 'right') {
    return false;
  }
  if (hand === 'left') {
    return true;
  }
  return rtl;
}

/** Whether the panel comes after the page in a row laid out in the reading direction. */
export function panelAtEnd(hand: WritingHand, rtl: boolean): boolean {
  return panelOnRight(hand, rtl) !== rtl;
}

/** The pen box and tool panels: away from the hand, in the middle when not set. */
export function popoverSide(hand: WritingHand): PopoverSide {
  if (hand === 'right') {
    return 'left';
  }
  if (hand === 'left') {
    return 'right';
  }
  return 'center';
}

export type FirstRunStep = 'welcome' | 'library' | 'hand' | 'sync';

/**
 * "Step n of m": the welcome and the library choice are step 1, hand and pen step 2, sync step 3.
 * A library in a folder or from another device has no sync step here.
 */
export function stepNumber(step: FirstRunStep): number {
  if (step === 'hand') {
    return 2;
  }
  if (step === 'sync') {
    return 3;
  }
  return 1;
}

export function stepCount(withSync: boolean): number {
  return withSync ? 3 : 2;
}

/** Every step but the library choice can be skipped; the welcome only goes on. */
export function canSkip(step: FirstRunStep): boolean {
  return step === 'hand' || step === 'sync';
}

/**
 * The contextual tips (flow 11), flow 2's first-use hint over the tray, and flow 3's "Tap a cell
 * to change the property in the note itself" over a base's table.
 */
export type TipId = 'twoFingerUndo' | 'lassoDrag' | 'writeHint' | 'baseCellEdit';

/** Where the tips keep their two settings: on/off and the seen ones. */
export interface TipStore {
  readOn(): boolean;
  writeOn(on: boolean): void;
  readSeen(): string;
  writeSeen(seen: string): void;
}

/** One app open: at most one tip shows in it. */
export class TipSession {
  used: boolean = false;

  newOpen(): void {
    this.used = false;
  }

  static readonly app: TipSession = new TipSession();
}

export function parseSeen(value: string): TipId[] {
  const out: TipId[] = [];
  value.split(',').forEach((s: string) => {
    const t = s.trim();
    if ((t === 'twoFingerUndo' || t === 'lassoDrag' || t === 'writeHint' || t === 'baseCellEdit') &&
      out.indexOf(t) < 0) {
      out.push(t);
    }
  });
  return out;
}

/**
 * The contextual tips: one at a time, the first time you meet a feature, at most one each time
 * you open the app, never again once seen. Settings › General turns them off ("Show tips", on by
 * default) and brings the seen ones back ("Reset tips"). Both stay on this device.
 */
export class Tips {
  private store: TipStore;
  private session: TipSession;
  showing: TipId | '' = '';

  constructor(store: TipStore, session: TipSession) {
    this.store = store;
    this.session = session;
  }

  on(): boolean {
    return this.store.readOn();
  }

  setOn(on: boolean): void {
    this.store.writeOn(on);
    if (!on) {
      this.showing = '';
    }
  }

  seen(): TipId[] {
    return parseSeen(this.store.readSeen());
  }

  canShow(id: TipId): boolean {
    return this.on() && this.seen().indexOf(id) < 0 && !this.session.used && this.showing === '';
  }

  /** Shows [id] when the rules let it; from then on it counts as seen. True when it shows. */
  offer(id: TipId): boolean {
    if (!this.canShow(id)) {
      return false;
    }
    this.session.used = true;
    const seen = this.seen();
    seen.push(id);
    this.store.writeSeen(seen.join(','));
    this.showing = id;
    return true;
  }

  dismiss(): void {
    this.showing = '';
  }

  /** Settings › General › Reset tips. */
  reset(): void {
    this.store.writeSeen('');
    this.session.newOpen();
  }
}
