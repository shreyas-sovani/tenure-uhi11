/** Human token amounts and slippage floors. Used by the deposit panel. */

export function parseTokenAmount(raw: string, decimals: number): bigint | null {
  const text = raw.trim();
  if (text === '' || text === '.') return null;
  if (!/^\d+(\.\d+)?$/.test(text)) return null;
  if (decimals < 0 || decimals > 36) return null;
  const [whole, frac = ''] = text.split('.');
  if (frac.length > decimals) return null;
  const scale = 10n ** BigInt(decimals);
  const padded = (frac + '0'.repeat(decimals)).slice(0, decimals);
  return BigInt(whole ?? '0') * scale + BigInt(padded === '' ? '0' : padded);
}

/** Floor `amount` by `slippageBps` (100 = 1%). */
export function applySlippage(amount: bigint, slippageBps: number): bigint {
  if (amount <= 0n) return 0n;
  if (!Number.isFinite(slippageBps) || slippageBps <= 0) return amount;
  if (slippageBps >= 10_000) return 0n;
  return (amount * BigInt(10_000 - Math.floor(slippageBps))) / 10_000n;
}
