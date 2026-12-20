/** Where to go after signing in: only a path on this site ("/orders?x=1"), never another site.
 *  Refuses "//host", "/\\host", tabs/newlines and other control characters (browsers drop them), also after decoding. */
export function safeNext(next: string | null, origin = typeof window === 'undefined' ? 'http://localhost' : window.location.origin): string {
  if (!next) return '/';
  let decoded = next;
  try { decoded = decodeURIComponent(next); } catch { return '/'; }
  for (const v of [next, decoded]) {
    if (!v.startsWith('/') || v.startsWith('//') || v.includes('\\') || /[\u0000-\u001f\u007f\s]/.test(v)) return '/';
  }
  try {
    const u = new URL(next, origin);
    if (u.origin !== origin) return '/';
    // "/.//host" or "/a/..//host" resolve to the path "//host", which the browser reads as another site
    const out = u.pathname + u.search + u.hash;
    if (out.startsWith('//') || out.includes('\\')) return '/';
    return out;
  } catch { return '/'; }
}
