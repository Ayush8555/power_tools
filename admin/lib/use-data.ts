'use client';
import { useCallback, useEffect, useRef, useState } from 'react';

/** Small loader: runs fn when deps change, keeps the last data while reloading, exposes reload(). */
export function useData<T>(fn: () => Promise<T>, deps: unknown[] = []) {
  const [data, setData] = useState<T | undefined>();
  const [error, setError] = useState<unknown>();
  const [loading, setLoading] = useState(true);
  const seq = useRef(0);
  const run = useCallback(async () => {
    const id = ++seq.current;
    setLoading(true);
    try {
      const r = await fn();
      if (id === seq.current) { setData(r); setError(undefined); }
    } catch (e) {
      if (id === seq.current) setError(e);
    } finally {
      if (id === seq.current) setLoading(false);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  useEffect(() => { run(); }, [run]);
  return { data, error, loading, reload: run, setData };
}

/** Throws the Supabase error so useData / try-catch see it. */
export async function must<T>(p: PromiseLike<{ data: unknown; error: unknown; count?: number | null }>) {
  const r = await p;
  if (r.error) throw r.error;
  return r.data as T;
}
export async function mustCount<T>(p: PromiseLike<{ data: unknown; error: unknown; count?: number | null }>) {
  const r = await p;
  if (r.error) throw r.error;
  return { rows: (r.data ?? []) as T, count: r.count ?? 0 };
}

export function useDebounced<T>(v: T, ms = 300) {
  const [d, setD] = useState(v);
  useEffect(() => { const t = setTimeout(() => setD(v), ms); return () => clearTimeout(t); }, [v, ms]);
  return d;
}
