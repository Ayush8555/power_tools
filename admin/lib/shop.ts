'use client';
import { useEffect, useState } from 'react';
import { sb } from '@/lib/supabase/client';

import { DEFAULT_SHOP } from '@/lib/shop-name';
export { DEFAULT_SHOP };

let cached: Promise<string> | null = null;
/** Shop name from Settings, read once per page load through public_settings(). */
export function useShopName(): string {
  const [name, setName] = useState(DEFAULT_SHOP);
  useEffect(() => {
    cached ??= Promise.resolve(sb().rpc('public_settings'))
      .then(({ data }) => (((data as Record<string, unknown> | null)?.shop_name as string | undefined) ?? '').trim() || DEFAULT_SHOP)
      .catch(() => DEFAULT_SHOP);
    let live = true; cached.then((n) => live && setName(n));
    return () => { live = false; };
  }, []);
  return name;
}

/** "Madina Power Tools" → ["MADINA", "POWER TOOLS"] for the two-line wordmark. */
export function wordmark(name: string): [string, string] {
  const [first, ...rest] = name.trim().toUpperCase().split(/\s+/);
  return [first ?? '', rest.join(' ')];
}
