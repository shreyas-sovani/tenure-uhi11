import fs from 'node:fs';
import path from 'node:path';
import { allMathFixtures } from '../fixtures/generate';
import { fixturesDir } from '../paths';

const dir = fixturesDir();
fs.mkdirSync(dir, { recursive: true });
for (const [name, content] of Object.entries(allMathFixtures())) {
  fs.writeFileSync(path.join(dir, name), JSON.stringify(content, null, 2) + '\n');
  console.log(`wrote fixtures/${name} (${content.cases.length} cases)`);
}
