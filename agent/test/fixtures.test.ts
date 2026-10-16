import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { allMathFixtures } from '../src/fixtures/generate';
import { fixturesDir } from '../src/paths';
import { Rng } from '../src/fixtures/rng';

const generated = allMathFixtures();

function walk(v: unknown, visit: (x: unknown) => void): void {
  visit(v);
  if (Array.isArray(v)) v.forEach((x) => walk(x, visit));
  else if (v && typeof v === 'object') Object.values(v).forEach((x) => walk(x, visit));
}

describe('math fixtures (S2)', () => {
  for (const [name, content] of Object.entries(generated)) {
    describe(name, () => {
      it('has ≥ 50 cases', () => {
        expect(content.cases.length).toBeGreaterThanOrEqual(50);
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
