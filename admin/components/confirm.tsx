'use client';
import { createContext, useCallback, useContext, useRef, useState, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { Button, Dialog, Field, Textarea } from './ui';

type Opts = { title: string; text?: ReactNode; yes?: string; danger?: boolean; reason?: string; reasonRequired?: boolean };
type Fn = (o: Opts) => Promise<false | { reason: string }>;
const Ctx = createContext<Fn | null>(null);

/** "Delete this product?" Yes / No — asked once for every destructive action (PRD 7.0 rule 5). Optional reason box. */
export function ConfirmProvider({ children }: { children: ReactNode }) {
  const t = useTranslations('common');
  const [o, setO] = useState<Opts | null>(null);
  const [reason, setReason] = useState('');
  const [err, setErr] = useState(false);
  const res = useRef<(v: false | { reason: string }) => void>(undefined);
  const ask = useCallback<Fn>((opts) => {
    setO(opts); setReason(''); setErr(false);
    return new Promise((r) => { res.current = r; });
  }, []);
  const done = (v: false | { reason: string }) => { res.current?.(v); setO(null); };
  return (
    <Ctx.Provider value={ask}>
      {children}
      <Dialog open={!!o} onClose={() => done(false)} title={o?.title ?? ''}
        footer={<>
          <Button variant="outline" onClick={() => done(false)}>{t('no')}</Button>
          <Button variant={o?.danger ? 'danger' : 'primary'} onClick={() => {
            if (o?.reasonRequired && !reason.trim()) { setErr(true); return; }
            done({ reason: reason.trim() });
          }}>{o?.yes ?? t('yes')}</Button>
        </>}>
        {o?.text && <div className="text-text2 mb-3">{o.text}</div>}
        {o?.reason && (
          <Field label={o.reason} required={o.reasonRequired} error={err ? t('required') : null}>
            <Textarea autoFocus value={reason} onChange={(e) => setReason(e.target.value)} />
          </Field>
        )}
      </Dialog>
    </Ctx.Provider>
  );
}
export function useConfirm() {
  const c = useContext(Ctx);
  if (!c) throw new Error('ConfirmProvider missing');
  return c;
}
