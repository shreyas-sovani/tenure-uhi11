import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { readmeProblems } from '../src/cli/readme-check';
import { repoRoot } from '../src/paths';

describe('readme', () => {
  it('has the sections the submission checklist asks for', () => {
    const md = fs.readFileSync(path.join(repoRoot(), 'README.md'), 'utf8');
    expect(readmeProblems(md)).toEqual([]);
  });
});
