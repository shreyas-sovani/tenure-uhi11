import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { allMathFixtures, eip712Fixture } from '../src/fixtures/generate';
import { fixturesDir } from '../src/paths';
import { Rng } from '../src/fixtures/rng';

const generated = { ...allMathFixtures(), 'eip712.json': await eip712Fixture() };

function walk(v: unknown, visit: (x: unknown) => void): void {
  visit(v);
  if (Array.isArray(v)) v.forEach((x) => walk(x, visit));
  else if (v && typeof v === 'object') Object.values(v).forEach((x) => walk(x, visit));
}

describe('math fixtures (S2)', () => {
  for (const [name, content] of Object.entries(generated)) {
    describe(name, () => {
      it('has enough cases', () => {
        expect(content.cases.length).toBeGreaterThanOrEqual(name === 'eip712.json' ? 10 : 50);
      });

      it('encodes every integer as a decimal string (no JSON numbers, no bigint)', () => {
        walk(content.cases, (x) => {
          expect(typeof x).not.toBe('number');
          expect(typeof x).not.toBe('bigint');
        });
      });

      it('is identical to the committed file (regenerate with `pnpm fixtures`)', () => {
        const onDisk = fs.readFileSync(path.join(fixturesDir(), name), 'utf8');
        expect(onDisk).toBe(JSON.stringify(content, null, 2) + '\n');
      });
    });
  }

  it('case names are unique within each file', () => {
    for (const content of Object.values(generated)) {
      const names = content.cases.map((c) => (c as { name: string }).name);
      expect(new Set(names).size).toBe(names.length);
    }
  });
});

describe('rng', () => {
  it('is deterministic and covers ranges', () => {
    const a = new Rng(42);
    const b = new Rng(42);
    for (let i = 0; i < 100; i++) expect(a.next()).toBe(b.next());
    const r = new Rng(1);
    for (let i = 0; i < 500; i++) {
      const v = r.logBig(1n, 10n ** 30n);
      expect(v >= 1n && v <= 10n ** 30n).toBe(true);
      expect(r.big(5n, 9n) >= 5n).toBe(true);
    }
    expect(['a', 'b']).toContain(r.pick(['a', 'b']));
  });
});

import { recoverTypedDataAddress, hashTypedData } from 'viem';
import { intentDigest, targetTypes, type intentDomain } from '../src/eip712';

describe('eip712 fixture', () => {
  it('digest equals viem hashTypedData and signature recovers the signer', async () => {
    const f = generated['eip712.json'];
    for (const c of f.cases as Array<{
      input: {
        domain: ReturnType<typeof intentDomain> & { chainId: string };
        message: Record<string, string>;
        signer: `0x${string}`;
      };
      output: { digest: `0x${string}`; signature: `0x${string}` };
    }>) {
      const domain = { ...c.input.domain, chainId: Number(c.input.domain.chainId) };
      const message = {
        strategyId: BigInt(c.input.message.strategyId!),
        tickLower: Number(c.input.message.tickLower),
        tickUpper: Number(c.input.message.tickUpper),
        coreWeightBps: Number(c.input.message.coreWeightBps),
        nonce: BigInt(c.input.message.nonce!),
        deadline: BigInt(c.input.message.deadline!),
      };
      expect(hashTypedData({ domain, types: targetTypes, primaryType: 'Target', message })).toBe(
        c.output.digest,
      );
      expect(intentDigest(domain.chainId, domain.verifyingContract, message)).toBe(c.output.digest);
      const recovered = await recoverTypedDataAddress({
        domain,
        types: targetTypes,
        primaryType: 'Target',
        message,
        signature: c.output.signature,
      });
      expect(recovered).toBe(c.input.signer);
    }
    expect(f.cases.length).toBeGreaterThanOrEqual(10);
  });
});
