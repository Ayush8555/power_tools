// Firebase Cloud Messaging HTTP v1 with a service account (FIREBASE_SERVICE_ACCOUNT = the JSON key).
// The OAuth token is signed with WebCrypto, so no extra library is needed.
type SA = { client_email: string; private_key: string; project_id: string };
let cached: { token: string; exp: number } | null = null;

const b64url = (b: ArrayBuffer | string) =>
  btoa(typeof b === 'string' ? b : String.fromCharCode(...new Uint8Array(b))).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');

function sa(): SA {
  return JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? '{}');
}

async function accessToken(): Promise<string> {
  if (cached && cached.exp > Date.now() / 1000 + 60) return cached.token;
  const s = sa();
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = b64url(JSON.stringify({
    iss: s.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }));
  const pem = s.private_key.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claim}`));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${header}.${claim}.${b64url(sig)}`,
  });
  const j = await res.json();
  cached = { token: j.access_token, exp: now + (j.expires_in ?? 3600) };
  return cached.token;
}

export type PushMessage = {
  token: string; title: string; body: string; image?: string | null;
  channel: 'orders' | 'offers'; data: Record<string, string>;
};

/** Returns 'ok', 'gone' (token no longer valid: delete it) or 'error'. */
export async function sendPush(m: PushMessage): Promise<'ok' | 'gone' | 'error'> {
  if (!Deno.env.get('FIREBASE_SERVICE_ACCOUNT')) return 'error';
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa().project_id}/messages:send`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      message: {
        token: m.token,
        notification: { title: m.title, body: m.body, ...(m.image ? { image: m.image } : {}) },
        data: m.data,
        android: {
          priority: m.channel === 'orders' ? 'HIGH' : 'NORMAL',
          notification: { channel_id: m.channel, color: '#C2410C', icon: 'ic_stat_brand' },
        },
        apns: { payload: { aps: { sound: 'default' } } },
      },
    }),
  });
  if (res.ok) return 'ok';
  const t = await res.text();
  return /UNREGISTERED|INVALID_ARGUMENT.*registration/i.test(t) ? 'gone' : 'error';
}
