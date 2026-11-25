// SPDX-License-Identifier: GPL-3.0-or-later

import { InkTheme } from 'inkdesign';
import { Ink } from '../design/Tokens';
import { contrastOf } from '../editor/DarkPages';
import { AuthorSpan, CursorRange, FollowTarget, Invite, JoinRequest, LiveStroke, Member, MemberRole, Mount, PagePoint,
  PageRect, Peer } from 'libinkstead_ohos.so';

// Plain logic for real-time collaboration (M8, docs/collaboration.md), kept apart from the UI:
// normalizing what the core sends, initials and colors for avatars, who is on which item.

/** 'inkstead.presenceVersion': bumped when other people moved, typed or wrote (read peers()). */
export const PRESENCE_VERSION_KEY: string = 'inkstead.presenceVersion';
/** 'inkstead.membersVersion': bumped when members or join requests changed. */
export const MEMBERS_VERSION_KEY: string = 'inkstead.membersVersion';
/** 'inkstead.shareSheet': bumped to open the share sheet of the open library. */
export const SHARE_SHEET_KEY: string = 'inkstead.shareSheet';
/** 'inkstead.librarySwitched': bumped after another library became the app's library. */
export const LIBRARY_SWITCH_KEY: string = 'inkstead.librarySwitched';

/** Roles an invite can give, in the order the sheet offers them. */
export const INVITE_ROLES: MemberRole[] = ['editor', 'reader', 'admin'];
/** Invites are valid this long and this often; the core counts 0 uses as no limit. */
export const INVITE_VALID_HOURS: number = 7 * 24;
export const INVITE_MAX_USES: number = 0;

/**
 * True when the open library syncs without a server (`server` empty or "lan"): people join and
 * work together over the local network only, and an admin always lets them in by hand
 * (docs/collaboration.md 3.3).
 */
export function sharesOverLan(syncOn: boolean, server: string): boolean {
  const s = server.trim().toLowerCase();
  return syncOn && (s.length === 0 || s === 'lan');
}

