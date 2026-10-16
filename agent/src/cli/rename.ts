/** `pnpm rename --name <Name>` — rewrites the PROJECT_NAME constant in web/lib/brand.ts and agent/src/brand.ts. */
import fs from 'node:fs';
import path from 'node:path';
import { repoRoot } from '../paths';

export const BRAND_FILES = ['web/lib/brand.ts', 'agent/src/brand.ts'];

export function renameProject(root: string, name: string): string[] {
  if (!/^[A-Za-z][A-Za-z0-9 _-]{0,40}$/.test(name))
    throw new Error(`invalid project name: ${name}`);
  const changed: string[] = [];
  for (const rel of BRAND_FILES) {
    const file = path.join(root, rel);
    const src = fs.readFileSync(file, 'utf8');
    const next = src.replace(
      /export const PROJECT_NAME = '[^']*';/,
      `export const PROJECT_NAME = '${name}';`,
    );
    if (next === src && !src.includes(`'${name}'`))
      throw new Error(`PROJECT_NAME not found in ${rel}`);
    if (next !== src) {
      fs.writeFileSync(file, next);
      changed.push(rel);
    }
  }
  return changed;
}

function main(): void {
  const idx = process.argv.indexOf('--name');
  const name = idx >= 0 ? process.argv[idx + 1] : undefined;
  if (!name) {
    console.error('usage: pnpm rename --name <NewName>');
    process.exit(1);
  }
  const changed = renameProject(repoRoot(), name);
  console.log(
    changed.length ? `renamed → ${name}: ${changed.join(', ')}` : `already named ${name}`,
  );
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) main();
