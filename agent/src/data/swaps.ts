import type { DatasetSwap } from './dataset';

export interface RawSwapLog {
  blockNumber: bigint;
  logIndex: number;
  args: { amount0: bigint; amount1: bigint; sqrtPriceX96: bigint; tick: number };
}

/**
 * Pool events report the swapper's balance delta: the input token is the one with the negative delta.
 * amountSpecified = |negative delta| (exact-input of the input token). Returns undefined for
 * degenerate swaps (no negative leg / zero amounts).
 */
export function toDatasetSwap(log: RawSwapLog, ts: number): DatasetSwap | undefined {
  const { amount0, amount1, sqrtPriceX96, tick } = log.args;
  let zeroForOne: boolean;
  let input: bigint;
  if (amount0 < 0n && amount1 >= 0n) {
    zeroForOne = true;
    input = -amount0;
  } else if (amount1 < 0n && amount0 >= 0n) {
    zeroForOne = false;
    input = -amount1;
  } else {
    return undefined;
  }
  if (input === 0n || sqrtPriceX96 === 0n) return undefined;
  return {
    block: Number(log.blockNumber),
    ts,
    zeroForOne,
    amountSpecified: input.toString(),
    sqrtPriceAfter: sqrtPriceX96.toString(),
    tickAfter: tick,
  };
}

export function sortLogs<T extends { blockNumber: bigint; logIndex: number }>(logs: T[]): T[] {
  return [...logs].sort((a, b) =>
    a.blockNumber === b.blockNumber ? a.logIndex - b.logIndex : a.blockNumber < b.blockNumber ? -1 : 1,
  );
}

/** Block timestamps for unique blocks, in bounded concurrency. */
export async function fetchTimestamps(
  blocks: readonly bigint[],
  getTs: (b: bigint) => Promise<bigint>,
  concurrency = 16,
): Promise<Map<bigint, number>> {
  const uniq = [...new Set(blocks)];
  const out = new Map<bigint, number>();
  let i = 0;
  async function worker(): Promise<void> {
    for (;;) {
      const idx = i++;
      if (idx >= uniq.length) return;
      const b = uniq[idx]!;
      let lastErr: unknown;
      for (let attempt = 0; attempt < 4; attempt++) {
        try {
          out.set(b, Number(await getTs(b)));
          lastErr = undefined;
          break;
        } catch (err) {
          lastErr = err;
          await new Promise((r) => setTimeout(r, 200 * 2 ** attempt));
        }
      }
      if (lastErr) throw lastErr;
    }
  }
  await Promise.all(Array.from({ length: Math.min(concurrency, uniq.length) }, () => worker()));
  return out;
}
