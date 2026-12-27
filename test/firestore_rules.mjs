// Checks firestore.rules against the local emulator, never the live database:
//   firebase emulators:exec --only firestore --project demo-embelia \
//     "node test/firestore_rules.mjs"
const host = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080';
const root = 'projects/demo-embelia/databases/(default)/documents';
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');

// The emulator accepts unsigned tokens, so any user can be simulated.
const token = (email) =>
  `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
    sub: email ?? 'no-email', user_id: email ?? 'no-email',
    aud: 'demo-embelia', iss: 'https://securetoken.google.com/demo-embelia',
    iat: 1, exp: 9999999999, ...(email && { email }),
  })}.`;
const ADMIN = 'owner'; // bypasses the rules, for setting up data
const alex = token('alex@example.com');
const sam = token('sam@example.com');
const noEmail = token(null);

const call = async (auth, path, body) => {
  const res = await fetch(`http://${host}/v1/${root}${path}`, {
    method: body ? 'POST' : 'GET',
    headers: auth ? { Authorization: `Bearer ${auth}` } : {},
    body: body && JSON.stringify(body),
  });
  await res.text();
  return res.status;
};
const int = (n) => ({ integerValue: `${n}` });
const set = (path, fields) => ({ update: { name: `${root}${path}`, fields } });
const commit = (auth, ...writes) => call(auth, ':commit', { writes });
const query = (auth, collectionId, allDescendants = false) =>
  call(auth, ':runQuery', {
    structuredQuery: { from: [{ collectionId, allDescendants }] },
  });

let failed = 0;
const check = async (name, allowed, status) => {
  const got = await status;
  // 404 is a permitted read of a document that doesn't exist.
  const ok = allowed ? got === 200 || got === 404 : got === 403;
  if (!ok) failed++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name} (${got})`);
};

const text = (s) => ({ stringValue: s });
const map = (fields) => ({ mapValue: { fields } });
const uids = (...list) => ({ arrayValue: { values: list.map(text) } });

const me = '/users/alex@example.com';
const other = '/users/sam@example.com';
await commit(ADMIN, set(other, { streak: int(5) }), set(`${other}/totalTask/t`, {}));

// Records.
await check('look for own record', true, call(alex, me));
await check('create own record', true, commit(alex, set(me, { streak: int(0) })));
await check('delete own old tasks', true, commit(alex, { delete: `${root}${me}/totalTask/t` }));
await check("read someone else's record", false, call(alex, other));
await check("change someone else's record", false, commit(alex, set(other, { streak: int(0) })));
await check("delete someone else's record", false, commit(alex, { delete: `${root}${other}` }));
await check("list someone else's tasks", false, call(alex, `${other}/totalTask`));
await check('list every user', false, query(alex, 'users'));
await check('use any other collection', false, commit(alex, set('/other/x', {})));
await check('signed out: read a record', false, call(null, other));
await check('account without email: read a record', false, call(noEmail, other));
await check('owner still has access', true, call(sam, other));

// Flowers. The test's user ids are the email addresses.
const [A, S, K] = ['alex@example.com', 'sam@example.com', 'kim@example.com'];
const kim = token(K);
const code = '/pairs/ABCDEFGH2345';
const names = (...list) => map(Object.fromEntries(list.map((n) => [n, text(n.slice(0, 3))])));
const open = { members: uids(A), names: names(A), flowers: map({}) };
const joined = { members: uids(A, S), names: names(A, S), flowers: map({}) };
const flower = (o = {}) => map({ kind: int(2), note: int(1), day: text('2026-12-27'), ...o });
const mine = (auth, uid) => call(auth, ':runQuery', { structuredQuery: {
  from: [{ collectionId: 'pairs' }],
  where: { fieldFilter: { field: { fieldPath: 'members' }, op: 'ARRAY_CONTAINS', value: text(uid) } },
} });

await check('invite as someone else', false, commit(alex, set(code, { ...open, members: uids(S) })));
await check('invite with a short code', false, commit(alex, set('/pairs/ABC', open)));
await check('invite with something extra', false, commit(alex, set(code, { ...open, note: text('x') })));
await check('invite', true, commit(alex, set(code, open)));
await check('try a code that does not exist', false, call(sam, '/pairs/ZZZZZZZZZZZZ'));
await check('look at an open invitation', true, call(sam, code));
await check('look at it signed out', false, call(null, code));
await check('send before anyone joined', false, commit(alex, set(code, { ...open, flowers: map({ [A]: flower() }) })));
await check('push the other one out', false, commit(sam, set(code, { ...joined, members: uids(S) })));
await check('join and rename the other one', false, commit(sam, set(code, { ...joined, names: map({ [A]: text('Bad'), [S]: text('Sam') }) })));
await check('join with a long name', false, commit(sam, set(code, { ...joined, names: map({ [A]: text('ale'), [S]: text('x'.repeat(41)) }) })));
await check('join', true, commit(sam, set(code, joined)));
await check('join as a third', false, commit(kim, set(code, { ...joined, members: uids(A, S, K), names: names(A, S, K) })));
await check('read it as a third', false, call(kim, code));
await check('send a flower', true, commit(sam, set(code, { ...joined, flowers: map({ [S]: flower() }) })));
await check('send one back', true, commit(alex, set(code, { ...joined, flowers: map({ [S]: flower(), [A]: flower() }) })));
await check("change the other one's flower", false, commit(alex, set(code, { ...joined, flowers: map({ [S]: flower({ kind: int(4) }), [A]: flower() }) })));
await check('write a text on it', false, commit(sam, set(code, { ...joined, flowers: map({ [S]: flower({ note: text('mean') }), [A]: flower() }) })));
await check('add a text to it', false, commit(sam, set(code, { ...joined, flowers: map({ [S]: flower({ extra: text('mean') }), [A]: flower() }) })));
await check('send as a third', false, commit(kim, set(code, { ...joined, flowers: map({ [K]: flower() }) })));
await check('list own friends', true, mine(sam, S));
await check("list someone else's friends", false, mine(kim, S));
await check('list every pair', false, query(alex, 'pairs'));
await check('end it as a third', false, commit(kim, { delete: `${root}${code}` }));
await check('end it', true, commit(sam, { delete: `${root}${code}` }));

console.log(failed ? `${failed} failed` : 'All rules checks passed');
process.exit(failed ? 1 : 0);
