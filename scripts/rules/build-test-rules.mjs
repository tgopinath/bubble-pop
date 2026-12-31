// Builds firebase/.build/database.rules.json = stand-in rules + our block, for the emulator.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { splice } from './rules-lib.mjs';

const base = readFileSync(new URL('../../firebase/standin.rules.jsonc', import.meta.url), 'utf8');
mkdirSync(new URL('../../firebase/.build/', import.meta.url), { recursive: true });
writeFileSync(new URL('../../firebase/.build/database.rules.json', import.meta.url), splice(base));
console.log('Wrote firebase/.build/database.rules.json');
