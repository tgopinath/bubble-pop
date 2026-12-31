// Splices Bubble Pop's block (firebase/bp.rules.jsonc) into a full Realtime
// Database rules file between its BEGIN/END markers, leaving every other
// character of the file as it was. Used for the tests (stand-in rules) and at
// deploy time (live rules of the shared project gopinath-apps).
import { readFileSync } from 'node:fs';

export const BEGIN = '// ── BUBBLE POP (begin)';
export const END = '// ── BUBBLE POP (end)';
export const OUR_KEYS = ['bp_rooms', 'bp_inbox'];

export function fragment() {
  return readFileSync(new URL('../../firebase/bp.rules.jsonc', import.meta.url), 'utf8').trimEnd();
}

// Removes // and /* */ comments outside strings (RTDB rules allow both).
export function stripComments(text) {
  let out = '';
  let i = 0;
  let inStr = false;
  while (i < text.length) {
    const c = text[i];
    if (inStr) {
      out += c;
      if (c === '\\') { out += text[i + 1] ?? ''; i += 2; continue; }
      if (c === '"') inStr = false;
      i++;
      continue;
    }
    if (c === '"') { inStr = true; out += c; i++; continue; }
    if (c === '/' && text[i + 1] === '/') { while (i < text.length && text[i] !== '\n') i++; continue; }
    if (c === '/' && text[i + 1] === '*') { const e = text.indexOf('*/', i + 2); i = e < 0 ? text.length : e + 2; continue; }
    out += c;
    i++;
  }
  return out;
}

export function parseRules(text) {
  return JSON.parse(stripComments(text));
}

// Returns the merged rules text.
export function splice(base, block = fragment()) {
  const body = block.replace(/,\s*$/, '');
  let before;
  let after;
  const a = base.indexOf(BEGIN);
  if (a >= 0) {
    const b = base.indexOf(END, a);
    if (b < 0) throw new Error('BEGIN marker without END marker');
    const lineStart = base.lastIndexOf('\n', a) + 1;
    before = base.slice(0, lineStart);
    after = base.slice(b + END.length).replace(/^,?/, '');
  } else {
    const m = /"rules"\s*:\s*\{/.exec(base);
    if (!m) throw new Error('No "rules": { in the base rules');
    before = base.slice(0, m.index + m[0].length) + '\n';
    after = '\n' + base.slice(m.index + m[0].length).replace(/^\s*\n/, '');
  }
  // a comma after our block only if another key follows it
  const rest = stripComments(after).trimStart();
  const sep = rest.startsWith('"') ? ',' : '';
  const merged = before + body.replace(/\n\s*\/\/ ── BUBBLE POP \(end\)$/, sep + '\n    ' + END) + after;
  check(base, merged);
  return merged;
}

// Throws unless the merged file parses, holds our keys, and every other key
// is exactly what the base had.
export function check(base, merged) {
  const b = parseRules(base).rules;
  const m = parseRules(merged).rules;
  for (const k of OUR_KEYS) if (!m[k]) throw new Error('merged rules miss ' + k);
  const others = (o) => JSON.stringify(Object.fromEntries(Object.entries(o).filter(([k]) => !OUR_KEYS.includes(k))));
  if (others(b) !== others(m)) throw new Error('merging changed another app\'s rules');
  const top = (o) => JSON.stringify(Object.keys(o).filter((k) => k !== 'rules'));
  if (top(parseRules(base)) !== top(parseRules(merged))) throw new Error('top-level keys changed');
}
