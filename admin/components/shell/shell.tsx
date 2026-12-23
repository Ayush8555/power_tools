'use client';
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Bell, Menu, Moon, Sun, LogOut, KeyRound, MoreHorizontal, ShieldCheck, X } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { AdminProvider, can, type Me } from '../admin-context';
import { ToastProvider, useToast } from '../toast';
import { ConfirmProvider } from '../confirm';
import { cx, Button, Dialog, Field, Input } from '../ui';
import { NAV, BOTTOM, pathAllowed, type NavItem } from './nav';
import { GlobalSearch } from './global-search';
import { InstallButton } from '../pwa/install';
import { locales, localeChips, type Locale } from '@/i18n/config';
import { dateTime } from '@/lib/format';
import { useShopName, wordmark } from '@/lib/shop';
import { passwordOk } from '@/lib/password';
import { safeNext } from '@/lib/safe-next';
import { useThrottled } from '@/lib/use-data';

type Counts = { requests: number; orders: number };

export function Shell({ me, children }: { me: Me; children: ReactNode }) {
  return (
    <AdminProvider value={me}>
      <ToastProvider>
        <ConfirmProvider>
          <Frame me={me}>{children}</Frame>
        </ConfirmProvider>
      </ToastProvider>
    </AdminProvider>
  );
}

function visible(me: Me) {
  return NAV.filter((n) => (me.role === 'dispatch' ? n.dispatch : can(me.role, n.need)));
}

