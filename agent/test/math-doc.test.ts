import { describe, expect, it } from 'vitest';
import { allMathFixtures } from '../src/fixtures/generate';
import { mathMarkdown } from '../src/docs/math-md';

describe('math doc', () => {
  it('embeds the first reshape fixture case so the prose cannot drift', () => {
    const md = mathMarkdown();
    const reshape = allMathFixtures()['reshape.json']!;
    const first = reshape.cases[0] as { name: string; output: { idle0: string } };
    expect(md).toContain(first.name);
    expect(md).toContain(first.output.idle0);
    expect(md).toContain('7.10');
    expect(md).toContain('pnpm fixtures');
  });
});