/** True for an invite to a library without a server (`s=lan`), read from the link as it is. */
export function isLanInvite(link: string): boolean {
  const t = link.trim();
  return (t.startsWith('inkstead://join?') || t.startsWith('https://inkstead.app/i/#')) && /[?&#]s=lan(&|$)/i.test(t);
}

function norm(value: string): string {
  return value.replace(/[_\-\s]/g, '').toLowerCase();
}

export function normRole(role: string | null | undefined): MemberRole {
  const r = norm(`${role ?? ''}`);
  return r === 'owner' || r === 'admin' || r === 'reader' ? r as MemberRole : 'editor';
}

/** Whether this role may invite people, answer requests and change roles. */
export function managesMembers(role: MemberRole | null): boolean {
  return role === 'owner' || role === 'admin';
}

export function normMember(m: Member): Member {
  return {
    personId: `${m.personId}`,
    name: `${m.name ?? ''}`,
    color: Number(m.color),
    role: normRole(m.role),
    thisPerson: m.thisPerson === true,
    online: m.online === true
  };
}

export function normRequest(r: JoinRequest): JoinRequest {
  return {
    id: `${r.id}`,
    name: `${r.name ?? ''}`,
    platform: norm(`${r.platform ?? ''}`),
    role: normRole(r.role),
    confirmCode: `${r.confirmCode ?? ''}`,
    createdMs: Number(r.createdMs)
  };
}

export function normInvite(i: Invite): Invite {
  return {
    id: `${i.id}`,
    link: `${i.link ?? ''}`,
    role: normRole(i.role),
    expiresMs: Number(i.expiresMs),
    maxUses: Number(i.maxUses),
    uses: Number(i.uses),
    confirm: i.confirm === true
  };
}

function text(v: string | null | undefined): string | null {
  return v === undefined || v === null || `${v}`.length === 0 ? null : `${v}`;
}

export function normPeer(p: Peer): Peer {
  const cursor: CursorRange | null = p.cursor === undefined || p.cursor === null ? null :
    { anchor: Number(p.cursor.anchor), head: Number(p.cursor.head) };
  const pointer: PagePoint | null = p.pointer === undefined || p.pointer === null ? null :
    { x: Number(p.pointer.x), y: Number(p.pointer.y) };
  let stroke: LiveStroke | null = null;
  if (p.stroke !== undefined && p.stroke !== null) {
    const pts: number[] = [];
    const raw = p.stroke.points ?? [];
    for (let i = 0; i < raw.length; i++) {
      pts.push(Number(raw[i]));
    }
    stroke = { color: Number(p.stroke.color), width: Number(p.stroke.width), points: pts };
  }
  return {
    personId: `${p.personId}`,
    name: `${p.name ?? ''}`,
    color: Number(p.color),
    item: text(p.item),
    page: text(p.page),
    cursor: cursor,
    pointer: pointer,
    tool: `${p.tool ?? ''}`,
    stroke: stroke,
    viewport: normRect(p.viewport),
    top: p.top === undefined || p.top === null ? null : Number(p.top),
    following: text(p.following),
    lastSeenMs: Number(p.lastSeenMs)
  };
}

export function normRect(r: PageRect | null | undefined): PageRect | null {
  if (r === undefined || r === null) {
    return null;
  }
  const rect: PageRect = { x: Number(r.x), y: Number(r.y), width: Number(r.width), height: Number(r.height) };
  return rect.width > 0 && rect.height > 0 ? rect : null;
}

export function normTarget(t: FollowTarget | null | undefined): FollowTarget | null {
  if (t === undefined || t === null) {
    return null;
  }
  return {
    personId: `${t.personId}`,
    name: `${t.name ?? ''}`,
    color: Number(t.color),
    item: text(t.item),
    page: text(t.page),
    viewport: normRect(t.viewport),
    top: t.top === undefined || t.top === null ? null : Number(t.top)
  };
}

export function normSpan(a: AuthorSpan): AuthorSpan {
  return {
    start: Number(a.start),
    end: Number(a.end),
    personId: `${a.personId}`,
    name: `${a.name ?? ''}`,
    color: Number(a.color)
  };
}

export function normMount(m: Mount): Mount {
  const k = norm(`${m.kind ?? ''}`);
  return {
    id: `${m.id}`,
    parent: `${m.parent ?? ''}`,
    name: `${m.name ?? ''}`,
    libraryId: `${m.libraryId ?? ''}`,
    item: `${m.item ?? ''}`,
    kind: k === 'library' || k === 'note' || k === 'notebook' ? k : 'folder'
  };
}

/** The part of the page on a view of `viewW` by `viewH` vp, with the page at `scale` and offsets. */
export function viewportOf(scale: number, offsetX: number, offsetY: number, viewW: number, viewH: number): PageRect | null {
  if (scale <= 0 || viewW <= 0 || viewH <= 0) {
    return null;
  }
  return { x: -offsetX / scale, y: -offsetY / scale, width: viewW / scale, height: viewH / scale };
}

/** The page's top-left offset in a view, so that `rect` shows centred at the same zoom it had there. */
export class FollowView {
  scale: number = 1;
  offsetX: number = 0;
  offsetY: number = 0;
}

export function followView(rect: PageRect, viewW: number, viewH: number): FollowView | null {
  if (rect.width <= 0 || rect.height <= 0 || viewW <= 0 || viewH <= 0) {
    return null;
  }
  const v = new FollowView();
  v.scale = Math.min(viewW / rect.width, viewH / rect.height);
  v.offsetX = viewW / 2 - (rect.x + rect.width / 2) * v.scale;
  v.offsetY = viewH / 2 - (rect.y + rect.height / 2) * v.scale;
  return v;
}

/** "Sara, Rami" for "following you". */
export function namesOf(peers: Peer[]): string {
  return peers.map((p: Peer) => p.name).join(', ');
}

/** Author runs within a text of `length`, clamped, empty ones dropped. */
export function clampSpans(spans: AuthorSpan[], length: number): AuthorSpan[] {
  const out: AuthorSpan[] = [];
  for (const s of spans) {
    const a = Math.min(Math.max(0, s.start), length);
    const b = Math.min(Math.max(0, s.end), length);
    if (b > a) {
      out.push({ start: a, end: b, personId: s.personId, name: s.name, color: s.color });
    }
  }
  return out;
}

/** The people on this item; with a page, only those on that page. */
export function peersOn(peers: Peer[], item: string, page?: string): Peer[] {
  if (item.length === 0) {
    return [];
  }
  return peers.filter((p: Peer) => p.item === item && (page === undefined || page.length === 0 || p.page === page));
}

/** Whether someone came or went between two reads of the people here. */
export function peopleChanged(before: Peer[], after: Peer[]): boolean {
  if (before.length !== after.length) {
    return true;
  }
  const ids = new Set<string>(before.map((p: Peer) => p.personId));
  return after.some((p: Peer) => !ids.has(p.personId));
}

/** One or two letters for an avatar: the first letters of the first and last word. */
export function initialsOf(name: string): string {
  const words = name.trim().split(/\s+/).filter((w: string) => w.length > 0);
  if (words.length === 0) {
    return '?';
  }
  const first = Array.from(words[0])[0] ?? '?';
  if (words.length === 1) {
    return first.toUpperCase();
  }
  const last = Array.from(words[words.length - 1])[0] ?? '';
  return `${first}${last}`.toUpperCase();
}

/** ARGB as a CSS color for the canvas, with the alpha multiplied by `alpha`. */
export function argbCss(argb: number, alpha: number = 1): string {
  const v = argb >>> 0;
  const a = ((v >>> 24) & 0xFF) / 255 * alpha;
  const r = (v >>> 16) & 0xFF;
  const g = (v >>> 8) & 0xFF;
  const b = v & 0xFF;
  return `rgba(${r},${g},${b},${Math.round(a * 1000) / 1000})`;
}

/**
 * The words and rings on a collaborator's own color (avatar initials, name tags, the pointer's ring,
 * the Following pill): the ink palette's black or the light theme's page white, whichever contrasts
 * more, so a light person color (yellow, light green) gets dark words and a deep one light words.
 * As Android's onPeerColor.
 */
export function onPeerColor(argb: number): string {
  const v = argb >>> 0;
  const rgb = `#${(v & 0xFFFFFF).toString(16).toUpperCase().padStart(6, '0')}`;
  const dark = Ink.inkBlack;
  const light = InkTheme.colors(InkTheme.LIGHT).page;
  return contrastOf(rgb, dark) >= contrastOf(rgb, light) ? dark : light;
}

/** ARGB as an ArkUI color string, '#AARRGGBB'. */
export function argbColor(argb: number): string {
  const v = (argb >>> 0).toString(16).toUpperCase();
  return `#${v.padStart(8, '0')}`;
}

/** "#RRGGBBAA" (the app's pen colors) as ARGB for the core. */
export function rgbaToArgb(color: string): number {
  const h = color.startsWith('#') ? color.substring(1) : color;
  const rgb = parseInt(h.substring(0, 6), 16);
  const a = h.length >= 8 ? parseInt(h.substring(6, 8), 16) : 0xFF;
  if (isNaN(rgb) || isNaN(a)) {
    return 0xFF000000;
  }
  return ((a << 24) >>> 0) + rgb;
}

/** 1-based line of a UTF-16 offset in the text. */
export function lineAt(text: string, offset: number): number {
  let n = 1;
  const end = Math.min(Math.max(0, offset), text.length);
  for (let i = 0; i < end; i++) {
    if (text.charCodeAt(i) === 10) {
      n++;
    }
  }
  return n;
}

/** Whether a path is an invite link the app should open (inkstead://join?…). */
export function looksLikeInvite(uri: string): boolean {
  return uri.trim().toLowerCase().startsWith('inkstead://join');
}
