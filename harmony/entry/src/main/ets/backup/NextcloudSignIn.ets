// SPDX-License-Identifier: GPL-3.0-or-later

import { NextcloudCredentials, NextcloudLogin } from 'libinkstead_ohos.so';
import { NEXTCLOUD_TIMED_OUT, nextcloudTimedOut } from './BackupModel';

export type LoginStarter = (server: string) => Promise<NextcloudLogin>;
export type LoginPoller = (login: NextcloudLogin) => Promise<NextcloudCredentials | null>;
export type LinkOpener = (url: string) => Promise<void>;

/**
 * Nextcloud Login Flow v2 (SYN-19) on the app's side: the core starts the login, the browser
 * shows Nextcloud's own sign-in, and the app asks every few seconds whether access was granted.
 * The person never types a password into Inkstead; the app password the server hands over goes
 * to the caller once (`credentials`) and is not kept here after that.
 *
 * Phases: 'idle', 'starting', 'browser' (waiting for the person), 'done' or 'failed' (see
 * `error`). The caller calls `tick` on a timer while the phase is 'browser'; the steps are passed
 * in so tests can drive it without a server or a browser.
 */
export class NextcloudSignIn {
  phase: string = 'idle';
  error: string = '';
  credentials: NextcloudCredentials | null = null;
  private login: NextcloudLogin | undefined = undefined;
  private startedMs: number = 0;
  private polling: boolean = false;
  /** Bumped by start and cancel, so an answer for an older login is dropped. */
  private generation: number = 0;
  private starter: LoginStarter;
  private poller: LoginPoller;
  private opener: LinkOpener;
  private onChange: () => void;

  constructor(starter: LoginStarter, poller: LoginPoller, opener: LinkOpener, onChange: () => void) {
    this.starter = starter;
    this.poller = poller;
    this.opener = opener;
    this.onChange = onChange;
  }

  /** Starts a login on the server at `server` and opens its page in the browser. */
  async start(server: string, nowMs: number): Promise<void> {
    this.generation++;
    const mine = this.generation;
    this.phase = 'starting';
    this.error = '';
    this.credentials = null;
    this.login = undefined;
    this.onChange();
    try {
      const login = await this.starter(server);
      if (mine !== this.generation) {
        return;
      }
      this.login = login;
      this.startedMs = nowMs;
      await this.opener(login.loginUrl);
      if (mine !== this.generation) {
        return;
      }
      this.phase = 'browser';
      this.onChange();
    } catch (e) {
      if (mine === this.generation) {
        this.fail(e as Error);
      }
    }
  }

  /** One poll; true once the credentials are here. */
  async tick(nowMs: number): Promise<boolean> {
    const login = this.login;
    if (this.phase !== 'browser' || login === undefined || this.polling) {
      return false;
    }
    if (nextcloudTimedOut(this.startedMs, nowMs)) {
      this.login = undefined;
      this.phase = 'failed';
      this.error = NEXTCLOUD_TIMED_OUT;
      this.onChange();
      return false;
    }
    const mine = this.generation;
    this.polling = true;
    try {
      const creds = await this.poller(login);
      this.polling = false;
      if (mine !== this.generation || creds === null) {
        return false;
      }
      this.login = undefined;
      this.credentials = creds;
      this.phase = 'done';
      this.onChange();
      return true;
    } catch (e) {
      this.polling = false;
      if (mine === this.generation) {
        this.fail(e as Error);
      }
      return false;
    }
  }

  /** The person gave up; a late answer is dropped. */
  cancel(): void {
    this.generation++;
    this.login = undefined;
    this.polling = false;
    this.phase = 'idle';
    this.error = '';
    this.onChange();
  }

  /** Hands the credentials over once and forgets them. */
  take(): NextcloudCredentials | null {
    const c = this.credentials;
    this.credentials = null;
    if (this.phase === 'done') {
      this.phase = 'idle';
    }
    return c;
  }

  private fail(e: Error): void {
    this.login = undefined;
    this.phase = 'failed';
    this.error = typeof e.message === 'string' ? e.message : `${e}`;
    this.onChange();
  }
}
