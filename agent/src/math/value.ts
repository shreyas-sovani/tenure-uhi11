/** PRD §7.2 position value in quote units. `q` is the quote currency (0 or 1; default 1). */
import { getAmountsForLiquidity } from './liquidity';
import { getSqrtPriceAtTick } from './tick';
import { mulDiv, Q96 } from './wad';

export type Quote = 0 | 1;

/** Value of `x` token0 in token1 terms: x·P, P = sqrtP² / 2^192. */
export function token0ToToken1(x: bigint, sqrtP: bigint): bigint {
  return mulDiv(mulDiv(x, sqrtP, Q96), sqrtP, Q96);
}

/** Value of `y` token1 in token0 terms: y / P. */
export function token1ToToken0(y: bigint, sqrtP: bigint): bigint {
  return mulDiv(mulDiv(y, Q96, sqrtP), Q96, sqrtP);
}

/** Quote value of a (token0, token1) pair. */
export function quoteValue(x: bigint, y: bigint, sqrtP: bigint, q: Quote = 1): bigint {
  return q === 1 ? y + token0ToToken1(x, sqrtP) : x + token1ToToken0(y, sqrtP);
}

/** Quote value of a single token amount: `isQuote` → itself; else converted through P. */
export function toQuote(
  amount: bigint,
  isQuoteToken: boolean,
  sqrtP: bigint,
  q: Quote = 1,
): bigint {
  if (isQuoteToken) return amount;
  return q === 1 ? token0ToToken1(amount, sqrtP) : token1ToToken0(amount, sqrtP);
}

export interface LegLike {
  lower: number;
  upper: number;
  liquidity: bigint;
}

export function legValue(leg: LegLike, sqrtP: bigint, q: Quote = 1): bigint {
  const { amount0, amount1 } = getAmountsForLiquidity(
    sqrtP,
    getSqrtPriceAtTick(leg.lower),
    getSqrtPriceAtTick(leg.upper),
    leg.liquidity,
  );
  return quoteValue(amount0, amount1, sqrtP, q);
}
