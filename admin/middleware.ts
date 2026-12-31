import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';

// '/api/catalog-photos': TEMPORARY one-time product name check, guarded by its own token (removed right after)
const PUBLIC = ['/login', '/login/reset', '/privacy', '/delete-account', '/terms', '/staff-invite', '/api/catalog-photos'];

export async function middleware(req: NextRequest) {
  let res = NextResponse.next({ request: req });
  const supabase = createServerClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, {
    cookies: {
      getAll: () => req.cookies.getAll(),
      setAll: (list) => {
        list.forEach(({ name, value }) => req.cookies.set(name, value));
        res = NextResponse.next({ request: req });
        list.forEach(({ name, value, options }) => res.cookies.set(name, value, options));
      },
    },
  });
  // Only a gate for the redirect to /login: reads the session from the cookie (no trip to the server unless the
  // token has expired and needs a refresh). The real check is currentAdmin() in the panel layout (getUser) and RLS.
  const { data: { session } } = await supabase.auth.getSession();
  const user = session?.user ?? null;
  const path = req.nextUrl.pathname;
  const isPublic = PUBLIC.some((p) => path === p || path.startsWith(p + '/'));
  if (!user && !isPublic) {
    const url = req.nextUrl.clone();
    url.pathname = '/login';
    url.search = path === '/' ? '' : `?next=${encodeURIComponent(path + req.nextUrl.search)}`;
    return NextResponse.redirect(url);
  }
  return res;
}

export const config = { matcher: ['/((?!_next/|fonts/|favicon|icon|apple-touch-icon|manifest\\.webmanifest|robots\\.txt|sw\\.js|.*\\.(?:png|svg|ico|webp|mp3|ttf)$).*)'] };
