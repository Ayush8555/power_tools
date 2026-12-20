'use client';
import { useEffect, useState } from 'react';
import { createBrowserClient } from '@supabase/ssr';
import type { SupabaseClient } from '@supabase/supabase-js';

let client: SupabaseClient | null = null;

/** One browser client. It uses the admin's own session, so Row Level Security applies to every call. */
export function sb(): SupabaseClient {
  if (!client) {
    client = createBrowserClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!);
  }
  return client;
}

export const mediaUrl = (path?: string | null, bucket = 'media') => {
  if (!path) return null;
  // customer photos are always files in the customer bucket (0018); never load a link a customer typed
  if (bucket === 'customer' && (/^[a-z][a-z0-9+.-]*:/i.test(path) || path.startsWith('//') || path.includes('..'))) return null;
  if (path.startsWith('http') || path.startsWith('blob:') || path.startsWith('data:')) return path;
  return `${process.env.NEXT_PUBLIC_SUPABASE_URL}/storage/v1/object/public/${bucket}/${path}`;
};

// Customer photos live in the private "customer" bucket (0020): the panel shows them through short-lived signed links.
const signed = new Map<string, { url: string; until: number }>();
const fresh = (path: string | null) => {
  const c = path ? signed.get(path) : undefined;
  return c && c.until > Date.now() ? c.url : null;
};

/** A signed link (1 hour) for a file in the private customer bucket, or null while loading / for a bad path. */
export function useCustomerPhoto(path?: string | null): string | null {
  const ok = path && mediaUrl(path, 'customer') && !/^(https?:|blob:|data:)/i.test(path) ? path : null;
  const [url, setUrl] = useState<string | null>(() => fresh(ok));
  useEffect(() => {
    if (!ok) { setUrl(null); return; }
    const hit = fresh(ok);
    if (hit) { setUrl(hit); return; }
    let live = true;
    sb().storage.from('customer').createSignedUrl(ok, 3600).then(({ data }) => {
      if (!live) return;
      const u = data?.signedUrl ?? null;
      if (u) signed.set(ok, { url: u, until: Date.now() + 50 * 60 * 1000 });
      setUrl(u);
    });
    return () => { live = false; };
  }, [ok]);
  return url;
}
