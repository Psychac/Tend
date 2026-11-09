// Copies the tracked hooks in .githooks into this clone's .git/hooks.
// Copying (rather than setting core.hooksPath) keeps any global hooks chain working.
import { chmodSync, copyFileSync, mkdirSync, readdirSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';

const root = execFileSync('git', ['rev-parse', '--show-toplevel'], { encoding: 'utf8' }).trim();
const gitDir = execFileSync('git', ['rev-parse', '--absolute-git-dir'], {
  encoding: 'utf8',
}).trim();
const target = join(gitDir, 'hooks');
mkdirSync(target, { recursive: true });

for (const name of readdirSync(join(root, '.githooks'))) {
  const to = join(target, name);
  copyFileSync(join(root, '.githooks', name), to);
  chmodSync(to, 0o755);
  console.log(`installed ${name}`);
}
