export function shortAddr(addr: string): string {
  if (addr.length < 10) return addr;
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

/** Human quote-per-base for an 18-decimal base and a 6-decimal quote (ETH/USDC). */
export function tickToQuote(tick: number): number {
  return 1.0001 ** tick * 1e12;
}

export function quote(n: number, digits = 2): string {
  if (!Number.isFinite(n)) return '—';
  return n.toLocaleString('en-US', {
    maximumFractionDigits: digits,
    minimumFractionDigits: digits,
  });
}

export function bps(n: number): string {
  return `${(n / 100).toFixed(2)}%`;
}

export function fromWad(w: bigint, digits = 2): string {
  const neg = w < 0n;
  const v = neg ? -w : w;
  const scale = 10n ** BigInt(digits);
  const scaled = (v * scale) / 10n ** 18n;
  const whole = scaled / scale;
  const frac = (scaled % scale).toString().padStart(digits, '0');
  return `${neg ? '-' : ''}${whole.toString()}.${frac}`;
}

export function feeTier(fee: number): string {
  return `${(fee / 10_000).toFixed(2)}%`;
}
