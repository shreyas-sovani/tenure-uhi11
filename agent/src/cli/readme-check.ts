import fs from 'node:fs';
import path from 'node:path';
import { repoRoot } from '../paths';

const REQUIRED = [
  '## Architecture',
  '## Ladder',
  '## Math',
  '## Addresses',
  '## How to run',
  '## Tests',
  '## Partner integrations',
  '## Prior art and credits',
  '## Limitations',
  '## License',
  '## Video',
];

export function readmeProblems(markdown: string): string[] {
  return REQUIRED.filter((h) => !markdown.includes(h)).map((h) => `missing ${h}`);
}

const isMain =
  process.argv[1] !== undefined && import.meta.url === new URL(`file://${process.argv[1]}`).href;
if (isMain) {
  const file = path.join(repoRoot(), 'README.md');
  const problems = readmeProblems(fs.readFileSync(file, 'utf8'));
  if (problems.length) {
    console.error(problems.join('\n'));
    process.exit(1);
  }
  console.log('README sections ok');
}
