'use client';
import { forwardRef, useEffect, useRef, type ButtonHTMLAttributes, type InputHTMLAttributes, type ReactNode,
  type SelectHTMLAttributes, type TextareaHTMLAttributes } from 'react';
import { useTranslations } from 'next-intl';
import { Cog, Loader2, Search, X, Phone, MessageCircle, Copy } from 'lucide-react';
import { mediaUrl } from '@/lib/supabase/client';
import { telLink, waLink } from '@/lib/format';

const cx = (...c: (string | number | false | null | undefined)[]) => c.filter(Boolean).join(' ');
export { cx };

type BtnProps = ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: 'primary' | 'outline' | 'ghost' | 'danger' | 'accent';
  size?: 'md' | 'sm';
  busy?: boolean;
  icon?: ReactNode;
};
export const Button = forwardRef<HTMLButtonElement, BtnProps>(function Button(
  { variant = 'primary', size = 'md', busy, icon, className, children, disabled, ...p }, ref) {
  return (
    <button ref={ref} {...p} disabled={disabled || busy}
      className={cx('press inline-flex items-center justify-center gap-2 font-semibold whitespace-nowrap disabled:opacity-50 disabled:cursor-not-allowed select-none',
        size === 'md' ? 'h-11 px-4 rounded-input text-[15px]' : 'h-9 px-3 rounded-sm text-sm min-w-9',
        variant === 'primary' && 'bg-primary text-on-primary hover:bg-primary2',
        variant === 'accent' && 'bg-accent-strong text-white hover:opacity-90',
        variant === 'outline' && 'border border-primary2 text-text bg-surface hover:bg-surface2',
        variant === 'ghost' && 'text-text2 hover:bg-surface2',
        variant === 'danger' && 'bg-danger text-on-primary hover:opacity-90',
        className)}>
      {busy ? <Loader2 size={18} className="animate-spin" /> : icon}
      {/* "+ Add …" labels already have a + icon next to them: show one plus, not two */}
      {icon && typeof children === 'string' ? children.replace(/^\+\s*/, '') : children}
    </button>
  );
});

export function IconButton({ label, children, className, ...p }: ButtonHTMLAttributes<HTMLButtonElement> & { label: string }) {
  return (
    <button aria-label={label} title={label} {...p}
      className={cx('inline-flex items-center justify-center w-11 h-11 rounded-icon bg-surface2 text-text hover:bg-surface3 disabled:opacity-50', className)}>
      {children}
    </button>
  );
}

const field = 'w-full h-11 px-3 rounded-input bg-surface border border-line focus:border-accent outline-none text-[15px]';
export const Input = forwardRef<HTMLInputElement, InputHTMLAttributes<HTMLInputElement>>(function Input({ className, ...p }, ref) {
  return <input ref={ref} {...p} className={cx(field, className)} />;
});
export const Select = forwardRef<HTMLSelectElement, SelectHTMLAttributes<HTMLSelectElement>>(function Select({ className, ...p }, ref) {
  return <select ref={ref} {...p} className={cx(field, 'pr-8', className)} />;
});
export const Textarea = forwardRef<HTMLTextAreaElement, TextareaHTMLAttributes<HTMLTextAreaElement>>(function Textarea({ className, ...p }, ref) {
  return <textarea ref={ref} rows={3} {...p} className={cx(field, 'h-auto py-2.5', className)} />;
});

export function Field({ label, required, error, hint, children, className }: {
  label: ReactNode; required?: boolean; error?: string | null; hint?: ReactNode; children: ReactNode; className?: string;
}) {
  return (
    <label className={cx('flex flex-col gap-1.5', className)}>
      <span className="text-sm font-medium text-text2">{label}{required && <span className="text-danger"> *</span>}</span>
      {children}
      {hint && !error && <span className="text-[13px] text-muted">{hint}</span>}
      {error && <span className="text-[13px] text-danger font-medium">{error}</span>}
    </label>
  );
}

