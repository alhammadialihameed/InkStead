// SPDX-License-Identifier: GPL-3.0-or-later

// #877: plain http:// works only for a server on the person's own network; the core refuses it elsewhere. The form
// then offers "Edit address", which puts the address and user name back in the Other WebDAV fields. Whether an error
// is that refusal is the core's call (isInsecureTransportError, webdavNeedsHttps), never the sentence's. Unit tested.

/** A WebDAV address and user name, without the password. */
export class WebDavAddress {
  url: string;
  user: string;

  constructor(url: string, user: string) {
    this.url = url;
    this.user = user;
  }
}

/** "Edit address" shows when the core refused plain http, no Nextcloud sign-in failed since, and nothing runs. */
export function showsEditAddress(needsHttps: boolean, flowError: string, busy: boolean): boolean {
  return needsHttps && flowError.length === 0 && !busy;
}

/**
 * What "Edit address" puts back: the address last handed over, else the running sync's (`prefill`), else nothing
 * (the form only switches to Other WebDAV).
 */
export function addressToEdit(attempt: WebDavAddress | undefined,
  prefill: WebDavAddress | undefined): WebDavAddress | undefined {
  if (attempt !== undefined && attempt.url.length > 0) {
    return attempt;
  }
  return prefill !== undefined && prefill.url.length > 0 ? prefill : undefined;
}
