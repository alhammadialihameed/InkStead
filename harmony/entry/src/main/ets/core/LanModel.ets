// SPDX-License-Identifier: GPL-3.0-or-later

import { CloudProvider, LanPeer, Transport } from 'libinkstead_ohos.so';
import { BuildConfig } from '../common/BuildConfig';

// Plain logic for LAN sync (SYN-09) and sync through your own cloud (SYN-29), kept apart from
// the UI and the system APIs so it can be unit tested: transport and peer records from the core,
// TXT values as bytes for mDNS, the providers this build offers, and reading OAuth redirects.

/** DNS-SD service type. The TXT record only carries the library's rotating discovery tag. */
export const LAN_SERVICE_TYPE: string = '_inkstead._tcp';

/** 'inkstead.cloudAuthVersion': bumped whenever the sign-in flow changes phase. */
export const CLOUD_AUTH_VERSION_KEY: string = 'inkstead.cloudAuthVersion';

function norm(value: string): string {
  return value.replace(/[_\-\s]/g, '').toLowerCase();
}

/**
 * 'server', 'lan', 'onedrive', 'dropbox', 'googledrive' or 'icloud'; '' for anything else. iCloud
 * comes only from Apple devices in the same library: it is shown, never offered here.
 */
export function normTransport(value: string): string {
  const t = norm(value);
  return t === 'server' || t === 'lan' || t === 'onedrive' || t === 'dropbox' || t === 'googledrive' ||
    t === 'icloud' || t === 'webdav' ? t : '';
}

/** The transports in a status, normalized, known ones only, each once, in a fixed order. */
export function transportsFrom(list: Transport[] | null | undefined): string[] {
  if (list === undefined || list === null) {
    return [];
  }
  const seen: string[] = list.map((t: Transport) => normTransport(`${t}`));
  return ['server', 'lan', 'onedrive', 'dropbox', 'googledrive', 'icloud', 'webdav'].filter((t: string) => seen.indexOf(t) >= 0);
}

export function normPeer(p: LanPeer): LanPeer {
  return { deviceId: p.deviceId, name: p.name, connected: p.connected === true };
}

/** A cloud provider this app offers, with the client id from BuildConfig. */
export class CloudOption {
  provider: CloudProvider;
  name: string;
  clientId: string;

  constructor(provider: CloudProvider, name: string, clientId: string) {
    this.provider = provider;
    this.name = name;
    this.clientId = clientId;
  }

  /** False when this build has no OAuth client id for the provider. */
  configured(): boolean {
    return this.clientId.trim().length > 0;
  }
}

/**
 * The providers, OneDrive and Dropbox before Google Drive: Google services are unreachable in
 * some regions where HarmonyOS devices are sold (SYN-29 platform notes).
 */
export function cloudOptions(): CloudOption[] {
  return [
    new CloudOption('onedrive', 'OneDrive', BuildConfig.ONEDRIVE_CLIENT_ID),
    new CloudOption('dropbox', 'Dropbox', BuildConfig.DROPBOX_CLIENT_ID),
    new CloudOption('googledrive', 'Google Drive', BuildConfig.GOOGLE_DRIVE_CLIENT_ID)
  ];
}

export function cloudOption(provider: string): CloudOption | undefined {
  const p = normTransport(provider);
  return cloudOptions().find((o: CloudOption) => o.provider === p);
}

/** "OneDrive", "Dropbox", "Google Drive", "iCloud", "WebDAV"; product names are not translated. */
export function providerName(provider: string): string {
  if (normTransport(provider) === 'icloud') {
    return 'iCloud';
  }
  if (normTransport(provider) === 'webdav') {
    return 'WebDAV';
  }
  const o = cloudOption(provider);
  return o === undefined ? provider : o.name;
}

/** The redirect registered with the OAuth app of [provider]: Microsoft's own form for OneDrive. */
export function redirectUriFor(provider: string, base: string, microsoft: string): string {
  return normTransport(provider) === 'onedrive' ? microsoft : base;
}

