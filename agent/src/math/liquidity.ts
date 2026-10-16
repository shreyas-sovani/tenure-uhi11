/** Mirrors v4-periphery `LiquidityAmounts` and v4-core `SqrtPriceMath` (rounding variants). */
import { divUp, mulDiv, mulDivUp, Q96 } from './wad';

function order(a: bigint, b: bigint): [bigint, bigint] {
  return a > b ? [b, a] : [a, b];
}

export function getLiquidityForAmount0(sqrtA: bigint, sqrtB: bigint, amount0: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  const intermediate = mulDiv(a, b, Q96);
  return mulDiv(amount0, intermediate, b - a);
}

export function getLiquidityForAmount1(sqrtA: bigint, sqrtB: bigint, amount1: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  return mulDiv(amount1, Q96, b - a);
}

export function getLiquidityForAmounts(
  sqrtP: bigint,
  sqrtA: bigint,
  sqrtB: bigint,
  amount0: bigint,
  amount1: bigint,
): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  if (sqrtP <= a) return getLiquidityForAmount0(a, b, amount0);
  if (sqrtP < b) {
    const l0 = getLiquidityForAmount0(sqrtP, b, amount0);
    const l1 = getLiquidityForAmount1(a, sqrtP, amount1);
    return l0 < l1 ? l0 : l1;
  }
  return getLiquidityForAmount1(a, b, amount1);
}

/** Floor-rounded token0 amount (LiquidityAmounts.getAmount0ForLiquidity). */
export function getAmount0ForLiquidity(sqrtA: bigint, sqrtB: bigint, liquidity: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  return mulDiv(liquidity << 96n, b - a, b) / a;
}

/** Floor-rounded token1 amount. */
export function getAmount1ForLiquidity(sqrtA: bigint, sqrtB: bigint, liquidity: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  return mulDiv(liquidity, b - a, Q96);
}

/** Round-up token0 amount (SqrtPriceMath.getAmount0Delta, roundUp = true). */
export function getAmount0Up(sqrtA: bigint, sqrtB: bigint, liquidity: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  return divUp(mulDivUp(liquidity << 96n, b - a, b), a);
}

/** Round-up token1 amount (SqrtPriceMath.getAmount1Delta, roundUp = true). */
export function getAmount1Up(sqrtA: bigint, sqrtB: bigint, liquidity: bigint): bigint {
  const [a, b] = order(sqrtA, sqrtB);
  return mulDivUp(liquidity, b - a, Q96);
}

export interface Amounts {
  amount0: bigint;
  amount1: bigint;
}

export function getAmountsForLiquidity(
  sqrtP: bigint,
  sqrtA: bigint,
  sqrtB: bigint,
  liquidity: bigint,
): Amounts {
  const [a, b] = order(sqrtA, sqrtB);
  if (sqrtP <= a) return { amount0: getAmount0ForLiquidity(a, b, liquidity), amount1: 0n };
  if (sqrtP < b) {
    return {
      amount0: getAmount0ForLiquidity(sqrtP, b, liquidity),
      amount1: getAmount1ForLiquidity(a, sqrtP, liquidity),
    };
  }
  return { amount0: 0n, amount1: getAmount1ForLiquidity(a, b, liquidity) };
}

/** Round-up amounts: what `PoolManager.modifyLiquidity` charges when adding liquidity. */
export function getAmountsForLiquidityUp(
  sqrtP: bigint,
  sqrtA: bigint,
  sqrtB: bigint,
  liquidity: bigint,
): Amounts {
  const [a, b] = order(sqrtA, sqrtB);
  if (sqrtP <= a) return { amount0: getAmount0Up(a, b, liquidity), amount1: 0n };
  if (sqrtP < b) {
    return {
      amount0: getAmount0Up(sqrtP, b, liquidity),
      amount1: getAmount1Up(a, sqrtP, liquidity),
    };
  }
  return { amount0: 0n, amount1: getAmount1Up(a, b, liquidity) };
}
