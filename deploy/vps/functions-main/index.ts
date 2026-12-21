// Router for the self-hosted Edge Runtime: /<name> runs supabase/functions/<name>/index.ts.
// Login check per function, as in supabase/config.toml: invite-staff and doc-url need a signed-in user
// (a valid JWT); send-push, low-stock-alert and notify-order are called only by the database and check
// x-push-secret themselves.
import * as jose from 'jsr:@panva/jose@6';

const FUNCTIONS = '/home/deno/functions';
const NEEDS_LOGIN = new Set(['invite-staff', 'doc-url']);
const OPEN = new Set(['send-push', 'low-stock-alert', 'notify-order']);
const secret = new TextEncoder().encode(Deno.env.get('JWT_SECRET') ?? '');
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const fail = (status: number, code: string) =>
  Response.json({ code, message: code }, { status, headers: cors });

async function loggedIn(req: Request): Promise<boolean> {
  const m = (req.headers.get('authorization') ?? '').match(/^Bearer\s+(\S+)$/i);
  if (!m || !secret.length) return false;
  try {
    await jose.jwtVerify(m[1], secret, { algorithms: ['HS256'] });
    return true;
  } catch {
    return false;
  }
}

Deno.serve(async (req: Request) => {
  const name = new URL(req.url).pathname.split('/')[1] ?? '';
  // only the five functions above; never _shared or anything else on disk
  if (!NEEDS_LOGIN.has(name) && !OPEN.has(name)) return fail(404, 'NOT_FOUND');
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (NEEDS_LOGIN.has(name) && !(await loggedIn(req))) return fail(401, 'UNAUTHORIZED');

  const envVars = Object.entries(Deno.env.toObject());
  try {
    const worker = await EdgeRuntime.userWorkers.create({
      servicePath: `${FUNCTIONS}/${name}`,
      memoryLimitMb: 256,
      workerTimeoutMs: 400_000,
      noModuleCache: false,
      envVars,
      forceCreate: false,
      cpuTimeSoftLimitMs: 10_000,
      cpuTimeHardLimitMs: 20_000,
    });
    return await worker.fetch(req);
  } catch (e) {
    console.error(`function ${name} failed`, e);
    return fail(500, 'FUNCTION_ERROR');
  }
});
