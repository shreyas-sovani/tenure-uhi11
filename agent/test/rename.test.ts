import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { BRAND_FILES, renameProject } from '../src/cli/rename';

describe('rename', () => {
  it('rewrites both brand files and rejects bad names', () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'tenure-rename-'));
    for (const rel of BRAND_FILES) {
      fs.mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
      fs.writeFileSync(path.join(root, rel), "export const PROJECT_NAME = 'Tenure';\n");
    }
    expect(renameProject(root, 'Callup')).toEqual(BRAND_FILES);
    for (const rel of BRAND_FILES) {
      expect(fs.readFileSync(path.join(root, rel), 'utf8')).toContain("'Callup'");
    }
    expect(renameProject(root, 'Callup')).toEqual([]);
    expect(() => renameProject(root, "x'; evil")).toThrow();
    fs.writeFileSync(path.join(root, BRAND_FILES[0]!), 'nothing here');
    expect(() => renameProject(root, 'Other')).toThrow();
  });
});
