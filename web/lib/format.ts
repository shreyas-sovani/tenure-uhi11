export function shortAddr(addr: string): string {
  if (addr.length < 10) return addr;
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

/** Human quote-per-base for an 18-decimal base and a 6-decimal quote (ETH/USDC). */
export function tickToQuote(tick: number): number {
  return 1.0001 ** tick * 1e12;
}

/**
 * Human price of 1 WETH in USDC when the pair is WETH/USDC, whatever the currency order.
 * Otherwise, token1 per 1 token0.
 */
export function pairPrice(
  tick: number,
  token0: { symbol: string; decimals: number },
  token1: { symbol: string; decimals: number },
): { label: string; price: number } {
  const token1PerToken0 = 1.0001 ** tick * 10 ** (token0.decimals - token1.decimals);
  const wethUsdc =
    (token0.symbol === 'WETH' && token1.symbol === 'USDC') ||
    (token0.symbol === 'USDC' && token1.symbol === 'WETH');
  if (!wethUsdc) {
    return { label: `${token1.symbol}/${token0.symbol}`, price: token1PerToken0 };
  }
  const usdcPerEth = token0.symbol === 'WETH' ? token1PerToken0 : 1 / token1PerToken0;
  return { label: 'USDC/ETH', price: usdcPerEth };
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
