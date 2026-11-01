// SPDX-License-Identifier: GPL-3.0-or-later

import { ChangeKind, InkLibrary, Invite, InviteJoin, JoinRequest, Member, MemberRole, Mount, Peer } from 'libinkstead_ohos.so';

// Real-time collaboration (M8, docs/collaboration.md) for the in-memory stub library, so the
// screens can be tried without the native core and a server. The stub is alone in its library:
// invites get a pretend link, and a pretend person asks to join a moment after one is made.

/** How long the stub takes for the calls that wait for the server in the core. */
const SLOW_MS = 300;
/** A pretend person asks to join this long after an invite is made. */
const ASK_AFTER_MS = 4000;
/** Joining with a link: the pretend owner says yes after this long. */
const JOIN_ANSWER_MS = 5000;
const ME_ID = 'stub-me';
const ME_COLOR = 0xFF1F5FBF;
const OTHER_COLORS: number[] = [0xFFD62828, 0xFF2A9D8F, 0xFFE76F51, 0xFF8E44AD];

function later<T>(value: T): Promise<T> {
  return new Promise<T>((resolve: (v: T) => void) => {
    setTimeout(() => resolve(value), SLOW_MS);
  });
}

function sixDigits(): string {
  return `${Math.floor(Math.random() * 1000000)}`.padStart(6, '0');
}

function randomId(): string {
  return `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`;
}

/** The stub's half of the collaboration API; StubLibrary delegates to it. */
export class StubCollab {
  private notify: (kind: ChangeKind) => void;
  private name: string = '';
  private people: Member[] = [];
  private open: Invite[] = [];
  private requests: JoinRequest[] = [];
  private visible: boolean = true;
  private authorsShown: boolean = false;
  private mountList: Mount[] = [];

  constructor(notify: (kind: ChangeKind) => void) {
    this.notify = notify;
  }

  isShared(): boolean {
    return this.people.length > 1;
  }

  displayName(): string {
    return this.name;
  }

  setDisplayName(name: string): void {
    this.name = name.trim();
    this.notify('members');
  }

  members(): Member[] {
    const me: Member = {
      personId: ME_ID,
      name: this.name.length > 0 ? this.name : 'Me',
      color: ME_COLOR,
      role: 'owner',
      thisPerson: true,
      online: true
    };
    return [me].concat(this.people.filter((m: Member) => !m.thisPerson));
  }

  myRole(): MemberRole | null {
    return 'owner';
  }

  refreshMembers(): Promise<void> {
    return later<void>(undefined);
  }

  createInvite(role: MemberRole, confirm: boolean, validHours: number, maxUses: number): Promise<Invite> {
    const id = randomId();
    const invite: Invite = {
      id: id,
      link: `inkstead://join?v=1&s=stub&k=${id}&n=Library`,
      role: role,
      expiresMs: Date.now() + validHours * 3600000,
      maxUses: maxUses,
      uses: 0,
      confirm: confirm
    };
    this.open.push(invite);
    setTimeout(() => this.someoneAsks(invite), ASK_AFTER_MS);
    return later<Invite>(invite);
  }

  invites(): Promise<Invite[]> {
    return later<Invite[]>(this.open.slice());
  }

  revokeInvite(id: string): Promise<void> {
    this.open = this.open.filter((i: Invite) => i.id !== id);
    return later<void>(undefined);
  }

  joinRequests(): JoinRequest[] {
    return this.requests.slice();
  }

  checkJoinRequests(): Promise<void> {
    return later<void>(undefined);
  }

  answerJoinRequest(id: string, accept: boolean): Promise<void> {
    const r = this.requests.find((j: JoinRequest) => j.id === id);
    this.requests = this.requests.filter((j: JoinRequest) => j.id !== id);
    if (r !== undefined && accept) {
      this.people.push({
        personId: `stub-${r.id}`,
        name: r.name,
        color: OTHER_COLORS[this.people.length % OTHER_COLORS.length],
        role: r.role,
        thisPerson: false,
        online: false
      });
    }
    this.notify('members');
    return later<void>(undefined);
  }

  setMemberRole(personId: string, role: MemberRole): Promise<void> {
    for (const m of this.people) {
      if (m.personId === personId) {
        m.role = role;
      }
    }
    this.notify('members');
    return later<void>(undefined);
  }

  removeMember(personId: string): Promise<void> {
    this.people = this.people.filter((m: Member) => m.personId !== personId);
    this.notify('members');
    return later<void>(undefined);
  }

  setPresenceVisible(visible: boolean): void {
    this.visible = visible;
  }

  /** Nobody else is in a stub library, so there is nothing to show. */
  peers(): Peer[] {
    return [];
  }

  showAuthors(): boolean {
    return this.authorsShown;
  }

  setShowAuthors(show: boolean): void {
    this.authorsShown = show;
    this.notify('presence');
  }

  mounts(): Mount[] {
    return this.mountList.slice();
  }

  addMount(folder: string, libraryId: string, name: string, item: string, kind: string): Mount {
    const m: Mount = {
      id: randomId(),
      parent: folder,
      name: name,
      libraryId: libraryId,
      item: item,
      kind: kind === 'library' ? 'library' : kind === 'note' ? 'note' : kind === 'notebook' ? 'notebook' : 'folder'
    };
    this.mountList.push(m);
    this.notify('tree');
    return m;
  }

  moveMount(id: string, folder: string, name: string | null): Mount {
    const m = this.mountList.find((x: Mount) => x.id === id);
    if (m === undefined) {
      throw new Error(`notFound|mount ${id}`);
    }
    m.parent = folder;
    if (name !== null) {
      m.name = name;
    }
    this.notify('tree');
    return m;
  }

  removeMount(id: string): void {
    this.mountList = this.mountList.filter((m: Mount) => m.id !== id);
    this.notify('tree');
  }

  private someoneAsks(invite: Invite): void {
    if (!invite.confirm || this.open.indexOf(invite) < 0) {
      return;
    }
    this.requests.push({
      id: randomId(),
      name: 'Sara',
      platform: 'android',
      role: invite.role,
      confirmCode: sixDigits(),
      createdMs: Date.now()
    });
    this.notify('members');
  }
}

/**
 * Joining with an invite link in the stub: shows a code, and the pretend owner says yes after a
 * few seconds with the library `make` returns. wait() resolves with null when its time runs out
 * first, like the core.
 */
export class StubInviteJoin implements InviteJoin {
  private code: string = sixDigits();
  private role_: MemberRole = 'editor';
  private name: string;
  private answerAt: number = Date.now() + JOIN_ANSWER_MS;
  private cancelled: boolean = false;
  private make: () => InkLibrary;

  constructor(name: string, make: () => InkLibrary) {
    this.name = name;
    this.make = make;
  }

  confirmCode(): string {
    return this.code;
  }

  libraryName(): string {
    return this.name;
  }

  role(): MemberRole {
    return this.role_;
  }

  wait(timeoutMs: number): Promise<InkLibrary | null> {
    return new Promise<InkLibrary | null>((resolve: (lib: InkLibrary | null) => void,
      reject: (reason: Error) => void) => {
      const left = this.answerAt - Date.now();
      setTimeout(() => {
        if (this.cancelled) {
          reject(new Error('Joining was cancelled.'));
        } else if (Date.now() >= this.answerAt) {
          resolve(this.make());
        } else {
          resolve(null);
        }
      }, Math.max(0, Math.min(left, timeoutMs)));
    });
  }

  cancel(): void {
    this.cancelled = true;
  }
}
