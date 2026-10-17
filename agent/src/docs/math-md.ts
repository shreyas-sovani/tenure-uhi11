/** Worked examples for docs/math.md. Numbers come from the same functions that write fixtures. */
import { allMathFixtures } from '../fixtures/generate';

export function mathMarkdown(): string {
  const all = allMathFixtures();
  const pick = (name: string) => {
    const file = all[name];
    if (!file) throw new Error(`missing ${name}`);
    const c = file.cases[0] as { name: string; input: unknown; output: unknown };
    return { schema: file.schema, description: file.description, example: c };
  };
  const blocks: Array<[string, string]> = [
    ['7.1 Valuation', 'valuation.json'],
    ['7.5 Benchmark', 'benchmark.json'],
    ['7.6 Scoring', 'scoring.json'],
    ['7.7 Ladder', 'ladder.json'],
    ['7.8 Performance fee', 'fee.json'],
    ['7.10 Reshape', 'reshape.json'],
    ['7.12 Volatility', 'vol.json'],
  ];
  const parts = [
    '# Tenure math',
    '',
    'These are the PRD §7 formulas as implemented in `agent/src/math`. Every integer in the',
    'examples is copied from `fixtures/*.json`. Regenerate both with `pnpm fixtures`.',
    '',
    'Units: `WAD = 1e18`. `t`, `alpha`, `R`, `S` are WAD. Drawdowns and consistency are basis points.',
    '`kDeflate` is in bps (5000 = 0.5). Ladder deflation uses `floor(log2 n)` = bit-length − 1.',
    '',
    'The contract scales shares by `SHARE_SCALE = 1e12`, so its per-share `S` is',
    '`nav * 1e18 * 1e12 / totalShares` (`docs/contracts/interface-v1.md`). These fixtures follow the PRD',
    'form `S = nav * 1e18 / totalShares` and do not apply that scale.',
    '`ProgramCtx.sigmaTicksWad` is `uint128`. `vol.json` keeps full-precision `sigmaWad`.',
    '',
  ];
  for (const [heading, file] of blocks) {
    const { description, example } = pick(file);
    parts.push(
      `## ${heading}`,
      '',
      description,
      '',
      'First fixture case:',
      '',
      '```json',
      JSON.stringify(example, null, 2),
      '```',
      '',
    );
  }
  parts.push(
    '## 7.13 VolBand',
    '',
    '`half = clamp(k · σ · √horizon, minW, maxW)` with the center on `valTick`, then align to spacing.',
    'DEFAULT is `(k=3, horizon=3600, τ=0.5, minW=600, maxW=6000, core=10000)`. A 1-tick σ',
    'over 3600 blocks is `3·1·60 = 180`, which clamps up to `minW = 600`. See `agent/test/volband.test.ts`.',
    '',
    '## 7.14 Intents',
    '',
    'Domain `Tenure` / `1`, type `Target(uint256 strategyId,int24 tickLower,int24 tickUpper,uint16 coreWeightBps,uint64 nonce,uint64 deadline)`.',
    'Vectors live in `fixtures/eip712.json` (anvil test key #1).',
    '',
  );
  return parts.join('\n');
}
