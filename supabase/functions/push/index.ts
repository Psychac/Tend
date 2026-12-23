// Supabase Edge Function `push` (tech spec TX45, TX45a).
//
// The database calls it (queue_push, migration 20261223000100) when a
// partner's shared entry on a Together item or a cheer arrives. It sends one
// FCM data message that tells the phone to sync, and nothing else: no names,
// no item, no entry (TX45). The phone pulls and decides what to show.
//
// One file, no imports, so it can be pasted into the dashboard's editor.
// Secrets (Edge Functions, then Secrets):
//   PUSH_SECRET          the same value as push_settings.secret
//   FCM_SERVICE_ACCOUNT  the Firebase service-account key, the whole JSON
// Deploy with JWT verification off: the database sends PUSH_SECRET instead.
//
// Tested in Node: supabase/tests/push_function.test.mjs.

export type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

export type Deps = {
  secret: string;
  account: ServiceAccount;
  fetch: typeof fetch;
  now: () => number; // milliseconds
};

const fcmScope = 'https://www.googleapis.com/auth/firebase.messaging';
const tokenUrl = 'https://oauth2.googleapis.com/token';

/** Handles one request from the database. */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return reply(405, { error: 'POST only' });
  if (!sameSecret(req.headers.get('x-tend-push-secret') ?? '', deps.secret)) {
    return reply(401, { error: 'wrong secret' });
  }
  let token: unknown;
  try {
    token = (await req.json())?.token;
  } catch {
    token = undefined;
  }
  if (typeof token !== 'string' || token.length === 0 || token.length > 4096) {
    return reply(400, { error: 'no token' });
  }

  const access = await accessToken(deps);
  const res = await deps.fetch(
    `https://fcm.googleapis.com/v1/projects/${deps.account.project_id}/messages:send`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${access}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ message: syncMessage(token) }),
    },
  );
  if (res.ok) return reply(200, { sent: true });
  const body = await res.text();
  // The phone uninstalled the app or got a new token; it registers the new
  // one at its next start, so there is nothing to do here.
  if (res.status === 404 || body.includes('UNREGISTERED')) {
    return reply(200, { sent: false, reason: 'unregistered' });
  }
  if (res.status === 401) cached = undefined; // try a new access token next time
  return reply(502, { sent: false, status: res.status, error: body.slice(0, 500) });
}

/**
 * The FCM message: data only, so the app's handler runs even when it is
 * closed, and high priority, so Android delivers it at once.
 */
export function syncMessage(token: string) {
  return {
    token,
    data: { type: 'sync' },
    android: { priority: 'high' },
  };
}

// ---- Google access token (service account, RS256 JWT) ----------------------

let cached: { token: string; until: number; email: string } | undefined;

/** A Google access token for FCM, reused until a minute before it ends. */
export async function accessToken(deps: Deps): Promise<string> {
  const now = deps.now();
  if (cached && cached.email === deps.account.client_email && now < cached.until) {
    return cached.token;
  }
  const iat = Math.floor(now / 1000);
  const jwt = await signJwt(
    { alg: 'RS256', typ: 'JWT' },
    { iss: deps.account.client_email, scope: fcmScope, aud: tokenUrl, iat, exp: iat + 3600 },
    deps.account.private_key,
  );
  const res = await deps.fetch(tokenUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }).toString(),
  });
  if (!res.ok) throw new Error(`Google token: ${res.status} ${await res.text()}`);
  const { access_token, expires_in } = await res.json();
  cached = {
    token: access_token,
    until: now + (Number(expires_in ?? 3600) - 60) * 1000,
    email: deps.account.client_email,
  };
  return access_token;
}

/** Forgets the cached access token (tests). */
export function forgetAccessToken() {
  cached = undefined;
}

export async function signJwt(
  header: object,
  claims: object,
  privateKeyPem: string,
): Promise<string> {
  const enc = (o: object) => base64url(new TextEncoder().encode(JSON.stringify(o)));
  const input = `${enc(header)}.${enc(claims)}`;
  const der = Uint8Array.from(
    atob(privateKeyPem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(input));
  return `${input}.${base64url(new Uint8Array(sig))}`;
}

function base64url(bytes: Uint8Array): string {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** Compares secrets in time that does not depend on where they differ. */
function sameSecret(a: string, b: string): boolean {
  if (b.length === 0 || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function reply(status: number, body: object): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

// ---- On Supabase -----------------------------------------------------------

// Read through globalThis, so the file also loads in Node for the tests.
const Deno = (globalThis as {
  Deno?: {
    env: { get(name: string): string | undefined };
    serve(handler: (req: Request) => Promise<Response>): void;
  };
}).Deno;

if (Deno) {
  const secret = Deno.env.get('PUSH_SECRET') ?? '';
  const account = JSON.parse(Deno.env.get('FCM_SERVICE_ACCOUNT') ?? '{}') as ServiceAccount;
  Deno.serve((req) =>
    handle(req, { secret, account, fetch: (...a) => fetch(...a), now: () => Date.now() }).catch(
      (e) => reply(500, { sent: false, error: String(e?.message ?? e).slice(0, 500) }),
    ),
  );
}
