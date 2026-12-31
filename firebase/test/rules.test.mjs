// Realtime Database rules tests for Bubble Pop's block (bp_rooms, bp_inbox),
// run on the emulator against the stand-in shared rules + our block:
//   sh scripts/rules/test-rules.sh
// Plain node:test + fetch, no npm packages.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

const HOST = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const NS = 'demo-bubble-pop-default-rtdb';
const SV = { '.sv': 'timestamp' };

function token(uid) {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  return b64({ alg: 'none', typ: 'JWT' }) + '.' + b64({
    sub: uid, user_id: uid, iat: now, exp: now + 3600, aud: 'demo-bubble-pop',
    iss: 'https://securetoken.google.com/demo-bubble-pop', firebase: { sign_in_provider: 'anonymous', identities: {} },
  }) + '.';
}

async function call(who, method, path, body) {
  const url = `http://${HOST}/${path}.json?ns=${NS}` + (who && who !== 'owner' ? `&auth=${token(who)}` : '');
  const headers = { 'Content-Type': 'application/json' };
  if (who === 'owner') headers.Authorization = 'Bearer owner';
  const r = await fetch(url, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await r.text();
  return { status: r.status, body: text ? JSON.parse(text) : null };
}
const ok = async (p) => { const r = await p; assert.equal(r.status, 200, JSON.stringify(r.body)); return r.body; };
const denied = async (p) => { const r = await p; assert.notEqual(r.status, 200, 'expected the rules to refuse this'); };

const CODE = 'ABCDEF';
const R = `bp_rooms/${CODE}`;
const HOST_UID = 'hostUid1';
const GUEST = 'guestUid2';
const THIRD = 'thirdUid3';
const STRANGER = 'strangerUid9';
const nk = { a: 3, b: 7 };

function newRoom(over = {}) {
  return {
    meta: { host: HOST_UID, mode: 'turn', seed: 4242, shots: 10, max: 2, created: SV, expires: Date.now() + 7200000, ...(over.meta || {}) },
    slots: { 0: HOST_UID },
    players: { [HOST_UID]: { slot: 0, nk, col: 1, seen: SV } },
    state: { phase: 'lobby', seq: 0, turn: 0 },
    ...(over.extra || {}),
  };
}
const joinUpd = (uid, slot) => ({ [`slots/${slot}`]: uid, [`players/${uid}`]: { slot, nk, col: 2, seen: SV } });
const startState = (order) => ({ phase: 'play', n: order.length, order: Object.fromEntries(order.map((u, i) => [String(i), u])), seq: 0, turn: 0, turnAt: SV, startAt: SV });
function moveUpd(by, n, nPlayers = 2, extra = {}) {
  return {
    [`moves/${n}`]: { by, a: 1800, c: 2, sw: false, h: 'abc', at: SV, ...(extra.move || {}) },
    'state/seq': n, 'state/turn': n % nPlayers, 'state/turnAt': SV,
    snap: { n, b: 'aaaa', s: '0,0|0,0|0,0|1,2|1|5|0,,-1', h: 'abc' },
    ...(extra.upd || {}),
  };
}

async function playingRoom(mode = 'turn', max = 2) {
  await ok(call(HOST_UID, 'PUT', R, newRoom({ meta: { mode, max } })));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await ok(call(HOST_UID, 'PUT', `${R}/state`, startState([HOST_UID, GUEST])));
}

beforeEach(async () => {
  await ok(call('owner', 'PUT', '', null));
});

// ---------------------------------------------------------------- creating

test('signed-out visitors can do nothing', async () => {
  await denied(call(null, 'PUT', R, newRoom()));
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  await denied(call(null, 'GET', `${R}/meta`));
  await denied(call(null, 'GET', R));
});

test('a guest creates a room as its host', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  const meta = await ok(call(HOST_UID, 'GET', `${R}/meta`));
  assert.equal(meta.host, HOST_UID);
});

test('room codes are 6 letters without I or O', async () => {
  await denied(call(HOST_UID, 'PUT', 'bp_rooms/ABCDE1', newRoom()));
  await denied(call(HOST_UID, 'PUT', 'bp_rooms/ABCDEI', newRoom()));
  await denied(call(HOST_UID, 'PUT', 'bp_rooms/abcdef', newRoom()));
});

