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
const add = (path, field) => ({
  transform: {
    document: `${root}${path}`,
    fieldTransforms: [{ fieldPath: field, increment: int(1) }],
  },
});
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

const me = '/users/alex@example.com';
const other = '/users/sam@example.com';
await commit(ADMIN, set(other, { xp: int(5) }),
  set(`${other}/totalTask/t`, { status: { stringValue: 'active' } }),
  set('/recommendedTasks/r', { taskName: { stringValue: 'Walk' } }));

// What the app does.
await check('look for own record', true, call(alex, me));
await check('create own record', true, commit(alex, set(me, { xp: int(0) })));
await check('add a task and count it', true, commit(alex,
  set(`${me}/totalTask/t`, { status: { stringValue: 'active' } }),
  add(me, 'totalTask')));
await check('complete a task and earn xp', true, commit(alex,
  set(`${me}/totalTask/t`, { status: { stringValue: 'completed' } }),
  add(me, 'xp')));
await check('list own tasks', true, call(alex, `${me}/totalTask`));
await check('list recommended tasks', true, query(alex, 'recommendedTasks'));

// What nobody should be able to do.
await check("read someone else's record", false, call(alex, other));
await check("change someone else's record", false, commit(alex, set(other, { xp: int(0) })));
await check("delete someone else's record", false, commit(alex, { delete: `${root}${other}` }));
await check("list someone else's tasks", false, call(alex, `${other}/totalTask`));
await check("change someone else's task", false, commit(alex, set(`${other}/totalTask/t`, {})));
await check('list every user', false, query(alex, 'users'));
await check("list everyone's tasks", false, query(alex, 'totalTask', true));
await check('edit recommended tasks', false, commit(alex, set('/recommendedTasks/r', {})));
await check('use any other collection', false, commit(alex, set('/other/x', {})));
await check('signed out: read a record', false, call(null, other));
await check('signed out: list recommended tasks', false, query(null, 'recommendedTasks'));
await check('account without email: read a record', false, call(noEmail, other));
await check('owner still has access', true, call(sam, other));

console.log(failed ? `${failed} failed` : 'All rules checks passed');
process.exit(failed ? 1 : 0);
