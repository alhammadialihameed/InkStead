// SPDX-License-Identifier: GPL-3.0-or-later

// Sunrise and sunset estimated from the time zone alone (flow 8, Eye comfort › Schedule › Sunset to sunrise), as on
// Apple (SettingsRules.swift SunTimes). Inkstead doesn't ask for the location: the longitude is the middle of the time
// zone and the latitude a fixed 45° (north, or south for southern time zones), so the times can be off by up to about
// an hour. Pure, for the tests; `sunTimesHere` reads the device's time zone.

import { i18n } from '@kit.LocalizationKit';

/** The latitude used everywhere, in degrees. */
const LATITUDE: number = 45;

/** Time zones south of the equator, by the start of their identifier. */
const SOUTHERN: string[] = [
  'Australia/', 'Antarctica/', 'Pacific/Auckland', 'Pacific/Chatham', 'Pacific/Fiji', 'Pacific/Tongatapu',
  'America/Argentina', 'America/Santiago', 'America/Sao_Paulo', 'America/Montevideo', 'America/Asuncion',
  'America/La_Paz', 'America/Lima', 'Africa/Johannesburg', 'Africa/Maputo', 'Africa/Harare', 'Africa/Windhoek',
  'Indian/Mauritius', 'Indian/Reunion', 'Atlantic/Stanley'
];

/** Minutes after local midnight. */
export class SunTimes {
  sunrise: number = 0;
  sunset: number = 0;
}

export function isSouthern(zoneId: string): boolean {
  return SOUTHERN.some((prefix: string) => zoneId.startsWith(prefix));
}

/**
 * Sunrise and sunset on day `dayOfYear` (1 = 1 January) in a time zone `offsetMin` minutes from UTC now, of which
 * `dstMin` is daylight saving time.
 */
export function sunTimes(dayOfYear: number, offsetMin: number, dstMin: number, southern: boolean): SunTimes {
  const phi = (southern ? -LATITUDE : LATITUDE) * Math.PI / 180;
  // The sun's declination and the equation of time, in the usual short forms.
  const delta = -23.44 * Math.PI / 180 * Math.cos(2 * Math.PI / 365 * (dayOfYear + 10));
  const b = 2 * Math.PI / 365 * (dayOfYear - 81);
  const equation = 9.87 * Math.sin(2 * b) - 7.53 * Math.cos(b) - 1.5 * Math.sin(b);
  const cosOmega = Math.max(-1, Math.min(1,
    (Math.sin(-0.833 * Math.PI / 180) - Math.sin(phi) * Math.sin(delta)) / (Math.cos(phi) * Math.cos(delta))));
  const halfDay = Math.acos(cosOmega) * 180 / Math.PI * 4;
  // The middle of the time zone: its standard offset in degrees.
  const longitude = (offsetMin - dstMin) / 4;
  const noon = 720 - 4 * longitude - equation + offsetMin;
  const wrap = (m: number): number => ((Math.round(m) % 1440) + 1440) % 1440;
  const t = new SunTimes();
  t.sunrise = wrap(noon - halfDay);
  t.sunset = wrap(noon + halfDay);
  return t;
}

export function dayOfYear(date: Date): number {
  const start = new Date(date.getFullYear(), 0, 1);
  return Math.floor((new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime() - start.getTime()) /
    86400000) + 1;
}

/** Today's sunrise and sunset in the device's time zone. */
export function sunTimesHere(date: Date = new Date()): SunTimes {
  try {
    const zone = i18n.getTimeZone();
    const offset = zone.getOffset(date.getTime()) / 60000;
    const dst = offset - zone.getRawOffset() / 60000;
    return sunTimes(dayOfYear(date), offset, dst, isSouthern(zone.getID()));
  } catch (e) {
    const offset = -date.getTimezoneOffset();
    return sunTimes(dayOfYear(date), offset, 0, false);
  }
}