test('creating checks host, mode, shots, size, times and starts empty', async () => {
  await denied(call(GUEST, 'PUT', R, newRoom()));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { mode: 'chat' } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { shots: 99 } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { max: 5 } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { created: 5 } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { expires: Date.now() + 30 * 86400000 } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ meta: { title: 'hello' } })));
  await denied(call(HOST_UID, 'PUT', R, newRoom({ extra: { moves: { 1: { by: HOST_UID, a: 1, c: 1, sw: false, at: SV } } } })));
  const two = newRoom();
  two.slots[1] = GUEST;
  two.players[GUEST] = { slot: 1, nk, col: 2, seen: SV };
  await denied(call(HOST_UID, 'PUT', R, two));
  const play = newRoom();
  play.state.phase = 'play';
  await denied(call(HOST_UID, 'PUT', R, play));
});

test('a live room cannot be taken over; an expired one can be reused or deleted', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  await denied(call(STRANGER, 'PUT', R, { ...newRoom(), meta: { ...newRoom().meta, host: STRANGER }, slots: { 0: STRANGER }, players: { [STRANGER]: { slot: 0, nk, col: 1, seen: SV } } }));
  await denied(call(STRANGER, 'DELETE', R));
  await ok(call('owner', 'PUT', `${R}/meta/expires`, Date.now() - 1000));
  await ok(call(STRANGER, 'PUT', R, { ...newRoom(), meta: { ...newRoom().meta, host: STRANGER }, slots: { 0: STRANGER }, players: { [STRANGER]: { slot: 0, nk, col: 1, seen: SV } } }));
  await ok(call('owner', 'PUT', `${R}/meta/expires`, Date.now() - 1000));
  await ok(call(THIRD, 'DELETE', R));
});

// ---------------------------------------------------------------- joining

test('anyone signed in can check a code, only members read the room', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  await ok(call(STRANGER, 'GET', `${R}/meta`));
  await ok(call(STRANGER, 'GET', `${R}/slots`));
  await ok(call(STRANGER, 'GET', `${R}/state`));
  await denied(call(STRANGER, 'GET', R));
  await denied(call(STRANGER, 'GET', `${R}/players`));
  await ok(call(HOST_UID, 'GET', R));
});

test('joining takes a free seat with a matching player entry', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom({ meta: { max: 3 } })));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST }));
  await denied(call(GUEST, 'PATCH', R, { [`players/${GUEST}`]: { slot: 1, nk, col: 2, seen: SV } }));
  await denied(call(GUEST, 'PATCH', R, joinUpd(THIRD, 1)));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST, [`players/${GUEST}`]: { slot: 2, nk, col: 2, seen: SV } }));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await ok(call(GUEST, 'GET', R));
  await denied(call(THIRD, 'PATCH', R, joinUpd(THIRD, 1)));
  await denied(call(GUEST, 'PATCH', R, joinUpd(GUEST, 2)));
  await ok(call(THIRD, 'PATCH', R, joinUpd(THIRD, 2)));
});

test('the room size is capped by its seats', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom({ meta: { max: 2 } })));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await denied(call(THIRD, 'PATCH', R, joinUpd(THIRD, 2)));
  await denied(call(THIRD, 'PATCH', R, joinUpd(THIRD, 3)));
  await denied(call(THIRD, 'PATCH', R, joinUpd(THIRD, 4)));
  await ok(call(HOST_UID, 'PUT', 'bp_rooms/BCDEFG', newRoom({ meta: { max: 4 } })));
  await ok(call(THIRD, 'PATCH', 'bp_rooms/BCDEFG', joinUpd(THIRD, 3)));
});

test('players are kid-safe: two word indexes, a colour, no free text', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST, [`players/${GUEST}`]: { slot: 1, nk, col: 2, seen: SV, name: 'Bob' } }));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST, [`players/${GUEST}`]: { slot: 1, nk: { a: 'Bob', b: 1 }, col: 2, seen: SV } }));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST, [`players/${GUEST}`]: { slot: 1, nk: { a: 99, b: 1 }, col: 2, seen: SV } }));
  await denied(call(GUEST, 'PATCH', R, { 'slots/1': GUEST, [`players/${GUEST}`]: { slot: 1, nk, col: 9, seen: SV } }));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await ok(call(GUEST, 'PUT', `${R}/players/${GUEST}/seen`, SV));
  await denied(call(GUEST, 'PUT', `${R}/players/${GUEST}/slot`, 0));
  await denied(call(GUEST, 'PUT', `${R}/players/${HOST_UID}/left`, true));
  await denied(call(GUEST, 'DELETE', `${R}/players/${GUEST}`));
});

// ---------------------------------------------------------------- starting

