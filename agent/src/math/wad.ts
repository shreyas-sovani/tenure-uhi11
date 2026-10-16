/**
 * Fixed-point primitives with Solidity semantics (BigInt):
 *  - unsigned division floors; signed division truncates toward zero (same as `/` on int256);
 *  - mulDiv reverts (throws) on division by zero or on a result that does not fit in uint256.
 */
export const WAD = 10n ** 18n;
export const Q96 = 1n << 96n;
export const Q128 = 1n << 128n;
export const BPS = 10_000n;
export const MAX_UINT256 = (1n << 256n) - 1n;
/** ε = 1e-12 · WAD, floor applied to a WAD-scaled variance (PRD §7.6). */
export const EPSILON = 1_000_000n;

export function mulDiv(a: bigint, b: bigint, d: bigint): bigint {
  if (d === 0n) throw new Error('mulDiv: division by zero');
  const r = (a * b) / d;
  if (r > MAX_UINT256) throw new Error('mulDiv: overflow');
  return r;
}

export function mulDivUp(a: bigint, b: bigint, d: bigint): bigint {
  if (d === 0n) throw new Error('mulDivUp: division by zero');
  const p = a * b;
  const r = p / d + (p % d === 0n ? 0n : 1n);
  if (r > MAX_UINT256) throw new Error('mulDivUp: overflow');
  return r;
}

export function divUp(a: bigint, d: bigint): bigint {
  if (d === 0n) throw new Error('divUp: division by zero');
  return a / d + (a % d === 0n ? 0n : 1n);
}

/** floor(sqrt(n)). */
export function isqrt(n: bigint): bigint {
  if (n < 0n) throw new Error('isqrt: negative');
  if (n < 2n) return n;
  let x = 1n << BigInt((n.toString(2).length + 1) >> 1);
  for (;;) {
    const y = (x + n / x) >> 1n;
    if (y >= x) return x;
    x = y;
  }
}

/** sqrt of a WAD-scaled value, result WAD-scaled: floor(sqrt(x · WAD)). */
export function sqrtWad(x: bigint): bigint {
  return isqrt(x * WAD);
}

/** Integer log2: bit-length − 1 (0 for n ≤ 1). Used for Sybil deflation (PRD §7.7). */
export function intLog2(n: bigint): number {
  if (n <= 1n) return 0;
  return n.toString(2).length - 1;
}

export function min(a: bigint, b: bigint): bigint {
  return a < b ? a : b;
}

export function max(a: bigint, b: bigint): bigint {
  return a > b ? a : b;
}

export function abs(a: bigint): bigint {
  return a < 0n ? -a : a;
}

/** Floor division for signed integers (rounds toward −∞). */
export function floorDiv(a: bigint, b: bigint): bigint {
  const q = a / b;
  return a % b !== 0n && a < 0n !== b < 0n ? q - 1n : q;
}

/** Recursively convert bigint to decimal strings (fixture serialisation). */
export function stringify<T>(value: T): unknown {
  if (typeof value === 'bigint') return value.toString();
  if (Array.isArray(value)) return value.map((v) => stringify(v));
  if (value !== null && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, stringify(v)]));
  }
  return value;
}
