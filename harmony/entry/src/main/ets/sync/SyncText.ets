// SPDX-License-Identifier: GPL-3.0-or-later

import { intl } from '@kit.LocalizationKit';
import { AppSettings } from '../common/AppSettings';
import { formatDateTime } from '../common/Format';
import { providerName } from '../core/LanModel';
import { SyncView, statusKind } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { ThemeColors } from '../design/Tokens';

// Labels, icons and times for the sync screens and the sidebar status card (SYN-12).

export function statusIcon(kind: string): string {
  switch (kind) {
    case 'upToDate':
      return IconPaths.synced;
    case 'syncing':
      return IconPaths.cloudSync;
    case 'offline':
      return IconPaths.cloudOff;
    case 'attention':
      return IconPaths.cloudAlert;
    default:
      return IconPaths.device;
  }
}

export function statusTitle(kind: string): Resource {
  switch (kind) {
    case 'upToDate':
      return $r('app.string.status_up_to_date');
    case 'syncing':
      return $r('app.string.status_syncing');
    case 'offline':
      return $r('app.string.status_offline');
    case 'attention':
      return $r('app.string.status_attention');
    default:
      return $r('app.string.status_local');
  }
}

/**
 * The first line of the status card for [v]: as [statusTitle], except that while the
 * connection is being made it says Connecting… (the same wording on every platform).
 */
export function statusTitleOf(v: SyncView): Resource {
  if (v.state === 'connecting') {
    return $r('app.string.status_connecting');
  }
  return statusTitle(statusKind(v));
}

export function statusColor(kind: string, c: ThemeColors): string {
  switch (kind) {
    case 'upToDate':
      return c.success;
    case 'syncing':
      return c.accent;
    case 'attention':
      return c.danger;
    case 'offline':
      return c.warning;
    default:
      return c.onSurfaceMuted;
  }
}

/** The second line of the status card: what is waiting, or when it last synced. */
export function statusDetail(v: SyncView): ResourceStr {
  const kind = statusKind(v);
  if (kind === 'local') {
    return $r('app.string.status_local_sub');
  }
  // ADR 0002: the keystore lost this device's keys, or cannot be read before the first unlock.
  if (v.secretsMissing) {
    return $r('app.string.sync_keys_missing_title');
  }
  if (v.secretsUnavailable) {
    return $r('app.string.sync_keys_wait_unlock');
  }
  if (kind === 'attention' && v.message.length > 0) {
    return v.message;
  }
  if (v.pending > 0) {
    return $r('app.plural.sync_pending', v.pending, v.pending);
  }
  if (kind === 'upToDate') {
    return $r('app.string.sync_everything_sent');
  }
  return v.lastSyncedMs > 0 ? $r('app.string.sync_last_synced', relativeTime(v.lastSyncedMs)) :
    $r('app.string.sync_never_synced');
}

export function stateLabel(state: string): Resource {
  switch (state) {
    case 'connecting':
      return $r('app.string.state_connecting');
    case 'online':
      return $r('app.string.state_online');
    case 'offline':
      return $r('app.string.state_offline');
    case 'error':
      return $r('app.string.state_error');
    default:
      return $r('app.string.state_off');
  }
}

/** "3 minutes ago", "yesterday", in the app's language; a date and time after a week. */
export function relativeTime(ms: number): string {
  const diff = Date.now() - ms;
  const locale = AppSettings.localeTag();
  if (diff > 7 * 24 * 3600 * 1000) {
    return formatDateTime(ms, locale);
  }
  try {
    const options: intl.RelativeTimeFormatInputOptions = { numeric: 'auto' };
    const f = new intl.RelativeTimeFormat(locale, options);
    const seconds = Math.round(diff / 1000);
    if (seconds < 45) {
      return f.format(0, 'second');
    }
    const minutes = Math.round(seconds / 60);
    if (minutes < 60) {
      return f.format(-minutes, 'minute');
    }
    const hours = Math.round(minutes / 60);
    if (hours < 24) {
      return f.format(-hours, 'hour');
    }
    return f.format(-Math.round(hours / 24), 'day');
  } catch (e) {
    return formatDateTime(ms, locale);
  }
}

/** "4:12" for a countdown. */
export function countdown(ms: number): string {
  const total = Math.max(0, Math.ceil(ms / 1000));
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}

/** A transport as people know it: "Server", "Same Wi-Fi", or the provider's own name. */
export function transportLabel(transport: string): ResourceStr {
  switch (transport) {
    case 'server':
      return $r('app.string.transport_server');
    case 'lan':
      return $r('app.string.transport_lan');
    default:
      return providerName(transport);
  }
}

export function transportIcon(transport: string): string {
  switch (transport) {
    case 'server':
    case 'webdav':
      return IconPaths.server;
    case 'lan':
      return IconPaths.wifi;
    default:
      return IconPaths.cloud;
  }
}