function Frame({ me, children }: { me: Me; children: ReactNode }) {
  const t = useTranslations('nav');
  const mark = wordmark(useShopName());
  const tAll = useTranslations();
  const path = usePathname();
  const router = useRouter();
  const toast = useToast();
  const [counts, setCounts] = useState<Counts>({ requests: 0, orders: 0 });
  const [more, setMore] = useState(false);
  const items = visible(me);

  // Dispatch staff have no dashboard: start them on Orders.
  useEffect(() => { if (me.role === 'dispatch' && path === '/') router.replace('/orders'); }, [me.role, path, router]);

  const loadCounts = useCallback(async () => {
    const s = sb();
    const [a, b, c, d] = await Promise.all([
      s.from('customers').select('id', { count: 'exact', head: true }).eq('status', 'pending_approval'),
      s.from('customers').select('id', { count: 'exact', head: true }).eq('status', 'active').eq('type', 'retail').eq('requested_type', 'wholesale'),
      s.from('profile_change_requests').select('id', { count: 'exact', head: true }).eq('status', 'pending'),
      s.from('bookings').select('id', { count: 'exact', head: true }).eq('status', 'pending'),
    ]);
    setCounts({ requests: (a.count ?? 0) + (b.count ?? 0) + (c.count ?? 0), orders: d.count ?? 0 });
  }, []);
  // Badge numbers: at start, then at most every 30 s while moving between screens (live alerts refresh them at once),
  // so a click spends the connection on the screen's own data.
  const countsAt = useRef(0);
  useEffect(() => { if (Date.now() - countsAt.current > 30_000) { countsAt.current = Date.now(); loadCounts(); } }, [loadCounts, path]);
  const countsSoon = useThrottled(loadCounts);
  // Scrolling the page over a number box must not change its value (1000 → 868 by accident).
  useEffect(() => {
    const stop = (e: WheelEvent) => { const a = document.activeElement; if (a instanceof HTMLInputElement && a.type === 'number' && a === e.target) a.blur(); };
    document.addEventListener('wheel', stop, { passive: true });
    return () => document.removeEventListener('wheel', stop);
  }, []);

  // New booking → sound + toast (PRD 7.1). Every admin alert refreshes counts and the bell.
  const [bellTick, setBellTick] = useState(0);
  useEffect(() => {
    const ch = sb().channel('admin-alerts')
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'admin_alerts' }, (p) => {
        const a = p.new as { kind: string; title: string; link: string | null };
        setBellTick((x) => x + 1);
        countsSoon();
        if (a.kind === 'new_booking') { ding(); toast.info(a.title, a.link ? { label: t('open'), href: a.link } : undefined); }
        else if (a.kind === 'new_request') toast.info(a.title, a.link ? { label: t('open'), href: a.link } : undefined);
      })
      .subscribe();
    return () => { sb().removeChannel(ch); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const active = (href: string) => (href === '/' ? path === '/' : path === href || path.startsWith(href + '/')) &&
    !(href === '/settings' && path.startsWith('/settings/deletion'));
  const badge = (n: NavItem) => (n.badge ? counts[n.badge] : 0);
  const current = [...items].reverse().find((n) => active(n.href));

  return (
    <div className="min-h-dvh md:flex">
      {/* Sidebar: primary bg, onPrimary text */}
      <aside className="tools-bg no-print hidden md:flex flex-col w-[248px] shrink-0 bg-side text-on-side h-dvh sticky top-0">
        <Link href={me.role === 'dispatch' ? '/orders' : '/'} className="px-5 pt-5 pb-4 block">
          <div className="h-display text-[26px] leading-none" style={{ fontFamily: '"Big Shoulders"' }}>{mark[0]}</div>
          <div className="flex items-center gap-2 mt-1">
            <span className="h-1 w-6 bg-accent-strong rounded" />
            <span className="text-[12px] tracking-[.2em] font-semibold opacity-80">{mark[1]}</span>
          </div>
        </Link>
        <nav className="flex-1 overflow-y-auto px-3 pb-4">
          {items.map((n) => (
            <Link key={n.href} href={n.href} prefetch
              className={cx('flex items-center gap-3 h-11 px-3 rounded-icon text-[15px] font-medium',
                active(n.href) ? 'bg-on-side text-side' : 'hover:bg-side2 opacity-90')}>
              <n.icon size={20} strokeWidth={1.8} />
              <span className="flex-1 truncate">{t(n.key)}</span>
              {badge(n) > 0 && (
                <span key={badge(n)} className={cx('bump text-xs font-bold rounded-chip px-2 py-0.5 num', n.badge === 'requests' ? 'bg-danger text-white' : 'bg-accent-strong text-white')}>{badge(n)}</span>
              )}
            </Link>
          ))}
        </nav>
        <div className="px-3 pb-4"><InstallButton variant="side" /></div>
      </aside>

      <div className="flex-1 min-w-0 flex flex-col">
        <TopBar me={me} title={current ? t(current.key) : ''} bellTick={bellTick} onMenu={() => setMore(true)} />
        <main className="flex-1 px-4 md:px-8 py-5 md:py-7 pb-28 md:pb-10 max-w-[1400px] w-full mx-auto">
          {pathAllowed(me.role, path) ? <div key={path} className="page-in">{children}</div> : (
            <div role="alert" className="mt-16 mx-auto max-w-md text-center grid gap-3 justify-items-center">
              <ShieldCheck size={40} className="text-muted" />
              <p className="text-[17px] font-semibold">{tAll('err.not_allowed')}</p>
              <Link href={me.role === 'dispatch' ? '/orders' : '/'} className="text-accent font-semibold underline">{tAll(me.role === 'dispatch' ? 'nav.orders' : 'nav.dashboard')}</Link>
            </div>
          )}
        </main>
      </div>

      {/* Phone bottom bar: Dashboard, Orders, Stock, Customers, More */}
      <nav className="no-print md:hidden fixed bottom-3 left-3 right-3 z-40 bg-surface border border-line rounded-nav h-16 flex items-stretch px-1"
        style={{ boxShadow: '0 1px 0 var(--line), 0 8px 24px rgba(0,0,0,.08)' }}>
        {BOTTOM.map((h) => items.find((n) => n.href === h)).filter((n): n is NavItem => !!n).map((n) => (
          <Link key={n.href} href={n.href} prefetch className={cx('flex-1 flex flex-col items-center justify-center gap-0.5 text-[11px] font-semibold rounded-icon m-1 relative',
            active(n.href) ? 'bg-primary text-on-primary' : 'text-muted')}>
            <n.icon size={22} strokeWidth={1.8} />
            <span className="truncate max-w-full px-1">{t(n.key)}</span>
            {badge(n) > 0 && <span key={badge(n)} className="bump absolute top-1 right-3 bg-danger text-white text-[10px] rounded-chip px-1.5 num">{badge(n)}</span>}
          </Link>
        ))}
        <button onClick={() => setMore(true)} className="flex-1 flex flex-col items-center justify-center gap-0.5 text-[11px] font-semibold text-muted m-1 relative">
          <MoreHorizontal size={22} /><span>{t('more')}</span>
          {counts.requests > 0 && <span className="absolute top-1 right-3 bg-danger text-white text-[10px] rounded-chip px-1.5 num">{counts.requests}</span>}
        </button>
      </nav>

      {more && (
        <div className="md:hidden fixed inset-0 z-50 bg-black/45" onClick={() => setMore(false)}>
          <div className="absolute bottom-0 left-0 right-0 bg-surface rounded-t-[14px] max-h-[80dvh] overflow-y-auto p-3 pb-6" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-center justify-between px-2 pb-2">
              <span className="h-display text-[21px]">{t('more')}</span>
              <button className="w-11 h-11 inline-flex items-center justify-center" onClick={() => setMore(false)} aria-label="close"><X size={20} /></button>
            </div>
            <div className="grid grid-cols-3 gap-2">
              {items.filter((n) => !BOTTOM.includes(n.href)).map((n) => (
                <Link key={n.href} href={n.href} prefetch onClick={() => setMore(false)}
                  className={cx('flex flex-col items-center gap-1.5 py-3 px-1 rounded-card border text-center text-[13px] font-semibold relative',
                    active(n.href) ? 'bg-primary text-on-primary border-primary' : 'border-line bg-bg')}>
                  <n.icon size={22} strokeWidth={1.8} />{t(n.key)}
                  {badge(n) > 0 && <span className="absolute top-1.5 right-1.5 bg-danger text-white text-[10px] rounded-chip px-1.5 num">{badge(n)}</span>}
                </Link>
              ))}
            </div>
            <InstallButton className="mt-3" />
          </div>
        </div>
      )}
    </div>
  );
}

/** Short two-tone "ding" made with WebAudio (no sound file to load). */
function ding() {
  try {
    const Ctx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    const ctx = new Ctx();
    [880, 1320].forEach((f, i) => {
      const o = ctx.createOscillator(); const g = ctx.createGain();
      o.frequency.value = f; o.type = 'sine';
      g.gain.setValueAtTime(0.0001, ctx.currentTime + i * 0.18);
      g.gain.exponentialRampToValueAtTime(0.3, ctx.currentTime + i * 0.18 + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + i * 0.18 + 0.35);
      o.connect(g).connect(ctx.destination); o.start(ctx.currentTime + i * 0.18); o.stop(ctx.currentTime + i * 0.18 + 0.4);
    });
  } catch { /* sound blocked until the first click: the toast still shows */ }
}

function TopBar({ me, title, bellTick, onMenu }: { me: Me; title: string; bellTick: number; onMenu: () => void }) {
  const t = useTranslations();
  const locale = useLocale() as Locale;
  const router = useRouter();
  const [theme, setTheme] = useState<'light' | 'dark'>('light');
  useEffect(() => { setTheme(document.documentElement.dataset.theme === 'dark' ? 'dark' : 'light'); }, []);
  const toggleTheme = () => {
    const n = theme === 'dark' ? 'light' : 'dark';
    setTheme(n); document.documentElement.dataset.theme = n;
    document.cookie = `theme=${n};path=/;max-age=31536000;samesite=lax`;
  };
  const setLang = async (l: Locale) => {
    document.cookie = `locale=${l};path=/;max-age=31536000;samesite=lax`;
    await sb().from('admins').update({ language: l }).eq('id', me.id); // choice saved per admin (PRD 4.1)
    router.refresh();
  };
  return (
    <header className="no-print sticky top-0 z-30 bg-bg/95 backdrop-blur-0 border-b border-line">
      <div className="flex items-center gap-2 md:gap-3 h-16 px-3 md:px-8 max-w-[1400px] mx-auto">
        <button className="md:hidden w-11 h-11 inline-flex items-center justify-center" onClick={onMenu} aria-label={t('nav.more')}><Menu size={22} /></button>
        <span className="md:hidden h-display text-[20px] truncate">{title}</span>
        <div className="flex-1 max-w-[520px] hidden md:block"><GlobalSearch /></div>
        <div className="flex-1 md:hidden" />
        <div className="hidden lg:flex bg-surface border border-line rounded-chip p-1 gap-1" role="group" aria-label={t('common.language')}>
          {locales.map((l) => (
            <button key={l} onClick={() => setLang(l)} className={cx('h-9 min-w-11 px-2 rounded-chip text-sm font-semibold', l === locale ? 'bg-primary text-on-primary' : 'text-text2 hover:bg-surface2')}>{localeChips[l]}</button>
          ))}
        </div>
        <select aria-label={t('common.language')} value={locale} onChange={(e) => setLang(e.target.value as Locale)}
          className="lg:hidden h-11 rounded-icon bg-surface2 px-2 text-sm font-semibold border-0">
          {locales.map((l) => <option key={l} value={l}>{localeChips[l]}</option>)}
        </select>
        <button onClick={toggleTheme} aria-label={t('common.theme')} title={t('common.theme')} className="w-11 h-11 rounded-icon bg-surface2 inline-flex items-center justify-center">
          {theme === 'dark' ? <Sun size={20} /> : <Moon size={20} />}
        </button>
        <BellMenu tick={bellTick} />
        <ProfileMenu me={me} />
      </div>
      <div className="md:hidden px-3 pb-3"><GlobalSearch /></div>
    </header>
  );
}

type Alert = { id: string; kind: string; title: string; link: string | null; read_at: string | null; created_at: string };
function BellMenu({ tick }: { tick: number }) {
  const t = useTranslations('bell');
  const locale = useLocale();
  const [open, setOpen] = useState(false);
  const [list, setList] = useState<Alert[]>([]);
  const ref = useRef<HTMLDivElement>(null);
  // read state is per panel user (0021): marking an alert read only clears it for me
  const load = useCallback(async () => {
    const { data } = await sb().from('admin_alerts').select('id, kind, title, link, created_at').order('created_at', { ascending: false }).limit(30);
    const rows = (data as Omit<Alert, 'read_at'>[]) ?? [];
    const { data: reads } = rows.length
      ? await sb().from('admin_alert_reads').select('alert_id, read_at').in('alert_id', rows.map((a) => a.id))
      : { data: [] };
    const seen = new Map(((reads as { alert_id: string; read_at: string }[]) ?? []).map((r) => [r.alert_id, r.read_at]));
    setList(rows.map((a) => ({ ...a, read_at: seen.get(a.id) ?? null })));
  }, []);
  useEffect(() => { load(); }, [load, tick]);
  useEffect(() => {
    const h = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener('click', h); return () => document.removeEventListener('click', h);
  }, []);
  const unread = list.filter((a) => !a.read_at).length;
  const markAll = async () => {
    await sb().rpc('mark_alerts_read', { p_id: null });
    load();
  };
  return (
    <div className="relative" ref={ref}>
      <button onClick={() => setOpen(!open)} aria-label={t('title')} className="w-11 h-11 rounded-icon bg-surface2 inline-flex items-center justify-center relative">
        <Bell size={20} />
        {unread > 0 && <span className="absolute -top-1 -right-1 bg-accent-strong text-white text-[11px] font-bold rounded-chip min-w-5 h-5 px-1 inline-flex items-center justify-center num">{unread > 99 ? '99+' : unread}</span>}
      </button>
      {open && (
        <div className="absolute right-0 top-12 w-[min(380px,calc(100vw-24px))] bg-surface border border-line rounded-card z-50 shadow-[0_8px_24px_rgba(0,0,0,.12)]">
          <div className="flex items-center justify-between px-4 py-3 border-b border-line">
            <span className="font-bold">{t('title')}</span>
            {unread > 0 && <button onClick={markAll} className="text-sm text-accent font-semibold">{t('markAll')}</button>}
          </div>
          <div className="max-h-[60dvh] overflow-y-auto">
            {list.length === 0 && <p className="p-6 text-center text-muted">{t('none')}</p>}
            {list.map((a) => (
              <a key={a.id} href={a.link ? safeNext(a.link) : '#'} onClick={() => { if (!a.read_at) sb().rpc('mark_alerts_read', { p_id: a.id }).then(); }}
                className={cx('block px-4 py-3 border-b border-line last:border-0 hover:bg-surface2', !a.read_at && 'bg-surface2/60')}>
                <div className="flex gap-2 items-start">
                  <span className={cx('mt-2 w-2 h-2 rounded-full shrink-0', !a.read_at ? 'bg-accent-strong' : 'bg-transparent')} />
                  <div className="min-w-0">
                    <div className="text-[13px] text-muted">{t(`kind.${a.kind}`)} · {dateTime(a.created_at, locale)}</div>
                    <div className="font-medium">{a.title}</div>
                  </div>
                </div>
              </a>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}

function ProfileMenu({ me }: { me: Me }) {
  const t = useTranslations();
  const toast = useToast();
  const [open, setOpen] = useState(false);
  const [pw, setPw] = useState(false);
  const [p1, setP1] = useState(''); const [p2, setP2] = useState('');
  const [busy, setBusy] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const h = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener('click', h); return () => document.removeEventListener('click', h);
  }, []);
  const signOut = async () => { await sb().auth.signOut(); window.location.href = '/login'; };
  const savePw = async () => {
    setBusy(true);
    const { error } = await sb().auth.updateUser({ password: p1 });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); setPw(false); setP1(''); setP2('');
  };
  return (
    <div className="relative" ref={ref}>
      <button onClick={() => setOpen(!open)} className="w-11 h-11 rounded-full bg-primary text-on-primary font-bold inline-flex items-center justify-center" aria-label={me.name}>
        {me.name.trim().charAt(0).toUpperCase()}
      </button>
      {open && (
        <div className="absolute right-0 top-12 w-64 bg-surface border border-line rounded-card z-50 shadow-[0_8px_24px_rgba(0,0,0,.12)] py-2">
          <div className="px-4 py-2 border-b border-line mb-1">
            <div className="font-bold truncate">{me.name}</div>
            <div className="text-sm text-muted truncate">{me.email}</div>
            <div className="text-[13px] mt-1 text-accent font-semibold">{t(`admins.role.${me.role}`)}</div>
          </div>
          <button onClick={() => { setPw(true); setOpen(false); }} className="w-full flex items-center gap-3 px-4 h-11 hover:bg-surface2"><KeyRound size={18} />{t('profile.changePassword')}</button>
          <button onClick={signOut} className="w-full flex items-center gap-3 px-4 h-11 hover:bg-surface2 text-danger"><LogOut size={18} />{t('profile.signOut')}</button>
        </div>
      )}
      <Dialog open={pw} onClose={() => setPw(false)} title={t('profile.changePassword')}
        footer={<Button busy={busy} disabled={!passwordOk(p1) || p1 !== p2} onClick={savePw}>{t('common.save')}</Button>}>
        <div className="grid gap-3">
          <Field label={t('profile.newPassword')} required hint={t('profile.pwHint')}><Input type="password" autoComplete="new-password" value={p1} onChange={(e) => setP1(e.target.value)} /></Field>
          <Field label={t('profile.repeatPassword')} required error={p2 && p1 !== p2 ? t('profile.pwMismatch') : null}><Input type="password" autoComplete="new-password" value={p2} onChange={(e) => setP2(e.target.value)} /></Field>
        </div>
      </Dialog>
    </div>
  );
}
