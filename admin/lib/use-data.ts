'use client';
import { useCallback, useEffect, useRef, useState } from 'react';

// Last answer of every loader, kept in memory for this tab (a sign-out reloads the page and empties it).
// Opening a screen again shows its last list at once while a fresh copy loads quietly behind it.
const memo = new Map<string, unknown>();
const MEMO_MAX = 80;
function memoKey(fn: () => unknown, deps: unknown[]) {
  try {
    const k = fn.toString() + '|' + JSON.stringify(deps);
    return k.length > 50_000 ? null : k;
  } catch { return null; }
}
function sameJson(a: unknown, b: unknown) { try { return JSON.stringify(a) === JSON.stringify(b); } catch { return false; } }
function remember(k: string | null, v: unknown) {
  if (!k || v === undefined) return;
  memo.delete(k); memo.set(k, v);
  if (memo.size > MEMO_MAX) memo.delete(memo.keys().next().value as string);
}

/** Small loader: runs fn when deps change, keeps the last data while reloading, exposes reload().
 *  A screen opened before shows its last data at once (no dimming) and refreshes it behind the scenes. */
export function useData<T>(fn: () => Promise<T>, deps: unknown[] = []) {
  const [data, setDataState] = useState<T | undefined>(() => { const k = memoKey(fn, deps); return k ? (memo.get(k) as T | undefined) : undefined; });
  const [error, setError] = useState<unknown>();
  const [loading, setLoading] = useState(true);
  const [quiet, setQuiet] = useState(false); // showing a remembered copy while the fresh one loads
  const seq = useRef(0);
  const key = useRef<string | null>(null);
  const run = useCallback(async () => {
    const id = ++seq.current;
    const k = memoKey(fn, deps); key.current = k;
    const known = k ? (memo.get(k) as T | undefined) : undefined;
    if (known !== undefined) { setDataState(known); setQuiet(true); } else setQuiet(false);
    setLoading(true);
    try {
      const r = await fn();
      if (id === seq.current) {
        // Same answer as the remembered copy: keep that object, so screens that depend on it do not load again.
        const same = known !== undefined && sameJson(known, r);
        if (!same) { setDataState(r); remember(k, r); }
        setError(undefined);
      }
    } catch (e) {
      if (id === seq.current) setError(e);
    } finally {
      if (id === seq.current) { setLoading(false); setQuiet(false); }
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  useEffect(() => { run(); }, [run]);
  const setData = useCallback((v: T | undefined | ((p: T | undefined) => T | undefined)) => {
    setDataState((prev) => { const n = typeof v === 'function' ? (v as (p: T | undefined) => T | undefined)(prev) : v; remember(key.current, n); return n; });
  }, []);
  return { data, error, loading: loading && !quiet, reload: run, setData };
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
