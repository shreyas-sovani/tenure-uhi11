import { repoRoot } from '../paths';
import { checkAll, generateAll, writeAll } from './gen-lib';

const root = repoRoot();
const out = generateAll(root);
if (process.argv.includes('--check')) {
  const stale = checkAll(root, out);
  if (stale.length > 0) {
    console.error(`stale generated files (run \`pnpm gen\`):\n  ${stale.join('\n  ')}`);
    process.exit(1);
  }
  console.log('generated files are up to date');
} else {
  const written = writeAll(root, out);
  console.log(written.length ? `generated:\n  ${written.join('\n  ')}` : 'already up to date');
}