test('only the host starts, with members only, and nobody joins after', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom({ meta: { max: 3 } })));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await denied(call(GUEST, 'PUT', `${R}/state`, startState([HOST_UID, GUEST])));
  await denied(call(HOST_UID, 'PUT', `${R}/state`, startState([HOST_UID, STRANGER])));
  await denied(call(HOST_UID, 'PUT', `${R}/state`, { ...startState([HOST_UID, GUEST]), n: 3 }));
  await denied(call(HOST_UID, 'PUT', `${R}/state`, { ...startState([HOST_UID, GUEST]), seq: 4 }));
  await ok(call(HOST_UID, 'PUT', `${R}/state`, startState([HOST_UID, GUEST])));
  await denied(call(THIRD, 'PATCH', R, joinUpd(THIRD, 2)));
  await denied(call(HOST_UID, 'PUT', `${R}/state`, startState([HOST_UID, GUEST])));
});

// ---------------------------------------------------------------- moves

test('moves: only the player whose turn it is, numbered seq + 1, with the turn passed on', async () => {
  await playingRoom();
  await denied(call(GUEST, 'PATCH', R, moveUpd(GUEST, 1)));
  await denied(call(STRANGER, 'PATCH', R, moveUpd(STRANGER, 1)));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 2)));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { upd: { 'state/turn': 0 } })));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(GUEST, 1)));
  await ok(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1)));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 2)));
  await ok(call(GUEST, 'PATCH', R, moveUpd(GUEST, 2)));
  const st = await ok(call(GUEST, 'GET', `${R}/state`));
  assert.equal(st.seq, 2);
  assert.equal(st.turn, 0);
});

test('moves are written once and need the seq, the snapshot and the timestamp', async () => {
  await playingRoom();
  const noSeq = moveUpd(HOST_UID, 1);
  delete noSeq['state/seq'];
  await denied(call(HOST_UID, 'PATCH', R, noSeq));
  const noSnap = moveUpd(HOST_UID, 1);
  delete noSnap.snap;
  await denied(call(HOST_UID, 'PATCH', R, noSnap));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { move: { at: 5 } })));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { move: { a: 9000 } })));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { move: { msg: 'hi' } })));
  await ok(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1)));
  await denied(call(HOST_UID, 'PUT', `${R}/moves/1`, { by: HOST_UID, a: 1, c: 1, sw: false, at: SV }));
  await denied(call(GUEST, 'PUT', `${R}/state/seq`, 5));
});

test('the match stops at players x shots moves', async () => {
  await playingRoom();
  await ok(call('owner', 'PATCH', `${R}/state`, { seq: 20, turn: 0 }));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 21, 2, { upd: { 'state/turn': 1 } })));
});

test('a turn can be skipped by others only after 24 s, or at once if that player left', async () => {
  await playingRoom();
  const skip = (by) => moveUpd(by, 1, 2, { move: { skip: true, a: undefined, c: undefined, sw: undefined } });
  await denied(call(GUEST, 'PATCH', R, skip(GUEST)));
  await ok(call('owner', 'PUT', `${R}/state/turnAt`, Date.now() - 30000));
  await ok(call(GUEST, 'PATCH', R, skip(GUEST)));
  // the guest's own turn now; the guest leaves, the host may skip at once
  await ok(call(GUEST, 'PUT', `${R}/players/${GUEST}/left`, true));
  await ok(call(HOST_UID, 'PATCH', R, { ...moveUpd(HOST_UID, 2, 2, { move: { skip: true } }) }));
});

test('a player may skip their own turn any time', async () => {
  await playingRoom();
  await ok(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { move: { skip: true } })));
});

test('a turn battle only ends with a move; a race can be ended by a member', async () => {
  await playingRoom();
  await denied(call(HOST_UID, 'PUT', `${R}/state/phase`, 'done'));
  await ok(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1, 2, { upd: { 'state/phase': 'done' } })));
  await denied(call(HOST_UID, 'PUT', `${R}/state/phase`, 'play'));
  await ok(call('owner', 'PUT', '', null));
  await playingRoom('race');
  await denied(call(STRANGER, 'PUT', `${R}/state/phase`, 'done'));
  await ok(call(GUEST, 'PUT', `${R}/state/phase`, 'done'));
});

// ---------------------------------------------------------------- race, reactions, rematch

