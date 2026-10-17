import fs from 'node:fs';
import path from 'node:path';
import { mathMarkdown } from '../docs/math-md';
import { allMathFixtures, eip712Fixture } from '../fixtures/generate';
import { fixturesDir, repoRoot } from '../paths';

const dir = fixturesDir();
fs.mkdirSync(dir, { recursive: true });
const all = { ...allMathFixtures(), 'eip712.json': await eip712Fixture() };
for (const [name, content] of Object.entries(all)) {
  fs.writeFileSync(path.join(dir, name), JSON.stringify(content, null, 2) + '\n');
  console.log(`wrote fixtures/${name} (${content.cases.length} cases)`);
}
const math = path.join(repoRoot(), 'docs', 'math.md');
fs.writeFileSync(math, mathMarkdown());
console.log('wrote docs/math.md');