/** Whether a URI that opened the app is the OAuth redirect (the base, then a query or nothing). */
export function isOAuthRedirect(uri: string, base: string): boolean {
  if (uri.length < base.length || uri.substring(0, base.length).toLowerCase() !== base.toLowerCase()) {
    return false;
  }
  if (uri.length === base.length) {
    return true;
  }
  const next = uri.charAt(base.length);
  return next === '?' || next === '#' || next === '/';
}

/** A parameter from the query or the fragment of a URI, decoded; '' when missing. */
export function queryParam(uri: string, name: string): string {
  const q = uri.indexOf('?');
  const h = uri.indexOf('#');
  const parts: string[] = [];
  if (q >= 0) {
    parts.push(uri.substring(q + 1, h > q ? h : uri.length));
  }
  if (h >= 0) {
    parts.push(uri.substring(h + 1));
  }
  for (const part of parts) {
    for (const pair of part.split('&')) {
      const eq = pair.indexOf('=');
      const key = eq >= 0 ? pair.substring(0, eq) : pair;
      if (key === name) {
        const raw = eq >= 0 ? pair.substring(eq + 1) : '';
        try {
          return decodeURIComponent(raw.replace(/\+/g, ' '));
        } catch (e) {
          return raw;
        }
      }
    }
  }
  return '';
}

/** UTF-8 bytes of a TXT value, as `mdns.ServiceAttribute.value` takes them. */
export function utf8Bytes(value: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < value.length; i++) {
    let c = value.charCodeAt(i);
    if (c >= 0xd800 && c <= 0xdbff && i + 1 < value.length) {
      const low = value.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        c = 0x10000 + ((c - 0xd800) << 10) + (low - 0xdc00);
        i++;
      }
    }
    if (c < 0x80) {
      out.push(c);
    } else if (c < 0x800) {
      out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
    } else if (c < 0x10000) {
      out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
    } else {
      out.push(0xf0 | (c >> 18), 0x80 | ((c >> 12) & 0x3f), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
    }
  }
  return out;
}

/** Text of TXT bytes; invalid sequences become U+FFFD. */
export function utf8Text(bytes: number[]): string {
  let out = '';
  let i = 0;
  while (i < bytes.length) {
    const b = bytes[i] & 0xff;
    let need = 0;
    let c = 0;
    if (b < 0x80) {
      c = b;
    } else if (b >= 0xc0 && b < 0xe0) {
      need = 1;
      c = b & 0x1f;
    } else if (b >= 0xe0 && b < 0xf0) {
      need = 2;
      c = b & 0x0f;
    } else if (b >= 0xf0 && b < 0xf8) {
      need = 3;
      c = b & 0x07;
    } else {
      out += '�';
      i++;
      continue;
    }
    if (i + need >= bytes.length) {
      // Cut off in the middle of a character.
      out += '�';
      break;
    }
    let ok = true;
    for (let k = 1; k <= need; k++) {
      const next = bytes[i + k] & 0xff;
      if ((next & 0xc0) !== 0x80) {
        ok = false;
        break;
      }
      c = (c << 6) | (next & 0x3f);
    }
    if (!ok) {
      out += '�';
      i++;
      continue;
    }
    out += String.fromCodePoint(c);
    i += need + 1;
  }
  return out;
}

/** One TXT entry; the mDNS layer turns these into ServiceAttribute records. */
export class TxtEntry {
  key: string;
  value: string;

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

/** The core's TXT map as entries, sorted by key; non-string values are skipped. */
export function txtEntries(txt: Record<string, string> | null | undefined): TxtEntry[] {
  if (txt === undefined || txt === null) {
    return [];
  }
  const out: TxtEntry[] = [];
  for (const key of Object.keys(txt).sort()) {
    const value: string | undefined = txt[key];
    if (typeof value === 'string') {
      out.push(new TxtEntry(key, value));
    }
  }
  return out;
}

/** Entries back into the map lanServiceFound takes. */
export function txtRecord(entries: TxtEntry[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const e of entries) {
    out[e.key] = e.value;
  }
  return out;
}
