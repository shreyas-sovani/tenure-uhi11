import { describe, expect, it } from 'vitest';
import { buildProgram } from '../src/index';

describe('cli', () => {
  it('lists all commands', () => {
    const names = buildProgram().commands.map((c) => c.name());
    for (const n of ['manager', 'keeper', 'flow', 'fetch-swaps', 'gen']) {
      expect(names).toContain(n);
    }
  });
});
