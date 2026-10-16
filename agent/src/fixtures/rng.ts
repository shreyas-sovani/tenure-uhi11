/** Deterministic PRNG (mulberry32) so generated fixtures are reproducible byte-for-byte. */
export class Rng {
  private s: number;
  constructor(seed: number) {
    this.s = seed >>> 0;
  }
  next(): number {
    this.s = (this.s + 0x6d2b79f5) >>> 0;
    let t = this.s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  /** Integer in [lo, hi] inclusive. */
  int(lo: number, hi: number): number {
    return lo + Math.floor(this.next() * (hi - lo + 1));
  }
  /** BigInt in [lo, hi] inclusive (up to ~2^52 granularity composed of two draws). */
  big(lo: bigint, hi: bigint): bigint {
    const span = hi - lo + 1n;
    let r = 0n;
    for (let i = 0; i < 6; i++) r = (r << 32n) | BigInt(Math.floor(this.next() * 4294967296));
    return lo + (r % span);
  }
  /** Log-uniform BigInt in [lo, hi] (lo ≥ 1): spreads cases across magnitudes. */
  logBig(lo: bigint, hi: bigint): bigint {
    const bl = (x: bigint) => x.toString(2).length;
    const bits = this.int(bl(lo), bl(hi));
    const top = (1n << BigInt(bits)) - 1n;
    const v = this.big(1n << BigInt(Math.max(bits - 1, 0)), top);
    return v < lo ? lo : v > hi ? hi : v;
  }
  pick<T>(xs: readonly T[]): T {
    return xs[this.int(0, xs.length - 1)] as T;
  }
}
