// SPDX-License-Identifier: GPL-3.0-or-later

import { CursorRange, Invite, JoinRequest, LiveStroke, Member, MemberRole, PagePoint, Peer } from 'libinkstead_ohos.so';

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
    lastSeenMs: Number(p.lastSeenMs)
  };
}

/** The people on this item; with a page, only those on that page. */
export function peersOn(peers: Peer[], item: string, page?: string): Peer[] {
  if (item.length === 0) {
    return [];
  }
  return peers.filter((p: Peer) => p.item === item && (page === undefined || page.length === 0 || p.page === page));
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
