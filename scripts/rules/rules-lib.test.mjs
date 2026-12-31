// Tests for the rules splicer (no emulator needed): node --test scripts/rules/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { splice, parseRules, BEGIN, END } from './rules-lib.mjs';

const live = `{
  // shared rules
  "rules": {
    "mactalk": { ".read": "auth != null" }, // trailing comment
    "neonStrike": {
      "$room": { ".write": "auth != null" }
    }
  }
}
`;

test('inserts our block and leaves every other byte alone', () => {
  const m = splice(live);
  assert.ok(m.includes(BEGIN) && m.includes(END));
  const r = parseRules(m).rules;
  assert.deepEqual(Object.keys(r), ['bp_rooms', 'bp_inbox', 'mactalk', 'neonStrike']);
  const outside = m.slice(0, m.indexOf('    ' + BEGIN)) + m.slice(m.indexOf(END) + END.length).replace(/^,/, '');
  assert.equal(outside.replace(/\n/g, ''), live.replace(/\n/g, ''));
});

test('a second merge replaces the block in place (no duplicate)', () => {
  const once = splice(live);
  const twice = splice(once);
  assert.equal(twice, once);
  assert.equal(twice.split(BEGIN).length, 2);
});

test('works when Bubble Pop is the only app (no trailing comma)', () => {
  const m = splice('{ "rules": { } }');
  assert.deepEqual(Object.keys(parseRules(m).rules), ['bp_rooms', 'bp_inbox']);
});

test('an old block is swapped for the new one', () => {
  const old = live.replace('"rules": {', `"rules": {\n    ${BEGIN}\n    "bp_rooms": { ".read": true },\n    ${END}`);
  const m = splice(old);
  assert.equal(parseRules(m).rules.bp_rooms['.read'], undefined);
  assert.ok(parseRules(m).rules.bp_inbox);
  assert.deepEqual(parseRules(m).rules.mactalk, parseRules(live).rules.mactalk);
});

test('refuses a base without a rules object', () => {
  assert.throws(() => splice('{ "nope": {} }'));
});
