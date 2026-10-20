/** Pyth ETH/USD → Uniswap tick. P1 S6. Quote (token1) per base (token0), integer price. */
import { getTickAtSqrtPrice, MAX_SQRT_PRICE, MIN_SQRT_PRICE } from '../math/tick';
import { isqrt } from '../math/wad';

const Q96 = 1n << 96n;

export interface HumanPrice {
  /** Integer price, e.g. 250000 with priceDecimals 2 = 2500.00 quote per base. */
  price: bigint;
  priceDecimals: number;
  decimals0: number;
  decimals1: number;
}

/** sqrtPriceX96 for a human quote/base price. token0 is base, token1 is quote. */
export function humanPriceToSqrtX96(p: HumanPrice): bigint {
  if (p.price <= 0n) throw new Error('price must be positive');
  // raw = price / 10^priceDecimals * 10^decimals1 / 10^decimals0
  // sqrtPriceX96 = sqrt(raw) * 2^96 = sqrt(price * 10^decimals1 * 2^192 / (10^priceDecimals * 10^decimals0))
  const num = p.price * 10n ** BigInt(p.decimals1) * Q96 * Q96;
  const den = 10n ** BigInt(p.priceDecimals + p.decimals0);
  const sqrt = isqrt(num / den);
  if (sqrt < MIN_SQRT_PRICE || sqrt >= MAX_SQRT_PRICE) {
    throw new Error('price is outside Uniswap tick range');
  }
  return sqrt;
}

export function humanPriceToTick(p: HumanPrice): number {
  return getTickAtSqrtPrice(humanPriceToSqrtX96(p));
}

/** Hermes publish times older than `maxAgeSec` (default 60) are stale. */
export function pythIsStale(publishTime: number, now: number, maxAgeSec = 60): boolean {
  return now - publishTime > maxAgeSec;
}

export const PYTH_ETH_USD_ID = '0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace';
/** Not the deployment chain. Ethereum Sepolia's Pyth contract is read from Pyth's EVM list before A6.5. */
export const PYTH_UNICHAIN_SEPOLIA = '0x2880aB155794e7179c9eE2e38200202908C17B43';
