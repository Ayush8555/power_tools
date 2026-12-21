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

/**
 * Runs fn at most once per `ms`: the first call runs at once, calls inside the window fold into one run at its end.
 * Live updates use it so a burst of new orders costs one reload, not one per order per open tab.
 */
export function useThrottled(fn: () => void, ms = 2000) {
  const last = useRef(0);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const f = useRef(fn);
  f.current = fn;
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);
  return useCallback(() => {
    if (timer.current) return;
    const wait = last.current + ms - Date.now();
    const go = () => { timer.current = null; last.current = Date.now(); f.current(); };
    if (wait <= 0) go(); else timer.current = setTimeout(go, wait);
  }, [ms]);
}