export function Switch({ checked, onChange, label, disabled }: { checked: boolean; onChange: (v: boolean) => void; label?: ReactNode; disabled?: boolean }) {
  return (
    <label className={cx('inline-flex items-center gap-3 min-h-11 cursor-pointer select-none', disabled && 'opacity-50 cursor-not-allowed')}>
      <button type="button" role="switch" aria-checked={checked} disabled={disabled} onClick={() => onChange(!checked)}
        className={cx('relative w-12 h-7 rounded-chip transition-colors shrink-0', checked ? 'bg-success' : 'bg-surface3')}>
        <span className={cx('absolute top-1 w-5 h-5 rounded-full bg-surface transition-all', checked ? 'left-6' : 'left-1')} />
      </button>
      {label && <span className="text-[15px]">{label}</span>}
    </label>
  );
}

/** `bare`: no inner padding, for cards whose content sets its own (lists, tables, forms). */
export function Card({ children, className, title, action, bare }: { children: ReactNode; className?: string; title?: ReactNode; action?: ReactNode; bare?: boolean }) {
  return (
    <section className={cx('bg-surface border border-line rounded-card', className)}>
      {(title || action) && (
        <div className="flex items-center justify-between gap-3 px-4 pt-4">
          {title && <h2 className="h-display text-[19px]">{title}</h2>}
          {action}
        </div>
      )}
      {bare ? children : <div className="p-4">{children}</div>}
    </section>
  );
}

export function PageHeader({ title, sub, action }: { title: ReactNode; sub?: ReactNode; action?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-3 mb-5">
      <div>
        <h1 className="h-display text-[28px] md:text-[32px]">{title}</h1>
        <span aria-hidden className="grow-bar block h-1 w-10 rounded bg-accent-strong mt-1" />
        {sub && <p className="text-text2 mt-1">{sub}</p>}
      </div>
      {action && <div className="flex flex-wrap gap-2 min-w-0 max-w-full">{action}</div>}
    </div>
  );
}

