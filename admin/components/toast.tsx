'use client';
import { createContext, useCallback, useContext, useRef, useState, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { CheckCircle2, AlertCircle, X } from 'lucide-react';
import { errKey } from '@/lib/errors';
import { celebrate, pop } from '@/lib/party';

type Toast = { id: number; text: string; kind: 'ok' | 'err' | 'info'; action?: { label: string; href: string } };
type Api = {
  saved: (text?: string) => void;
  /** a save worth a party: confetti poppers with the message */
  party: (text?: string) => void;
  error: (e: unknown) => void;
  info: (text: string, action?: Toast['action']) => void;
};
const Ctx = createContext<Api | null>(null);

export function ToastProvider({ children }: { children: ReactNode }) {
  const t = useTranslations();
  const [list, setList] = useState<Toast[]>([]);
  const n = useRef(0);
  const push = useCallback((x: Omit<Toast, 'id'>, ms = 3500) => {
    const id = ++n.current;
    setList((l) => [...l.slice(-3), { ...x, id }]);
    setTimeout(() => setList((l) => l.filter((y) => y.id !== id)), ms);
  }, []);
  const api: Api = {
    saved: (text) => {
      push({ text: text ?? t('common.saved'), kind: 'ok' });
      // a little pop where the message shows (bottom right on a laptop, bottom middle on a phone)
      const phone = window.innerWidth < 768;
      pop(phone ? .5 : 1 - 180 / window.innerWidth, phone ? 1 - 110 / window.innerHeight : 1 - 60 / window.innerHeight);
    },
    party: (text) => { push({ text: text ?? t('common.saved'), kind: 'ok' }, 4500); celebrate(); },
    error: (e) => { const k = errKey(e); push({ text: t(`err.${k.key}`, k.values ?? {}), kind: 'err' }, 6000); },
    info: (text, action) => push({ text, kind: 'info', action }, 8000),
  };
  return (
    <Ctx.Provider value={api}>
      {children}
      <div className="fixed z-[100] bottom-20 md:bottom-6 right-4 left-4 md:left-auto flex flex-col gap-2 items-end pointer-events-none" aria-live="polite">
        {list.map((x) => (
          <div key={x.id} className={`toast-in pointer-events-auto shadow-lg flex items-center gap-3 rounded-card px-4 py-3 min-w-[260px] max-w-[420px] text-[15px] font-medium border ${
            x.kind === 'ok' ? 'bg-success text-on-primary border-success' : x.kind === 'err' ? 'bg-danger text-on-primary border-danger' : 'bg-primary text-on-primary border-primary'}`}>
            {x.kind === 'ok' ? <CheckCircle2 size={20} /> : x.kind === 'err' ? <AlertCircle size={20} /> : null}
            <span className="flex-1">{x.text}</span>
            {x.action && <a href={x.action.href} className="underline font-semibold">{x.action.label}</a>}
            <button aria-label="close" onClick={() => setList((l) => l.filter((y) => y.id !== x.id))}><X size={16} /></button>
          </div>
        ))}
      </div>
    </Ctx.Provider>
  );
}
export function useToast() {
  const c = useContext(Ctx);
  if (!c) throw new Error('ToastProvider missing');
  return c;
}
