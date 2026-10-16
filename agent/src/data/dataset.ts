import { z } from 'zod';

export interface DatasetMeta {
  chain: string;
  poolId: string;
  fromBlock: number;
  toBlock: number;
  tickSpacing: number;
  fee: number;
}

export interface DatasetSwap {
  block: number;
  ts: number;
  zeroForOne: boolean;
  /** exact-input amount of the input token (base units, decimal string) */
  amountSpecified: string;
  sqrtPriceAfter: string;
  tickAfter: number;
}

export interface Dataset {
  meta: DatasetMeta;
  swaps: DatasetSwap[];
}

const decStr = z.string().regex(/^[0-9]+$/, 'decimal string');

export const datasetSchema = z.object({
  meta: z.object({
    chain: z.string().min(1),
    poolId: z.string().regex(/^0x[0-9a-fA-F]{64}$/),
    fromBlock: z.number().int().nonnegative(),
    toBlock: z.number().int().nonnegative(),
    tickSpacing: z.number().int().positive(),
    fee: z.number().int().nonnegative(),
  }),
  swaps: z.array(
    z.object({
      block: z.number().int().nonnegative(),
      ts: z.number().int().nonnegative(),
      zeroForOne: z.boolean(),
      amountSpecified: decStr,
      sqrtPriceAfter: decStr,
      tickAfter: z.number().int(),
    }),
  ),
});

/** One swap per line keeps diffs small and the file ~120 bytes/swap. Valid JSON. */
export function serializeDataset(ds: Dataset): string {
  const head = JSON.stringify(ds.meta);
  const lines = ds.swaps.map((s) => '    ' + JSON.stringify(s));
  return `{\n  "meta": ${head},\n  "swaps": [\n${lines.join(',\n')}\n  ]\n}\n`;
}

export interface ValidationResult {
  ok: boolean;
  errors: string[];
  swaps: number;
  blocks: number;
  fromBlock: number;
  toBlock: number;
}

export function validateDataset(raw: unknown, opts: { minSwaps?: number } = {}): ValidationResult {
  const errors: string[] = [];
  const parsed = datasetSchema.safeParse(raw);
  if (!parsed.success) {
    const issues = parsed.error.issues.slice(0, 5).map((i) => `${i.path.join('.')}: ${i.message}`);
    return { ok: false, errors: issues, swaps: 0, blocks: 0, fromBlock: 0, toBlock: 0 };
  }
  const { meta, swaps } = parsed.data;
  let prevBlock = -1;
  let prevTs = -1;
  const blocks = new Set<number>();
  swaps.forEach((s, i) => {
    if (s.block < prevBlock) errors.push(`swap ${i}: block ${s.block} < previous ${prevBlock}`);
    if (s.ts < prevTs) errors.push(`swap ${i}: ts ${s.ts} < previous ${prevTs}`);
    if (BigInt(s.amountSpecified) === 0n) errors.push(`swap ${i}: zero amountSpecified`);
    if (BigInt(s.sqrtPriceAfter) === 0n) errors.push(`swap ${i}: zero sqrtPriceAfter`);
    if (s.block < meta.fromBlock || s.block > meta.toBlock) errors.push(`swap ${i}: block outside meta range`);
    prevBlock = s.block;
    prevTs = s.ts;
    blocks.add(s.block);
  });
  if (opts.minSwaps !== undefined && swaps.length < opts.minSwaps) {
    errors.push(`only ${swaps.length} swaps, need ≥ ${opts.minSwaps}`);
  }
  return {
    ok: errors.length === 0,
    errors: errors.slice(0, 10),
    swaps: swaps.length,
    blocks: blocks.size,
    fromBlock: swaps[0]?.block ?? 0,
    toBlock: swaps[swaps.length - 1]?.block ?? 0,
  };
}
