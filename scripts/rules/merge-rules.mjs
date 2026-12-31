// DEPLOY STEP 1 of 2 (run only when a deploy is wanted).
// Realtime Database rules in gopinath-apps are shared by several apps. This
// reads the LIVE rules with the signed-in Firebase CLI, swaps in only the
// BUBBLE POP block, checks no other app's rules changed, and writes
//   firebase/.build/database.rules.merged.json   (to deploy)
//   firebase/.build/database.rules.live-backup.json
// Both are git-ignored: the shared rules never go into this public repo.
// The CLI needs a default project to read live rules, so a temporary
// .firebaserc (default gopinath-apps) is written and removed again.
// Step 2 (prints below): npx firebase-tools database:set /.settings/rules ...
import { execFileSync } from 'node:child_process';
import { existsSync, writeFileSync, unlinkSync, mkdirSync } from 'node:fs';
import { splice } from './rules-lib.mjs';

const root = new URL('../../', import.meta.url).pathname;
const rc = root + '.firebaserc';
const madeRc = !existsSync(rc);
if (madeRc) writeFileSync(rc, JSON.stringify({ projects: { default: 'gopinath-apps' } }));
let live;
try {
  live = execFileSync('npx', ['-y', 'firebase-tools@15', 'database:get', '/.settings/rules',
    '--project', 'gopinath-apps', '--instance', 'gopinath-apps-default-rtdb'], { cwd: root, encoding: 'utf8' });
} finally {
  if (madeRc) unlinkSync(rc);
}
if (!live.includes('"rules"')) throw new Error('Could not read live rules:\n' + live);
const merged = splice(live);
mkdirSync(root + 'firebase/.build', { recursive: true });
writeFileSync(root + 'firebase/.build/database.rules.live-backup.json', live);
writeFileSync(root + 'firebase/.build/database.rules.merged.json', merged);
console.log('Wrote firebase/.build/database.rules.merged.json (live backup next to it).');
console.log('Run the rules tests against it, re-read live to confirm nothing changed, then deploy with:');
console.log('  npx -y firebase-tools@15 database:set /.settings/rules firebase/.build/database.rules.merged.json --project gopinath-apps --instance gopinath-apps-default-rtdb');
