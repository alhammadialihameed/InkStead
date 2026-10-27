// SPDX-License-Identifier: GPL-3.0-or-later

// Fractional order keys, the same base-62 scheme as the core's order.rs (David Greenspan's
// "Implementing Fractional Indexing"): the first key is a0, then a1, a2, ..., and a key between
// a0 and a1 is a0V. The app needs them to move outline items (OutlineItem.order) and layers.

const DIGITS = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
const ZERO = '0';
const SMALLEST_INTEGER = 'A00000000000000000000000000';

function midpoint(a: string, b: string | undefined): string {
  if (b !== undefined && b.length > 0) {
    let n = 0;
    while (n < b.length && (n < a.length ? a.charAt(n) : ZERO) === b.charAt(n)) {
      n++;
    }
    if (n > 0) {
      return b.substring(0, n) + midpoint(a.substring(Math.min(n, a.length)), b.substring(n));
    }
  }
  const digitA = a.length > 0 ? DIGITS.indexOf(a.charAt(0)) : 0;
  const digitB = b !== undefined && b.length > 0 ? DIGITS.indexOf(b.charAt(0)) : DIGITS.length;
  if (digitB - digitA > 1) {
    return DIGITS.charAt(Math.round(0.5 * (digitA + digitB)));
  }
  if (b !== undefined && b.length > 1) {
    return b.substring(0, 1);
  }
  return DIGITS.charAt(digitA) + midpoint(a.substring(Math.min(1, a.length)), undefined);
}

function integerLength(head: string): number {
  if (head >= 'a' && head <= 'z') {
    return head.charCodeAt(0) - 'a'.charCodeAt(0) + 2;
  }
  if (head >= 'A' && head <= 'Z') {
    return 'Z'.charCodeAt(0) - head.charCodeAt(0) + 2;
  }
  throw new Error(`invalid order key head ${head}`);
}

function integerPart(key: string): string {
  const len = integerLength(key.charAt(0));
  if (len > key.length) {
    throw new Error(`invalid order key ${key}`);
  }
  return key.substring(0, len);
}

function increment(x: string): string | undefined {
  const head = x.charAt(0);
  const digs = x.substring(1).split('');
  let carry = true;
  for (let i = digs.length - 1; carry && i >= 0; i--) {
    const d = DIGITS.indexOf(digs[i]) + 1;
    if (d === DIGITS.length) {
      digs[i] = ZERO;
    } else {
      digs[i] = DIGITS.charAt(d);
      carry = false;
    }
  }
  if (carry) {
    if (head === 'Z') {
      return 'a' + ZERO;
    }
    if (head === 'z') {
      return undefined;
    }
    const h = String.fromCharCode(head.charCodeAt(0) + 1);
    if (h > 'a') {
      digs.push(ZERO);
    } else {
      digs.pop();
    }
    return h + digs.join('');
  }
  return head + digs.join('');
}

function decrement(x: string): string | undefined {
  const head = x.charAt(0);
  const digs = x.substring(1).split('');
  let borrow = true;
  const last = DIGITS.charAt(DIGITS.length - 1);
  for (let i = digs.length - 1; borrow && i >= 0; i--) {
    const d = DIGITS.indexOf(digs[i]) - 1;
    if (d === -1) {
      digs[i] = last;
    } else {
      digs[i] = DIGITS.charAt(d);
      borrow = false;
    }
  }
  if (borrow) {
    if (head === 'a') {
      return 'Z' + last;
    }
    if (head === 'A') {
      return undefined;
    }
    const h = String.fromCharCode(head.charCodeAt(0) - 1);
    if (h < 'Z') {
      digs.push(last);
    } else {
      digs.pop();
    }
    return h + digs.join('');
  }
  return head + digs.join('');
}

/** True for a key the core accepts. */
export function isValidKey(key: string): boolean {
  if (key.length === 0 || key === SMALLEST_INTEGER) {
    return false;
  }
  try {
    const i = integerPart(key);
    const f = key.substring(i.length);
    for (let n = 0; n < key.length; n++) {
      if (DIGITS.indexOf(key.charAt(n)) < 0) {
        return false;
      }
    }
    return !f.endsWith(ZERO);
  } catch (e) {
    return false;
  }
}

/** A key that sorts between a and b; '' stands for "no key" at either end. */
export function keyBetween(a: string, b: string): string {
  if (a.length > 0 && b.length > 0 && a >= b) {
    throw new Error(`order keys out of order: ${a} >= ${b}`);
  }
  if (a.length === 0) {
    if (b.length === 0) {
      return 'a' + ZERO;
    }
    const ib = integerPart(b);
    const fb = b.substring(ib.length);
    if (ib === SMALLEST_INTEGER) {
      return ib + midpoint('', fb);
    }
    if (ib < b) {
      return ib;
    }
    const res = decrement(ib);
    if (res === undefined) {
      throw new Error('cannot make a key before the smallest one');
    }
    return res;
  }
  const ia = integerPart(a);
  const fa = a.substring(ia.length);
  if (b.length === 0) {
    const i = increment(ia);
    return i === undefined ? ia + midpoint(fa, undefined) : i;
  }
  const ib = integerPart(b);
  const fb = b.substring(ib.length);
  if (ia === ib) {
    return ia + midpoint(fa, fb);
  }
  const i = increment(ia);
  if (i === undefined) {
    throw new Error('cannot make a key after the largest one');
  }
  if (i < b) {
    return i;
  }
  return ia + midpoint(fa, undefined);
}

/** The key after the last one, or the first key. */
export function keyAfter(last: string): string {
  return keyBetween(last, '');
}
