// The `push` Edge Function (tech spec TX45, TX45a), run in Node against a
// fake Google: the real function file, with fetch and the clock given.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, createVerify } from 'node:crypto';
import {
  forgetAccessToken, handle, syncMessage,
} from '../functions/push/index.ts';

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const account = {
  project_id: 'tend-test',
  client_email: 'push@tend-test.iam.gserviceaccount.com',
  private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
};

/** A fake Google: hands out access tokens and accepts FCM sends. */
function google({ fcmStatus = 200, fcmBody = '{"name":"m1"}' } = {}) {
  const calls = [];
  const fetch = async (url, init) => {
    calls.push({ url: String(url), init });
    if (String(url).startsWith('https://oauth2.googleapis.com/token')) {
      return new Response(JSON.stringify({ access_token: `at-${calls.length}`, expires_in: 3600 }));
    }
    return new Response(fcmBody, { status: fcmStatus });
  };
  return { calls, fetch };
}

let clock = Date.UTC(2026, 11, 23, 10);
const deps = (g) => ({ secret: 's3cret', account, fetch: g.fetch, now: () => clock });

const request = (body, secret = 's3cret', method = 'POST') =>
  new Request('https://x.supabase.co/functions/v1/push', {
    method,
    headers: { 'x-tend-push-secret': secret, 'Content-Type': 'application/json' },
    body: method === 'POST' ? JSON.stringify(body) : undefined,
  });

beforeEach(() => {
  forgetAccessToken();
  clock = Date.UTC(2026, 11, 23, 10);
});

test('TX45 the message only says to sync: no names, item or entry', () => {
  assert.deepEqual(syncMessage('tok'), {
    token: 'tok', data: { type: 'sync' }, android: { priority: 'high' },
  });
});

test('TX45a sends one FCM message to the token, signed in as the service account', async () => {
  const g = google();
  const res = await handle(request({ token: 'phone-token' }), deps(g));
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { sent: true });

  const [auth, send] = g.calls;
  // A JWT for the FCM scope, signed with the service account's key.
  const assertion = new URLSearchParams(auth.init.body).get('assertion');
  const [h, c, sig] = assertion.split('.');
  const claims = JSON.parse(Buffer.from(c, 'base64url').toString());
  assert.equal(claims.iss, account.client_email);
  assert.equal(claims.scope, 'https://www.googleapis.com/auth/firebase.messaging');
  assert.equal(claims.exp - claims.iat, 3600);
  assert.ok(createVerify('RSA-SHA256').update(`${h}.${c}`)
    .verify(publicKey, Buffer.from(sig, 'base64url')));

  assert.equal(send.url, 'https://fcm.googleapis.com/v1/projects/tend-test/messages:send');
  assert.equal(send.init.headers.Authorization, 'Bearer at-1');
  assert.deepEqual(JSON.parse(send.init.body), { message: syncMessage('phone-token') });
});

test('the access token is reused until shortly before it ends', async () => {
  const g = google();
  await handle(request({ token: 'a' }), deps(g));
  await handle(request({ token: 'b' }), deps(g));
  assert.equal(g.calls.filter((c) => c.url.includes('oauth2')).length, 1);
  clock += 3600 * 1000;
  await handle(request({ token: 'c' }), deps(g));
  assert.equal(g.calls.filter((c) => c.url.includes('oauth2')).length, 2);
});

test('a wrong or missing secret sends nothing', async () => {
  const g = google();
  assert.equal((await handle(request({ token: 'a' }, 'nope'), deps(g))).status, 401);
  assert.equal((await handle(request({ token: 'a' }, ''), deps(g))).status, 401);
  assert.equal((await handle(request(null, 's3cret', 'GET'), deps(g))).status, 405);
  assert.equal(g.calls.length, 0);
});

test('a request without a token sends nothing', async () => {
  const g = google();
  assert.equal((await handle(request({}), deps(g))).status, 400);
  assert.equal((await handle(request({ token: '' }), deps(g))).status, 400);
  assert.equal(g.calls.length, 0);
});

test('an unregistered token is not an error: the phone registers anew', async () => {
  const g = google({ fcmStatus: 404, fcmBody: '{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}' });
  const res = await handle(request({ token: 'old' }), deps(g));
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { sent: false, reason: 'unregistered' });
});

test('another FCM failure is reported to the database\'s request log', async () => {
  const g = google({ fcmStatus: 500, fcmBody: 'busy' });
  const res = await handle(request({ token: 'a' }), deps(g));
  assert.equal(res.status, 502);
  assert.equal((await res.json()).status, 500);
});