export function Chip({ active, children, onClick, count }: { active?: boolean; children: ReactNode; onClick?: () => void; count?: number }) {
  return (
    <button type="button" onClick={onClick}
      className={cx('h-10 px-4 rounded-chip text-sm font-semibold whitespace-nowrap inline-flex items-center gap-2 border transition-colors',
        active ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line text-text2 hover:bg-surface2')}>
      {children}
      {count != null && <span className={cx('text-xs rounded-chip px-2 py-0.5', active ? 'bg-on-primary/20' : 'bg-surface2')}>{count}</span>}
    </button>
  );
}
export function ChipRow({ children }: { children: ReactNode }) {
  return <div className="flex gap-2 overflow-x-auto pb-1 -mx-1 px-1 scrollbar-none min-w-0 max-w-full">{children}</div>;
}

/** Underlined tabs (orders, customer detail). */
export function Tabs<T extends string>({ value, onChange, items }: { value: T; onChange: (v: T) => void; items: { key: T; label: ReactNode; count?: number }[] }) {
  return (
    <div className="flex gap-1 overflow-x-auto border-b border-line mb-4 -mx-1 px-1" role="tablist">
      {items.map((i) => (
        <button key={i.key} role="tab" aria-selected={value === i.key} onClick={() => onChange(i.key)}
          className={cx('h-11 px-3 text-[15px] font-semibold whitespace-nowrap border-b-2 -mb-px inline-flex items-center gap-2',
            value === i.key ? 'border-accent text-text' : 'border-transparent text-muted hover:text-text2')}>
          {i.label}
          {i.count != null && <span className={cx('text-xs rounded-chip px-2 py-0.5', value === i.key ? 'bg-accent text-on-primary' : 'bg-surface2')}>{i.count}</span>}
        </button>
      ))}
    </div>
  );
}

export function SearchBox({ value, onChange, placeholder, autoFocus, className }: { value: string; onChange: (v: string) => void; placeholder?: string; autoFocus?: boolean; className?: string }) {
  const t = useTranslations('common');
  return (
    <div className={cx('relative', className)}>
      <Search size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted pointer-events-none" />
      <input type="search" value={value} autoFocus={autoFocus} onChange={(e) => onChange(e.target.value)} placeholder={placeholder ?? t('searchHint')}
        className={cx(field, 'pl-10 pr-9')} />
      {value && <button aria-label={t('clear')} onClick={() => onChange('')} className="absolute right-2 top-1/2 -translate-y-1/2 p-1 text-muted"><X size={16} /></button>}
    </div>
  );
}

export function Code({ children }: { children: ReactNode }) {
  return <span className="code inline-block bg-surface2 text-text rounded-sm px-1.5 py-0.5">#{children}</span>;
}

const statusColor: Record<string, string> = {
  pending: 'text-warning border-warning', confirmed: 'text-info border-info', packed: 'text-info border-info',
  dispatched: 'text-info border-info', completed: 'text-success border-success', cancelled: 'text-danger border-danger',
  active: 'text-success border-success', pending_approval: 'text-warning border-warning', rejected: 'text-danger border-danger',
  blocked: 'text-danger border-danger', deleted: 'text-muted border-line', open: 'text-warning border-warning',
  replied: 'text-info border-info', closed: 'text-muted border-line', draft: 'text-muted border-line',
  published: 'text-success border-success', stopped: 'text-danger border-danger', queued: 'text-warning border-warning',
  sent: 'text-success border-success', failed: 'text-danger border-danger', skipped: 'text-muted border-line',
};
export function Status({ s }: { s: string }) {
  const t = useTranslations('status');
  return <span className={cx('inline-flex items-center h-7 px-2.5 rounded-chip border text-[13px] font-semibold whitespace-nowrap', statusColor[s] ?? 'text-text2 border-line')}>{t.has(s) ? t(s) : s}</span>;
}

export function Spinner({ className }: { className?: string }) {
  return <Loader2 className={cx('animate-spin text-muted', className)} size={22} />;
}
/** Two small gears turning against each other while a screen's data comes. */
export function Loading() {
  return (
    <div className="py-16 flex justify-center" role="status" aria-label="Loading">
      <div className="relative w-14 h-12 text-muted" aria-hidden>
        <Cog className="gear-spin absolute left-0 top-0" size={30} strokeWidth={1.8} />
        <Cog className="gear-spin absolute right-0 bottom-0 text-accent" size={24} strokeWidth={1.8} style={{ animationDirection: 'reverse', animationDuration: '1.25s' }} />
      </div>
    </div>
  );
}
export function Empty({ text, action }: { text: ReactNode; action?: ReactNode }) {
  return (
    <div className="py-14 flex flex-col items-center gap-3 text-center text-text2">
      {/* an open toolbox with a wrench and a screwdriver, floating over its shadow, with a spark */}
      <div className="relative w-[120px] h-[96px]" aria-hidden>
        <svg viewBox="0 0 120 96" className="absolute inset-0 float" fill="none">
          <path d="M38 30l-6-14a6 6 0 0 1 8-7l2 4 6-3-2-4a6 6 0 0 1 9 5l-7 19" stroke="var(--muted)" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" />
          <path d="M72 32l10-22" stroke="var(--accent)" strokeWidth="5" strokeLinecap="round" />
          <path d="M82 10l3-6" stroke="var(--muted)" strokeWidth="2.5" strokeLinecap="round" />
          <rect x="16" y="32" width="88" height="44" rx="8" fill="var(--surface3)" />
          <rect x="16" y="32" width="88" height="14" rx="6" fill="var(--accent-strong)" />
          <rect x="52" y="42" width="16" height="10" rx="3" fill="var(--surface)" stroke="var(--primary2)" strokeWidth="2" />
          <path d="M46 32v-6a4 4 0 0 1 4-4h20a4 4 0 0 1 4 4v6" stroke="var(--primary2)" strokeWidth="3" />
        </svg>
        <svg viewBox="0 0 20 20" className="spark absolute right-1 top-1 w-4 h-4"><path d="M10 0Q10 10 20 10Q10 10 10 20Q10 10 0 10Q10 10 10 0Z" fill="#F5C542" /></svg>
        <svg viewBox="0 0 20 20" className="spark absolute left-2 top-6 w-3 h-3" style={{ animationDelay: '1.2s' }}><path d="M10 0Q10 10 20 10Q10 10 10 20Q10 10 0 10Q10 10 10 0Z" fill="var(--accent)" /></svg>
        <div className="absolute left-1/2 -translate-x-1/2 bottom-0 w-20 h-2.5 rounded-full bg-[radial-gradient(closest-side,rgb(0_0_0/.18),transparent)]" />
      </div>
      <p>{text}</p>
      {action}
    </div>
  );
}
export function ErrorBox({ error, retry }: { error: unknown; retry?: () => void }) {
  const t = useTranslations();
  if (!error) return null;
  return (
    <div className="rounded-card border border-danger text-danger bg-surface p-4 flex items-center justify-between gap-3 my-3">
      <span>{t('err.loadFailed')}</span>
      {retry && <Button variant="outline" size="sm" onClick={retry}>{t('common.retry')}</Button>}
    </div>
  );
}

export function Thumb({ path, size = 48, alt = '' }: { path?: string | null; size?: number; alt?: string }) {
  const url = mediaUrl(path);
  return (
    <span className="inline-flex items-center justify-center bg-tile rounded-sm overflow-hidden shrink-0" style={{ width: size, height: size }}>
      {url ? <img src={url} alt={alt} loading="lazy" className="w-full h-full object-contain" /> : null}
    </span>
  );
}

export function CallButtons({ phone, text }: { phone?: string | null; text?: string }) {
  const t = useTranslations('common');
  if (!phone) return null;
  return (
    <span className="inline-flex gap-2">
      <a href={telLink(phone)} aria-label={t('call')} title={t('call')} className="inline-flex items-center justify-center w-11 h-11 rounded-icon bg-surface2 hover:bg-surface3"><Phone size={18} /></a>
      <a href={waLink(phone, text)} target="_blank" rel="noreferrer" aria-label="WhatsApp" title="WhatsApp" className="inline-flex items-center justify-center w-11 h-11 rounded-icon bg-surface2 hover:bg-surface3 text-success"><MessageCircle size={18} /></a>
    </span>
  );
}

export function CopyText({ text }: { text: string }) {
  return <button className="text-muted hover:text-text p-1" aria-label="copy" onClick={() => navigator.clipboard?.writeText(text)}><Copy size={14} /></button>;
}

export function Stat({ label, value, tone, href, sub, icon }: { label: ReactNode; value: ReactNode; tone?: 'danger' | 'warning' | 'success' | 'accent'; href?: string; sub?: ReactNode; icon?: ReactNode }) {
  const body = (
    <div className={cx('relative overflow-hidden bg-surface border border-line rounded-card p-4 h-full hover:border-primary2', href && 'lift')}>
      {icon && (
        <span aria-hidden className={cx('absolute right-3 top-3 w-9 h-9 rounded-full inline-flex items-center justify-center',
          tone === 'danger' ? 'bg-danger/12 text-danger' : tone === 'warning' ? 'bg-warning/15 text-warning' : tone === 'success' ? 'bg-success/12 text-success' : tone === 'accent' ? 'bg-accent/12 text-accent' : 'bg-surface2 text-text2')}>{icon}</span>
      )}
      <div className={cx('text-sm text-muted font-medium', !!icon && 'pr-10')}>{label}</div>
      <div className={cx('mt-1 text-[22px] 2xl:text-[26px] font-bold num leading-tight', tone === 'danger' && 'text-danger', tone === 'warning' && 'text-warning', tone === 'success' && 'text-success', tone === 'accent' && 'text-accent')}>{value}</div>
      {sub && <div className="text-[13px] text-text2 mt-1">{sub}</div>}
    </div>
  );
  return href ? <a href={href} className="block">{body}</a> : body;
}

/** Native <dialog>: Esc closes, focus is trapped by the browser. */
export function Dialog({ open, onClose, title, children, footer, wide }: {
  open: boolean; onClose: () => void; title: ReactNode; children: ReactNode; footer?: ReactNode; wide?: boolean;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current; if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);
  return (
    <dialog ref={ref} onClose={onClose} onCancel={(e) => { e.preventDefault(); onClose(); }}
      className={cx('bg-surface rounded-card border border-line p-0 w-[calc(100%-24px)] m-auto max-h-[calc(100dvh-24px)]', wide ? 'max-w-3xl' : 'max-w-lg')}>
      {open && (
        <div className="flex flex-col max-h-[calc(100dvh-24px)]">
          <div className="flex items-center justify-between gap-3 px-5 pt-4 pb-3 border-b border-line">
            <h2 className="h-display text-[21px]">{title}</h2>
            <button onClick={onClose} aria-label="close" className="w-11 h-11 -mr-2 inline-flex items-center justify-center text-muted hover:text-text"><X size={20} /></button>
          </div>
          <div className="px-5 py-4 overflow-y-auto flex-1">{children}</div>
          {footer && <div className="px-5 py-3 border-t border-line flex flex-wrap justify-end gap-2">{footer}</div>}
        </div>
      )}
    </dialog>
  );
}