test('race progress: own row only, shots never go back, frozen once done', async () => {
  await playingRoom('race');
  const row = (shots, done = false) => ({ score: 120, shots, left: 40, done, clear: false, at: SV });
  await ok(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(2)));
  await denied(call(GUEST, 'PUT', `${R}/race/${HOST_UID}`, row(2)));
  await denied(call(STRANGER, 'PUT', `${R}/race/${STRANGER}`, row(2)));
  await denied(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(1)));
  await denied(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(11)));
  await denied(call(GUEST, 'PUT', `${R}/race/${GUEST}`, { ...row(3), clear: true }));
  await ok(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(4, true)));
  await denied(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(5, true)));
  await ok(call('owner', 'PUT', '', null));
  await playingRoom('turn');
  await denied(call(GUEST, 'PUT', `${R}/race/${GUEST}`, row(2)));
});

test('reactions: fixed faces only, own row, not more than one a second', async () => {
  await playingRoom();
  await ok(call(GUEST, 'PUT', `${R}/react/${GUEST}`, { e: 3, at: SV }));
  await denied(call(GUEST, 'PUT', `${R}/react/${GUEST}`, { e: 2, at: SV }));
  await denied(call(HOST_UID, 'PUT', `${R}/react/${HOST_UID}`, { e: 6, at: SV }));
  await denied(call(HOST_UID, 'PUT', `${R}/react/${HOST_UID}`, { e: 1, at: SV, text: 'hi' }));
  await denied(call(HOST_UID, 'PUT', `${R}/react/${GUEST}`, { e: 1, at: SV }));
  await denied(call(STRANGER, 'PUT', `${R}/react/${STRANGER}`, { e: 1, at: SV }));
  await ok(call(HOST_UID, 'PUT', `${R}/react/${HOST_UID}`, { e: 5, at: SV }));
});

test('rematch link: a member sets it once', async () => {
  await playingRoom();
  await denied(call(STRANGER, 'PUT', `${R}/next`, 'GHJKLM'));
  await denied(call(GUEST, 'PUT', `${R}/next`, 'not a code'));
  await ok(call(GUEST, 'PUT', `${R}/next`, 'GHJKLM'));
  await denied(call(HOST_UID, 'PUT', `${R}/next`, 'MNPQRS'));
});

test('expired rooms cannot be read or played', async () => {
  await playingRoom();
  await ok(call('owner', 'PUT', `${R}/meta/expires`, Date.now() - 1000));
  await denied(call(HOST_UID, 'GET', R));
  await denied(call(HOST_UID, 'PATCH', R, moveUpd(HOST_UID, 1)));
  await denied(call(GUEST, 'PUT', `${R}/react/${GUEST}`, { e: 1, at: SV }));
});

// ---------------------------------------------------------------- invites

test('invites: from a lobby member, read and cleared only by the invited player', async () => {
  await ok(call(HOST_UID, 'PUT', R, newRoom()));
  const inv = { code: CODE, nk, at: SV };
  await ok(call(HOST_UID, 'PUT', `bp_inbox/${GUEST}/${HOST_UID}`, inv));
  await denied(call(STRANGER, 'PUT', `bp_inbox/${GUEST}/${STRANGER}`, inv));
  await denied(call(STRANGER, 'PUT', `bp_inbox/${GUEST}/${HOST_UID}`, inv));
  await denied(call(HOST_UID, 'PUT', `bp_inbox/${GUEST}/${HOST_UID}`, { ...inv, text: 'come play' }));
  await denied(call(HOST_UID, 'PUT', `bp_inbox/${HOST_UID}/${HOST_UID}`, inv));
  await ok(call(GUEST, 'GET', `bp_inbox/${GUEST}`));
  await denied(call(STRANGER, 'GET', `bp_inbox/${GUEST}`));
  await denied(call(HOST_UID, 'DELETE', `bp_inbox/${GUEST}/${HOST_UID}`));
  await ok(call(GUEST, 'DELETE', `bp_inbox/${GUEST}/${HOST_UID}`));
  await ok(call(GUEST, 'PATCH', R, joinUpd(GUEST, 1)));
  await ok(call(HOST_UID, 'PUT', `${R}/state`, startState([HOST_UID, GUEST])));
  await denied(call(HOST_UID, 'PUT', `bp_inbox/${THIRD}/${HOST_UID}`, inv));
});

// ---------------------------------------------------------------- other apps

test('the other apps in the shared rules keep their own rules', async () => {
  await ok(call(GUEST, 'PUT', 'otherApp/x1', { owner: GUEST }));
  await denied(call(GUEST, 'PUT', 'otherApp/x2', { owner: HOST_UID }));
  await denied(call(GUEST, 'GET', 'anotherApp'));
  await denied(call(GUEST, 'PUT', 'bp_other/x', { a: 1 }));
});
